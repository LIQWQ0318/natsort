# INVARIANTS — natsort

每条：**陈述 → 为什么需要 → 证明 / 锁住它的测试**。

---

## 已成立（有测试锁定）

### I-1 `compare` 是全序的前序：自反、反对称、传递

**陈述**：对任意字符串 `a b c` 与任意 `Options`：`compare(a, a) == 0`；`compare(a, b) == -compare(b, a)`；若 `compare(a, b) ≤ 0` 且 `compare(b, c) ≤ 0` 则 `compare(a, c) ≤ 0`（`≥ 0` 同理）；返回值恒在 `{-1, 0, 1}` 内。

**为什么需要**：排序的正确性完全建立在这条上；任何一条不成立，`sort` 的结果就依赖输入顺序。

**证明要点**：单个 token 的比较是全序——文本段按码点，数字/小数按「数值 + 字面量位数」；文本段与数字段只可能在 token 0 相遇，且按首字符码点比较（文本首字符不可能是 ASCII 数字，所以永不相等），等价于按首字符分三类：首字符 `< '0'` 的文本 < 数字 < 首字符 `> '9'` 的文本——全序。token 序列的字典序（前缀短者在前）保持全序。`ignore_case` = 先按折叠键比较、相等再按原始键比较，即 `(folded_key, raw_key)` 的字典序，仍是全序。

**锁**：
- `src/property_test.mbt`：`property: compare is antisymmetric and reflexive`（120 对随机串 × 12 组选项，Seed 20261227；含 `equal ⇔ compare == 0`）；`property: compare is transitive`（300 个随机三元组 × 12 组选项，Seed 20261228）。
- `src/golden_test.mbt` 的 135 条比较断言（独立 oracle 生成）。

### I-2 `equal` 与 `compare == 0` 一致

**陈述**：`equal(a, b, options)` 当且仅当 `compare(a, b, options) == 0`。

**为什么需要**：调用方用 `equal` 做去重 / 判等时，必须与排序的等价类一致。

**证明**：`equal` 的定义就是 `compare(...) == 0`（`src/compare.mbt`）。

**锁**：`property: compare is antisymmetric and reflexive` 中每轮断言 `equal(a, b) == (ab == 0)`；`compare: default options, natural_compare, equal`；`compare: leading-zero rules`（`001` vs `1` 在 `Equal` 下相等、默认不等）。

### I-3 `compare(a, b)` 与预编译的 `NaturalKey` 一致

**陈述**：对同一组选项，`NaturalKey::new(a, options).compare(NaturalKey::new(b, options)) == compare(a, b, options)`；`source()` 返回原串，`options()` 返回构造时选项。

**为什么需要**：`NaturalKey` 是公开 API（预编译比较键），不能是一条与 `compare` 不同的比较路径。

**证明**：`compare` 就是构造两个 `NaturalKey` 再调用 `compare`；`source` / `options` 直接返回字段。

**锁**：`compare: NaturalKey keeps source, options and compares`；`property: sort matches stable insertion sort, ...`（`sort` 内部用 `NaturalKey::compare`，结果与用 `compare` 的插入排序一致）。

### I-4 数字比较是任意长度精确整数（不溢出、不经过浮点）

**陈述**：连续 ASCII 数字按精确无符号整数值比较，任意位数。`2^53+1 > 2^53`，`2^64 > 2^64-1`，60 位数字按位数 / 逐位决定。

**为什么需要**：自然排序的意义是「按数值」；文件名 / 版本号里的数字可以任意长，用 Double 或 Int64 会出现相等或回绕。

**证明**：`cmp_int_value` 去前导零后比有效位数，再逐位比较字符（不转数值类型）；`LeadingZeros` 只在数值相等后使用。

**锁**：`compare: arbitrary-length integers are exact`（`2^53+1`、`2^64`、60 位 9 vs 1 后 60 个 0）；`golden` 的 `100000000000000000000` vs `99999999999999999999` 等行。

### I-5 小数比较是精确十进制（任意位数、无浮点误差）

**陈述**：`decimal = true` 时，`整数.小数` 按精确十进制值比较：`1.10 < 1.2`（1.10 = 1.1）、`1.05 < 1.5`、`0.1000…001 > 0.1`（30 位小数仍可区分，Double 会把它们当相等）；数值相等时按 `LeadingZeros` 比原始字面量长度。

**为什么需要**：价格、度量、科学数据常有多位小数；浮点舍入会让 `<` 变成 `==`。

**证明**：`cmp_decimal_parts` 只做字符串操作：`cmp_int_value` 比整数部分，小数部分按较长长度补 `'0'` 后逐位比；最后按原始字面量长度（含 `.`）打破平局。

