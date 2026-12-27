///|
/// CLI 纯逻辑测试：`run_cli` 接受 argv（argv[0] 程序名，argv[1] 子命令），
/// 通过回调收集 stdout / stderr 行并返回退出码。

///|
struct Cap {
  code : Int32
  outs : Array[String]
  errs : Array[String]
}

///|
fn capture(argv : Array[String]) -> Cap {
  let outs : Array[String] = []
  let errs : Array[String] = []
  let code = run_cli(argv, fn(s) { outs.push(s) }, fn(s) { errs.push(s) })
  Cap::{ code, outs, errs, }
}

///|
fn tmp_dir() -> String {
  let dir = "_build/natsort_cli_test"
  if !@fs.path_exists(dir) {
    let _ = @fs.create_dir(dir) catch { _ => () }
  }
  dir
}

///|
fn write_tmp_bytes(name : String, data : Bytes) -> String {
  let path = tmp_dir() + "/" + name
  let _ = @fs.write_bytes_to_file(path, data) catch { _ => () }
  path
}

///|
fn write_tmp(name : String, text : String) -> String {
  let path = tmp_dir() + "/" + name
  let _ = @fs.write_string_to_file(path, text) catch { _ => () }
  path
}

///|
test "cli: help prints usage and exits 0" {
  let r = capture(["natsort", "help"])
  assert_eq(r.code, 0)
  assert_eq(r.errs.length(), 0)
  assert_true(r.outs.length() > 10)
  assert_true(r.outs[0].contains("natsort"))
  assert_true(r.outs.contains("  natsort help | --help | -h"))
  let r2 = capture(["natsort", "--help"])
  assert_eq(r2.code, 0)
  assert_eq(r2.outs, r.outs)
  let r3 = capture(["natsort", "-h"])
  assert_eq(r3.code, 0)
  assert_eq(r3.outs, r.outs)
}

///|
test "cli: help with extra arguments is a usage error" {
  let r = capture(["natsort", "help", "extra"])
  assert_eq(r.code, 2)
  assert_true(r.errs[0].contains("help takes no arguments"))
  let r2 = capture(["natsort", "help", "--items", "a,b"])
  assert_eq(r2.code, 2)
}

///|
test "cli: no arguments prints usage to stderr and exits 2" {
  let r = capture(["natsort"])
  assert_eq(r.code, 2)
  assert_eq(r.outs.length(), 0)
  assert_eq(r.errs.length(), 1)
  assert_true(r.errs[0].contains("natsort"))
}

///|
test "cli: unknown command exits 2" {
  let r = capture(["natsort", "shuffle", "--items", "a,b"])
  assert_eq(r.code, 2)
  assert_true(r.errs[0].contains("unknown command 'shuffle'"))
}

///|
test "cli: compare prints -1 / 0 / 1" {
  let r = capture(["natsort", "compare", "--items", "file2,file10"])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["-1"])
  assert_eq(r.errs.length(), 0)
  let r2 = capture(["natsort", "compare", "--items", "file10,file2"])
  assert_eq(r2.outs, ["1"])
  let r3 = capture(["natsort", "compare", "--items", "file2,file2"])
  assert_eq(r3.outs, ["0"])
}

///|
test "cli: compare options" {
  let r = capture(["natsort", "compare", "--items", "a1,A2", "--ignore-case"])
  assert_eq(r.outs, ["-1"])
  let r2 = capture(["natsort", "compare", "--items", "a1,A2"])
  assert_eq(r2.outs, ["1"])
  let r3 = capture(["natsort", "compare", "--items", "1.10,1.2", "--decimal"])
  assert_eq(r3.outs, ["-1"])
  let r4 = capture(["natsort", "compare", "--items", "1.10,1.2"])
  assert_eq(r4.outs, ["1"])
  let r5 = capture(["natsort", "compare", "--items", "a/b,a//b", "--path"])
  assert_eq(r5.outs, ["0"])
  let r6 = capture([
    "natsort", "compare", "--items", "01,1", "--leading-zeros", "short-first",
  ])
  assert_eq(r6.outs, ["1"])
}

///|
test "cli: compare requires exactly 2 items" {
  let r = capture(["natsort", "compare", "--items", "only"])
  assert_eq(r.code, 2)
  assert_true(r.errs[0].contains("needs exactly 2 items"))
  let r2 = capture(["natsort", "compare", "--items", "a,b,c"])
  assert_eq(r2.code, 2)
}

///|
test "cli: sort --items" {
  let r = capture(["natsort", "sort", "--items", "file10,file2,file1"])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["file1", "file2", "file10"])
  let r2 = capture(["natsort", "sort", "--items=img10.png,img2.png,img1.png"])
  assert_eq(r2.outs, ["img1.png", "img2.png", "img10.png"])
}

