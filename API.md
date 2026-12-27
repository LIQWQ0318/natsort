# API — natsort

包名 `LIQWQ0318/natsort/src`。接口与 `src/pkg.generated.mbti` 一致。CLI 在 `cmd/natsort`（`LIQWQ0318/natsort/cmd/natsort`）。

## 语义

### 词法单元 `Token`

`tokenize(s, decimal?)` 把字符串切成严格交替的文本段与数字段：

| 变体 | 含义 | 例子 |
|---|---|---|
| `Text(String)` | 一段非 ASCII 数字的字符（原样） | `"img"`、`".png"`、`"-"` |
| `Number(String)` | 一段连续的 ASCII `0`–`9`（原始字面量，保留前导零） | `"007"`、`"12"` |
| `Decimal(String, String)` | 仅 `decimal = true`：`数字 '.' 数字` 合并（整数部分, 小数部分，原始字面量） | `"1.10"` → `Decimal("1", "10")` |

- 只有 ASCII `0`–`9` 是数字；阿拉伯-印度数字 `١٢`、全角 `１２`、上标 `²³` 都按文本处理。
- 小数模式：数字段紧跟 `.` 且 `.` 后还有至少一个 ASCII 数字才合并。`1.` → `Number("1") + Text(".")`；`.5` → `Text(".") + Number("5")`；`1..2` → `Number("1") + Text("..") + Number("2")`；`1.2.3` → `Decimal("1","2") + Text(".") + Number("3")`。没有指数，没有正负号（`-`、`+` 是文本）。
- 无损：把每个 token 的原始文本拼回去（`Decimal` 用 `整数 + "." + 小数`）恰好等于输入。

### 比较规则

两个字符串各自切成 token 序列后逐段比较（字典序；一方先结束则短的在前）：

| 左 vs 右 | 规则 |
|---|---|
| `Text` vs `Text` | 按 Unicode 码点逐位；前缀短者在前。 |
| `Number` vs `Number` | 按精确无符号整数值（去前导零，比有效位数再逐位）；相等时按 `LeadingZeros` 比原始数字位数。 |
| `Decimal` vs `Decimal`、`Number` vs `Decimal` | 按精确十进制值：先比整数部分，再比小数部分（短侧补零）；相等时按 `LeadingZeros` 比原始字面量长度（`Decimal` 含小数点，`1.50` 长度 4）。 |
| `Text` vs 数字/小数 | 只可能出现在 token 0（段类型交替）。比较文本首字符码点与数字首位字符码点：`'-'`(45) < `'0'`(48) … `'9'`(57) < `'a'`(97)。所以 `"-1"` < `"1"` < `"a1"`。 |

`ignore_case`（整串两遍比较）：开启时比较键等价于 `(folded_key, raw_key)` 的字典序——先把两个字符串的每个 `Text` token 做 ASCII 折叠（仅 `A`–`Z` → `a`–`z`，非 ASCII 字母不折叠），按上表规则比较**整个折叠后的 token 序列**；只有整个折叠序列相等时，才用未折叠的原始 token 序列再比一遍（路径模式下对整个段列表做同样的两遍比较）。例：`A2` > `a1`（折叠后 `a2 > a1`，数字先定胜负）；`A1` < `a1`（折叠后全等，原始大小写打破平局）。

`compare` 的返回值恒为 `-1` / `0` / `1`（左在前 / 等价 / 左在后），满足全序前序公理（`INVARIANTS.md` I-1）。

`LeadingZeros`（数值相等时按原始字面量位数打破平局）：

- `LongFirst`（默认）：位数更多的在前。`001` < `01` < `1`。
- `ShortFirst`：位数更少的在前。`1` < `01` < `001`。
- `Equal`：数值相等即等价（`compare == 0`，稳定排序保持输入顺序）。`001` ≡ `1`。

（`decimal = true` 的小数模式下）数值相等的 `Decimal` / 整数字面量同样按原始字面量长度（含 `.`）打破平局：

- `LongFirst`：`1.50` < `1.5`（字面量更长）；`1.0` < `1`。
- `ShortFirst`：`1.5` < `1.50`。
- `Equal`：`1.5` ≡ `1.50`；`1` ≡ `1.0`。

