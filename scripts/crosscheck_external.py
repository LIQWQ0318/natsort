#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Optional cross-checks of the oracle against external tools.

Not needed for `moon test` (golden/fuzz vectors are committed).  This script
documents where the natsort contract agrees with widely used implementations
and where it deliberately differs:

  1. Python `natsort` 8.4.0 (pip install natsort) — on the subset where the
     two contracts coincide the sorted order must be identical.
  2. GNU `sort -V` (coreutils, `filevercmp`) — on a curated corpus of plain
     filenames / version strings.

Run:  python scripts/crosscheck_external.py
"""

import os
import random
import shutil
import subprocess
import sys

from oracle import EQUAL, LONG_FIRST, Options, sort

SEED = 20261227


def section(title):
    print("\n== %s ==" % title)


def check_python_natsort():
    section("Python natsort 8.4.0")
    try:
        import natsort as ns
    except ImportError:
        print("SKIP: python package 'natsort' is not installed")
        return
    print("natsort version:", ns.__version__)

    rng = random.Random(SEED)

    def alnum_item():
        # letter-leading ASCII: avoids Python's implicit leading '' chunk
        head = rng.choice("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
        rest = "".join(rng.choice("0123456789abcXYZ.-_ +") for _ in range(rng.randrange(0, 9)))
        return head + rest

    # 1) default integer mode == our default options with LeadingZeros::Equal
    ok = total = 0
    first_diff = None
    for _ in range(300):
        items = [alnum_item() for _ in range(8)]
        want = ns.natsorted(items)
        got = sort(items, Options(leading_zeros=EQUAL))
        total += 1
        if got == want:
            ok += 1
        elif first_diff is None:
            # Capture the first mismatch explicitly; a condition like
            # `got != want and ok == total` can never hold (ok lags total once
            # a mismatch occurs), so it would make the report unreachable.
            first_diff = (items, want, got)
    print("default (alg=0) vs oracle leading-zeros=equal : %d/%d lists identical" % (ok, total))
    if first_diff is not None:
        items, want, got = first_diff
        print("  first mismatch:", items, "\n   natsort:", want, "\n   oracle :", got)

    # 2) FLOAT == our decimal mode (simple d.d decimals, Equal tie)
    def decimal_item():
        word = rng.choice(["img", "v", "file", "a", "Chapter", "x"])
        if rng.random() < 0.5:
            num = "%d.%s" % (rng.randrange(0, 20), "".join(rng.choice("0123456789") for _ in range(rng.randrange(1, 3))))
        else:
            num = str(rng.randrange(0, 20))
        tail = "" if rng.random() < 0.6 else rng.choice(["b", ".txt", "z"])
        return word + num + tail

    ok = total = 0
    first_diff = None
    for _ in range(300):
        items = [decimal_item() for _ in range(8)]
        want = ns.natsorted(items, alg=ns.FLOAT)
        got = sort(items, Options(decimal=True, leading_zeros=EQUAL))
        total += 1
        if got == want:
            ok += 1
        elif first_diff is None:
            first_diff = (items, want, got)
    print("FLOAT           vs oracle decimal   = equal : %d/%d lists identical" % (ok, total))
    if first_diff is not None:
        items, want, got = first_diff
        print("  note: FLOAT drops the dot of an extension (img12.png -> ('img', 12.0, 'png'));")
        print("        our decimal mode keeps '.' as text, so '.txt' sorts before 'b' while FLOAT compares 'txt' vs 'b'.")
        print("  example items:", items)
        print("  natsort FLOAT:", want)
        print("  oracle decimal:", got)

    # 3) IGNORECASE == our ignore_case when no two folded keys tie
    ok = total = skipped = 0
    keygen = ns.natsort_keygen(alg=ns.IGNORECASE)
    for _ in range(300):
        items = [alnum_item() for _ in range(8)]
        keys = [keygen(x) for x in items]
        if len(set(keys)) != len(keys):
            skipped += 1
            continue
        want = ns.natsorted(items, alg=ns.IGNORECASE)
        got = sort(items, Options(ignore_case=True, leading_zeros=EQUAL))
        total += 1
        ok += 1 if got == want else 0
    print("IGNORECASE      vs oracle ignore_case, no ties : %d/%d lists identical (%d lists skipped: case-only ties)" % (ok, total, skipped))


def check_gnu_sort_v():
    section("GNU sort -V")
    sort_exe = shutil.which("sort")
    if sort_exe is None:
        print("SKIP: `sort` not found on PATH")
        return
    version = subprocess.run([sort_exe, "--version"], capture_output=True, text=True).stdout.splitlines()
    print("sort:", version[0] if version else "unknown")
    corpus = [
        "file1", "file2", "file10", "file01", "file001",
        "img2.png", "img10.png", "img02.png", "img01.png",
        "v1.9", "v1.10", "v1.2", "v1.2.10", "v1.2.9",
        "1E3", "1e2", "1e5", "1e10",
        "2024-01-02", "2024-01-10", "2024-01-2", "2024-1-10",
        "a1", "a2", "a10", "a01", "a001",
        "chapter 9", "chapter 10", "Chapter 2",
        "v1.0.0", "v1.0.0-alpha", "v1.0.0-rc1", "v1.0.0-rc10",
    ]
    text_in = "\n".join(corpus) + "\n"
    env = dict(os.environ)
    env["LC_ALL"] = "C"
    env["LANG"] = "C"
    # bytes (not text=True): on Windows text mode would turn \n into \r\n
    res = subprocess.run([sort_exe, "-V"], input=text_in.encode("utf-8"), capture_output=True, env=env)
    gnu = res.stdout.decode("utf-8").splitlines()
    ours = sort(corpus, Options())
    if gnu == ours:
        print("curated corpus (%d names): GNU sort -V order == oracle default order" % len(corpus))
    else:
        print("curated corpus differs:")
        for i, (a, b) in enumerate(zip(gnu, ours)):
            if a != b:
                print("  first difference at rank %d: gnu=%r oracle=%r" % (i, a, b))
                break

    # Known deliberate divergences, shown side by side
    print("\nknown deliberate divergences (gnu vs oracle):")
    for pair in [
        ["file1a", "file1.5"],
        ["a~1", "a1"],
        ["1.0", "1.00"],
        ["a.b", "ab", "a-b"],
    ]:
        g = subprocess.run([sort_exe, "-V"], input=("\n".join(pair) + "\n").encode("utf-8"),
                           capture_output=True, env=env).stdout.decode("utf-8").splitlines()
        o = sort(pair, Options())
        print("  %-28s gnu=%-28s oracle=%s" % (" ".join(pair), " ".join(g), " ".join(o)))


if __name__ == "__main__":
    check_python_natsort()
    check_gnu_sort_v()
