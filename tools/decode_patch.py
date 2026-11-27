#!/usr/bin/env python3
"""Print one patch from an SX-700 bulk dump as readable parameters (read-only).

usage: decode_patch.py DUMP.syx U8 [--all]
  --all  also print slots marked unused for the patch's effect types
"""
import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import sx700  # noqa: E402


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("dump")
    ap.add_argument("patch", help="U1..U128")
    ap.add_argument("--all", action="store_true")
    a = ap.parse_args()

    n = int(a.patch.upper().lstrip("U")) - 1
    dump = sx700.Dump(open(a.dump, "rb").read())
    p = dump.patch(n)
    print(f"U{n + 1}  {p.name!r}   addresses {[bytes(sx700.patch_block_address(n, b)).hex(' ') for b in range(5)]}")
    if p.anomalies():
        print(f"!! SUSPECT DATA: {'; '.join(p.anomalies())}")
    order = " -> ".join(sx700.EFFECTOR_IDS.get(u, '?') for u in p.units)
    print(f"units 1..5: {order}\n")
    print(f"{'nib':>4}  {'group':10s} {'parameter':24s} {'raw':>7}  {'reading':22s} confidence")
    print("-" * 84)
    for off, group, name, raw, conf in p.rows():
        if name == "(unused for this type)" and not a.all and raw == 0:
            continue
        if isinstance(raw, int):
            print(f"{off:04X}  {group:10s} {name:24s} {raw:7d}  {sx700.describe(group, name, raw):22s} {conf}")
        else:
            print(f"{off:04X}  {group:10s} {name:24s} {raw}  [{conf}]")


if __name__ == "__main__":
    main()
