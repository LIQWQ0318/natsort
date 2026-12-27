# natsort — 实现规格（v1）

> 本文件是实现与测试的**契约**。实现必须逐条满足，测试必须逐条锁定。

## 0. 范围与命名

```text
src/
  options.mbt    Options、LeadingZeros
  token.mbt      Token、tokenize、path_components
  compare.mbt    NaturalKey、compare、natural_compare、equal
  sort.mbt       sort、sort_by、sort_in_place、sort_unique、is_sorted
cmd/natsort/     CLI：compare / sort / unique / check / key / help
scripts/
  oracle.py      独立 Python 参考实现（两条独立算法 + selfcheck）
  gen_golden.py  黄金向量生成器 → src/golden_test.mbt
  gen_fuzz.py    确定性随机差分生成器 → src/fuzz_test.mbt
  crosscheck_external.py  与 Python natsort 8.4.0 / GNU sort -V 的可选对照
```

**范围内**：ASCII 数字段的自然排序（任意长度精确整数）；可选精确十进制段；三种前导零 / 字面量位数规则；ASCII 大小写不敏感 + 原始大小写 tie-break；`/` `\` 路径逐段比较；稳定排序、去重、有序检查；独立 oracle 交叉验证；CLI（含 `sort` / `unique` / `check` 的稳定降序开关 `--reverse`）。

**不在范围内**：locale 排序（UCA / DUCET）；非 ASCII 数字（阿拉伯-印度、全角、上标都按文本）；负数 / 正号 / 指数 / 千分位；文件名后缀特例（GNU filevercmp 的 `.` `~` 规则）；库级排序方向选项（`Options` 没有方向字段，降序只在 CLI 层实现为 `--reverse`）；stdin 管道（三个后端没有可用的同步 stdin，统一用 `--items` / `--item` / `--file`）。

## 1. 硬约束

1. **确定性 / 跨后端一致**：输出只依赖输入与选项，不依赖宿主平台、时钟、随机数、locale。`wasm` / `wasm-gc` / `js` 三后端结果一致。
2. **精确**：数字不经过 `Int` / `UInt64` / `Double`，任意长度不溢出不舍入（整数按十进制字符串逐位，小数按字符串补零逐位）。
3. **只认 ASCII 数字**：`0`–`9`；其它 Unicode 数字按文本。
4. **只依赖 core**：`src` 不 import 任何包（`src/moon.pkg` 无 import）；CLI 另外使用 `moonbitlang/x` 的 `fs` / `encoding` / `sys` 与 `core/env`。
5. **拒绝静默修正**：CLI 对未知 / 重复 / 位置参数、缺值、非法枚举值、`compare` 项数不对一律用法错误（2）；无法读文件 / 非法 UTF-8 是数据错误（1）；非法 UTF-8 不做 lossy 替换。
6. **显式契约 + 独立对拍**：比较规则完全定义在本文件；期望值由 `scripts/oracle.py` 生成且经其第二条实现复核。

## 2. 词法

```text
number  ::= [0-9]+
decimal ::= number '.' number                （仅 decimal = true）
token   ::= text | number | decimal           （text = 一段不含 ASCII 数字的字符）
```

- token 严格交替：文本 / 数字（小数算数字）。
- 小数只在「数字段后紧跟 `.` 且 `.` 后还有数字」时合并；`1.` `.5` `1..2` `1.2.3` 的分割见 `API.md`。
- 无损：token 原始文本拼接等于输入。

## 3. 选项

`Options { ignore_case, decimal, path, leading_zeros }`，默认 `false, false, false, LongFirst`。
`LeadingZeros`：`LongFirst`（字面量位数多的在前，默认）/ `ShortFirst`（少在前）/ `Equal`（数值相等即等价）。

## 4. 比较规则

1. token 序列字典序；前缀短者在前。
2. `Text` vs `Text`：按 Unicode 码点；前缀短者在前。
3. `Number` vs `Number`：按精确整数值（去前导零 → 比有效位数 → 逐位）；数值相等时按 `LeadingZeros` 比较原始位数。
4. `Decimal` vs `Decimal`、`Number` vs `Decimal`：整数部分按精确整数值；小数部分补 `'0'` 到等长逐位；数值相等时按 `LeadingZeros` 比较原始字面量长度（`Decimal` 含 `.`）。
5. `Text` vs 数字：只在 token 0 出现；比较文本首字符码点与数字首位字符码点。
6. `ignore_case`（整串两遍比较）：开启时比较键等价于 `(folded_key, raw_key)` 的字典序——先把两个字符串的每个 `Text` token 做 ASCII 折叠（仅 `A`–`Z`→`a`–`z`，非 ASCII 字母不折叠），按规则 1–5 比较**整个折叠后的 token 序列**；只有整个折叠序列相等时，才用未折叠的原始 token 序列按规则 1–5 再比一遍。例：`A2` > `a1`（折叠后 `a2 > a1`，数字先定胜负）；`A1` < `a1`（折叠后全等，原始大小写打破平局）。
7. 路径模式：先用 `path_components` 按 `/` `\` 拆段并丢弃空段，再对段列表逐段按 1–6 比较；少于两段的先结束。空路径与只有分隔符的路径都是 0 段、互相等价。

`compare(a, b, options?) -> -1 | 0 | 1`；`equal := compare == 0`；`NaturalKey::compare` 与 `compare` 等价。
数学性质：自反、反对称、传递（全序前序）—— 见 `INVARIANTS.md` I-1。

## 5. 排序

- `sort(items, options?)`：稳定排序（相等键保持输入顺序），返回新数组，不修改输入。
- `sort_by(items, key, options?)`：对任意类型的元素按字符串键 `key(x)` 稳定排序（键相等的元素保持输入顺序），返回新数组，不修改输入；每个元素只调用一次 `key`、只编译一次 `NaturalKey`（比较时不再切词）；选项语义与 `sort` 完全相同。空数组与单元素是平凡情形。
- `sort_in_place(items, options?)`：原地稳定排序，结果 == `sort`。
- `sort_unique(items, options?)`：排序后相邻比较去重，保留每组最先出现者。
- `is_sorted(items, options?)`：相邻 `compare <= 0`。
- 实现：自底向上归并排序（`c <= 0` 取左半保证稳定），`sort` 与 `sort_by` 共用同一个归并核心（`sort` 就是恒等键的 `sort_by`），每个元素只编译一次 `NaturalKey`。

## 6. CLI（`cmd/natsort`）

| 子命令 | 输入 | 输出 | 退出码 |
|---|---|---|---|
| `compare` | 恰 2 项 | `-1` / `0` / `1` | 0 |
| `sort` | ≥ 0 项 | 每行一项 | 0 |
| `unique` | ≥ 0 项 | 每行一项 | 0 |
| `check` | ≥ 0 项 | `sorted` / `not sorted` | 0 / 1 |
| `key` | ≥ 0 项（`--items` / `--item` / `--file` / `--nul` / `--decimal`） | 每项一行 `#i: <tokens>` | 0 |
| `help` / `--help` / `-h` | 无参数 | 用法文本 | 0 |

