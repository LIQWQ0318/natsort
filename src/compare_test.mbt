///|
/// 比较规则的手写测试：整数、前导零、文本码点、段首跨类型、小数模式、
/// 大小写折叠、路径模式、NaturalKey。

///|
test "compare: integers by value" {
  assert_eq(compare("file2", "file10"), -1)
  assert_eq(compare("file10", "file2"), 1)
  assert_eq(compare("file10", "file10"), 0)
  assert_eq(compare("a1", "a2"), -1)
  assert_eq(compare("a2", "a10"), -1)
  assert_eq(compare("a10", "a9"), 1)
  assert_eq(compare("x1y2", "x1y10"), -1)
  assert_eq(compare("x1y10", "x1y2"), 1)
  assert_eq(compare("img2.png", "img10.png"), -1)
  // 默认（非小数）模式：'.' 是文本段，9 < 10
  assert_eq(compare("v1.9", "v1.10"), -1)
  assert_eq(compare("v1.10", "v1.9"), 1)
  assert_eq(compare("1.2.3", "1.2.10"), -1)
  assert_eq(compare("1.2.10", "1.2.9"), 1)
}

///|
test "compare: arbitrary-length integers are exact" {
  // 2^53 与 2^53+1：Double 无法区分
  assert_eq(compare("9007199254740993", "9007199254740992"), 1)
  // 2^64 与 2^64-1：UInt64 装不下
  assert_eq(compare("18446744073709551616", "18446744073709551615"), 1)
  let nines = "a" + String::make(60, '9')
  let power = "a1" + String::make(60, '0')
  assert_eq(compare(nines, power), -1)
  assert_eq(compare(power, nines), 1)
  assert_eq(compare(nines, "a" + String::make(60, '9')), 0)
}

///|
test "compare: leading-zero rules" {
  // 默认 LongFirst：数值相等时字面量位数多的在前
  assert_eq(compare("001", "01"), -1)
  assert_eq(compare("01", "1"), -1)
  assert_eq(compare("001", "1"), -1)
  assert_eq(compare("000", "0"), -1)
  assert_eq(compare("a01", "a1"), -1)
  assert_eq(compare("x02", "x2"), -1)
  // ShortFirst：字面量位数少的在前
  let s = mkopts(false, false, false, ShortFirst)
  assert_eq(compare("001", "01", options=s), 1)
  assert_eq(compare("01", "1", options=s), 1)
  assert_eq(compare("1", "001", options=s), -1)
  assert_eq(compare("a01", "a1", options=s), 1)
  // Equal：数值相等视为等价
  let e = mkopts(false, false, false, Equal)
  assert_eq(compare("001", "01", options=e), 0)
  assert_eq(compare("01", "1", options=e), 0)
  assert_eq(compare("1", "001", options=e), 0)
  assert_eq(equal("001", "1", options=e), true)
  assert_eq(equal("001", "1"), false)
}

///|
test "compare: text by code point" {
  assert_eq(compare("a", "b"), -1)
  assert_eq(compare("A", "a"), -1) // 'A' = 65 < 'a' = 97
  assert_eq(compare("a", "ab"), -1) // 前缀短者在前
  assert_eq(compare("ab", "a"), 1)
  assert_eq(compare("a!", "a1"), 1) // 段序列：「a」是「a!」的前缀
  assert_eq(compare("a1", "a!"), -1)
  assert_eq(compare("\u{E9}", "z"), 1) // 0xE9 > 'z' = 0x7A
  assert_eq(compare("\u{4E2D}", "\u{1F600}"), -1)
  // 按码点比较：U+E000 < U+10000（UTF-16 码元序恰好相反）
  assert_eq(compare("\u{E000}", "\u{10000}"), -1)
  assert_eq(compare("\u{10000}", "\u{E000}"), 1)
}

///|
test "compare: text vs number only at token 0" {
  assert_eq(compare("-1", "1"), -1) // '-' 45 < '1' 49
  assert_eq(compare("!", "1"), -1)
  assert_eq(compare(":a", "1a"), 1) // ':' 58 > '1' 49
  assert_eq(compare("9a", "a"), -1) // '9' 57 < 'a' 97
  assert_eq(compare("1a", "a1"), -1)
  assert_eq(compare("~1", "a"), 1) // '~' 126 > 'a' 97
  assert_eq(compare("", "a"), -1)
  assert_eq(compare("", "1"), -1)
  assert_eq(compare("", ""), 0)
}

///|
test "compare: decimal mode" {
  let d = mkopts(false, true, false, LongFirst)
  assert_eq(compare("1.10", "1.2", options=d), -1)
  assert_eq(compare("1.2", "1.10", options=d), 1)
  // 小数模式下 1.10 = 1.1 < 1.9；默认整数模式下 9 < 10，两者顺序相反
  assert_eq(compare("1.9", "1.10", options=d), 1)
  assert_eq(compare("1.9", "1.10"), -1)
  assert_eq(compare("2", "1.5", options=d), 1)
  // 数值相等时按字面量长度（含小数点）打破平局
  assert_eq(compare("1.5", "1.50", options=d), 1)
  assert_eq(compare("1.50", "1.5", options=d), -1)
  assert_eq(compare("1.5", "1.50"), -1) // 默认模式不是小数：5 < 50
  assert_eq(
    compare("1.5", "1.50", options=mkopts(false, true, false, ShortFirst)),
    -1,
  )
  assert_eq(
    compare("1.5", "1.50", options=mkopts(false, true, false, Equal)),
    0,
  )
  assert_eq(compare("1.05", "1.5", options=d), -1)
  assert_eq(compare("1.0", "1", options=d), -1)
  assert_eq(compare("1", "1.0", options=d), 1)
  assert_eq(compare("1", "1.0", options=mkopts(false, true, false, Equal)), 0)
  assert_eq(compare("01.5", "1.5", options=d), -1)
  assert_eq(compare("1.", "1", options=d), 1)
  assert_eq(compare(".5", "0.5", options=d), -1)
  assert_eq(compare("1.2.3", "1.2.10", options=d), -1)
}

