///|
/// 确定性伪随机属性测试：全序公理、归并排序与稳定插入排序一致、
/// 排列、稳定性、去重语义。
///
/// 随机数用 32 位 LCG（结果始终非负），种子固定，三个后端结果一致。

///|
fn prng_next(state : Int32) -> Int32 {
  (state * 1103515245 + 12345) & 0x7FFFFFFF
}

///|
fn rand_string(
  state : Int32,
  alphabet : String,
  max_len : Int32,
) -> (String, Int32) {
  let chars = alphabet.to_array()
  let mut st = prng_next(state)
  if st < 0 {
    st = -st
  }
  let len = st % (max_len + 1)
  let sb = StringBuilder()
  let mut i = 0
  while i < len {
    st = prng_next(st)
    sb.write_char(chars[st % chars.length()])
    i = i + 1
  }
  (sb.to_string(), st)
}

///|
/// 稳定插入排序：作为归并排序的独立参照（同一 compare 语义）。
fn insertion_sort(items : Array[String], opts : Options) -> Array[String] {
  let out : Array[String] = []
  for s in items {
    out.push(s)
  }
  let mut i = 1
  while i < out.length() {
    let cur = out[i]
    let mut j = i
    while j > 0 && compare(out[j - 1], cur, options=opts) > 0 {
      out[j] = out[j - 1]
      j = j - 1
    }
    out[j] = cur
    i = i + 1
  }
  out
}

///|
fn option_matrix() -> Array[Options] {
  [
    Options::default(),
    mkopts(true, false, false, LongFirst),
    mkopts(false, true, false, LongFirst),
    mkopts(false, false, true, LongFirst),
    mkopts(true, true, false, LongFirst),
    mkopts(true, false, true, LongFirst),
    mkopts(false, true, true, LongFirst),
    mkopts(true, true, true, LongFirst),
    mkopts(false, false, false, ShortFirst),
    mkopts(false, false, false, Equal),
    mkopts(false, true, true, ShortFirst),
    mkopts(true, true, true, Equal),
  ]
}

///|
test "property: compare is antisymmetric and reflexive" {
  let alphabet = "0123456789abAB.-_/\\ +~\u{E9}\u{4E2D}\u{1F600}"
  let opts_list = option_matrix()
  let mut st = 20261227
  let mut k = 0
  while k < 120 {
    let (a, s1) = rand_string(st, alphabet, 8)
    let (b, s2) = rand_string(s1, alphabet, 8)
    st = s2
    for o in opts_list {
      let ab = compare(a, b, options=o)
      let ba = compare(b, a, options=o)
      assert_eq(ab, -ba)
      assert_true(ab >= -1 && ab <= 1)
      assert_eq(compare(a, a, options=o), 0)
      // equal 与 compare == 0 一致
      assert_eq(equal(a, b, options=o), ab == 0)
    }
    k = k + 1
  }
}

///|
test "property: compare is transitive" {
  let alphabet = "0123456789abAB.-_/\\ +~\u{E9}\u{4E2D}"
  let opts_list = option_matrix()
  let mut st = 20261228
  let mut k = 0
  while k < 300 {
    let (a, s1) = rand_string(st, alphabet, 8)
    let (b, s2) = rand_string(s1, alphabet, 8)
    let (c, s3) = rand_string(s2, alphabet, 8)
    st = s3
    for o in opts_list {
      let ab = compare(a, b, options=o)
      let bc = compare(b, c, options=o)
      let ac = compare(a, c, options=o)
      if ab <= 0 && bc <= 0 {
        assert_true(ac <= 0)
      }
      if ab >= 0 && bc >= 0 {
        assert_true(ac >= 0)
      }
    }
    k = k + 1
  }
}

///|
test "property: sort matches stable insertion sort, is_sorted, idempotent" {
  let alphabet = "0123456789abAB.-_/\\ +~\u{E9}\u{4E2D}\u{1F600}"
  let opts_list = option_matrix()
  let mut st = 20261229
  let mut round = 0
  while round < 30 {
    let items : Array[String] = []
    let mut st2 = st
    let mut n = 0
    while n < 22 {
      let (s, s1) = rand_string(st2, alphabet, 7)
      st2 = s1
      items.push(s)
      n = n + 1
    }
    st = st2
    for o in opts_list {
      let got = sort(items, options=o)
      assert_eq(got, insertion_sort(items, o))
      assert_true(is_sorted(got, options=o))
      assert_eq(got.length(), items.length())
      // 幂等：再排一次不变
      assert_eq(sort(got, options=o), got)
      // 是输入的一个排列（每个输入元素在输出中都出现，计数一致）
      let counts : Map[String, Int32] = Map([])
      for s in items {
        let cur = match counts.get(s) {
          Some(v) => v
          None => 0
        }
        counts[s] = cur + 1
      }
      for s in got {
        let cur = match counts.get(s) {
          Some(v) => v
          None => 0
        }
        assert_true(cur > 0)
        counts[s] = cur - 1
      }
    }
    round = round + 1
  }
}