**锁**：`compare: decimal mode`、`compare: decimals are exact, not floating point`；`golden` 的 `decimal` 断言（含 30 位小数、`1.5` vs `1.50` 三种 `LeadingZeros`）。

### I-6 文本按 Unicode 码点比较（不是 UTF-16 码元）

**陈述**：`Text` 段按 Unicode 码点比较：`U+E000 < U+10000`（UTF-16 码元序恰好相反），`中`(U+4E2D) < `😀`(U+1F600)。

**为什么需要**：MoonBit `String` 是 UTF-16；直接用码元比较会把增补平面字符排到错误位置。跨后端一致要求平台无关的明确顺序。

**证明**：`key_token_of` 用 `String::to_array()`（解码代理对得到 Unicode 字符）再 `Char::to_int()` 得码点；`cmp_text` 逐码点比较。

**锁**：`compare: text by code point`（`\u{E000}` vs `\u{10000}`、`\u{4E2D}` vs `\u{1F600}`）；`tokenize: only ASCII digits are numeric`。

### I-7 `ignore_case` 只折叠 ASCII，且以原始大小写为第二键

**陈述**：`ignore_case = true` 时先按 ASCII 折叠（仅 `A`–`Z` → `a`–`z`）比较；折叠后相等再按原始字符比较，因此 `A1 < a1`、`a > A`；`É` / `é` 等非 ASCII 字符不折叠；`equal("A", "a", ignore_case=true)` 为 `false`。

**为什么需要**：折叠只用于主序，必须仍然是全序（不把 `A1` 与 `a1` 变成依赖输入顺序的等价类）；只认 ASCII 与 core 的 `String::to_lower` 行为一致且无 Unicode 表依赖。

**证明**：`NaturalKey::compare` 先 `fold=true` 比较，为 0 且 `ignore_case` 再 `fold=false` 比较；`fold_code` 只映射 65..90。

**锁**：`compare: ASCII case folding`；`golden` 的 `ignore_case` 行；`fuzz` 随机选项含 `ignore_case`。

### I-8 路径模式：`/` 与 `\` 等价、空段丢弃、逐段比较

**陈述**：`path = true` 时，`a//b/`、`/a/b`、`a\b` 比较等价于 `a/b`；`""` ≡ `"/"`；`a/b < a/b/c`；`a/2 < a/10`。路径模式下的比较同样是全序（I-1 的实例）。

**为什么需要**：Windows 与 POSIX 路径混排、脚本拼接产生的重复 / 尾随分隔符不应影响排序。

