#!/usr/bin/env python3
"""Two ways to rename the patch now playing (the temporary area; never stored). For testing only.

  --method bulk : the whole patch (588 bytes, 5 DT1) into the temporary bulk area 20 00 00 ... 20 04 00, then a
                  Sound Change Request (DT1 61 01 00, data 00). Booklet p. 18: "the data is held until an SCR is
                  received".
  --method block: one DT1 carrying all 16 name characters (32 nibbles) at 60 00 00.

The patch comes from --source (a read of the patch now playing, so every other byte stays as it is). Default is a
DRY RUN that writes the messages to logs/ for review and prints their SHA-256; sending needs --send, the port, and
--confirm-sha with that SHA-256. Messages go 60 ms apart. Everything sent is appended to logs/sent_messages.jsonl.
"""
import argparse
import hashlib
import json
import os
import sys
import time
from datetime import datetime

import mido

import sx700

mido.set_backend("mido.backends.rtmidi")


def dt1(addr: bytes, data: bytes) -> bytes:
    body = addr + data
    return bytes([0xF0, 0x41, 0x00, 0x7A, 0x12]) + body + bytes([(128 - sum(body) % 128) % 128, 0xF7])


def read_temporary(path: str) -> bytes:
    msgs = {}
    for raw in sx700.split_messages(open(path, "rb").read()):
        m = sx700.parse_message(raw)
        if not m.checksum_ok:
            raise ValueError("bad checksum in source")
        msgs[m.addr] = m.data
    data = b"".join(msgs[(0x20, k, 0x00)] for k in range(5))
    if len(data) != 588:
        raise ValueError("source isn't a 588-byte read of the temporary area")
    return data


def with_name(nib: bytes, name: str) -> bytes:
    if len(name) > 16 or any(not 0x20 <= ord(c) <= 0x7E for c in name):
        raise ValueError("name: up to 16 printable ASCII characters")
    b = bytearray(nib)
    for i, c in enumerate(name.ljust(16).encode("ascii")):
        b[2 * i], b[2 * i + 1] = c >> 4, c & 0xF
    return bytes(b)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--method", choices=["bulk", "bulk-eob", "block"], required=True)
    ap.add_argument("--source", required=True, help="read of the patch now playing (SX-700_rq1_temporary_*.syx)")
    ap.add_argument("--name", help="new name, 16 characters max (padded with spaces); default: keep the name")
    ap.add_argument("--word", action="append", default=[],
                    help="also set a 16-bit parameter, OFFSET=VALUE with the nibble offset, e.g. 0x1A4=800 (RevTm 8.00 s)")
    ap.add_argument("--table", action="append", default=[],
                    help="also set Harmonist scale table entries, FIRST-LAST=RAW or INDEX=RAW (0..47, raw 0..48 = -24..+24 semi)")
    ap.add_argument("--send", action="store_true")
    ap.add_argument("--out-port")
    ap.add_argument("--confirm-sha")
    args = ap.parse_args()

    src = read_temporary(args.source)
    new = with_name(src, args.name) if args.name is not None else src
    for w in args.word:
        o, v = (int(x, 0) for x in w.split("="))
        if not 0x022 <= o <= 0x218 or not -32768 <= v <= 32767:
            raise ValueError(f"--word {w}: offset must be a parameter word (0x022-0x218), value 16-bit")
        u = v & 0xFFFF
        b = bytearray(new); b[o:o + 4] = bytes([(u >> 12) & 15, (u >> 8) & 15, (u >> 4) & 15, u & 15]); new = bytes(b)
    for t in args.table:
        span, v = t.split("="); v = int(v)
        a, _, b = span.partition("-"); a = int(a); b = int(b) if b else a
        if not (0 <= a <= b < 48 and 0 <= v <= 0x30):
            raise ValueError(f"--table {t}: entries 0..47, raw 0..48")
        n = bytearray(new); n[0x21C + a:0x21C + b + 1] = bytes([v]) * (b - a + 1); new = bytes(n)
    if args.method in ("bulk", "bulk-eob"):
        msgs = [dt1(bytes([0x20, k, 0x00]), new[k * 128:(k + 1) * 128]) for k in range(5)]
        if args.method == "bulk-eob":                                         # End Of Bulk, as after any bulk data
            msgs.append(dt1(bytes([0x1F, 0x7F, 0x7F]), bytes([0x00])))
        msgs.append(dt1(bytes([0x61, 0x01, 0x00]), bytes([0x00])))          # Sound Change Request
    else:
        msgs = [dt1(bytes([0x60, 0x00, 0x00]), new[:32])]
    blob = b"".join(msgs)
    sha = hashlib.sha256(blob).hexdigest()
    changed = [i for i in range(588) if src[i] != new[i]]
    print(f"method {args.method}: name {bytes(src[2*i]<<4|src[2*i+1] for i in range(16))!r} -> "
          f"{bytes(new[2*i]<<4|new[2*i+1] for i in range(16))!r}; words {args.word}; table {args.table}; "
          f"{len(changed)} nibble(s) differ from the source: {[hex(i) for i in changed]}")
    for m in msgs:
        print(f"  {len(m):3d} bytes  {m[:12].hex(' ').upper()} ... {m[-2:].hex(' ').upper()}")
    print(f"SHA-256 of all {len(blob)} bytes: {sha}")
    if not args.send:
        os.makedirs("logs", exist_ok=True)
        base = f"logs/pending_name_{args.method}_{datetime.now().strftime('%Y%m%d-%H%M%S')}"
        open(base + ".syx", "wb").write(blob)
        with open(base + ".txt", "w") as f:
            f.write(f"name test, method {args.method}, SHA-256 {sha}\n")
            for m in msgs:
                f.write(m.hex(" ").upper() + "\n")
        print(f"Dry run: nothing sent. Review: {base}.txt")
        return 0
    if args.confirm_sha != sha:
        print("Refusing to send: --confirm-sha doesn't match these bytes.", file=sys.stderr)
        return 2
    if args.out_port not in mido.get_output_names():
        print(f"Refusing to send: output port {args.out_port!r} not found.", file=sys.stderr)
        return 2
    out = mido.open_output(args.out_port)
    try:
        with open("logs/sent_messages.jsonl", "a") as log:
            for m in msgs:
                out.send(mido.Message.from_bytes(list(m)))
                log.write(json.dumps({"time": datetime.now().isoformat(timespec="seconds"), "port": args.out_port,
                                      "bytes": m.hex(" ").upper(), "purpose": f"name test ({args.method})"}) + "\n")
                time.sleep(0.06)
    finally:
        out.close()
    print(f"Sent {len(msgs)} messages on {args.out_port}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