///|
test "cli: sort --items keeps empty tokens" {
  let r = capture(["natsort", "sort", "--items", "b,a,"])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["", "a", "b"])
  let r2 = capture(["natsort", "sort", "--items", ""])
  assert_eq(r2.code, 0)
  assert_eq(r2.outs, [""])
  let r3 = capture(["natsort", "sort", "--items", ","])
  assert_eq(r3.outs, ["", ""])
}

///|
test "cli: sort options" {
  let r = capture(["natsort", "sort", "--items", "b,A,a,B", "--ignore-case"])
  assert_eq(r.outs, ["A", "a", "B", "b"])
  let r2 = capture([
    "natsort", "sort", "--items", "1.5,1.50,1.05,1.2", "--decimal",
  ])
  assert_eq(r2.outs, ["1.05", "1.2", "1.50", "1.5"])
  let r3 = capture(["natsort", "sort", "--items", "a/10,a/2,a/1", "--path"])
  assert_eq(r3.outs, ["a/1", "a/2", "a/10"])
  let r4 = capture([
    "natsort", "sort", "--items", "001,1,01", "--leading-zeros", "short-first",
  ])
  assert_eq(r4.outs, ["1", "01", "001"])
  let r5 = capture([
    "natsort", "sort", "--items", "001,1,01", "--leading-zeros=equal",
  ])
  assert_eq(r5.outs, ["001", "1", "01"])
}

///|
test "cli: sort --file lines (LF, CRLF, no trailing newline)" {
  let p1 = write_tmp("names_lf.txt", "file10\nfile2\nfile1\n")
  let r1 = capture(["natsort", "sort", "--file", p1])
  assert_eq(r1.code, 0)
  assert_eq(r1.outs, ["file1", "file2", "file10"])
  let p2 = write_tmp("names_crlf.txt", "file10\r\nfile2\r\nfile1\r\n")
  let r2 = capture(["natsort", "sort", "--file", p2])
  assert_eq(r2.outs, ["file1", "file2", "file10"])
  let p3 = write_tmp("names_no_nl.txt", "b\na")
  let r3 = capture(["natsort", "sort", "--file", p3])
  assert_eq(r3.outs, ["a", "b"])
  // 中间空行是合法的空字符串项，排在最先
  let p4 = write_tmp("names_blank.txt", "b\n\na\n")
  let r4 = capture(["natsort", "sort", "--file", p4])
  assert_eq(r4.outs, ["", "a", "b"])
}

///|
test "cli: sort --file empty and blank-only files" {
  let p1 = write_tmp("empty.txt", "")
  let r1 = capture(["natsort", "sort", "--file", p1])
  assert_eq(r1.code, 0)
  assert_eq(r1.outs.length(), 0)
  let p2 = write_tmp("only_nl.txt", "\n")
  let r2 = capture(["natsort", "sort", "--file", p2])
  assert_eq(r2.code, 0)
  assert_eq(r2.outs, [""])
}

///|
test "cli: --file ignores a leading UTF-8 BOM" {
  let p = write_tmp_bytes("bom.txt", b"\xef\xbb\xbfb\na\n")
  let r = capture(["natsort", "sort", "--file", p])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["a", "b"])
}

///|
test "cli: --file missing or invalid UTF-8 is a data error" {
  let r = capture([
    "natsort", "sort", "--file", "_build/natsort_cli_test/does_not_exist.txt",
  ])
  assert_eq(r.code, 1)
  assert_true(r.errs[0].contains("cannot read file"))
  let p = write_tmp_bytes("invalid_utf8.txt", b"\xff\xfe\x00")
  let r2 = capture(["natsort", "sort", "--file", p])
  assert_eq(r2.code, 1)
  assert_true(r2.errs[0].contains("not valid UTF-8"))
}

///|
test "cli: input source must be exactly one of --items / --file" {
  let r = capture(["natsort", "sort"])
  assert_eq(r.code, 2)
  assert_true(r.errs[0].contains("requires --items"))
  let r2 = capture(["natsort", "sort", "--items", "a", "--file", "x.txt"])
  assert_eq(r2.code, 2)
  assert_true(r2.errs[0].contains("mutually exclusive"))
}

///|
test "cli: missing option values are usage errors" {
  let r = capture(["natsort", "sort", "--items"])
  assert_eq(r.code, 2)
  assert_true(r.errs[0].contains("--items requires a value"))
  let r2 = capture(["natsort", "sort", "--items", "--decimal"])
  assert_eq(r2.code, 2)
  let r3 = capture(["natsort", "sort", "--file"])
  assert_eq(r3.code, 2)
  let r4 = capture(["natsort", "sort", "--file", ""])
  assert_eq(r4.code, 2)
  assert_true(r4.errs[0].contains("non-empty path"))
  let r5 = capture(["natsort", "sort", "--items", "a", "--leading-zeros"])
  assert_eq(r5.code, 2)
  assert_true(r5.errs[0].contains("requires a value"))
}

