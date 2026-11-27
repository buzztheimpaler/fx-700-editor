#!/usr/bin/env python3
"""Export the Python decoder's view of every patch in a dump as JSON, so the Swift port can be tested against it.
Reads files only.  usage: export_golden.py DUMP.syx OUT.json"""
import json
import sys

import sx700


def main() -> int:
    dump = sx700.Dump(open(sys.argv[1], "rb").read())
    out = []
    for i in range(sx700.PATCH_COUNT):
        p = dump.patch(i)
        rows = []
        for off, group, name, raw, conf in p.rows():
            if not isinstance(raw, int):
                continue
            rows.append({"offset": off, "group": group, "name": name, "raw": raw,
                         "reading": sx700.describe(group, name, raw)})
        out.append({"patch": i + 1, "name": p.name, "algorithm": p.algorithm, "units": p.units, "rows": rows})
    json.dump({"source": sys.argv[1].split("/")[-1], "patches": out}, open(sys.argv[2], "w"), indent=0)
    return 0


if __name__ == "__main__":
    sys.exit(main())
