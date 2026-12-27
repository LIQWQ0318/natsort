///|
/// 稳定排序、去重、is_sorted 与 sort_in_place 的手写测试。

///|
test "sort: filenames" {
  let input = ["file10", "file2", "file1", "file1a", "file01"]
  assert_eq(sort(input), ["file01", "file1", "file1a", "file2", "file10"])
  // 输入数组不被修改
  assert_eq(input, ["file10", "file2", "file1", "file1a", "file01"])
}

///|
test "sort: empty and single item" {
  let empty : Array[String] = []
  assert_eq(sort(empty), empty)
  assert_eq(sort(["x"]), ["x"])
  assert_eq(is_sorted(empty), true)
  assert_eq(is_sorted(["x"]), true)
}

///|
test "sort: stability with equal keys" {
  let eq = mkopts(false, false, false, Equal)
  // Equal 模式下 a01 / a1 / a001 等价，稳定排序保持输入顺序
  assert_eq(sort(["a01", "a1", "a001"], options=eq), ["a01", "a1", "a001"])
  assert_eq(sort(["a001", "a01", "a1"], options=eq), ["a001", "a01", "a1"])
  // 默认 LongFirst 下它们不等价：位数多的在前
  assert_eq(sort(["a1", "a01", "a001"]), ["a001", "a01", "a1"])
  // 路径模式下 a//b 与 a/b 等价，保持输入顺序
  let p = mkopts(false, false, true, LongFirst)
  assert_eq(sort(["a//b", "a/b", "/a/b"], options=p), ["a//b", "a/b", "/a/b"])
}

///|
test "sort: decimal and case-insensitive modes" {
  let d = mkopts(false, true, false, LongFirst)
  assert_eq(sort(["1.5", "1.50", "1.05", "1.2", "1.10"], options=d), [
    "1.05", "1.10", "1.2", "1.50", "1.5",
  ])
  let ic = mkopts(true, false, false, LongFirst)
  assert_eq(sort(["b", "a", "B", "A"], options=ic), ["A", "a", "B", "b"])
  assert_eq(sort(["b", "a", "B", "A"]), ["A", "B", "a", "b"])
}

///|
test "sort: duplicates and sort_unique" {
  let eq = mkopts(false, false, false, Equal)
  assert_eq(sort(["a1", "a01", "a1", "a2"]), ["a01", "a1", "a1", "a2"])
  assert_eq(sort_unique(["a1", "a01", "a1", "a2"]), ["a01", "a1", "a2"])
  assert_eq(sort_unique(["a1", "a01", "a1", "a2"], options=eq), ["a1", "a2"])
  let empty : Array[String] = []
  assert_eq(sort_unique(empty), empty)
  assert_eq(sort_unique(["a", "a", "a"]), ["a"])
  assert_eq(
    sort_unique(
      ["a/b", "a//b", "a/c"],
      options=mkopts(false, false, true, LongFirst),
    ),
    ["a/b", "a/c"],
  )
}

///|
test "sort: is_sorted" {
  let empty : Array[String] = []
  assert_eq(is_sorted(empty), true)
  assert_eq(is_sorted(["a1", "a2", "a10"]), true)
  assert_eq(is_sorted(["a10", "a2"]), false)
  assert_eq(is_sorted(["a2", "a10"]), true)
  assert_eq(is_sorted(["a", "a"]), true)
  assert_eq(
    is_sorted(["a/b", "a/b/c"], options=mkopts(false, false, true, LongFirst)),
    true,
  )
  assert_eq(is_sorted(["b", "a"]), false)
}

///|
test "sort_in_place: replaces contents and keeps length" {
  let items = ["file10", "file2", "file1"]
  sort_in_place(items)
  assert_eq(items, ["file1", "file2", "file10"])
  assert_eq(items.length(), 3)
  let more = ["b", "a", "c"]
  sort_in_place(more)
  assert_eq(more, ["a", "b", "c"])
}
