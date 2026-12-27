///|
/// 自然比较的核心：把字符串预编译成 `NaturalKey`，再按段逐位比较。
///
/// 比较的完整定义见 `PLAN.md`；要点：
/// 1. 段序列按字典序比较：先比第一段，不同就定胜负，否则比下一段；
///    一方段用完而另一方还有 → 短的在前（`"a"` < `"a1"`）。
/// 2. 数字段按**数值**比较，任意长度精确（不经过 Int / Double，不存在溢出或舍入）：
///    先去掉前导零比有效位数，再逐位比；数值相等时按 `LeadingZeros` 规则打破平局。
/// 3. 小数段按精确十进制比较：先比整数部分，再比小数部分（短的一侧补零）——
///    `1.5` 与 `1.50` 数值相等，再按 `LeadingZeros` 规则看原始字面量长度。
/// 4. 文本段按 Unicode 码点逐位比较（不是 UTF-16 码元，所以 U+E000 < U+10000 与
///    码点顺序一致）；`ignore_case` 时先做 ASCII 折叠比较，折叠后仍相等再按原始大小写比较。
/// 5. 一段文本对一段数字（只可能出现在段首：`"1a"` vs `"a1"`）：比较文本段首字符
///    与数字段首位数字的码点。于是 `'-'`(45) < `'0'`(48)、`'9'`(57) < `'a'`(97)，
///    数字在字符表里的位置不变：`"-1"` < `"1"` < `"a1"`。
/// 6. 路径模式：先按 `/` `\` 拆段，再对「段列表」整体按 1–5 比较；空段忽略，
///    所以 `"a//b/"` 与 `"a/b"` 等价。

///|
/// 预编译后的词法单元。文本段直接存 Unicode 码点数组（原始大小写），
/// 折叠在比较时按 `fold` 参数做，这样 `ignore_case` 的二次比较不用重新切词。
priv enum KeyToken {
  KText(Array[Int32])
  KNumber(String)
  KDecimal(String, String)
}

///|
pub struct NaturalKey {
  priv raw : String
  priv options : Options
  /// 非路径模式下只有一个元素；路径模式下每个路径段一个元素（空路径为 0 个）。
  priv components : Array[Array[KeyToken]]
}

///|
fn ascii_digit_code(s : String, i : Int32) -> Int32 {
  s[i].to_int()
}

///|
fn fold_code(c : Int32) -> Int32 {
  if c >= 65 && c <= 90 {
    c + 32
  } else {
    c
  }
}

