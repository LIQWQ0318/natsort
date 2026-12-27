///|
/// 词法单元：字符串被切成「文本段」和「数字段」。
///
/// 切分规则（教科书式的自然排序）：
/// - 连续 ASCII 数字 `0`–`9` 是一个数字段；其余连续字符是一个文本段；
/// - 各段始终交替出现；
/// - 非 ASCII 数字（如阿拉伯-印度数字 `٠١٢`）按普通文本处理，只认 ASCII 数字。
///
/// 小数模式（`decimal = true`）下，如果数字段紧跟 `.` 且 `.` 后还有至少一个
/// ASCII 数字，则整个 `整数部分 . 小数部分` 合成一个 `Decimal` 段：
/// `1.10` 是一个小数（不是 `1` + `.` + `10`），`1.` 仍是 `Number("1")` + `Text(".")`，
/// `.5` 仍是 `Text(".")` + `Number("5")`，`1.2.3` 是 `Decimal("1","2")` + `Text(".")` + `Number("3")`。
/// 没有指数、没有正负号 —— `-` `+` 属于文本段。

///|
/// 一个词法单元。数字段保存**原始字面量**（前导零 / 末尾零都保留），
/// 比较时再做数值归一化。
#derive(Eq, Debug)
pub(all) enum Token {
  /// 一段非数字文本（原始字符）。
  Text(String)
  /// 一段连续 ASCII 数字（原始字面量，如 `"007"`）。
  Number(String)
  /// 小数模式下的「整数部分 . 小数部分」（两段原始数字，如 `Decimal("1", "50")`）。
  Decimal(String, String)
}

///|
/// 文本形式：`Text("file")`、`Number("10")`、`Decimal("1", "50")`。
pub impl Show for Token with fn to_string(self) -> String {
  match self {
    Text(s) => "Text(\"\{s}\")"
    Number(s) => "Number(\"\{s}\")"
    Decimal(i, f) => "Decimal(\"\{i}\", \"\{f}\")"
  }
}

///|
pub extend Token with Show::{to_string}

///|
/// 是不是 ASCII 数字 `0`–`9`。
fn is_ascii_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
/// `chars[start..end)` → `String`。
fn slice_to_string(chars : Array[Char], start : Int32, end : Int32) -> String {
  let sb = StringBuilder()
  let mut i = start
  while i < end {
    sb.write_char(chars[i])
    i = i + 1
  }
  sb.to_string()
}

///|
/// 把字符数组切成词法单元。`decimal = false` 时不会产生 `Decimal`。
fn tokenize_chars(chars : Array[Char], decimal : Bool) -> Array[Token] {
  let out : Array[Token] = []
  let n = chars.length()
  let mut i = 0
  while i < n {
    let c = chars[i]
    if is_ascii_digit(c) {
      let start = i
      while i < n && is_ascii_digit(chars[i]) {
        i = i + 1
      }
      if decimal && i + 1 < n && chars[i] == '.' && is_ascii_digit(chars[i + 1]) {
        let dot = i
        i = i + 1
        let fstart = i
        while i < n && is_ascii_digit(chars[i]) {
          i = i + 1
        }
        out.push(
          Token::Decimal(
            slice_to_string(chars, start, dot),
            slice_to_string(chars, fstart, i),
          ),
        )
      } else {
        out.push(Token::Number(slice_to_string(chars, start, i)))
      }
    } else {
      let start = i
      while i < n && !is_ascii_digit(chars[i]) {
        i = i + 1
      }
      out.push(Token::Text(slice_to_string(chars, start, i)))
    }
  }
  out
}

///|
/// 把一个字符串切成词法单元（不做路径拆分）。
///
/// `tokenize("img12.png")` → `[Text("img"), Number("12"), Text(".png")]`；
/// `tokenize("v1.10", decimal=true)` → `[Text("v"), Decimal("1", "10")]`。
pub fn tokenize(s : String, decimal~ : Bool = false) -> Array[Token] {
  tokenize_chars(s.to_array(), decimal)
}

///|
/// 按 `/` 和 `\` 拆分路径，丢掉空段（首尾分隔符、连续分隔符都不产生空段）。
///
/// `path_components("a//b/")` → `["a", "b"]`；
/// `path_components("/")` → `[]`；`path_components("")` → `[]`。
pub fn path_components(s : String) -> Array[String] {
  let out : Array[String] = []
  let chars = s.to_array()
  let n = chars.length()
  let mut start = 0
  let mut i = 0
  while i <= n {
    if i == n || chars[i] == '/' || chars[i] == '\\' {
      if i > start {
        out.push(slice_to_string(chars, start, i))
      }
      start = i + 1
    }
    i = i + 1
  }
  out
}