///|
test "cli: invalid --leading-zeros value is a usage error" {
  let r = capture([
    "natsort", "sort", "--items", "a,b", "--leading-zeros", "bogus",
  ])
  assert_eq(r.code, 2)
  assert_true(r.errs[0].contains("invalid value 'bogus'"))
}

///|
test "cli: unknown options, positional arguments, duplicates, flag values" {
  let r = capture(["natsort", "sort", "--items", "a,b", "--bogus"])
  assert_eq(r.code, 2)
  assert_true(r.errs[0].contains("unknown option '--bogus'"))
  let r2 = capture(["natsort", "sort", "stray"])
  assert_eq(r2.code, 2)
  assert_true(r2.errs[0].contains("unexpected positional argument 'stray'"))
  let r3 = capture(["natsort", "sort", "--items", "a", "--items", "b"])
  assert_eq(r3.code, 2)
  assert_true(r3.errs[0].contains("more than once"))
  let r4 = capture(["natsort", "sort", "--items", "a,b", "--ignore-case=true"])
  assert_eq(r4.code, 2)
  assert_true(r4.errs[0].contains("does not take a value"))
  let r5 = capture(["natsort", "sort", "--", "a"])
  assert_eq(r5.code, 2)
  // key 只接受 --items / --file / --decimal
  let r6 = capture(["natsort", "key", "--items", "a", "--path"])
  assert_eq(r6.code, 2)
  assert_true(r6.errs[0].contains("unknown option '--path'"))
}

///|
test "cli: unique" {
  let r = capture(["natsort", "unique", "--items", "a1,a01,a1,a2"])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["a01", "a1", "a2"])
  let r2 = capture([
    "natsort", "unique", "--items", "a1,a01,a1,a2", "--leading-zeros", "equal",
  ])
  assert_eq(r2.outs, ["a1", "a2"])
  let r3 = capture(["natsort", "unique", "--items", "a/b,a//b,a/c", "--path"])
  assert_eq(r3.outs, ["a/b", "a/c"])
}

///|
test "cli: check exit codes" {
  let r = capture(["natsort", "check", "--items", "file1,file2,file10"])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["sorted"])
  assert_eq(r.errs.length(), 0)
  let r2 = capture(["natsort", "check", "--items", "file10,file2"])
  assert_eq(r2.code, 1)
  assert_eq(r2.outs, ["not sorted"])
  assert_eq(r2.errs.length(), 0)
  let r3 = capture(["natsort", "check", "--items", "1.10,1.2", "--decimal"])
  assert_eq(r3.code, 0)
  // 空输入（空文件）视为已排序
  let p = write_tmp("check_empty.txt", "")
  let r4 = capture(["natsort", "check", "--file", p])
  assert_eq(r4.code, 0)
  assert_eq(r4.outs, ["sorted"])
}

///|
test "cli: key prints token breakdown" {
  let r = capture(["natsort", "key", "--items", "img12.png"])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["#0: Text(\"img\") Number(\"12\") Text(\".png\")"])
  let r2 = capture(["natsort", "key", "--items", ",v1.10", "--decimal"])
  assert_eq(r2.outs, ["#0: (empty)", "#1: Text(\"v\") Decimal(\"1\", \"10\")"])
  let r3 = capture(["natsort", "key", "--items", "v1.10"])
  assert_eq(r3.outs, [
    "#0: Text(\"v\") Number(\"1\") Text(\".\") Number(\"10\")",
  ])
}

///|
test "cli: --key=value forms and combined options" {
  let r = capture([
    "natsort", "sort", "--items=a/b,a//b,a/1.10,a/1.2", "--path", "--decimal",
  ])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["a/1.10", "a/1.2", "a/b", "a//b"])
}

///|
test "cli: split_items and split_lines pure helpers" {
  assert_eq(split_items(""), [""])
  assert_eq(split_items("a"), ["a"])
  assert_eq(split_items("a,,b"), ["a", "", "b"])
  assert_eq(split_items(","), ["", ""])
  let none : Array[String] = []
  assert_eq(split_lines(""), none)
  assert_eq(split_lines("a"), ["a"])
  assert_eq(split_lines("a\n"), ["a"])
  assert_eq(split_lines("\n"), [""])
  assert_eq(split_lines("a\n\nb\n"), ["a", "", "b"])
  assert_eq(split_lines("a\r\nb\r\n"), ["a", "b"])
  assert_eq(split_lines("a\r\nb"), ["a", "b"])
  assert_eq(split_lines("\u{FEFF}a\nb\n"), ["a", "b"])
  assert_eq(split_lines("a\rb\n"), ["a\rb"])
}