默认选项（`decimal = false`）下 `.` 是普通文本：`1.50` 切成 `Number("1") Text(".") Number("50")`，`1.5` 切成 `Number("1") Text(".") Number("5")`，所以 `1.5` < `1.50`（`compare("1.50", "1.5") == 1`）；`1` 是 `1.0` 的 token 前缀，所以 `1` < `1.0`（`compare("1", "1.0") == -1`，与 `LeadingZeros` 无关）。

路径模式（`Options.path = true`）：

- `path_components(s)` 按 `/` 和 `\` 拆分，**丢弃空段**（首尾分隔符、重复分隔符都不产生段）。`"a//b/"` → `["a", "b"]`；`"/"`、`""` → `[]`。
- 逐段按上面的规则比较；段列表前缀短者在前。`a/b` < `a/b/c`；`a/b` ≡ `a//b/` ≡ `/a/b`；`""` ≡ `"/"`。
- 例：`a/b` < `a-b`（路径模式第一段 `a` < `a-b`），而默认模式下 `"a/b"` > `"a-b"`（`'/'` 47 > `'-'` 45）。

### 选项 `Options`

| 字段 | 默认 | 说明 |
|---|---|---|
| `ignore_case : Bool` | `false` | `true` 时整串两遍比较：先比较整体 ASCII 折叠后的 token 序列，整体相等时再按原始大小写比较（`(folded_key, raw_key)` 字典序；`A2 > a1`、`A1 < a1`）。 |
| `decimal : Bool` | `false` | `true` 时启用 `Decimal` 段（精确小数），否则 `.` 只是文本。 |
| `path : Bool` | `false` | `true` 时按路径段比较（见上）。 |
| `leading_zeros : LeadingZeros` | `LongFirst` | 数值相等时按字面量位数打破平局。 |

`Options::default()` 返回 `{ ignore_case: false, decimal: false, path: false, leading_zeros: LongFirst }`。`Options` 是 `pub(all)`，可用结构体更新：`{ ..Options::default(), ignore_case: true }`。

## 类型

### `LeadingZeros`

```moonbit
#derive(Eq, Debug)
pub(all) enum LeadingZeros {
  LongFirst
  ShortFirst
  Equal
}
```

### `Options`

```moonbit
#derive(Eq, Debug)
pub(all) struct Options {
  ignore_case : Bool
  decimal : Bool
  path : Bool
  leading_zeros : LeadingZeros
}

pub fn Options::default() -> Options
```

### `Token`

```moonbit
#derive(Eq, Debug)
pub(all) enum Token {
  Text(String)
  Number(String)
  Decimal(String, String)
}

pub fn Token::to_string(Self) -> String   // Show 输出：Text("a") / Number("10") / Decimal("1", "50")
pub impl Show for Token
```

### `NaturalKey`

```moonbit
pub struct NaturalKey { /* private */ }

pub fn NaturalKey::new(s : String, options? : Options = Options::default()) -> NaturalKey
pub fn NaturalKey::compare(self : NaturalKey, other : NaturalKey) -> Int
pub fn NaturalKey::source(self : NaturalKey) -> String
pub fn NaturalKey::options(self : NaturalKey) -> Options
```

把字符串按选项**预编译**成比较键：一次切词、多次比较（`sort` / `sort_by` 内部就是这么做的）。`compare` 返回 `-1` / `0` / `1`，与 `compare(source(), other.source(), options)` 一致。两端应使用同一组选项构造；`compare` 使用 `self` 的选项（`ignore_case` / `leading_zeros`）。

## 函数

```moonbit
pub fn tokenize(s : String, decimal? : Bool = false) -> Array[Token]
pub fn path_components(s : String) -> Array[String]

pub fn compare(a : String, b : String, options? : Options = Options::default()) -> Int
pub fn natural_compare(a : String, b : String) -> Int
pub fn equal(a : String, b : String, options? : Options = Options::default()) -> Bool

pub fn sort(items : Array[String], options? : Options = Options::default()) -> Array[String]
pub fn[T] sort_by(items : Array[T], key : (T) -> String, options? : Options = Options::default()) -> Array[T]
pub fn sort_in_place(items : Array[String], options? : Options = Options::default()) -> Unit
pub fn sort_unique(items : Array[String], options? : Options = Options::default()) -> Array[String]
pub fn is_sorted(items : Array[String], options? : Options = Options::default()) -> Bool
```