///|
fn min_int(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn max_int(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
/// 文本段比较：按码点；`fold = true` 时先把 ASCII 大写折叠成小写。前缀短者在前。
fn cmp_text(a : Array[Int32], b : Array[Int32], fold : Bool) -> Int32 {
  let n = min_int(a.length(), b.length())
  let mut i = 0
  while i < n {
    let mut x = a[i]
    let mut y = b[i]
    if fold {
      x = fold_code(x)
      y = fold_code(y)
    }
    if x != y {
      return if x < y { -1 } else { 1 }
    }
    i = i + 1
  }
  if a.length() == b.length() {
    0
  } else if a.length() < b.length() {
    -1
  } else {
    1
  }
}

///|
/// 十进制数字串里第一个非 `'0'` 字符的下标；全是零（或空串）时返回长度。
fn first_nonzero(s : String) -> Int32 {
  let n = s.length()
  let mut i = 0
  while i < n && s[i] == '0' {
    i = i + 1
  }
  i
}

///|
/// 两个无符号整数串按数值比较（忽略前导零，任意长度精确）：-1 / 0 / 1。
fn cmp_int_value(a : String, b : String) -> Int32 {
  let ia = first_nonzero(a)
  let ib = first_nonzero(b)
  let la = a.length() - ia
  let lb = b.length() - ib
  if la != lb {
    return if la < lb { -1 } else { 1 }
  }
  let mut k = 0
  while k < la {
    let da = a[ia + k]
    let db = b[ib + k]
    if da != db {
      return if da < db { -1 } else { 1 }
    }
    k = k + 1
  }
  0
}

///|
/// 数值相等时按原始字面量长度打破平局：
/// `LongFirst` 长的在前，`ShortFirst` 短的在前，`Equal` 不管。
fn cmp_zero_pad(len_a : Int32, len_b : Int32, mode : LeadingZeros) -> Int32 {
  match mode {
    LongFirst => if len_a == len_b { 0 } else if len_a > len_b { -1 } else { 1 }
    ShortFirst =>
      if len_a == len_b {
        0
      } else if len_a < len_b {
        -1
      } else {
        1
      }
    Equal => 0
  }
}

///|
/// 精确十进制比较。`frac` 为空串表示没有小数部分（整数 token，或整数的 `.0`）。
/// `raw_len` 是原始字面量的长度：整数就是数字位数，小数是 `整数 + "." + 小数` 的位数。
fn cmp_decimal_parts(
  int_a : String,
  frac_a : String,
  raw_len_a : Int32,
  int_b : String,
  frac_b : String,
  raw_len_b : Int32,
  mode : LeadingZeros,
) -> Int32 {
  let c = cmp_int_value(int_a, int_b)
  if c != 0 {
    return c
  }
  let n = max_int(frac_a.length(), frac_b.length())
  let mut i = 0
  while i < n {
    let da = if i < frac_a.length() {
      ascii_digit_code(frac_a, i)
    } else {
      48 // '0'
    }
    let db = if i < frac_b.length() { ascii_digit_code(frac_b, i) } else { 48 }
    if da != db {
      return if da < db { -1 } else { 1 }
    }
    i = i + 1
  }
  cmp_zero_pad(raw_len_a, raw_len_b, mode)
}

///|
/// 数字 token 的首位数字码点（`'0'`–`'9'`）。
fn number_first_code(t : KeyToken) -> Int32 {
  match t {
    KNumber(s) => ascii_digit_code(s, 0)
    KDecimal(s, _) => ascii_digit_code(s, 0)
    KText(_) => -1
  }
}

///|
/// 文本段在段首对数字段：比较文本段首字符（可选折叠）与数字首位。
fn cmp_text_vs_number(
  codes : Array[Int32],
  number : KeyToken,
  fold : Bool,
) -> Int32 {
  let x = if fold { fold_code(codes[0]) } else { codes[0] }
  let y = number_first_code(number)
  if x < y {
    -1
  } else if x > y {
    1
  } else {
    0
  }
}

///|
/// 两个词法单元比较。`fold` 控制文本段是否做 ASCII 大小写折叠；`mode` 是
/// 数值相等时的前导零规则（小数部分还用它比较原始字面量长度）。
fn cmp_key_token(
  a : KeyToken,
  b : KeyToken,
  fold : Bool,
  mode : LeadingZeros,
) -> Int32 {
  match (a, b) {
    (KText(x), KText(y)) => cmp_text(x, y, fold)
    (KNumber(x), KNumber(y)) => {
      let c = cmp_int_value(x, y)
      if c != 0 {
        c
      } else {
        cmp_zero_pad(x.length(), y.length(), mode)
      }
    }
    (KDecimal(ai, af), KDecimal(bi, bf)) =>
      cmp_decimal_parts(
        ai,
        af,
        ai.length() + 1 + af.length(),
        bi,
        bf,
        bi.length() + 1 + bf.length(),
        mode,
      )
    (KNumber(x), KDecimal(yi, yf)) =>
      cmp_decimal_parts(
        x,
        "",
        x.length(),
        yi,
        yf,
        yi.length() + 1 + yf.length(),
        mode,
      )
    (KDecimal(xi, xf), KNumber(y)) =>
      cmp_decimal_parts(
        xi,
        xf,
        xi.length() + 1 + xf.length(),
        y,
        "",
        y.length(),
        mode,
      )
    (KText(x), _) => cmp_text_vs_number(x, b, fold)
    (_, KText(y)) => -cmp_text_vs_number(y, a, fold)
  }
}

///|
/// 两个词法单元序列比较：按位比较，前缀短者在前。
fn cmp_tokens(
  a : Array[KeyToken],
  b : Array[KeyToken],
  fold : Bool,
  mode : LeadingZeros,
) -> Int32 {
  let n = min_int(a.length(), b.length())
  let mut i = 0
  while i < n {
    let c = cmp_key_token(a[i], b[i], fold, mode)
    if c != 0 {
      return c
    }
    i = i + 1
  }
  if a.length() == b.length() {
    0
  } else if a.length() < b.length() {
    -1
  } else {
    1
  }
}

///|
/// 路径段列表比较：先比第一个路径段（按完整词法单元序列），相同再比下一段；
/// 段序列前缀短者在前。
fn cmp_component_seq(
  a : Array[Array[KeyToken]],
  b : Array[Array[KeyToken]],
  fold : Bool,
  mode : LeadingZeros,
) -> Int32 {
  let n = min_int(a.length(), b.length())
  let mut i = 0
  while i < n {
    let c = cmp_tokens(a[i], b[i], fold, mode)
    if c != 0 {
      return c
    }
    i = i + 1
  }
  if a.length() == b.length() {
    0
  } else if a.length() < b.length() {
    -1
  } else {
    1
  }
}

///|
fn key_token_of(t : Token) -> KeyToken {
  match t {
    Text(s) => {
      let codes : Array[Int32] = []
      for c in s.to_array() {
        codes.push(c.to_int())
      }
      KText(codes)
    }
    Number(s) => KNumber(s)
    Decimal(i, f) => KDecimal(i, f)
  }
}

///|
fn build_component(s : String, decimal : Bool) -> Array[KeyToken] {
  let out : Array[KeyToken] = []
  for t in tokenize(s, decimal~) {
    out.push(key_token_of(t))
  }
  out
}

///|
/// 把字符串按选项预编译成比较键。一次 `sort` 里每个字符串只切一次词，
/// 比较时不再解析字符串。
pub fn NaturalKey::new(
  s : String,
  options~ : Options = Options::default(),
) -> NaturalKey {
  let components : Array[Array[KeyToken]] = []
  if options.path {
    for part in path_components(s) {
      components.push(build_component(part, options.decimal))
    }
  } else {
    components.push(build_component(s, options.decimal))
  }
  NaturalKey::{ raw: s, options, components, }
}

///|
/// 原始字符串。
pub fn NaturalKey::source(self : NaturalKey) -> String {
  self.raw
}

///|
/// 构造这个键时用的选项。
pub fn NaturalKey::options(self : NaturalKey) -> Options {
  self.options
}

///|
/// 比较两个键：-1（self 在前）/ 0（等价）/ 1（self 在后）。
///
/// 先按 `ignore_case`（若开启则折叠比较，否则原样比较）；折叠后仍相等且开启了
/// `ignore_case`，再按原始大小写比较一次（`A1` < `a1`）。两端应使用同一组选项构造。
pub fn NaturalKey::compare(self : NaturalKey, other : NaturalKey) -> Int32 {
  let fold = self.options.ignore_case
  let mode = self.options.leading_zeros
  let c = cmp_component_seq(self.components, other.components, fold, mode)
  if c != 0 {
    return c
  }
  if fold {
    return cmp_component_seq(self.components, other.components, false, mode)
  }
  0
}

///|
/// 自然比较两个字符串：-1（a 在前）/ 0（等价）/ 1（a 在后）。
///
/// 示例（默认选项）：`compare("file2", "file10") == -1`。
pub fn compare(
  a : String,
  b : String,
  options~ : Options = Options::default(),
) -> Int32 {
  let ka = NaturalKey::new(a, options~)
  let kb = NaturalKey::new(b, options~)
  ka.compare(kb)
}

///|
/// 默认选项下的自然比较，等价于 `compare(a, b)`。
pub fn natural_compare(a : String, b : String) -> Int32 {
  compare(a, b)
}

///|
/// 按给定选项判断两个字符串是否等价（`compare == 0`）。
pub fn equal(
  a : String,
  b : String,
  options~ : Options = Options::default(),
) -> Bool {
  compare(a, b, options~) == 0
}