///|
test "cli: --reverse sort is stable descending" {
  let r = capture([
    "natsort", "sort", "--items", "file1,file10,file2", "--reverse",
  ])
  assert_eq(r.code, 0)
  assert_eq(r.errs.length(), 0)
  assert_eq(r.outs, ["file10", "file2", "file1"])
  // 稳定性：等价类降序，同一等价类内部保持输入顺序
  let r2 = capture([
    "natsort", "sort", "--items", "a1,a01,b2,a2", "--leading-zeros", "equal", "--reverse",
  ])
  assert_eq(r2.code, 0)
  assert_eq(r2.outs, ["b2", "a2", "a1", "a01"])
  // 全部等价时整体保持输入顺序（不是把升序结果简单倒过来）
  let r3 = capture([
    "natsort", "sort", "--items", "x1,x01,x001", "--leading-zeros", "equal", "--reverse",
  ])
  assert_eq(r3.outs, ["x1", "x01", "x001"])
  let r4 = capture(["natsort", "sort", "--items", "", "--reverse"])
  assert_eq(r4.code, 0)
  assert_eq(r4.outs, [""])
  let p = write_tmp("reverse_empty.txt", "")
  let r5 = capture(["natsort", "sort", "--file", p, "--reverse"])
  assert_eq(r5.code, 0)
  assert_eq(r5.outs.length(), 0)
  // 选项顺序无关，--items=... 形式同样接受
  let r6 = capture([
    "natsort", "sort", "--reverse", "--items=img1.png,img10.png,img2.png",
  ])
  assert_eq(r6.outs, ["img10.png", "img2.png", "img1.png"])
}

///|
test "cli: --reverse unique keeps the same representatives in descending class order" {
  let r = capture([
    "natsort", "unique", "--items", "a1,a01,a1,a2", "--leading-zeros", "equal", "--reverse",
  ])
  assert_eq(r.code, 0)
  assert_eq(r.errs.length(), 0)
  assert_eq(r.outs, ["a2", "a1"])
  // 默认 long-first 下 a01 < a1，两类都保留
  let r2 = capture(["natsort", "unique", "--items", "a1,a01,a1,a2", "--reverse"])
  assert_eq(r2.outs, ["a2", "a1", "a01"])
  let r3 = capture([
    "natsort", "unique", "--items", "a/b,a//b,a/c", "--path", "--reverse",
  ])
  assert_eq(r3.outs, ["a/c", "a/b"])
  let r4 = capture([
    "natsort", "unique", "--items", "1.5,1.50,1.05,1.2", "--decimal", "--leading-zeros",
    "equal", "--reverse",
  ])
  assert_eq(r4.outs, ["1.5", "1.2", "1.05"])
}

///|
test "cli: --reverse check accepts non-increasing order" {
  let r = capture([
    "natsort", "check", "--items", "file10,file2,file1", "--reverse",
  ])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["sorted"])
  assert_eq(r.errs.length(), 0)
  let r2 = capture(["natsort", "check", "--items", "file1,file2", "--reverse"])
  assert_eq(r2.code, 1)
  assert_eq(r2.outs, ["not sorted"])
  assert_eq(r2.errs.length(), 0)
  // 相邻等价对满足 compare >= 0
  let r3 = capture([
    "natsort", "check", "--items", "a1,a01", "--leading-zeros", "equal", "--reverse",
  ])
  assert_eq(r3.code, 0)
  assert_eq(r3.outs, ["sorted"])
  // 默认 long-first 下 compare(a01, a1) == -1，不满足非递增
  let r4 = capture(["natsort", "check", "--items", "a01,a1", "--reverse"])
  assert_eq(r4.code, 1)
  assert_eq(r4.outs, ["not sorted"])
  // 空输入与单项视为已排序
  let p = write_tmp("check_reverse_empty.txt", "")
  let r5 = capture(["natsort", "check", "--file", p, "--reverse"])
  assert_eq(r5.code, 0)
  assert_eq(r5.outs, ["sorted"])
  let r6 = capture(["natsort", "check", "--items", "only", "--reverse"])
  assert_eq(r6.code, 0)
  assert_eq(r6.outs, ["sorted"])
}

///|
test "cli: --reverse combines with --decimal / --path / --ignore-case" {
  let r = capture([
    "natsort", "sort", "--items", "1.5,1.50,1.05,1.2", "--decimal", "--reverse",
  ])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["1.5", "1.50", "1.2", "1.05"])
  let r2 = capture([
    "natsort", "sort", "--items", "a/10,a/2,a/1", "--path", "--reverse",
  ])
  assert_eq(r2.outs, ["a/10", "a/2", "a/1"])
  let r3 = capture([
    "natsort", "sort", "--items", "b,A,a,B", "--ignore-case", "--reverse",
  ])
  assert_eq(r3.outs, ["b", "B", "a", "A"])
  let r4 = capture([
    "natsort", "check", "--items", "1.5,1.50,1.2", "--decimal", "--reverse",
  ])
  assert_eq(r4.code, 0)
  assert_eq(r4.outs, ["sorted"])
  let r5 = capture([
    "natsort", "check", "--items", "b,B,a,A", "--ignore-case", "--reverse",
  ])
  assert_eq(r5.code, 0)
  assert_eq(r5.outs, ["sorted"])
  let r6 = capture([
    "natsort", "check", "--items", "a/1,a/10,a/2", "--path", "--reverse",
  ])
  assert_eq(r6.code, 1)
  assert_eq(r6.outs, ["not sorted"])
}

