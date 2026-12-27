# natsort

**自然排序（natural sort / human-friendly ordering）：`file2` 排在 `file10` 前面，`v1.9` 排在 `v1.10` 前面。**

[![CI](https://github.com/LIQWQ0318/natsort/actions/workflows/ci.yml/badge.svg)](https://github.com/LIQWQ0318/natsort/actions/workflows/ci.yml)
[![MoonBit](https://img.shields.io/badge/MoonBit-1.0.0--rc1*-blueviolet)](https://www.moonbitlang.com/)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue)](LICENSE)

把字符串切成「文本段」与「数字段」再逐段比较：数字按**精确数值**比（任意长度，不经过浮点），文本按 Unicode 码点比；数值相等时按 `LeadingZeros` 规则决定前导零的先后。附一个命令行工具 `natsort`。

---

## 为什么

文件名列表、版本号、章节号、带编号的路径，普通字典序都会把 `file10` 排在 `file2` 前面。自然排序是 Python `natsort`、GNU `sort -V`、`ls -v` 这些工具在做的事；MoonBit 生态里还没有同类库。

### 生态查重（2026-12-27 的 mooncakes 索引，4609 个模块）

| 关键词 | 命中 | 说明 |
|---|---|---|
| `natsort` / `natural sort` / `natural-sort` / `natural order` / `natural compare` | 0 / 0 / 0 / 0 / 0 | |
| `human sort` / `human-sort` / `human sorting` | 0 / 0 / 0 | |
| `alphanumeric sort` / `filename sort` / `file name sort` / `case insensitive sort` | 0 / 0 / 0 / 0 | |
| `leading zero` / `version sort` / `version-sort` | 0 / 0 / 0 | |
| 相邻但不重复 | — | `bobzhang/sort`、`cli/sort`（coreutils 风格的普通行排序）、`moon-collate`（Unicode Collation Algorithm / DUCET 排序键，locale 敏感）、`Lxxbv/glob` / `moonbitstack/moonglob`（路径 glob）、各类 semver 库（版本号比较） |

## 功能

| 能力 | 说明 |
|---|---|
| 整数段按数值比较 | `file2` < `file10`；任意长度精确（`2^53+1` 与 `2^53` 能区分，`2^64` 不回绕） |
| 小数模式 `--decimal` | `1.10` 是 1.1：`1.10` < `1.2` < `1.9`；精确十进制，不受 Double 舍入影响，任意位数 |
| 前导零规则 | `LeadingZeros::LongFirst`（默认，`001 < 01 < 1`）/ `ShortFirst`（`1 < 01 < 001`）/ `Equal`（数值相等即等价） |
| 大小写 | 默认敏感；`ignore_case` 对整串做两遍比较：先比较整体 ASCII 折叠后的段序列，整体相等时再用原始大小写打破平局（`A2 > a1`、`A1` 在 `a1` 前，与输入顺序无关） |
| 路径模式 `--path` | 按 `/` 和 `\` 拆成路径段逐段比较，空段忽略（`a//b/` 与 `a/b` 等价） |
| 稳定排序 | 手写自底向上归并排序，比较为 0 的元素保持输入顺序 |
| 按记录键稳定排序 | `sort_by(items, key)` 对任意记录按字符串键稳定排序：键只调用一次、只编译一次，返回新数组不修改输入，选项与 `sort` 相同 |
| 去重 / 检查 | `sort_unique`（每组等价只留最先出现者）；`is_sorted` |
| 预编译比较键 | `NaturalKey` 一次切词、反复比较 |
| 降序 `--reverse`（CLI） | `sort --reverse` 稳定降序（等价类降序、类内保持输入顺序）；`unique --reverse` 代表元素不变、类按降序；`check --reverse` 校验非递增 |
| 可重复 `--item`（CLI） | 每次出现原样贡献一个 item（不按逗号 / 换行切分，`--item ""` 是一个空串项）；与 `--items` / `--file` 三选一 |
| NUL 分隔输入 `--nul`（CLI） | 仅与 `--file` 同用：按 NUL（`U+0000`）切分，每个字段原样使用（不剥 `\r` / BOM，字段内换行保留），适合 `find -print0` 这类输入；与 `--items` / `--item` 同用是用法错误 |
| CLI | `compare` / `sort` / `unique` / `check` / `key` / `help` |

## 默认比较规则

1. **词法**：连续 ASCII 数字 `0`–`9` 是一个数字段，其余连续字符是一个文本段；两类段交替出现。非 ASCII 数字（`١٢`、`１２`、`²³`）按文本处理。
2. **段序列字典序**：先比第一段，不同就定胜负；一方段用完则短的在前（`a` < `a1`）。
3. **数字段**：按精确无符号整数值（去前导零、比有效位数、再逐位）；数值相等时按 `LeadingZeros` 比原始位数。
4. **文本段**：按 Unicode 码点逐位（不是 UTF-16 码元：`U+E000` < `U+10000`、`中` < `😀`）。
5. **文本段 vs 数字段**（只可能在段首相遇，如 `1a` vs `a1`）：比较文本首字符与数字首字符的码点。于是 `'!'`(33) < `'-'`(45) < `'0'`(48) … `'9'`(57) < `'a'`(97)：`"-1"` < `"1"` < `"a1"`。
6. **大小写不敏感**（`ignore_case = true`）：整串两遍比较，比较键等价于 `(folded_key, raw_key)` 字典序——先对每个文本段做 ASCII 折叠（仅 `A`–`Z` → `a`–`z`，非 ASCII 字母不折叠），按 1–5 比较**整个折叠后的段序列**；只有整个折叠序列相等时，才用未折叠的原始大小写按 1–5 再比一遍。`A2` > `a1`（折叠后 `a2 > a1`，数字先定胜负）；`A1` < `a1`（折叠后全等，原始大小写打破平局）。
7. **小数模式**（`decimal = true`）：`数字 '.' 数字` 合成一个 `Decimal` 段；按精确十进制值比较（整数部分，再小数部分补零逐位），数值相等时按整个字面量位数（含小数点）打破平局。
8. **路径模式**（`path = true`）：先按 `/` `\` 拆段（丢弃空段），再对段列表逐段按 1–7 比较（`ignore_case` 时整个段列表同样两遍比较）。

完整定义与验收标准见 [`PLAN.md`](PLAN.md)，每条不变量与锁住它的测试见 [`INVARIANTS.md`](INVARIANTS.md)。

## 快速开始

### 作为库

```moonbit
let names = ["file10.txt", "file2.txt", "file1.txt"]
sort(names)                        // ["file1.txt", "file2.txt", "file10.txt"]

compare("file2", "file10")         // -1
compare("v1.9", "v1.10")           // -1（默认按段：9 < 10）

let dec : Options = { ..Options::default(), decimal: true }
compare("v1.10", "v1.2", options=dec)   // -1（1.10 = 1.1 < 1.2）

let ic : Options = { ..Options::default(), ignore_case: true }
compare("A1", "a1", options=ic)         // -1（折叠后全等，'A' 65 < 'a' 97）

let key = NaturalKey::new("img12.png")  // 一次切词，多次比较
key.compare(NaturalKey::new("img2.png")) // 1

let paths : Options = { ..Options::default(), path: true }
compare("a/b", "a//b", options=paths)   // 0（空段忽略）
```

### 命令行

```text
$ moon run cmd/natsort -- sort --file examples/names.txt
.vscode
README.md
file01.txt
file1.txt
file2.txt
file10.txt
img2.png
img10.png

$ moon run cmd/natsort -- sort --file examples/versions.txt --decimal
v1.10
v1.2
v1.2.9
v1.2.10
v1.9

$ moon run cmd/natsort -- sort --file examples/paths.txt --path
docs/intro.md
src/Sub/a.rs
src/Sub/b.rs
src/z2.rs
src/z10.rs

$ moon run cmd/natsort -- compare --items file2,file10
-1

$ moon run cmd/natsort -- sort --item "Doe, Jane" --item "Doe, John"
Doe, Jane
Doe, John

$ moon run cmd/natsort -- sort --items file1,file10,file2 --reverse
file10
file2
file1

$ printf 'photo10.jpg\0photo2.jpg\0' > photos.nul && moon run cmd/natsort -- sort --file photos.nul --nul
photo2.jpg
photo10.jpg

$ moon run cmd/natsort -- check --file examples/names.txt
not sorted
$ echo $?
1

$ moon run cmd/natsort -- key --items "img12.png,v1.10" --decimal
#0: Text("img") Number("12") Text(".png")
#1: Text("v") Decimal("1", "10")
```

命令行完整说明见 [`API.md`](API.md) 的 CLI 一节，更多输出见 [`docs/DEMO.md`](docs/DEMO.md)。

## 与 Python natsort / GNU sort -V 的关系

契约是本库自己定义的（`PLAN.md`），在常用输入上与两者一致，在边界上有明确记录（[`docs/DIVERGENCES.md`](docs/DIVERGENCES.md)）。`python scripts/crosscheck_external.py` 可复现：

| 对照 | 结果 |
|---|---|
| Python natsort 8.4.0 默认模式 vs 本库 `leading_zeros = Equal`（300 组 × 8 个随机 ASCII 字母开头串） | **300 / 300** 排序一致 |
| Python natsort 8.4.0 `FLOAT` vs 本库 `decimal = true, Equal`（300 组） | **299 / 300** 一致（唯一差异：FLOAT 丢掉扩展名的 `.`，本库保留） |
| Python natsort 8.4.0 `IGNORECASE` vs 本库 `ignore_case = true`（无大小写并列的 297 组） | **297 / 297** 一致（3 组因并列跳过） |
| GNU `sort -V`（coreutils 8.32，`LC_ALL=C`，34 个常见文件名 / 版本号） | **34 / 34** 顺序一致 |

与 GNU `sort -V` 的已知差异（filevercmp 的版本排序特例）：`file1a` vs `file1.5`、`a~1` vs `a1`、`1.0` vs `1.00`、`a.b` / `ab` / `a-b`。

## 交叉验证与测试

- **独立参考实现** [`scripts/oracle.py`](scripts/oracle.py)（Python，stdlib only，与 MoonBit 实现不共享代码）：同一契约用两条独立算法实现——
  A. 把字符串编译成嵌套元组（Python 任意精度 `int` / `fractions.Fraction` + 元组比较）；
  B. 不建元组，逐段逐位比较（小数逐位补零）。
  `selfcheck` 用种子 20261227 随机生成 2000 对比较、200 组排序、400 组传递性三元组，两条路径必须一致。
- **黄金向量** [`src/golden_test.mbt`](src/golden_test.mbt)（由 `scripts/gen_golden.py` 生成，勿手改）：**234 条断言** = 词法 62（整数 32 + 小数 30）+ 比较 135（默认 65 + 选项 70）+ 排序 30 + 去重 7。每条期望值由 oracle 路径 A 给出，生成时用路径 B 复核。
- **确定性随机差分** [`src/fuzz_test.mbt`](src/fuzz_test.mbt)（由 `scripts/gen_fuzz.py` 生成，种子 20261227）：**260 条断言** = 词法 40 + 比较 160 + 排序 40 + 去重 20，覆盖随机选项组合（大小写 / 小数 / 路径 / 三种前导零）。
- **手写测试**：词法 5、比较 11、排序 7、`sort_by` 11（基本顺序、稳定性、各选项透传与组合、空 / 单元素、`key` 每元素只调用一次、不修改输入、与 `sort` 跨选项矩阵一致）、属性测试 7（全序公理：反身、反对称、传递；归并排序与稳定插入排序一致；排列、幂等、稳定性、去重等价类；词法无损与交替）、CLI 42。

合计 **98 个测试**，`wasm` / `wasm-gc` / `js` 三个后端全部通过：

```text
$ moon test --release
Total tests: 98, passed: 98, failed: 0
$ moon test --release --target wasm-gc
Total tests: 98, passed: 98, failed: 0
$ moon test --release --target js
Total tests: 98, passed: 98, failed: 0
```

## 目录

```text
src/                 库（只依赖 core，moon.pkg 无 import）
  options.mbt        Options / LeadingZeros
  token.mbt          Token、tokenize、path_components
  compare.mbt        NaturalKey、compare、natural_compare、equal
  sort.mbt           sort / sort_by / sort_in_place / sort_unique / is_sorted
  *_test.mbt         手写测试（token / compare / sort / sort_by / property）
  golden_test.mbt    scripts/gen_golden.py 生成的黄金向量
  fuzz_test.mbt      scripts/gen_fuzz.py 生成的差分用例
cmd/natsort/         CLI（executable）
  main.mbt           入口：argv、退出码
  cli.mbt            纯逻辑：参数解析 / 输入读取 / 命令执行
  cli_wbtest.mbt     CLI 测试（42 个）
scripts/
  oracle.py          独立 Python 参考实现 + selfcheck
  gen_golden.py      黄金向量生成器
  gen_fuzz.py        随机差分生成器
  crosscheck_external.py  与 Python natsort / GNU sort -V 的可选对照
docs/                DIVERGENCES.md、DEMO.md
examples/            names.txt、versions.txt、paths.txt（CLI 演示输入）
```

## 工具链

MoonBit 1.0：`moon 0.1.20261126` / `moonc v1.0.0-rc1`（同工作区其它项目）。库只用 core；`cmd/natsort` 另外使用 `moonbitlang/x` 的 `fs` / `encoding` / `sys` 与 `core/env`。

## License

Apache-2.0，见 [LICENSE](LICENSE)。
