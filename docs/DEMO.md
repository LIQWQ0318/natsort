# DEMO — natsort CLI

> 下列命令都在仓库根目录执行（MoonBit 1.0 工具链，见工作区 `README.md`）。输出是实际运行结果。

## 1. 排序文件名

`examples/names.txt`：

```text
file10.txt
file2.txt
file1.txt
file01.txt
img2.png
img10.png
README.md
.vscode
```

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
```

默认 `LongFirst`：`file01.txt` 在 `file1.txt` 前；`file2.txt` 在 `file10.txt` 前；`file10.txt` < `img2.png` < `img10.png`；`.` 开头的在最前，`'R'`(82) < `'f'`(102)。

## 2. 版本号：默认按段，`--decimal` 按小数

`examples/versions.txt`：`v1.9` `v1.10` `v1.2` `v1.2.10` `v1.2.9`。

```text
$ moon run cmd/natsort -- sort --file examples/versions.txt
v1.2
v1.2.9
v1.2.10
v1.9
v1.10

$ moon run cmd/natsort -- sort --file examples/versions.txt --decimal
v1.10
v1.2
v1.2.9
v1.2.10
v1.9
```

- 默认模式把 `.` 当文本分隔：`v1.2.9` < `v1.2.10`（9 < 10），`v1.9` < `v1.10`。
- `--decimal` 下 `v1.10` 是小数 1.1：`v1.10` < `v1.2` < `v1.9`；`v1.2.9` 与 `v1.2.10` 仍按最后一段的整数 9 < 10。

## 3. 路径：`--path`

```text
$ moon run cmd/natsort -- sort --file examples/paths.txt --path
docs/intro.md
src/Sub/a.rs
src/Sub/b.rs
src/z2.rs
src/z10.rs
```

逐段比较：`docs` < `src`；`src` 内 `Sub`（`'S'` 83）< `z...`（`'z'` 122）；`a.rs` < `b.rs`；`z2.rs` < `z10.rs`。

## 4. 比较、检查、去重、词法分解

```text
$ moon run cmd/natsort -- compare --items file2,file10
-1

$ moon run cmd/natsort -- check --file examples/names.txt
not sorted
$ echo $?
1

$ moon run cmd/natsort -- unique --items "a1,a01,a1,a2" --leading-zeros equal
a1
a2

$ moon run cmd/natsort -- key --items "img12.png,v1.10" --decimal
#0: Text("img") Number("12") Text(".png")
#1: Text("v") Decimal("1", "10")
```

`unique` 在 `--leading-zeros equal` 下把 `a1` 与 `a01` 视为等价，只留先出现的 `a1`；默认 `long-first` 下 `a01` < `a1`，两者都保留。

## 5. 降序：`--reverse`（仅 `sort` / `unique` / `check`）

```text
$ moon run cmd/natsort -- sort --items file1,file10,file2 --reverse
file10
file2
file1

$ moon run cmd/natsort -- sort --items a1,a01,b2,a2 --leading-zeros equal --reverse
b2
a2
a1
a01

$ moon run cmd/natsort -- unique --items a1,a01,a1,a2 --leading-zeros equal --reverse
a2
a1

$ moon run cmd/natsort -- check --items file10,file2,file1 --reverse
sorted
$ echo $?
0
```

`sort --reverse` 是稳定降序：等价类按降序排列，同一等价类内部保持输入顺序——所以 `a1` 与 `a01` 仍按输入的 `a1`、`a01` 顺序输出，而不是把升序结果整体倒过来。`unique --reverse` 与升序 `unique` 保留同样的代表元素（每类输入中最先出现者），只是类按降序输出。`check --reverse` 验证非递增，未排序时打印 `not sorted` 并退出 1。

## 6. 用法错误与退出码

## 5. 用法错误与退出码

```text
$ moon run cmd/natsort -- compare --items only
natsort: compare needs exactly 2 items (got 1)
run 'natsort help' for usage
$ echo $?
2

$ moon run cmd/natsort -- bogus
natsort: unknown command 'bogus'
run 'natsort help' for usage
$ echo $?
2

$ moon run cmd/natsort help | head -3
natsort — natural (human-friendly) string ordering

  natsort compare --items <a,b> | --file <path> [options]     print -1, 0 or 1
```