///|
test "property: sort is stable under Equal with padded numbers and paths" {
  let eq = mkopts(false, false, false, Equal)
  let items = ["k1", "k001", "k01", "k0001", "k1", "k01"]
  assert_eq(sort(items, options=eq), items)
  let p = mkopts(false, false, true, Equal)
  let paths = ["a/b", "a//b", "/a/b", "a/b/", "a//b/", "a\\b"]
  assert_eq(sort(paths, options=p), paths)
}

///|
test "property: sort_in_place equals sort and does not alias the result" {
  let alphabet = "0123456789abAB.-_/"
  let opts_list = option_matrix()
  let mut st = 20261230
  let mut round = 0
  while round < 12 {
    let items : Array[String] = []
    let mut st2 = st
    let mut n = 0
    while n < 18 {
      let (s, s1) = rand_string(st2, alphabet, 6)
      st2 = s1
      items.push(s)
      n = n + 1
    }
    st = st2
    let orig : Array[String] = []
    for s in items {
      orig.push(s)
    }
    for o in opts_list {
      let expected = sort(orig, options=o)
      let copy : Array[String] = []
      for s in orig {
        copy.push(s)
      }
      sort_in_place(items, options=o)
      assert_eq(items, expected)
      // sort 返回新数组：改结果不影响输入 copy
      let fresh = sort(copy, options=o)
      assert_eq(fresh, expected)
      if fresh.length() > 0 {
        fresh[0] = "\u{0}sentinel"
      }
      assert_eq(copy, orig)
    }
    round = round + 1
  }
}

///|
test "property: sort_unique keeps exactly one per equivalence class" {
  let alphabet = "0123456789ab.-_/"
  let opts_list = option_matrix()
  let mut st = 20261231
  let mut round = 0
  while round < 16 {
    let items : Array[String] = []
    let mut st2 = st
    let mut n = 0
    while n < 20 {
      let (s, s1) = rand_string(st2, alphabet, 5)
      st2 = s1
      items.push(s)
      n = n + 1
    }
    st = st2
    for o in opts_list {
      let u = sort_unique(items, options=o)
      assert_true(is_sorted(u, options=o))
      // 任意两个不同元素都不等价
      let mut i = 0
      while i < u.length() {
        let mut j = i + 1
        while j < u.length() {
          assert_true(compare(u[i], u[j], options=o) != 0)
          j = j + 1
        }
        i = i + 1
      }
      // 每个输入元素都与 u 中某个元素等价
      for s in items {
        let mut found = false
        for t in u {
          if compare(s, t, options=o) == 0 {
            found = true
          }
        }
        assert_true(found)
      }
      // 等价类个数 = 排序后相邻不等价计数的个数
      let sorted = sort(items, options=o)
      let mut classes = 0
      let mut i = 0
      while i < sorted.length() {
        if i == 0 || compare(sorted[i - 1], sorted[i], options=o) != 0 {
          classes = classes + 1
        }
        i = i + 1
      }
      assert_eq(u.length(), classes)
    }
    round = round + 1
  }
}

///|
fn token_text(t : Token) -> String {
  match t {
    Text(s) => s
    Number(s) => s
    Decimal(i, f) => "\{i}.\{f}"
  }
}

///|
fn all_ascii_digits(s : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  for c in s.to_array() {
    if c.to_int() < 48 || c.to_int() > 57 {
      return false
    }
  }
  true
}

///|
fn token_is_valid(t : Token) -> Bool {
  match t {
    Text(s) => {
      if s.length() == 0 {
        return false
      }
      for c in s.to_array() {
        if c.to_int() >= 48 && c.to_int() <= 57 {
          return false
        }
      }
      true
    }
    Number(s) => all_ascii_digits(s)
    Decimal(i, f) => all_ascii_digits(i) && all_ascii_digits(f)
  }
}

///|
fn token_is_numeric(t : Token) -> Bool {
  match t {
    Text(_) => false
    _ => true
  }
}

///|
test "property: tokenize is lossless and alternates text / numeric tokens" {
  let alphabet = "0123456789abAB.-_/\\ +~\u{E9}\u{4E2D}\u{1F600}"
  let mut st = 20270101
  let mut round = 0
  while round < 60 {
    let (s, s1) = rand_string(st, alphabet, 12)
    st = s1
    for dec in [false, true] {
      let toks = tokenize(s, decimal=dec)
      let sb = StringBuilder()
      let mut prev_numeric = false
      for i, t in toks {
        assert_true(token_is_valid(t))
        let numeric = token_is_numeric(t)
        if i > 0 {
          assert_true(numeric != prev_numeric)
        }
        prev_numeric = numeric
        sb.write_string(token_text(t))
      }
      assert_eq(sb.to_string(), s)
    }
    round = round + 1
  }
}