- 输入三选一：`--items <a,b,c>`（`,` 切分保留空 token）、`--item <value>`（可重复，每次出现原样贡献一个 item，不按逗号或换行切分，`--item ""` 是一个空字符串项）或 `--file <path>`（UTF-8；`\n` 分行、去行尾 `\r`、末尾换行不产生空项、中间空行是空字符串项、空文件 0 项、开头一个 UTF-8 BOM 忽略、严格 UTF-8）。同时给两种及以上是「mutually exclusive」用法错误（退出 2），一种都没给也是用法错误（退出 2）。
- `--item` 是唯一允许重复出现的选项：每次出现贡献一个 item；任一次出现缺少值（在末尾或下一个 token 以 `--` 开头）是用法错误（退出 2）。其它选项重复仍报「more than once」。`--item value` 与 `--item=value` 等价，`--item=--x` 传字面量 `--x`。
- 选项：`--ignore-case`、`--decimal`、`--path`、`--leading-zeros long-first|short-first|equal`；`sort` / `unique` / `check` 另外接受 `--reverse`；五个子命令都接受仅用于 `--file` 的 `--nul`（`compare` / `key` 的 `--nul` 也只能配 `--file`）；`key` 只接受 `--decimal` 与 `--nul`。`compare` 用 `--item` 时仍要求恰好 2 项。
- `--nul`（只影响 `--file` 的切分方式）：把严格解码后的 UTF-8 文本按 NUL 字符（`U+0000`）切分，每个字段原样成为一项——`a\0b\0c` → `a`、`b`、`c`；末尾 NUL 不产生额外空项（`a\0` → 1 项）；空文件 0 项；`\0` → 1 个空字符串项；中间连续 NUL 产生空字符串项（`a\0\0b` → `a`、`""`、`b`）；不做 `\r` 剥离，也不剥离开头 BOM。非法 UTF-8 或读不到文件仍是数据错误（退出 1）。`--nul` 与 `--items` / `--item` 同用、或没有任何输入来源都是用法错误（退出 2，`option --nul can only be used with --file`）；`--nul=true` 是「开关不接受值」（退出 2）；重复 `--nul` 是重复选项错误（退出 2）。
- `--reverse`（仅 `sort` / `unique` / `check`，与其它选项正交，`Options` 不新增字段）：
  - `sort --reverse`：降序且**稳定**——等价类按降序排列，同一等价类内部保持输入顺序（不是把升序结果倒过来）。实现：先 `@lib.sort` 升序，再用 `@lib.equal` 切成极大等价类连续段，从后往前按段输出。
  - `unique --reverse`：等价类与代表元素（每类输入中最先出现者）同不加 `--reverse`，仅等价类按降序输出（`@lib.sort_unique` 的结果倒序）。
  - `check --reverse`：相邻对全部满足 `compare(items[i-1], items[i]) >= 0` 时打印 `sorted`（退出 0），否则 `not sorted`（退出 1）；空 / 单项视为已排序。
  - `compare` / `key` 传 `--reverse` 是未知选项（退出 2）；`--reverse=true` 是「开关不接受值」（退出 2）；重复 `--reverse` 是重复选项错误（退出 2）。