///|
test "cli: --reverse rejected for compare and key; value and duplicate errors" {
  let r = capture(["natsort", "compare", "--items", "a,b", "--reverse"])
  assert_eq(r.code, 2)
  assert_true(r.errs[0].contains("unknown option '--reverse' for compare"))
  let r2 = capture(["natsort", "key", "--items", "a,b", "--reverse"])
  assert_eq(r2.code, 2)
  assert_true(r2.errs[0].contains("unknown option '--reverse' for key"))
  let r3 = capture(["natsort", "sort", "--items", "a,b", "--reverse=true"])
  assert_eq(r3.code, 2)
  assert_true(r3.errs[0].contains("does not take a value"))
  let r4 = capture([
    "natsort", "sort", "--items", "a,b", "--reverse", "--reverse",
  ])
  assert_eq(r4.code, 2)
  assert_true(r4.errs[0].contains("more than once"))
  let r5 = capture(["natsort", "unique", "--items", "a,b", "--reverse=1"])
  assert_eq(r5.code, 2)
  assert_true(r5.errs[0].contains("does not take a value"))
  // 用法文本提到 --reverse
  let h = capture(["natsort", "help"])
  let mut mentions = false
  for line in h.outs {
    if line.contains("--reverse") {
      mentions = true
    }
  }
  assert_true(mentions)
}

///|
test "cli: --item repeats one verbatim item per occurrence" {
  let r = capture([
    "natsort", "sort", "--item", "file10", "--item", "file2", "--item", "file1",
  ])
  assert_eq(r.code, 0)
  assert_eq(r.errs.length(), 0)
  assert_eq(r.outs, ["file1", "file2", "file10"])
  // --item=value 形式同样可重复，选项顺序无关
  let r2 = capture([
    "natsort", "sort", "--item=file10", "--reverse", "--item=file2", "--item=file1",
  ])
  assert_eq(r2.code, 0)
  assert_eq(r2.outs, ["file10", "file2", "file1"])
  // 值里的逗号不切分：每项原样保留
  let r3 = capture(["natsort", "sort", "--item", "x,y", "--item", "x"])
  assert_eq(r3.code, 0)
  assert_eq(r3.outs, ["x", "x,y"])
  let r4 = capture(["natsort", "compare", "--item", "a,b", "--item", "a"])
  assert_eq(r4.code, 0)
  assert_eq(r4.outs, ["1"])
  let r5 = capture(["natsort", "compare", "--item", "a", "--item", "a,b"])
  assert_eq(r5.outs, ["-1"])
  let r6 = capture([
    "natsort", "compare", "--item", "Doe, John", "--item", "Doe, John",
  ])
  assert_eq(r6.outs, ["0"])
}

///|
test "cli: --item empty, newline, and literal --value forms" {
  let r = capture(["natsort", "sort", "--item", "", "--item", "a"])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["", "a"])
  let r2 = capture(["natsort", "sort", "--item=", "--item=a"])
  assert_eq(r2.code, 0)
  assert_eq(r2.outs, ["", "a"])
  // 值里的换行不切分：仍是一个 item
  let r3 = capture(["natsort", "sort", "--item", "a\nb", "--item", "a"])
  assert_eq(r3.code, 0)
  assert_eq(r3.outs, ["a", "a\nb"])
  // --item=--x 传字面量 --x
  let r4 = capture(["natsort", "sort", "--item=--x", "--item", "a"])
  assert_eq(r4.code, 0)
  assert_eq(r4.outs, ["--x", "a"])
  let r5 = capture(["natsort", "key", "--item=--x"])
  assert_eq(r5.code, 0)
  assert_eq(r5.outs, ["#0: Text(\"--x\")"])
}

///|
test "cli: --item input source is mutually exclusive with --items and --file" {
  let r = capture(["natsort", "sort", "--item", "a", "--items", "b"])
  assert_eq(r.code, 2)
  assert_true(r.errs[0].contains("mutually exclusive"))
  let r2 = capture(["natsort", "sort", "--item", "a", "--file", "x.txt"])
  assert_eq(r2.code, 2)
  assert_true(r2.errs[0].contains("mutually exclusive"))
  // 一种来源都没给仍然报 requires --items，并提到 --item / --file
  let r3 = capture(["natsort", "sort"])
  assert_eq(r3.code, 2)
  assert_true(r3.errs[0].contains("requires --items"))
  assert_true(r3.errs[0].contains("--item"))
  assert_true(r3.errs[0].contains("--file"))
}

