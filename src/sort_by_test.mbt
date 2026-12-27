///|
/// `sort_by` 的手写测试。
///
/// 用带 `id` 的记录模拟真实调用方（文件条目 / 表格行）：`name` 是排序键，
/// `id` 是输入下标，用来断言排序稳定、结果不修改输入、键与记录始终一一对应。

///|
#derive(Eq, Debug)
priv struct Row {
  name : String
  id : Int32
}

///|
fn make_rows(names : Array[String]) -> Array[Row] {
  let rows : Array[Row] = []
  for i, name in names {
    rows.push(Row::{ name, id: i, })
  }
  rows
}

///|
fn row_names(rows : Array[Row]) -> Array[String] {
  let out : Array[String] = []
  for r in rows {
    out.push(r.name)
  }
  out
}

///|
fn row_ids(rows : Array[Row]) -> Array[Int32] {
  let out : Array[Int32] = []
  for r in rows {
    out.push(r.id)
  }
  out
}

///|
/// 把 `names` 包成 `Row`，按 `name` 自然排序后返回名字序列。
fn sorted_names(names : Array[String], options : Options) -> Array[String] {
  row_names(sort_by(make_rows(names), fn(r) { r.name }, options~))
}

///|
test "sort_by: basic ordering keeps record payloads" {
  let rows = make_rows(["file10", "file2", "file1", "file1a", "file01"])
  let got = sort_by(rows, fn(r) { r.name })
  assert_eq(row_names(got), ["file01", "file1", "file1a", "file2", "file10"])
  assert_eq(row_ids(got), [4, 2, 3, 1, 0])
  // 与直接对字符串 sort 的顺序一致
  assert_eq(row_names(got), sort(row_names(rows)))
  // 输入数组保持原样
  assert_eq(row_names(rows), ["file10", "file2", "file1", "file1a", "file01"])
  assert_eq(row_ids(rows), [0, 1, 2, 3, 4])
}

///|
test "sort_by: empty and single element" {
  let empty : Array[Row] = []
  assert_eq(sort_by(empty, fn(r) { r.name }), empty)
  let one = [Row::{ name: "only10", id: 7, }]
  let got = sort_by(one, fn(r) { r.name })
  assert_eq(got, one)
  // 返回的是新数组：改结果不影响输入
  got[0] = Row::{ name: "changed", id: 99, }
  assert_eq(one, [Row::{ name: "only10", id: 7, }])
  // 泛型适用于其它元素类型
  let nums : Array[Int32] = []
  assert_eq(sort_by(nums, fn(n) { n.to_string() }), nums)
  assert_eq(sort_by([20, 3], fn(n) { n.to_string() }), [3, 20])
}

///|
test "sort_by: stability under equal keys" {
  // Equal 模式下 a01 / a1 / a001 等价：保持输入顺序（id 递增）
  let eq = mkopts(false, false, false, Equal)
  let rows = make_rows(["b1", "a01", "b001", "a1", "a001", "b01"])
  let got = sort_by(rows, fn(r) { r.name }, options=eq)
  assert_eq(row_names(got), ["a01", "a1", "a001", "b1", "b001", "b01"])
  assert_eq(row_ids(got), [1, 3, 4, 0, 2, 5])
  // 路径模式下 a//b / a/b / a\b / /a/b 等价，a/c 与 a/c/ 等价：同样保持输入顺序
  let p = mkopts(false, false, true, Equal)
  let paths = make_rows(["a/c", "a//b", "a/b", "a\\b", "a/c/", "/a/b"])
  let got_paths = sort_by(paths, fn(r) { r.name }, options=p)
  assert_eq(row_names(got_paths), ["a//b", "a/b", "a\\b", "/a/b", "a/c", "a/c/"])
  assert_eq(row_ids(got_paths), [1, 2, 3, 5, 0, 4])
}

///|
test "sort_by: ignore_case option" {
  let ic = mkopts(true, false, false, LongFirst)
  let names = ["b2", "A10", "a2", "B1", "a10", "b10"]
  // 折叠后按自然顺序；折叠相等时按原始大小写（A10 < a10）
  assert_eq(sorted_names(names, ic), ["a2", "A10", "a10", "B1", "b2", "b10"])
  // 默认大小写敏感：大写字母（码点更小）全在小写之前
  assert_eq(sorted_names(names, Options::default()), [
    "A10", "B1", "a2", "a10", "b2", "b10",
  ])
}

///|
test "sort_by: decimal option" {
  let d = mkopts(false, true, false, LongFirst)
  let names = ["1.5", "1.50", "1.05", "1.2", "1.10"]
  // decimal = true：按精确十进制值；1.50 与 1.5 数值相等，LongFirst 字面量更长者在前
  assert_eq(sorted_names(names, d), ["1.05", "1.10", "1.2", "1.50", "1.5"])
  // 默认模式：`.` 是普通文本，数字段按整数比：2 < 05 < 5 < 10 < 50
  assert_eq(sorted_names(names, Options::default()), [
    "1.2", "1.05", "1.5", "1.10", "1.50",
  ])
}

///|
test "sort_by: path option" {
  let p = mkopts(false, false, true, LongFirst)
  let names = ["a/b", "a-b", "a/c", "a/b/c", "a//b"]
  // 路径模式：逐段比较（a/b ≡ a//b，a/b < a/b/c < a/c），首段 a 在 a-b 之前
  assert_eq(sorted_names(names, p), ["a/b", "a//b", "a/b/c", "a/c", "a-b"])
  // 默认模式：整串按码点，'-'(45) < '/'(47) < 'b'(98)
  assert_eq(sorted_names(names, Options::default()), [
    "a-b", "a//b", "a/b", "a/b/c", "a/c",
  ])
}

