#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Generate src/golden_test.mbt: hand-picked golden vectors from the oracle.

Every expected value comes from the independent reference implementation in
scripts/oracle.py (key path), and every row is re-checked against the oracle's
second, tuple-free direct comparator (compare_direct).  A disagreement aborts
generation.

Run:  python scripts/gen_golden.py src/golden_test.mbt && moon fmt
"""

import sys
from functools import cmp_to_key

from oracle import (
    EQUAL, LONG_FIRST, SHORT_FIRST, Options, check_row, compare_direct, sort,
    sort_unique, tokenize,
)


# --- MoonBit source emitters -------------------------------------------------

def mbt_str(s):
    out = ['"']
    for ch in s:
        o = ord(ch)
        if ch == '"':
            out.append('\\"')
        elif ch == "\\":
            out.append("\\\\")
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\r":
            out.append("\\r")
        elif ch == "\t":
            out.append("\\t")
        elif 32 <= o < 127:
            out.append(ch)
        else:
            out.append("\\u{%X}" % o)
    out.append('"')
    return "".join(out)


def mbt_token(t):
    if t[0] == "T":
        return "Text(%s)" % mbt_str(t[1])
    if t[0] == "N":
        return "Number(%s)" % mbt_str(t[1])
    return "Decimal(%s, %s)" % (mbt_str(t[1]), mbt_str(t[2]))


def mbt_lz(lz):
    return {LONG_FIRST: "LongFirst", SHORT_FIRST: "ShortFirst", EQUAL: "Equal"}[lz]


def mbt_bool(b):
    return "true" if b else "false"


def mbt_opts(opt):
    return "mkopts(%s, %s, %s, %s)" % (
        mbt_bool(opt.ignore_case), mbt_bool(opt.decimal), mbt_bool(opt.path),
        mbt_lz(opt.leading_zeros))


def mbt_tokens(toks):
    return "[" + ", ".join(mbt_token(t) for t in toks) + "]"


def mbt_strs(items):
    return "[" + ", ".join(mbt_str(s) for s in items) + "]"


# --- Cross-checks against the direct (tuple-free) oracle path ----------------

def checked_sort(items, opt):
    s1 = sort(items, opt)
    s2 = sorted(items, key=cmp_to_key(lambda x, y: compare_direct(x, y, opt)))
    if s1 != s2:
        raise AssertionError("sort disagreement: %r %r\n %r\n %r"
                             % (items, opt, s1, s2))
    return s1


def checked_unique(items, opt):
    u = sort_unique(items, opt)
    for i in range(1, len(u)):
        if compare_direct(u[i - 1], u[i], opt) == 0:
            raise AssertionError("sort_unique kept equal neighbours: %r %r"
                                 % (u, opt))
    return u


# --- Block emitters ----------------------------------------------------------

def emit_tokenize_block(out, name, rows):
    out.append('///|')
    out.append('test "%s" {' % name)
    for s, decimal in rows:
        out.append("  assert_eq(tokenize(%s%s), %s)" % (
            mbt_str(s), ", decimal=true" if decimal else "",
            mbt_tokens(tokenize(s, decimal))))
    out.append("}")
    out.append("")


def emit_compare_block(out, name, rows):
    out.append('///|')
    out.append('test "%s" {' % name)
    for a, b, opt in rows:
        c = check_row(a, b, opt if opt is not None else Options())
        if opt is None:
            out.append("  assert_eq(compare(%s, %s), %d)" % (
                mbt_str(a), mbt_str(b), c))
        else:
            out.append("  assert_eq(compare(%s, %s, options=%s), %d)" % (
                mbt_str(a), mbt_str(b), mbt_opts(opt), c))
    out.append("}")
    out.append("")


def emit_sort_block(out, name, rows):
    out.append('///|')
    out.append('test "%s" {' % name)
    for items, opt in rows:
        s = checked_sort(items, opt)
        out.append("  assert_eq(sort(%s, options=%s), %s)" % (
            mbt_strs(items), mbt_opts(opt), mbt_strs(s)))
    out.append("}")
    out.append("")


def emit_unique_block(out, name, rows):
    out.append('///|')
    out.append('test "%s" {' % name)
    for items, opt in rows:
        u = checked_unique(items, opt)
        out.append("  assert_eq(sort_unique(%s, options=%s), %s)" % (
            mbt_strs(items), mbt_opts(opt), mbt_strs(u)))
    out.append("}")
    out.append("")


# --- Hand-picked golden vectors ---------------------------------------------

TOKENIZE_INT = [
    "", "a", "abc", "0", "123", "a1b2", "01", "a01b", "10/20/30", "-1", "+1",
    "1.10", "1.", ".5", "a.b", "1..2", "a 1", "\u0661\u0662" + "3",
    "\uff11\uff12", "\u00b2\u00b3", "img12.png", "v1.10", "file1a", "A1",
    "x1y10", "1e5", "a_b-c.d", "\U0001F600" + "1", "\u4e2d2\u6587", "1.2.3",
    "007", "a\t1",
]

TOKENIZE_DEC = [
    "", "1.10", "v1.10", "1.", ".5", "1..2", "1.2.3", "1.2.3.4", "-1.5",
    "0.0", "00.50", "1.0e5", "1.2a", "a1.2b", "1.2.3a", "10.5.20", "1", "123",
    "a1b2", "0.", "a.1", "a1.", "1.0.0", "1.2.", "\U0001F6001.5",
    "\u4e2d2.5\u6587", "\u0661.\u0665", "007.50",
    "1.234567890123456789", "1.234567890123456788",
]

COMPARE_DEFAULT = [
    ("file2", "file10"), ("file1", "file2"), ("file10", "file2"),
    ("a", "a1"), ("a1", "a"), ("a", "a!"), ("a1", "a!"), ("a!", "a1"),
    ("!", "1"), ("-1", "1"), ("1", "a1"), ("9", "a"), ("a", "~1"),
    ("01", "1"), ("001", "01"), ("1", "01"), ("0", "00"), ("00", "000"),
    ("1.10", "1.2"), ("1.2", "1.10"), ("1.5", "1.50"), ("1.50", "1.5"),
    ("a10", "a2"), ("img12.png", "img10.png"), ("img01.png", "img1.png"),
    ("v1.9", "v1.10"), ("v1.10", "v1.9"), ("x1y10", "x1y2"),
    ("x1y2", "x1y02"), ("x1y02", "x1y2"),
    ("100000000000000000000", "99999999999999999999"),
    ("99999999999999999999", "100000000000000000000"),
    ("9007199254740993", "9007199254740992"),
    ("18446744073709551616", "18446744073709551615"),
    ("0.1000000000000000055511151231257827021181583404541015625", "0.1"),
    ("1.05", "1.5"), ("1.050", "1.05"), ("1", "1.0"), ("1.0", "1"),
    ("\uE000", "\U00010000"), ("\U0001F600", "\u4e2d"), ("a", "A"),
    ("A", "a"), ("a/b", "a//b"), ("a/b", "a/b/c"), ("", "a"), ("", "1"),
    ("1", ""), ("a 1", "a1"), ("a-1", "a.1"), ("a_1", "a1"),
    ("chapter 9", "chapter 10"), ("chapter 10", "chapter 9"),
    ("\u00c9", "\u00e9"), ("\u00e9", "z"), ("a/10", "a/2"),
    ("a/b", "a-b"), ("1.2.3", "1.2.10"), ("1.2.10", "1.2.9"),
    ("1..2", "1.2"), ("1a", "1.5"), ("1.5", "1a"),
    ("", ""), ("file10", "file10"), ("a1", "a1"),
]

COMPARE_OPTS = [
    ("A1", "a1", Options(ignore_case=True)),
    ("a1", "A1", Options(ignore_case=True)),
    ("a1", "A2", Options(ignore_case=True)),
    ("B", "a", Options(ignore_case=True)),
    ("a", "B", Options(ignore_case=True)),
    ("Ab", "aB", Options(ignore_case=True)),
    ("Ab", "aB", Options()),
    ("aB", "Ab", Options()),
    ("abc", "ABD", Options(ignore_case=True)),
    ("A10", "a2", Options(ignore_case=True)),
    ("A2", "a10", Options(ignore_case=True)),
    ("\u00c9", "\u00e9", Options(ignore_case=True)),
    ("a", "A", Options(ignore_case=True)),
    ("A", "a", Options(ignore_case=True)),
    ("1.5", "1.50", Options(decimal=True, leading_zeros=LONG_FIRST)),
    ("1.5", "1.50", Options(decimal=True, leading_zeros=SHORT_FIRST)),
    ("1.5", "1.50", Options(decimal=True, leading_zeros=EQUAL)),
    ("1.10", "1.2", Options(decimal=True)),
    ("1.2", "1.10", Options(decimal=True)),
    ("1.9", "1.10", Options(decimal=True)),
    ("1.05", "1.5", Options(decimal=True)),
    ("1", "1.0", Options(decimal=True, leading_zeros=LONG_FIRST)),
    ("1", "1.0", Options(decimal=True, leading_zeros=SHORT_FIRST)),
    ("1", "1.0", Options(decimal=True, leading_zeros=EQUAL)),
    ("1.0", "1", Options(decimal=True, leading_zeros=LONG_FIRST)),
    ("01.5", "1.5", Options(decimal=True, leading_zeros=LONG_FIRST)),
    ("01.5", "1.5", Options(decimal=True, leading_zeros=SHORT_FIRST)),
    ("v1.10", "v1.9", Options(decimal=True)),
    ("v1.9", "v1.10", Options(decimal=True)),
    ("1.2.3", "1.2.10", Options(decimal=True)),
    ("1.2.10", "1.2.9", Options(decimal=True)),
    ("0.1", "0.10", Options(decimal=True, leading_zeros=EQUAL)),
    ("0.1", "0.10", Options(decimal=True, leading_zeros=LONG_FIRST)),
    ("1.0000000000000000000000000000001",
     "1.0000000000000000000000000000002",
     Options(decimal=True, leading_zeros=EQUAL)),
    ("1.5", "1.5", Options(decimal=True, leading_zeros=EQUAL)),
    ("1.", "1", Options(decimal=True)),
    (".5", "0.5", Options(decimal=True)),
    ("1.2a", "1.2b", Options(decimal=True)),
    ("1.2", "1.2a", Options(decimal=True)),
    ("1.0e5", "1.0e6", Options(decimal=True)),
    ("a/b", "a//b", Options(path=True)),
    ("a/b/", "a/b", Options(path=True)),
    ("/a", "a", Options(path=True)),
    ("a\\b", "a/b", Options(path=True)),
    ("a/b", "a/b/c", Options(path=True)),
    ("a", "a/b", Options(path=True)),
    ("a/2", "a/10", Options(path=True)),
    ("a/10", "a/2", Options(path=True)),
    ("a/b", "a/c", Options(path=True)),
    ("b/a", "a/b", Options(path=True)),
    ("a/b", "a-b", Options(path=True)),
    ("a/b", "a-b", Options()),
    ("a/1.5", "a/1.50", Options(decimal=True, path=True,
                               leading_zeros=LONG_FIRST)),
    ("a/1.5", "a/1.50", Options(decimal=True, path=True,
                                leading_zeros=EQUAL)),
    ("a//b/", "a/b", Options(path=True, leading_zeros=EQUAL)),
    ("", "/", Options(path=True)),
    ("", "a", Options(path=True)),
    ("/", "a", Options(path=True)),
    ("C:\\dir2\\file10", "C:\\dir10\\file2", Options(path=True)),
    ("01", "1", Options(leading_zeros=SHORT_FIRST)),
    ("001", "01", Options(leading_zeros=SHORT_FIRST)),
    ("01", "1", Options(leading_zeros=EQUAL)),
    ("1", "01", Options(leading_zeros=EQUAL)),
    ("001", "1", Options(leading_zeros=EQUAL)),
    ("a01", "a1", Options(leading_zeros=SHORT_FIRST)),
    ("a01", "a1", Options(leading_zeros=EQUAL)),
    ("a01", "a1", Options(leading_zeros=LONG_FIRST)),
    ("A/b", "a/B", Options(ignore_case=True, path=True)),
    ("A/z", "a/b", Options(ignore_case=True, path=True)),
    ("Dir2/file10", "dir10/file2", Options(ignore_case=True, path=True)),
]

SORT_CASES = [
    (["file10", "file2", "file1"], Options()),
    (["a1", "a01", "a001"], Options()),
    (["a1", "a01", "a001"], Options(leading_zeros=SHORT_FIRST)),
    (["a1", "a01", "a001", "a1"], Options(leading_zeros=EQUAL)),
    (["v1.9", "v1.10", "v1.2", "v1.2.1"], Options()),
    (["1.5", "1.50", "1.05", "1.2", "1.10"],
     Options(decimal=True, leading_zeros=LONG_FIRST)),
    (["1.5", "1.50", "1.05", "1.2", "1.10"],
     Options(decimal=True, leading_zeros=SHORT_FIRST)),
    (["1.5", "1.50", "1.05", "1.2", "1.10"],
     Options(decimal=True, leading_zeros=EQUAL)),
    (["a/b", "a//b", "a/b/", "a/b/c", "a", "b"], Options(path=True)),
    (["B2", "a1", "A10", "a2", "b1"], Options(ignore_case=True)),
    (["img12.png", "img10.png", "img2.png", "img1.png", "img02.png",
      "img01.png"], Options()),
    (["x1y10", "x1y2", "x1y02"], Options()),
    (["", "a", "1", "!", "-1", "a1", "01"], Options()),
    (["\U0001F60010", "\U0001F6002", "\u4e2d10", "\u4e2d2", "a10", "a2"],
     Options()),
    (["a\\b10", "a\\b2", "a/b1"], Options(path=True)),
    (["a 1", "a1", "a-1", "a.1", "a_1"], Options()),
    (["chapter 9", "chapter 10", "chapter 1", "Chapter 2"],
     Options(ignore_case=True)),
    ([], Options()),
    (["only"], Options()),
    (["b", "a", "B", "A"], Options()),
    (["b", "a", "B", "A"], Options(ignore_case=True)),
    (["a1", "a1", "a1"], Options()),
    (["10", "2", "1", "20", "3", "100"], Options()),
    (["file001.txt", "file01.txt", "file1.txt", "file010.txt", "file10.txt"],
     Options()),
    (["1.0", "1", "1.00", "1.5", "1.05"],
     Options(decimal=True, leading_zeros=LONG_FIRST)),
    (["a/10/b2", "a/2/b10", "a/10/b10", "a/2/b2"], Options(path=True)),
    (["x", "y", "X", "Y", "x1", "X1"], Options(ignore_case=True)),
    (["9007199254740993", "9007199254740992", "9007199254740994"],
     Options()),
    (["70.10", "70.9", "70.09", "70.1"], Options(decimal=True)),
    (["/b", "/a", "/", "a", ""], Options(path=True)),
]

UNIQUE_CASES = [
    (["a1", "a01", "a1", "a001"], Options()),
    (["a1", "a01", "a1", "a001"], Options(leading_zeros=EQUAL)),
    (["b", "a", "B"], Options(ignore_case=True)),
    (["a/b", "a//b", "a/b/"], Options(path=True)),
    (["1.5", "1.50", "1.5"], Options(decimal=True, leading_zeros=EQUAL)),
    (["file2", "file10", "file2", "file1"], Options()),
    ([], Options()),
]

HEADER = """// Generated by scripts/gen_golden.py from the independent oracle
// (scripts/oracle.py).  DO NOT EDIT BY HAND.
// Regenerate:  python scripts/gen_golden.py src/golden_test.mbt && moon fmt
//
// Every expected value below is produced by the oracle's key path and
// re-checked against its tuple-free direct comparator before emission.
"""


def build_golden_text():
    out = [HEADER]
    emit_tokenize_block(out, "golden: tokenize (integer mode)",
                        [(s, False) for s in TOKENIZE_INT])
    emit_tokenize_block(out, "golden: tokenize (decimal mode)",
                        [(s, True) for s in TOKENIZE_DEC])
    half = len(COMPARE_DEFAULT) // 2
    emit_compare_block(out, "golden: compare with default options (1/2)",
                       [(a, b, None) for a, b in COMPARE_DEFAULT[:half]])
    emit_compare_block(out, "golden: compare with default options (2/2)",
                       [(a, b, None) for a, b in COMPARE_DEFAULT[half:]])
    half = len(COMPARE_OPTS) // 2
    emit_compare_block(out, "golden: compare with options (1/2)",
                       COMPARE_OPTS[:half])
    emit_compare_block(out, "golden: compare with options (2/2)",
                       COMPARE_OPTS[half:])
    half = len(SORT_CASES) // 2
    emit_sort_block(out, "golden: sort (1/2)", SORT_CASES[:half])
    emit_sort_block(out, "golden: sort (2/2)", SORT_CASES[half:])
    emit_unique_block(out, "golden: sort_unique", UNIQUE_CASES)
    return "\n".join(out) + "\n"


def main(argv):
    text = build_golden_text()
    if len(argv) > 1:
        with open(argv[1], "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        print("wrote %s (%d lines)" % (argv[1], text.count("\n")))
    else:
        sys.stdout.write(text)


if __name__ == "__main__":
    main(sys.argv)