///|
test "cli: --item missing values are usage errors" {
  let r = capture(["natsort", "sort", "--item"])
  assert_eq(r.code, 2)
  assert_true(r.errs[0].contains("--item requires a value"))
  let r2 = capture(["natsort", "sort", "--item", "--decimal"])
  assert_eq(r2.code, 2)
  assert_true(r2.errs[0].contains("--item requires a value"))
  let r3 = capture(["natsort", "sort", "--item", "a", "--item"])
  assert_eq(r3.code, 2)
  assert_true(r3.errs[0].contains("--item requires a value"))
  // 前一次缺值不会被后面的 --item 掩盖
  let r4 = capture(["natsort", "sort", "--item", "--item", "a"])
  assert_eq(r4.code, 2)
  assert_true(r4.errs[0].contains("--item requires a value"))
  let r5 = capture(["natsort", "sort", "--item", "--bogus"])
  assert_eq(r5.code, 2)
  assert_true(r5.errs[0].contains("--item requires a value"))
}

///|
test "cli: --item works for compare, unique, check, key and other options" {
  let r = capture(["natsort", "compare", "--item", "file2", "--item", "file10"])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["-1"])
  let r2 = capture([
    "natsort", "compare", "--item", "a", "--item", "b", "--item", "c",
  ])
  assert_eq(r2.code, 2)
  assert_true(r2.errs[0].contains("needs exactly 2 items"))
  let r3 = capture([
    "natsort", "unique", "--item", "a1", "--item", "a01", "--item", "a1", "--item",
    "a2",
  ])
  assert_eq(r3.code, 0)
  assert_eq(r3.outs, ["a01", "a1", "a2"])
  let r4 = capture([
    "natsort", "check", "--item", "file1", "--item", "file2", "--item", "file10",
  ])
  assert_eq(r4.code, 0)
  assert_eq(r4.outs, ["sorted"])
  let r5 = capture(["natsort", "check", "--item", "file10", "--item", "file2"])
  assert_eq(r5.code, 1)
  assert_eq(r5.outs, ["not sorted"])
  let r6 = capture([
    "natsort", "check", "--item", "file10", "--item", "file2", "--reverse",
  ])
  assert_eq(r6.code, 0)
  assert_eq(r6.outs, ["sorted"])
  let r7 = capture(["natsort", "key", "--item", "img12.png"])
  assert_eq(r7.code, 0)
  assert_eq(r7.outs, ["#0: Text(\"img\") Number(\"12\") Text(\".png\")"])
  let r8 = capture(["natsort", "key", "--item", "a,b", "--item", ""])
  assert_eq(r8.outs, ["#0: Text(\"a,b\")", "#1: (empty)"])
  let r9 = capture([
    "natsort", "sort", "--item", "b", "--item", "A", "--ignore-case",
  ])
  assert_eq(r9.outs, ["A", "b"])
}

///|
test "cli: --item does not relax duplicate, unknown, or flag-value errors" {
  let r = capture(["natsort", "sort", "--item", "a", "--reverse", "--reverse"])
  assert_eq(r.code, 2)
  assert_true(r.errs[0].contains("more than once"))
  let r2 = capture([
    "natsort", "sort", "--item", "a", "--items", "x", "--items", "y",
  ])
  assert_eq(r2.code, 2)
  assert_true(r2.errs[0].contains("--items was given more than once"))
  let r3 = capture([
    "natsort", "sort", "--item", "a", "--file", "a", "--file", "b",
  ])
  assert_eq(r3.code, 2)
  assert_true(r3.errs[0].contains("--file was given more than once"))
  let r4 = capture(["natsort", "sort", "--item", "a", "--ignore-case=true"])
  assert_eq(r4.code, 2)
  assert_true(r4.errs[0].contains("does not take a value"))
  let r5 = capture(["natsort", "sort", "--item", "a", "--bogus"])
  assert_eq(r5.code, 2)
  assert_true(r5.errs[0].contains("unknown option '--bogus'"))
  // 用法文本提到 --item 与「可重复」
  let h = capture(["natsort", "help"])
  let mut mentions = false
  for line in h.outs {
    if line.contains("--item <value>") {
      mentions = true
    }
  }
  assert_true(mentions)
}