**证明**：`path_components` 按 `/` `\` 切分并丢弃空段；`NaturalKey` 对每段切词后比较段列表。

**锁**：`compare: path mode`；`property: sort is stable under Equal with padded numbers and paths`；`golden` 的 `path` 行；`cli: --key=value forms and combined options`。

### I-9 `sort` 稳定：比较为 0 的元素保持输入顺序

**陈述**：`sort(items, options)` 与 `sort_in_place` 都是稳定排序。例：`Equal` 模式下 `["a01","a1","a001"]` 排序后顺序不变；路径模式下 `["a/b","a//b"]` 顺序不变。

**为什么需要**：等价元素（如 `001` 与 `1` 在 `Equal` 下）的先后就是输入顺序；这是「同一列表多次排序结果一致」的前提，`sort_unique` 保留「先出现的」也依赖它。

**证明**：自底向上归并排序，比较 `c <= 0` 时取左半，相等的右半不会越过左半；`sort` 为每个输入构造一次 `NaturalKey`。

**锁**：`sort: stability with equal keys`；`property: sort is stable under Equal with padded numbers and paths`；`property: sort matches stable insertion sort, is_sorted, idempotent`（与稳定插入排序逐项相等）。

### I-10 `sort` 结果有序、是输入的排列、幂等，且不修改输入

**陈述**：`is_sorted(sort(x)) == true`；`sort(x)` 与 `x` 长度相同、元素计数一致（排列）；`sort(sort(x)) == sort(x)`；`sort` 不修改 `x`，返回的是新数组（改结果不影响输入）；`sort_in_place` 后数组等于 `sort` 结果且长度不变。

**为什么需要**：排序 API 最基本的正确性契约。

**证明**：归并排序按 `compare` 合并；`sort` 只读输入、构造新数组；`sort_in_place` 排序后写回。

**锁**：`property: sort matches stable insertion sort, is_sorted, idempotent`（30 轮 × 22 个随机串 × 12 组选项）；`property: sort_in_place equals sort and does not alias the result`（12 轮 × 18 个随机串 × 12 组选项，含改 `fresh[0]` 不影响 `copy`）；`sort: filenames`（输入不变）。

### I-11 `sort_unique` 每个等价类恰好保留一个，且保留最先出现者

**陈述**：`u = sort_unique(items, options)` 满足：`is_sorted(u)`；`u` 中任意两元素都不等价；每个输入元素都与 `u` 中某个元素等价；`u.length()` 等于 `items` 的等价类个数。因排序稳定，「最先出现」指输入中最早的元素。

**为什么需要**：去重不能误删不等价元素，也不能漏掉某个等价类。

**证明**：`sort_unique` 先 `sort`（稳定），再线性扫描相邻比较，只在与前一个保留的键不等价时保留。

**锁**：`property: sort_unique keeps exactly one per equivalence class`（16 轮 × 20 个随机串 × 12 组选项）；`sort: duplicates and sort_unique`；`fuzz` 的 20 组去重差分；`golden` 的 7 行去重。

### I-12 `tokenize` 无损、token 合法且文本 / 数字严格交替；`path_components` 丢弃空段

**陈述**：对任意字符串 `s` 与两种 `decimal` 模式：把各 token 的原始文本拼回去恰好等于 `s`；每个 token 非空，`Number` 全是 ASCII 数字，`Decimal` 两段都是非空 ASCII 数字，`Text` 不含 ASCII 数字；相邻 token 一文本一数字交替。

**为什么需要**：比较建立在 token 上；切词必须可逆且类型良构。

**证明**：`tokenize_chars` 顺序扫描连续同类字符；`Decimal` 只在 `数字 '.' 数字` 时合并并消耗点；`path_components` 只在非空段边界 push。

**锁**：`property: tokenize is lossless and alternates text / numeric tokens`（60 个随机串 × 2 模式，Seed 20270101）；`tokenize: basic runs`、`tokenize: decimal mode`、`path_components: separators dropped`；`golden` / `fuzz` 的词法断言（独立 oracle）。

### I-13 与独立参考实现一致；两个 oracle 内部一致

**陈述**：本库的 `tokenize` / `compare`（全选项）/ `sort` / `sort_unique` 与 `scripts/oracle.py` 一致；oracle 的两条独立实现（嵌套元组键路径 vs 无元组逐位直接比较）在自检中必须给出一致结果。

**为什么需要**：测试若只由被测实现生成就是自证；独立语言、独立算法、独立库（`fractions.Fraction`、Python 任意精度 `int`、Python 元组比较）才能交叉验证。

**证明**：`gen_golden.py` / `gen_fuzz.py` 的每条期望值来自 oracle 路径 A，并在生成时用路径 B 复核，不一致就 abort；`oracle.py selfcheck` 固定种子 20261227，2000 对比较 + 200 组排序 + 400 组传递性三元组。

**锁**：`src/golden_test.mbt`（234 条断言）、`src/fuzz_test.mbt`（260 条断言）作为 committed 测试；`scripts/oracle.py selfcheck` 与生成器可重跑（输出确定）。

### I-14 CLI 的退出码、输出流与输入边界

**陈述**：`run_cli(argv, out, err)` 的返回值与文本：0 成功（`check` 已排序）/ 1 数据错误（`check` 未排序、文件读不到、非法 UTF-8）/ 2 用法错误（未知命令 / 未知选项 / 重复选项 / 位置参数 / 缺值 / `--items`、`--item` 与 `--file` 同时给两种或以上或都未给 / 空 `--file` 路径 / 非法 `--leading-zeros` / 布尔开关带值 / `--nul` 未与 `--file` 同用 / `compare` 项数 ≠ 2）。成功与 verdict 走 `out`，错误走 `err`。`--file` 支持 LF / CRLF、无尾随换行、空文件（0 项）、内部空行（空串项）、忽略开头 BOM、拒绝非法 UTF-8。`--item <value>` 可重复（唯一允许重复的选项），每次出现原样贡献一个 item（不按逗号 / 换行切分，`--item ""` 是空串项）；`--item value` 与 `--item=value` 等价，`--item=--x` 传字面量 `--x`；任一次 `--item` 缺值是用法错误（2）；其它选项重复仍报重复选项错误（2）。`--reverse` 只被 `sort` / `unique` / `check` 接受：`sort --reverse` 稳定降序（等价类降序、类内保持输入顺序），`unique --reverse` 等价类与代表元素同升序、类按降序输出，`check --reverse` 在相邻 `compare >= 0` 时为 `sorted`（0）否则 `not sorted`（1）；`compare` / `key` 传 `--reverse` 是未知选项（2），`--reverse=true` 是「开关不接受值」（2），重复是重复选项错误（2）。`--nul` 被五个子命令（`compare` / `sort` / `unique` / `check` / `key`）接受且只影响 `--file`：解码后的文本按 NUL（`U+0000`）切分，每个字段原样成为一项（`a\0b\0c` → `a`、`b`、`c`；末尾 NUL 不产生额外空项；空文件 0 项；`\0` → 1 个空串项；中间连续 NUL 是空串项；不剥 `\r`、不剥 BOM）；与 `--items` / `--item` 同用或没有输入来源是用法错误（2），`--nul=true` 是「开关不接受值」（2），重复是重复选项错误（2）；不带 `--nul` 时 `--file` 行为不变。

**为什么需要**：脚本依赖退出码与流分离；边界规则不清会出现「静默丢数据」。

**证明**：逻辑集中在 `cmd/natsort/cli.mbt`；`run_cli` 通过回调输出且不调用 `@sys.exit`，所以测试能直接断言退出码与文本。`parse_args` 把每次 `--item` 的值追加进 `Args.item_values`，只要有一次缺值就保持 `valued["item"] = false`；`duplicate_arg_error` 对 `item` 豁免计数；`load_items` 统计三个来源并拒绝多选，`--nul` 存在但不是 `--file` 时判用法错误，文件分支按 `--nul` 选择 `split_nul` 或 `split_lines`（两者共用同一个严格 UTF-8 读取与错误信息）。降序只在 CLI 层实现：`sort --reverse` 先做稳定升序再用 `@lib.equal` 切成极大等价类连续段、从后往前按段输出；`unique --reverse` 是对 `@lib.sort_unique` 结果倒序；`check --reverse` 检查相邻 `compare >= 0`。

**锁**：`cmd/natsort/cli_wbtest.mbt` 42 个测试（help / compare / sort / unique / check / key / `--item` 可重复、值含逗号 / 换行 / 空串、`--item=--x`、与 `--items` / `--file` 互斥、缺值、其它选项重复仍报错、各命令支持 / `--reverse` 的 sort 稳定性、unique 代表元素、check 退出码、与 `--decimal` / `--path` / `--ignore-case` / `--leading-zeros` 组合、`compare` / `key` 拒绝与带值 / 重复错误 / 全部用法错误分支 / 文件读取 / BOM / 非法 UTF-8 / 缺文件 / split 辅助 / `--nul` 的 `split_nul` 纯函数、各命令 `--file ... --nul`、空文件 / 单个 NUL / 末尾 NUL / 内部空字段 / BOM 不剥离 / 缺文件与非法 UTF-8 退出 1 / `--nul` 与 `--items` / `--item` / 无输入来源退出 2 / `--nul=true` 与重复 `--nul` 退出 2 / 不加 `--nul` 时含 NUL 文件仍按行切分）。

### I-15 `sort_by` 按键稳定排序：键只调用 / 编译一次，选项语义与 `sort` 相同

**陈述**：对任意元素数组 `items`、键函数 `key` 与选项 `o`：`sort_by(items, key, o)` 不修改 `items`、返回新数组；键序列按 `compare(key(a), key(b), o)` 非递减；键等价的元素保持输入顺序；`key` 对每个输入元素恰好调用一次（按输入顺序）；恒等键的 `sort_by` 与 `sort` 逐项相等；空数组与单元素是平凡情形。

**为什么需要**：真实调用方通常持有记录（文件条目、表格行），需要按字符串字段排序且保持稳定；若每次比较都调用 `key` 或重新切词，既慢又可能放大键函数的副作用。

**证明**：`sort_by` 先对每个元素调用一次 `key` 并构造一次 `NaturalKey`，打包成 `SortEntry[T]`，再走与 `sort` 相同的 `stable_sort_entries`（`c <= 0` 取左半），最后把原元素取出写入新数组；`sort` 就是恒等键的 `sort_by`。

**锁**：`sort_by: stability under equal keys`；`sort_by: key is called exactly once per element`；`sort_by: result does not alias or mutate the input`；`sort_by: matches sort across the option matrix`（20 轮 × 20 个随机串 × 12 组选项）；选项分支 `sort_by: ignore_case option` / `decimal option` / `path option` / `leading_zeros option` / `all options combined`。

---

## 三后端一致

`wasm` / `wasm-gc` / `js` 三个后端运行同一组 **98** 个测试，全部通过（`moon test --release [--target …]`）。实现不使用宿主浮点、时钟、随机数（测试的伪随机是确定性 LCG）或平台 API（`cmd/natsort` 的 `--file` 走 `moonbitlang/x/fs`，三个后端都有实现）。
