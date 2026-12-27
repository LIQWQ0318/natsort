#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Independent reference implementation ("oracle") of the natsort contract.

This file shares no code with the MoonBit library.  It implements the
semantics documented in PLAN.md twice, by two different algorithms:

  A. key path   — compile a string into nested Python tuples (ints /
                  ``fractions.Fraction``) and let Python's own tuple ordering
                  decide (``natural_key`` / ``compare`` / ``sort``);
  B. direct path — walk the token lists and compare field by field without
                  building tuples; decimals are compared digit by digit
                  (``compare_direct``).

``selfcheck()`` cross-checks A against B on deterministic random inputs.
Golden vectors and differential fuzz cases are generated from path A while
every emitted row is verified against path B, so a disagreement aborts
generation instead of being frozen into a test.

Contract in one paragraph
-------------------------
Split a string into alternating Text (non-digit runs) and Number (ASCII digit
runs) tokens; in decimal mode a Number immediately followed by ``.`` and at
least one ASCII digit becomes a Decimal(int, frac).  Compare token lists
lexicographically; a shorter prefix sorts first.  Text compares by Unicode
code point (ASCII A-Z folded to a-z first when ``ignore_case``, with the
original-case comparison as a tiebreak).  Numbers compare by exact integer
value, ties broken by literal length according to ``leading_zeros``
(long-first / short-first / equal).  Decimals compare by exact decimal value
(integer part, then fraction padded with zeros), ties broken by the literal
length including the dot.  A text token and a numeric token only meet at
token index 0; they compare by first character code point.  In path mode the
string is split on ``/`` and ``\\`` with empty components dropped, and the
component lists are compared lexicographically.
"""

from fractions import Fraction
from functools import cmp_to_key
import random
import sys

# The contract requires exact integer comparison at arbitrary length, but
# Python 3.11+ refuses int(str) conversions longer than 4300 digits by
# default (sys.int_max_str_digits).  Remove the limit so path A can build
# keys for digit runs of any length.
if hasattr(sys, "set_int_max_str_digits"):
    sys.set_int_max_str_digits(0)

LONG_FIRST = "long-first"
SHORT_FIRST = "short-first"
EQUAL = "equal"
LEADING_ZEROS = (LONG_FIRST, SHORT_FIRST, EQUAL)


def _is_digit(ch):
    return "0" <= ch <= "9"


class Options:
    __slots__ = ("ignore_case", "decimal", "path", "leading_zeros")

    def __init__(self, ignore_case=False, decimal=False, path=False,
                 leading_zeros=LONG_FIRST):
        if leading_zeros not in LEADING_ZEROS:
            raise ValueError("unknown leading_zeros: %r" % (leading_zeros,))
        self.ignore_case = bool(ignore_case)
        self.decimal = bool(decimal)
        self.path = bool(path)
        self.leading_zeros = leading_zeros

    def __repr__(self):
        return "Options(ignore_case=%r, decimal=%r, path=%r, leading_zeros=%r)" % (
            self.ignore_case, self.decimal, self.path, self.leading_zeros)

    def __eq__(self, other):
        return (isinstance(other, Options)
                and self.ignore_case == other.ignore_case
                and self.decimal == other.decimal
                and self.path == other.path
                and self.leading_zeros == other.leading_zeros)

    def __hash__(self):
        return hash((self.ignore_case, self.decimal, self.path,
                     self.leading_zeros))


# ---------------------------------------------------------------------------
# Tokenizer
# ---------------------------------------------------------------------------

def tokenize(s, decimal=False):
    """Return a list of tokens: ("T", text) | ("N", digits) | ("D", int, frac)."""
    out = []
    i = 0
    n = len(s)
    while i < n:
        c = s[i]
        if _is_digit(c):
            start = i
            while i < n and _is_digit(s[i]):
                i += 1
            if (decimal and i + 1 < n and s[i] == "."
                    and _is_digit(s[i + 1])):
                dot = i
                i += 1
                fstart = i
                while i < n and _is_digit(s[i]):
                    i += 1
                out.append(("D", s[start:dot], s[fstart:i]))
            else:
                out.append(("N", s[start:i]))
        else:
            start = i
            while i < n and not _is_digit(s[i]):
                i += 1
            out.append(("T", s[start:i]))
    return out


def path_components(s):
    """Split on '/' and '\\', dropping empty components."""
    out = []
    cur = []
    for ch in s:
        if ch == "/" or ch == "\\":
            if cur:
                out.append("".join(cur))
                cur = []
        else:
            cur.append(ch)
    if cur:
        out.append("".join(cur))
    return out


# ---------------------------------------------------------------------------
# Path A: comparable key tuples
# ---------------------------------------------------------------------------

def _fold_text(s):
    return "".join(chr(ord(c) + 32) if "A" <= c <= "Z" else c for c in s)


def _tie_len(raw_len, leading_zeros):
    if leading_zeros == LONG_FIRST:
        return -raw_len
    if leading_zeros == SHORT_FIRST:
        return raw_len
    return 0


def _token_key(t, fold, leading_zeros):
    """Comparable key for one token.

    Text tokens never start with an ASCII digit, so a text token's first code
    point is either below '0' (48) or above '9' (57) (ASCII case folding never
    moves a letter into the digit range).  Therefore cross-kind ordering by
    first code point is exactly the class order:  text-low (0) < numeric (1)
    < text-high (2).  Within a class the payload types always match, which is
    what lets plain Python tuples do the comparison.
    """
    kind = t[0]
    if kind == "T":
        s = _fold_text(t[1]) if fold else t[1]
        codes = tuple(ord(c) for c in s)
        cls = 0 if codes[0] < 48 else 2
        return (cls, codes)
    if kind == "N":
        digits = t[1]
        return (1, Fraction(int(digits), 1),
                _tie_len(len(digits), leading_zeros))
    ip, fp = t[1], t[2]
    return (1, Fraction(int(ip + fp), 10 ** len(fp)),
            _tie_len(len(ip) + 1 + len(fp), leading_zeros))


def _build_key(s, opt, fold):
    comps = path_components(s) if opt.path else [s]
    result = []
    for comp in comps:
        toks = tokenize(comp, opt.decimal)
        result.append(tuple(_token_key(t, fold, opt.leading_zeros)
                            for t in toks))
    return tuple(result)


def natural_key(s, opt):
    if opt.ignore_case:
        return (_build_key(s, opt, True), _build_key(s, opt, False))
    return _build_key(s, opt, False)


def compare(a, b, opt):
    ka = natural_key(a, opt)
    kb = natural_key(b, opt)
    if ka < kb:
        return -1
    if ka > kb:
        return 1
    return 0


def sort(items, opt):
    """Stable sort (Python's sorted is stable)."""
    return sorted(items, key=lambda s: natural_key(s, opt))


def sort_unique(items, opt):
    out = []
    prev = None
    for s in sort(items, opt):
        k = natural_key(s, opt)
        if prev is None or k != prev:
            out.append(s)
            prev = k
    return out


# ---------------------------------------------------------------------------
# Path B: direct token walk (no tuples, Decimal handled digit by digit)
# ---------------------------------------------------------------------------

def _cmp_text(a, b, fold):
    if fold:
        a = _fold_text(a)
        b = _fold_text(b)
    if a < b:
        return -1
    if a > b:
        return 1
    return 0


def _cmp_int_str(a, b):
    a2 = a.lstrip("0")
    b2 = b.lstrip("0")
    if len(a2) != len(b2):
        return -1 if len(a2) < len(b2) else 1
    if a2 < b2:
        return -1
    if a2 > b2:
        return 1
    return 0


def _cmp_tie(la, lb, leading_zeros):
    if la == lb or leading_zeros == EQUAL:
        return 0
    if leading_zeros == LONG_FIRST:
        return -1 if la > lb else 1
    return -1 if la < lb else 1


def _cmp_dec(ai, af, ra, bi, bf, rb, leading_zeros):
    c = _cmp_int_str(ai, bi)
    if c:
        return c
    n = max(len(af), len(bf))
    for k in range(n):
        da = af[k] if k < len(af) else "0"
        db = bf[k] if k < len(bf) else "0"
        if da != db:
            return -1 if da < db else 1
    return _cmp_tie(ra, rb, leading_zeros)


def _cmp_token(a, b, fold, leading_zeros):
    at = a[0] == "T"
    bt = b[0] == "T"
    if at and bt:
        return _cmp_text(a[1], b[1], fold)
    if at != bt:
        t = a if at else b
        n = b if at else a
        tc = t[1][0]
        x = ord(_fold_text(tc)) if fold else ord(tc)
        y = ord(n[1][0])
        c = -1 if x < y else (1 if x > y else 0)
        return c if at else -c
    if a[0] == "N":
        ai, af, ra = a[1], "", len(a[1])
    else:
        ai, af, ra = a[1], a[2], len(a[1]) + 1 + len(a[2])
    if b[0] == "N":
        bi, bf, rb = b[1], "", len(b[1])
    else:
        bi, bf, rb = b[1], b[2], len(b[1]) + 1 + len(b[2])
    return _cmp_dec(ai, af, ra, bi, bf, rb, leading_zeros)


def _cmp_token_lists(la, lb, fold, leading_zeros):
    for x, y in zip(la, lb):
        c = _cmp_token(x, y, fold, leading_zeros)
        if c:
            return c
    if len(la) != len(lb):
        return -1 if len(la) < len(lb) else 1
    return 0


def _cmp_component_lists(ca, cb, fold, leading_zeros):
    for x, y in zip(ca, cb):
        c = _cmp_token_lists(x, y, fold, leading_zeros)
        if c:
            return c
    if len(ca) != len(cb):
        return -1 if len(ca) < len(cb) else 1
    return 0


def compare_direct(a, b, opt):
    ca = path_components(a) if opt.path else [a]
    cb = path_components(b) if opt.path else [b]
    ta = [tokenize(c, opt.decimal) for c in ca]
    tb = [tokenize(c, opt.decimal) for c in cb]
    c = _cmp_component_lists(ta, tb, opt.ignore_case, opt.leading_zeros)
    if c == 0 and opt.ignore_case:
        c = _cmp_component_lists(ta, tb, False, opt.leading_zeros)
    return c


# ---------------------------------------------------------------------------
# Self-check
# ---------------------------------------------------------------------------

FUZZ_ALPHABET = list("0123456789abAB.-_/\\ !~+,:") + [
    "\u00e9", "\u4e2d", "\U0001F600", "\u00b2", "\uff11",
]


def random_string(rng, max_len=12):
    n = rng.randrange(0, max_len + 1)
    return "".join(rng.choice(FUZZ_ALPHABET) for _ in range(n))


def random_options(rng):
    return Options(
        ignore_case=rng.random() < 0.5,
        decimal=rng.random() < 0.5,
        path=rng.random() < 0.5,
        leading_zeros=rng.choice(LEADING_ZEROS),
    )


def check_row(a, b, opt):
    """Assert both oracle paths agree; return the common compare result."""
    c1 = compare(a, b, opt)
    c2 = compare_direct(a, b, opt)
    if c1 != c2:
        raise AssertionError("oracle paths disagree on %r vs %r with %r: key=%d direct=%d"
                             % (a, b, opt, c1, c2))
    return c1


def selfcheck(trials=2000, seed=20261227):
    rng = random.Random(seed)
    pairs = 0
    for _ in range(trials):
        opt = random_options(rng)
        a = random_string(rng)
        b = random_string(rng)
        c = check_row(a, b, opt)
        if check_row(b, a, opt) != -c:
            raise AssertionError("antisymmetry broken: %r %r %r" % (a, b, opt))
        if check_row(a, a, opt) != 0:
            raise AssertionError("reflexivity broken: %r %r" % (a, opt))
        pairs += 1
    lists = 0
    for _ in range(max(1, trials // 10)):
        opt = random_options(rng)
        items = [random_string(rng) for _ in range(rng.randrange(0, 15))]
        s1 = sort(items, opt)
        s2 = sorted(items, key=cmp_to_key(lambda x, y: compare_direct(x, y, opt)))
        if s1 != s2:
            raise AssertionError("sort paths disagree: %r %r\n %r\n %r"
                                 % (items, opt, s1, s2))
        for i in range(1, len(s1)):
            if compare_direct(s1[i - 1], s1[i], opt) > 0:
                raise AssertionError("sort result not sorted: %r %r" % (s1, opt))
        u = sort_unique(items, opt)
        for i in range(len(u)):
            for j in range(i + 1, len(u)):
                if compare_direct(u[i], u[j], opt) == 0:
                    raise AssertionError("sort_unique kept duplicate: %r %r" % (u, opt))
        lists += 1
    # transitivity on a small deterministic sample
    triples = 0
    for _ in range(400):
        opt = random_options(rng)
        a, b, c = random_string(rng), random_string(rng), random_string(rng)
        ab = compare_direct(a, b, opt)
        bc = compare_direct(b, c, opt)
        ac = compare_direct(a, c, opt)
        if ab <= 0 and bc <= 0 and ac > 0:
            raise AssertionError("transitivity broken: %r %r %r %r" % (a, b, c, opt))
        if ab >= 0 and bc >= 0 and ac < 0:
            raise AssertionError("transitivity broken: %r %r %r %r" % (a, b, c, opt))
        triples += 1
    # deterministic long-number coverage: digit runs longer than Python's
    # default 4300-digit int-str limit must still compare exactly on both
    # oracle paths (path A builds int/Fraction keys, path B walks digits).
    long_a = "1" * 4301
    long_b = "1" * 4300
    if check_row(long_a, "2", Options()) != 1:
        raise AssertionError("long number should exceed 2")
    if check_row("2", long_a, Options()) != -1:
        raise AssertionError("2 should be below long number")
    if check_row(long_a, long_b, Options()) != 1:
        raise AssertionError("4301-digit number should exceed 4300-digit one")
    if check_row(long_a, long_a, Options()) != 0:
        raise AssertionError("long number reflexivity broken")
    long_prefix = "1." + "0" * 4299 + "1"
    long_prefix_2 = "1." + "0" * 4299 + "2"
    if check_row(long_prefix, long_prefix_2, Options(decimal=True)) != -1:
        raise AssertionError("long decimal fraction comparison broken")
    if check_row("9" * 4301 + ".1", "9" * 4301 + ".01",
                 Options(decimal=True)) != 1:
        raise AssertionError("long decimal integer part comparison broken")
    lz_short = Options(leading_zeros=SHORT_FIRST)
    if check_row("0" * 10 + long_a, long_a, lz_short) != 1:
        raise AssertionError("long number leading-zero tiebreak broken")
    if check_row("0" * 10 + long_a, long_a, Options()) != -1:
        raise AssertionError("long number long-first tiebreak broken")
    print("oracle selfcheck OK: %d pairs, %d sort lists, %d transitivity triples (seed=%d)"
          % (pairs, lists, triples, seed))


if __name__ == "__main__":
    selfcheck()