///|
test "cli: --nul split_nul pure helper" {
  let none : Array[String] = []
  assert_eq(split_nul(""), none)
  assert_eq(split_nul("\u{0}"), [""])
  assert_eq(split_nul("a\u{0}"), ["a"])
  assert_eq(split_nul("a\u{0}b"), ["a", "b"])
  assert_eq(split_nul("a\u{0}b\u{0}c"), ["a", "b", "c"])
  assert_eq(split_nul("a\u{0}b\u{0}c\u{0}"), ["a", "b", "c"])
  assert_eq(split_nul("a\u{0}\u{0}b"), ["a", "", "b"])
  // 字段里的换行 / 回车 / BOM 原样保留：不剥 \r、不剥 BOM、不按 \n 切分
  assert_eq(split_nul("a\r\nb\u{0}c\rd\u{0}"), ["a\r\nb", "c\rd"])
  assert_eq(split_nul("\u{FEFF}a\u{0}b"), ["\u{FEFF}a", "b"])
  assert_eq(split_nul("a\nb"), ["a\nb"])
}

///|
test "cli: --nul sort --file splits on NUL with verbatim fields" {
  let p = write_tmp("nul_sort.txt", "file10\nx\u{0}file2\u{0}file1\r\u{0}")
  let r = capture(["natsort", "sort", "--file", p, "--nul"])
  assert_eq(r.code, 0)
  assert_eq(r.errs.length(), 0)
  // file10\nx 是一个 item（\n 不切分）；file1\r 的 \r 原样保留；末尾 NUL 不产生空项
  assert_eq(r.outs, ["file1\r", "file2", "file10\nx"])
  // --nul 与 --reverse / --ignore-case 组合，选项顺序无关
  let r2 = capture(["natsort", "sort", "--nul", "--file", p, "--reverse"])
  assert_eq(r2.code, 0)
  assert_eq(r2.outs, ["file10\nx", "file2", "file1\r"])
  let p2 = write_tmp("nul_ic.txt", "B\u{0}a\u{0}")
  let r3 = capture(["natsort", "sort", "--file", p2, "--nul", "--ignore-case"])
  assert_eq(r3.code, 0)
  assert_eq(r3.outs, ["a", "B"])
}

///|
test "cli: --nul --file empty, single NUL, empty fields and BOM kept verbatim" {
  let p1 = write_tmp("nul_empty.txt", "")
  let r1 = capture(["natsort", "sort", "--file", p1, "--nul"])
  assert_eq(r1.code, 0)
  assert_eq(r1.outs.length(), 0)
  let p2 = write_tmp("nul_only.txt", "\u{0}")
  let r2 = capture(["natsort", "sort", "--file", p2, "--nul"])
  assert_eq(r2.code, 0)
  assert_eq(r2.outs, [""])
  let p3 = write_tmp("nul_trailing.txt", "b\u{0}a\u{0}")
  let r3 = capture(["natsort", "sort", "--file", p3, "--nul"])
  assert_eq(r3.code, 0)
  assert_eq(r3.outs, ["a", "b"])
  let p4 = write_tmp("nul_interior.txt", "b\u{0}\u{0}a")
  let r4 = capture(["natsort", "sort", "--file", p4, "--nul"])
  assert_eq(r4.code, 0)
  assert_eq(r4.outs, ["", "a", "b"])
  // 开头 BOM 不剥离：U+FEFF 是首项的一部分，排在 ASCII 文本之后
  let p5 = write_tmp_bytes("nul_bom.txt", b"\xef\xbb\xbfb\x00a\x00")
  let r5 = capture(["natsort", "sort", "--file", p5, "--nul"])
  assert_eq(r5.code, 0)
  assert_eq(r5.outs, ["a", "\u{FEFF}b"])
}

///|
test "cli: --nul --file missing or invalid UTF-8 is a data error" {
  let r = capture([
    "natsort", "sort", "--file", "_build/natsort_cli_test/nul_missing.txt", "--nul",
  ])
  assert_eq(r.code, 1)
  assert_true(r.errs[0].contains("cannot read file"))
  let p = write_tmp_bytes("nul_invalid_utf8.bin", b"a\x00\xff\xfe\x00")
  let r2 = capture(["natsort", "sort", "--file", p, "--nul"])
  assert_eq(r2.code, 1)
  assert_true(r2.errs[0].contains("not valid UTF-8"))
  let r3 = capture(["natsort", "key", "--file", p, "--nul"])
  assert_eq(r3.code, 1)
  assert_true(r3.errs[0].contains("not valid UTF-8"))
}