- 参数语法：`--key value` == `--key=value`；布尔开关不带值；`--` 与位置参数是用法错误；值以 `--` 开头时记「缺少值」。
- 退出码：0 成功 / 1 数据错误（`check` 未排序也走 1）/ 2 用法错误。错误信息走 stderr，首行 `natsort: …`（用法错误附 `run 'natsort help' for usage`）或 `error: …`（数据错误）。
- 没有任何参数调用 `natsort` 是把完整用法文本打印到 stderr 并退出 2：属于用法错误，但首行是用法标题 `natsort — natural (human-friendly) string ordering`，没有 `natsort: …` 前缀，也没有 `run 'natsort help' for usage` 行。
- `main.mbt` 处理 js 后端的 `argv_prefix`（js 跳过 `node` 与脚本路径），其余逻辑全在 `cli.mbt` 的纯函数 `run_cli(argv, out, err)` 里，可用回调断言输出。

## 7. 验收

- `moon check`：0 error，0 warning。
- `moon fmt --check`：通过。
- `moon test --release`（wasm）、`--target wasm-gc`、`--target js`：**98 / 98**。
- `moon build` 三个目标（wasm / wasm-gc / js）通过。
- 黄金向量 234 条断言、随机差分 260 条断言（种子 20261227）、手写 + 属性 + CLI 测试全部通过。
- `python scripts/oracle.py`：`oracle selfcheck OK: 2000 pairs, 200 sort lists, 400 transitivity triples (seed=20261227)`。
- `python scripts/gen_golden.py src/golden_test.mbt` 与 `python scripts/gen_fuzz.py src/fuzz_test.mbt` 可重跑且输出确定。
- 可选外部对照 `python scripts/crosscheck_external.py` 结果见 `docs/DIVERGENCES.md`。

## 8. 与外部实现的差异

见 `docs/DIVERGENCES.md`（与 Python natsort 8.4.0、GNU sort -V 的一致子集与已知差异）。
