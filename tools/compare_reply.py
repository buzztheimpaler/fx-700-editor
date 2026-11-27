#!/usr/bin/env python3
"""Compare an RQ1 reply file with the same patch in a bulk dump, byte for byte. Reads files only.

usage: compare_reply.py REPLY.syx DUMP.syx U118
"""
import sys

import sx700


def parse(path: str):
    raw = open(path, "rb").read()
    out, i = [], 0
    while i < len(raw):
        j = raw.index(0xF7, i)
        out.append(raw[i:j + 1])
        i = j + 1
    return out


def main() -> int:
    reply_path, dump_path, patch = sys.argv[1], sys.argv[2], int(sys.argv[3].lstrip("Uu"))
    msgs = parse(reply_path)
    print(f"reply: {len(msgs)} messages")
    reply = {}
    for m in msgs:
        hdr, addr, data, cs = m[:5], tuple(m[5:8]), m[8:-2], m[-2]
        ok = (sum(m[5:-1]) % 128) == 0
        print(f"  {hdr.hex(' ')} addr {bytes(addr).hex(' ')}  {len(data):3d} data bytes  checksum {'OK' if ok else 'BAD'}")
        reply[addr] = data
    dump = sx700.Dump(open(dump_path, "rb").read())
    total_reply = sum(len(d) for d in reply.values())
    diffs, total_dump = [], 0
    for k in range(5):
        a = (patch - 1) * 0x10 + 4 + k
        addr = (a >> 7, a & 0x7F, 0)
        ref = dump.by_addr[addr].data
        total_dump += len(ref)
        got = reply.get(addr)
        if got is None:
            print(f"  block {bytes(addr).hex(' ')}: missing from reply (dump has {len(ref)} bytes)")
            continue
        if len(got) != len(ref):
            print(f"  block {bytes(addr).hex(' ')}: reply {len(got)} bytes, dump {len(ref)} bytes")
        for n, (x, y) in enumerate(zip(got, ref)):
            if x != y:
                diffs.append((addr, n, x, y))
    extra = [a for a in reply if a not in {((((patch - 1) * 0x10 + 4 + k) >> 7), (((patch - 1) * 0x10 + 4 + k) & 0x7F), 0) for k in range(5)}]
    print(f"data bytes: reply {total_reply}, dump {total_dump}")
    if extra:
        print(f"reply blocks not in this patch: {[bytes(a).hex(' ') for a in extra]}")
    if diffs:
        print(f"{len(diffs)} differing bytes:")
        for addr, n, x, y in diffs[:50]:
            print(f"  {bytes(addr).hex(' ')} +{n:3d}: reply {x:02X}  dump {y:02X}")
    else:
        print("no differing bytes in the overlap")
    return 0


if __name__ == "__main__":
    sys.exit(main())