///|
test "cli: --nul can only be used with --file" {
  let r = capture(["natsort", "sort", "--items", "a,b", "--nul"])
  assert_eq(r.code, 2)
  assert_eq(r.errs.length(), 2)
  assert_true(r.errs[0].contains("option --nul can only be used with --file"))
  let r2 = capture(["natsort", "sort", "--item", "a", "--nul"])
  assert_eq(r2.code, 2)
  assert_true(r2.errs[0].contains("can only be used with --file"))
  let r3 = capture(["natsort", "sort", "--nul"])
  assert_eq(r3.code, 2)
  assert_true(r3.errs[0].contains("can only be used with --file"))
  let r4 = capture(["natsort", "compare", "--items", "a,b", "--nul"])
  assert_eq(r4.code, 2)
  assert_true(r4.errs[0].contains("can only be used with --file"))
  let r5 = capture(["natsort", "key", "--item", "a", "--nul"])
  assert_eq(r5.code, 2)
  assert_true(r5.errs[0].contains("can only be used with --file"))
  let r6 = capture([
    "natsort", "sort", "--file", "x.txt", "--items", "a", "--nul",
  ])
  assert_eq(r6.code, 2)
  assert_true(r6.errs[0].contains("mutually exclusive"))
  // 用法文本提到 --nul
  let h = capture(["natsort", "help"])
  let mut mentions = false
  for line in h.outs {
    if line.contains("--nul") {
      mentions = true
    }
  }
  assert_true(mentions)
}

///|
test "cli: --nul rejects flag values and duplicates" {
  let r = capture(["natsort", "sort", "--items", "a,b", "--nul=true"])
  assert_eq(r.code, 2)
  assert_true(r.errs[0].contains("does not take a value"))
  let r2 = capture(["natsort", "key", "--file", "x.txt", "--nul="])
  assert_eq(r2.code, 2)
  assert_true(r2.errs[0].contains("does not take a value"))
  let r3 = capture(["natsort", "sort", "--file", "x.txt", "--nul", "--nul"])
  assert_eq(r3.code, 2)
  assert_true(r3.errs[0].contains("--nul was given more than once"))
  let r4 = capture(["natsort", "unique", "--file", "x.txt", "--nul", "--nul"])
  assert_eq(r4.code, 2)
  assert_true(r4.errs[0].contains("more than once"))
}

///|
test "cli: --nul works for compare, unique, check, key" {
  let p = write_tmp("nul_cmds.txt", "file2\u{0}file10\u{0}")
  let r = capture(["natsort", "compare", "--file", p, "--nul"])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["-1"])
  let r2 = capture(["natsort", "compare", "--nul", "--file", p])
  assert_eq(r2.code, 0)
  assert_eq(r2.outs, ["-1"])
  let p3 = write_tmp("nul_three.txt", "a\u{0}b\u{0}c\u{0}")
  let r3 = capture(["natsort", "compare", "--file", p3, "--nul"])
  assert_eq(r3.code, 2)
  assert_true(r3.errs[0].contains("needs exactly 2 items"))
  let r4 = capture(["natsort", "check", "--file", p, "--nul"])
  assert_eq(r4.code, 0)
  assert_eq(r4.outs, ["sorted"])
  let p2 = write_tmp("nul_unsorted.txt", "file10\u{0}file2\u{0}")
  let r5 = capture(["natsort", "check", "--file", p2, "--nul"])
  assert_eq(r5.code, 1)
  assert_eq(r5.outs, ["not sorted"])
  let r6 = capture(["natsort", "check", "--file", p2, "--nul", "--reverse"])
  assert_eq(r6.code, 0)
  assert_eq(r6.outs, ["sorted"])
  let p4 = write_tmp("nul_dup.txt", "a1\u{0}a01\u{0}a1\u{0}a2\u{0}")
  let r7 = capture(["natsort", "unique", "--file", p4, "--nul"])
  assert_eq(r7.code, 0)
  assert_eq(r7.outs, ["a01", "a1", "a2"])
  let p5 = write_tmp("nul_key.txt", "img12.png\u{0}v1.10\u{0}")
  let r8 = capture(["natsort", "key", "--file", p5, "--nul", "--decimal"])
  assert_eq(r8.code, 0)
  assert_eq(r8.errs.length(), 0)
  assert_eq(r8.outs, [
    "#0: Text(\"img\") Number(\"12\") Text(\".png\")", "#1: Text(\"v\") Decimal(\"1\", \"10\")",
  ])
  let p6 = write_tmp("nul_key_empty.txt", "\u{0}a\u{0}")
  let r9 = capture(["natsort", "key", "--file", p6, "--nul"])
  assert_eq(r9.code, 0)
  assert_eq(r9.outs, ["#0: (empty)", "#1: Text(\"a\")"])
}

///|
test "cli: without --nul a NUL-containing --file is still split into lines" {
  let p = write_tmp("nul_no_flag.txt", "b\u{0}a\nc\u{0}d\u{0}\n")
  let r = capture(["natsort", "sort", "--file", p])
  assert_eq(r.code, 0)
  assert_eq(r.outs, ["b\u{0}a", "c\u{0}d\u{0}"])
  // 同一文件加 --nul 后按 NUL 切分：4 个字段（最后的 \n 是第 4 项）
  let r2 = capture(["natsort", "sort", "--file", p, "--nul"])
  assert_eq(r2.code, 0)
  assert_eq(r2.outs, ["\n", "a\nc", "b", "d"])
}
