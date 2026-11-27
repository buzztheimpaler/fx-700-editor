#!/usr/bin/env python3
"""Check a bulk dump against the layout in sx700.py (read-only)."""
import sys
from collections import defaultdict

sys.path.insert(0, __import__("os").path.dirname(__file__))
import sx700  # noqa: E402


def main(path: str) -> None:
    dump = sx700.Dump(open(path, "rb").read())
    print(f"messages: {len(dump.msgs)}   bad checksums: {dump.bad_checksums() or 'none'}")
    print(f"device byte(s): {sorted({m.device for m in dump.msgs})}  -> MIDI DEVICE ID {dump.device_id()}")
    print("system block 00 00 00:")
    for name, raw, reading, conf in dump.system():
        print(f"  {name:15s} raw {raw:3d}  {reading:8s} [{conf}]")
    pm = dump.program_map()
    ident = all(v == i for i, v in enumerate(pm))
    print(f"program change map: {'identity (MIDI# n -> U-n)' if ident else pm}")

    patches = [dump.patch(n) for n in range(sx700.PATCH_COUNT)]
    bad = {p.index + 1: p.anomalies() for p in patches if p.anomalies()}
    print("anomalous patches:")
    for n, why in bad.items():
        print(f"  U{n:<3d} {patches[n - 1].name!r}: {'; '.join(why)}")
    # U118's only issue is one display glyph in its name; keep it in the statistics.
    good = [p for p in patches if (p.index + 1) not in bad or bad[p.index + 1] == ["non-ASCII byte in name"]]
    c1 = [p.index + 1 for p in good if p.algorithm == 18]
    print(f"algorithm C1 patches: {c1}")

    onoff = [0xB0] + [b[1] for b in sx700.BLOCKS]
    vals = {hex(o): sorted({p.word(o) for p in good}) for o in onoff}
    print(f"on/off fields take values: {vals}")

    print("\nparameter-count check (slots past the manual's list must be 0 in every patch of that type):")
    for label, start, end, types, table in sx700.BLOCKS:
        used = defaultdict(set)
        count = defaultdict(int)
        for p in good:
            t = p.word(start + 4)
            count[t] += 1
            for k, o in enumerate(range(start + 8, end, 4)):
                if p.word(o) != 0:
                    used[t].add(k + 1)
        for t in sorted(count):
            last = max(used[t]) if used[t] else 0
            n = len(table[t]) if t in table else None
            verdict = "no manual list yet" if n is None else ("OK" if last <= n else "MISMATCH")
            print(f"  {label:10s} {types[t]:9s} patches={count[t]:3d}  last nonzero slot={last:2d}"
                  f"  manual params={n}  {verdict}")


if __name__ == "__main__":
    main(sys.argv[1])