///|
test "sort_by: leading_zeros option" {
  let names = ["a01", "a1", "a001", "a2"]
  // LongFirst（默认）：字面量位数多的在前
  assert_eq(sorted_names(names, Options::default()), ["a001", "a01", "a1", "a2"])
  // ShortFirst：位数少的在前
  assert_eq(sorted_names(names, mkopts(false, false, false, ShortFirst)), [
    "a1", "a01", "a001", "a2",
  ])
  // Equal：数值相等即等价，稳定排序保持输入顺序
  assert_eq(sorted_names(names, mkopts(false, false, false, Equal)), [
    "a01", "a1", "a001", "a2",
  ])
}

///|
test "sort_by: all options combined" {
  // ignore_case + decimal + path + ShortFirst
  let all = mkopts(true, true, true, ShortFirst)
  let names = [
    "dir/file2", "dir/file1.5", "DIR/File1.050", "Dir/file1.5", "Dir/File1.50", "dir/file1.50",
  ]
  // 折叠后：1.05 < 1.5（ShortFirst：1.5 长 3 在 1.50 长 4 之前）< 2；
  // 折叠相等的 Dir/... 在 dir/... 之前（原始大小写 'D' 68 < 'd' 100）
  assert_eq(sorted_names(names, all), [
    "DIR/File1.050", "Dir/file1.5", "dir/file1.5", "Dir/File1.50", "dir/file1.50",
    "dir/file2",
  ])
}

///|
test "sort_by: key is called exactly once per element" {
  let rows = make_rows(["b10", "a2", "b2", "a10", "a1", "b1"])
  let seen : Array[String] = []
  let got = sort_by(rows, fn(r) {
    seen.push(r.name)
    r.name
  })
  // 每个元素恰好调用一次 key，且按输入顺序调用
  assert_eq(seen, ["b10", "a2", "b2", "a10", "a1", "b1"])
  assert_eq(seen.length(), rows.length())
  assert_eq(row_names(got), ["a1", "a2", "a10", "b1", "b2", "b10"])
  // 空数组与单元素同样满足「每元素一次」
  let seen_empty : Array[String] = []
  let empty : Array[Row] = []
  assert_eq(
    sort_by(empty, fn(r) {
      seen_empty.push(r.name)
      r.name
    }),
    empty,
  )
  assert_eq(seen_empty.length(), 0)
  let seen_one : Array[String] = []
  let one = [Row::{ name: "only", id: 0, }]
  assert_eq(
    row_names(
      sort_by(one, fn(r) {
        seen_one.push(r.name)
        r.name
      }),
    ),
    ["only"],
  )
  assert_eq(seen_one, ["only"])
}

///|
test "sort_by: result does not alias or mutate the input" {
  let rows = make_rows(["file10", "file2", "file1"])
  let before = make_rows(["file10", "file2", "file1"])
  let got = sort_by(rows, fn(r) { r.name })
  // 输入数组的内容与顺序不变
  assert_eq(rows, before)
  assert_eq(row_names(rows), ["file10", "file2", "file1"])
  // 返回的是新数组：修改结果（覆盖元素 / 追加）不影响输入
  assert_eq(row_names(got), ["file1", "file2", "file10"])
  got[0] = Row::{ name: "sentinel", id: 99, }
  got.push(Row::{ name: "extra", id: 100, })
  assert_eq(rows, before)
  assert_eq(rows.length(), 3)
  // 字符串元素同理：与 sort 结果一致且不共享数组
  let names = ["file10", "file2", "file1"]
  let sorted_arr = sort_by(names, fn(s) { s })
  assert_eq(sorted_arr, sort(names))
  assert_eq(sorted_arr, ["file1", "file2", "file10"])
  sorted_arr[0] = "sentinel"
  assert_eq(names, ["file10", "file2", "file1"])
}

///|
test "sort_by: matches sort across the option matrix" {
  let alphabet = "0123456789abAB.-_/\\ +~\u{E9}\u{4E2D}\u{1F600}"
  let opts_list = option_matrix()
  let mut st = 20270201
  let mut round = 0
  while round < 20 {
    let items : Array[String] = []
    let mut st2 = st
    let mut n = 0
    while n < 20 {
      let (s, s1) = rand_string(st2, alphabet, 7)
      st2 = s1
      items.push(s)
      n = n + 1
    }
    st = st2
    for o in opts_list {
      // 恒等键：sort_by 与 sort 完全一致
      assert_eq(sort_by(items, fn(s) { s }, options=o), sort(items, options=o))
      // 记录按键排序：键序列与 sort 一致，且等价键内 id 保持递增（稳定）
      let rows = make_rows(items)
      let sorted_rows = sort_by(rows, fn(r) { r.name }, options=o)
      let keys = row_names(sorted_rows)
      assert_eq(keys, sort(items, options=o))
      let ids = row_ids(sorted_rows)
      assert_eq(ids.length(), items.length())
      let mut i = 1
      while i < ids.length() {
        let c = compare(keys[i - 1], keys[i], options=o)
        assert_true(c <= 0)
        if c == 0 {
          assert_true(ids[i - 1] < ids[i])
        }
        i = i + 1
      }
    }
    round = round + 1
  }
}
