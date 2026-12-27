///|
/// 词法切分与路径拆分的测试。

///|
test "tokenize: basic runs" {
  let empty : Array[Token] = []
  assert_eq(tokenize(""), empty)
  assert_eq(tokenize("abc"), [Text("abc")])
  assert_eq(tokenize("0123"), [Number("0123")])
  assert_eq(tokenize("img12.png"), [Text("img"), Number("12"), Text(".png")])
  assert_eq(tokenize("10/20/30"), [
    Number("10"),
    Text("/"),
    Number("20"),
    Text("/"),
    Number("30"),
  ])
  assert_eq(tokenize("a1b2c3"), [
    Text("a"),
    Number("1"),
    Text("b"),
    Number("2"),
    Text("c"),
    Number("3"),
  ])
  assert_eq(tokenize("1"), [Number("1")])
  assert_eq(tokenize("a1"), [Text("a"), Number("1")])
  assert_eq(tokenize("1a"), [Number("1"), Text("a")])
}

///|
test "tokenize: only ASCII digits are numeric" {
  // 阿拉伯-印度数字、全角数字、上标都按文本处理
  assert_eq(tokenize("\u{661}\u{662}3"), [Text("\u{661}\u{662}"), Number("3")])
  assert_eq(tokenize("\u{FF11}\u{FF12}"), [Text("\u{FF11}\u{FF12}")])
  assert_eq(tokenize("\u{B2}\u{B3}"), [Text("\u{B2}\u{B3}")])
}

///|
test "tokenize: decimal mode" {
  assert_eq(tokenize("1.10", decimal=true), [Decimal("1", "10")])
  assert_eq(tokenize("v1.10", decimal=true), [Text("v"), Decimal("1", "10")])
  // 小数点后必须至少有一位数字
  assert_eq(tokenize("1.", decimal=true), [Number("1"), Text(".")])
  assert_eq(tokenize(".5", decimal=true), [Text("."), Number("5")])
  assert_eq(tokenize("1..2", decimal=true), [
    Number("1"),
    Text(".."),
    Number("2"),
  ])
  assert_eq(tokenize("1.2.3", decimal=true), [
    Decimal("1", "2"),
    Text("."),
    Number("3"),
  ])
  assert_eq(tokenize("1.2.3.4", decimal=true), [
    Decimal("1", "2"),
    Text("."),
    Decimal("3", "4"),
  ])
  // 负号是小数字面量之外的文本
  assert_eq(tokenize("-1.5", decimal=true), [Text("-"), Decimal("1", "5")])
  // 非小数模式下 '.' 只是文本
  assert_eq(tokenize("1.10"), [Number("1"), Text("."), Number("10")])
}

///|
test "tokenize: Show output" {
  let t1 : Token = Text("a")
  let t2 : Token = Number("007")
  let t3 : Token = Decimal("1", "50")
  inspect(t1, content="Text(\"a\")")
  inspect(t2, content="Number(\"007\")")
  inspect(t3, content="Decimal(\"1\", \"50\")")
}

///|
test "path_components: separators dropped" {
  let none : Array[String] = []
  assert_eq(path_components("a//b/"), ["a", "b"])
  assert_eq(path_components("/"), none)
  assert_eq(path_components(""), none)
  assert_eq(path_components("///"), none)
  assert_eq(path_components("a"), ["a"])
  assert_eq(path_components("/a/b/"), ["a", "b"])
  assert_eq(path_components("a/b\\c"), ["a", "b", "c"])
  assert_eq(path_components("a\\b"), ["a", "b"])
}