- `tokenize(s, decimal?)`：见「词法单元」。
- `path_components(s)`：按 `/` `\` 拆路径，丢弃空段，不修改输入。
- `compare(a, b, options?)`：自然比较，返回 `-1` / `0` / `1`。
- `natural_compare(a, b)`：等价于 `compare(a, b)`（默认选项）。
- `equal(a, b, options?)`：`compare(a, b, options) == 0`。
- `sort(items, options?)`：返回**新数组**，稳定（比较为 0 的元素保持输入顺序），不修改 `items`。
- `sort_by(items, key, options?)`：按字符串键 `key(x)` 稳定排序任意类型的元素（记录、文件条目、表格行等），返回**新数组**，不修改 `items`；键比较为 0 的元素保持输入顺序。每个元素只调用一次 `key`，其 `NaturalKey` 只编译一次（比较时不再切词）；选项语义与 `sort` 完全相同（`ignore_case` / `decimal` / `path` / `leading_zeros`）。空数组与单元素是平凡情形。`sort(items, options)` 等价于恒等键的 `sort_by`，两者共用同一个归并实现。
- `sort_in_place(items, options?)`：原地稳定排序，结果与 `sort(items, options)` 一致。
- `sort_unique(items, options?)`：稳定排序后按相邻比较去重（每组等价只保留排序后最先出现的一个；因排序稳定，即输入中先出现者）。
- `is_sorted(items, options?)`：是否非递减（空数组与单元素为 `true`）。

## CLI — `cmd/natsort`

```text
natsort compare --items <a,b> | --file <path> [options]     print -1, 0 or 1
natsort sort    --items <a,b,c> | --file <path> [options]   print items in natural order, one per line
natsort unique  --items <a,b,c> | --file <path> [options]   print sorted items with equivalent duplicates removed
natsort check   --items <a,b,c> | --file <path> [options]   print 'sorted' or 'not sorted'; exit 1 when not sorted
natsort key     --items <a,b,c> | --file <path> [--decimal] print the token breakdown of each item
natsort help | --help | -h
```

**输入**（`--items`、`--item` 与 `--file` 恰选其一；同时给两种及以上是 `mutually exclusive` 用法错误，退出 2）

- `--items <a,b,c>`：按 `,` 切分，保留空 token（`--items ""` 是 1 个空字符串项，`--items "b,a,"` 是 `["b","a",""]`）。项内含逗号时用 `--item` 或 `--file`。
- `--item <value>`：**可重复**的值选项（整个 CLI 里唯一允许重复出现的选项）：每一次出现恰好贡献一个 item，原样使用（不按逗号或换行切分；`--item ""` 是一个空字符串项）。`--item value` 与 `--item=value` 等价；`--item=--x` 传入字面量 `--x`，`--item --x` 按「下一个 token 以 `--` 开头视为缺少值」处理；任何一次出现缺少值都是用法错误（退出 2，`option --item requires a value`）。例：`sort --item "Doe, John" --item "Doe, Jane"` 输出 `Doe, Jane`、`Doe, John`。`compare` 用 `--item` 时仍要求恰好 2 项。
- `--file <path>`：UTF-8 文本，每行一项：`\n` 分行，每行去掉一个行尾 `\r`（LF / CRLF 都接受）；末尾换行不产生额外空项；中间空行是合法的空字符串项；空文件是 0 项；开头的一个 UTF-8 BOM（U+FEFF）被忽略。严格 UTF-8 解码：非法字节是数据错误，不做 lossy 替换。加 `--nul` 时改为按 NUL（`U+0000`）切分且每个字段原样使用（不剥 `\r`、不剥 BOM），见选项 `--nul`。

**选项**（`compare` / `sort` / `unique` / `check` 接受 `--ignore-case` / `--decimal` / `--path` / `--leading-zeros`；`sort` / `unique` / `check` 另外接受 `--reverse`；五个子命令都接受仅用于 `--file` 的 `--nul`；`key` 只接受 `--decimal` 与 `--nul`）

- `--ignore-case`：`Options.ignore_case = true`。
- `--decimal`：`Options.decimal = true`。
- `--path`：`Options.path = true`。
- `--leading-zeros long-first | short-first | equal`：`Options.leading_zeros`，默认 `long-first`。
- `--reverse`（仅 `sort` / `unique` / `check`）：按自然序降序，与上面四个选项正交（方向只属于 CLI，`Options` 没有方向字段）。
  - `sort --reverse`：按自然序降序输出且**保持稳定**——等价类按降序排列，同一等价类内部的元素保持输入顺序（不是把升序结果简单倒过来）。例：`sort --items a1,a01,b2,a2 --leading-zeros equal --reverse` → `b2`、`a2`、`a1`、`a01`。
  - `unique --reverse`：等价类与保留的代表元素和不加 `--reverse` 时完全相同（每类保留输入中最先出现者），只是等价类按降序输出。例：`unique --items a1,a01,a1,a2 --leading-zeros equal --reverse` → `a2`、`a1`。
  - `check --reverse`：当且仅当每个相邻对都满足 `compare(items[i-1], items[i]) >= 0` 时打印 `sorted` 并退出 0，否则打印 `not sorted` 并退出 1；空输入与单项视为已排序。例：`check --items file10,file2,file1 --reverse` → `sorted`（0）；`check --items file1,file2 --reverse` → `not sorted`（1）。
  - `compare` / `key` 不接受 `--reverse`（未知选项，退出 2）。
- `--nul`（仅与 `--file` 同用；`compare` / `sort` / `unique` / `check` / `key` 五个子命令都接受）：把严格解码后的 UTF-8 文本按 NUL 字符（`U+0000`）切分，每个字段原样成为一项。
  - `a\0b\0c` → `a`、`b`、`c`；末尾的 NUL 不产生额外空项（`a\0` → 1 项）；空文件 → 0 项；`\0` → 1 个空字符串项；中间连续 NUL 产生空字符串项（`a\0\0b` → `a`、`""`、`b`）。
  - 字段里的 `\n`、`\r` 与开头的 U+FEFF（BOM）都原样保留：不做 `\r` 剥离，也不剥离 BOM。
  - 解码仍严格：非法 UTF-8 或读不到文件是数据错误（退出 1）。无 `--nul` 时 `--file` 行为完全不变。
  - 与 `--items` 或 `--item` 同用、或没有任何输入来源（如 `sort --nul`）是用法错误（退出 2，`option --nul can only be used with --file`）；`--nul=true` 是「开关不接受值」（退出 2）；重复 `--nul` 是重复选项错误（退出 2）。

**语法与错误**

- `--key value` 与 `--key=value` 等价；布尔开关（`--ignore-case` / `--decimal` / `--path` / `--reverse` / `--nul`）不带值（`--ignore-case=true`、`--reverse=true`、`--nul=true` 是用法错误）。
- 未知选项、重复选项（`--item` 除外，它是唯一允许重复的选项）、位置参数（含 `--`）、缺失值（含任一 `--item` 缺值）、空 `--file` 路径、非法 `--leading-zeros` 值、输入来源同时给两种及以上、`--nul` 未与 `--file` 同用 → 用法错误（退出码 2）。
- 无法读取 `--file` 或文件不是合法 UTF-8 → 数据错误（退出码 1）。
- `compare` 要求恰好 2 项，否则用法错误（退出码 2）。
- 没有任何参数调用 `natsort`：把完整用法文本打印到 stderr 并退出 2。这属于用法错误，但首行是用法标题 `natsort — natural (human-friendly) string ordering`，没有 `natsort: …` 前缀，也没有 `run 'natsort help' for usage` 行。
- 错误走 stderr（用法错误首行 `natsort: …` 并附 `run 'natsort help' for usage`；数据错误首行 `error: …`；无参数调用除外，见上一条）。

**输出与退出码**

| 命令 | stdout | 退出码 |
|---|---|---|
| `compare` | `-1` / `0` / `1` | 0 |
| `sort` / `unique` | 每行一项 | 0 |
| `check` | `sorted` 或 `not sorted` | 0 已排序 / 1 未排序 |
| `key` | 每项一行 `#<i>: Text("img") Number("12") Text(".png")`；无 token 的项打印 `#<i>: (empty)` | 0 |
| `help` | 用法文本（逐行） | 0 |
| 任意 | — | 1 数据错误 / 2 用法错误 |