///|
test "compare: decimals are exact, not floating point" {
  let d = mkopts(false, true, false, Equal)
  // Double 会认为这两者都是 0.1
  assert_eq(compare("0.1000000000000000000000000000001", "0.1", options=d), 1)
  assert_eq(
    compare(
      "1.0000000000000000000000000000001",
      "1.0000000000000000000000000000002",
      options=d,
    ),
    -1,
  )
  assert_eq(
    compare(
      "12345678901234567890.00000000000000000001",
      "12345678901234567890.00000000000000000002",
      options=d,
    ),
    -1,
  )
  // 字面上确实更大（0.3 在二进制里无法精确表示，本库不受影响）
  assert_eq(compare("0.30000000000000004", "0.3", options=d), 1)
  assert_eq(compare("0.1", "0.10", options=d), 0)
  // 'e' 是文本，不是指数
  assert_eq(compare("1.5e3", "1.5000", options=d), 1)
  assert_eq(compare("1.5", "1.5e3", options=d), -1)
}

///|
test "compare: ASCII case folding" {
  let ic = mkopts(true, false, false, LongFirst)
  // 整串两遍比较：先比整个折叠后的 token 序列（(folded_key, raw_key) 字典序）
  assert_eq(compare("A2", "a1", options=ic), 1) // 折叠后 a2 > a1，数字先定胜负
  assert_eq(compare("a1", "A2", options=ic), -1)
  assert_eq(compare("A1", "a1", options=ic), -1) // 折叠后全等，原始大小写打破平局
  // 折叠后相等 → 按原始大小写：'A' 65 < 'a' 97
  assert_eq(compare("A1", "a1", options=ic), -1)
  assert_eq(compare("a1", "A1", options=ic), 1)
  assert_eq(compare("a", "B", options=ic), -1)
  assert_eq(compare("B", "a", options=ic), 1)
  assert_eq(compare("a1", "A2", options=ic), -1)
  assert_eq(compare("a1", "A2"), 1) // 不折叠：'a' 97 > 'A' 65
  assert_eq(compare("Ab", "aB", options=ic), -1)
  assert_eq(compare("abc", "ABD", options=ic), -1)
  assert_eq(compare("a", "A", options=ic), 1)
  assert_eq(compare("A", "a", options=ic), -1)
  // 只折叠 ASCII 字母
  assert_eq(compare("\u{C9}", "\u{E9}", options=ic), -1)
  assert_eq(equal("A", "a", options=ic), false)
}

///|
test "compare: path mode" {
  let p = mkopts(false, false, true, LongFirst)
  assert_eq(compare("a/b", "a//b", options=p), 0)
  assert_eq(compare("a/b/", "a/b", options=p), 0)
  assert_eq(compare("/a", "a", options=p), 0)
  assert_eq(compare("a\\b", "a/b", options=p), 0)
  assert_eq(compare("a/b", "a/b/c", options=p), -1)
  assert_eq(compare("a", "a/b", options=p), -1)
  assert_eq(compare("a/2", "a/10", options=p), -1)
  assert_eq(compare("a/10", "a/2", options=p), 1)
  assert_eq(compare("a/b", "a/c", options=p), -1)
  assert_eq(compare("b/a", "a/b", options=p), 1)
  // 路径模式逐段比较：「a」<「a-b」；非路径模式 '/' 47 > '-' 45
  assert_eq(compare("a/b", "a-b", options=p), -1)
  assert_eq(compare("a/b", "a-b"), 1)
  assert_eq(compare("", "/", options=p), 0)
  assert_eq(compare("", "a", options=p), -1)
  assert_eq(compare("/", "a", options=p), -1)
  assert_eq(compare("C:\\dir2\\file10", "C:\\dir10\\file2", options=p), -1)
}

///|
test "compare: NaturalKey keeps source, options and compares" {
  let o = mkopts(true, false, false, LongFirst)
  let k1 = NaturalKey::new("File10", options=o)
  let k2 = NaturalKey::new("file2", options=o)
  assert_eq(k1.source(), "File10")
  assert_eq(k1.options(), o)
  assert_eq(k1.compare(k1), 0)
  // 折叠后 file10 > file2
  assert_eq(k1.compare(k2), 1)
  assert_eq(k2.compare(k1), -1)
  assert_eq(k1.compare(NaturalKey::new("File10", options=o)), 0)
}

///|
test "compare: default options, natural_compare, equal" {
  assert_eq(Options::default(), mkopts(false, false, false, LongFirst))
  assert_eq(natural_compare("file2", "file10"), -1)
  assert_eq(compare("file2", "file10"), natural_compare("file2", "file10"))
  assert_eq(equal("a1", "a1"), true)
  assert_eq(equal("a1", "a01"), false)
  assert_eq(
    equal("a1", "a01", options=mkopts(false, false, false, Equal)),
    true,
  )
  assert_eq(
    equal("A1", "a1", options=mkopts(true, false, false, LongFirst)),
    false,
  )
}
