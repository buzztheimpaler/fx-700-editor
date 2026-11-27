#!/usr/bin/env python3
"""Send ONE RQ1 (data request) for one SX-700 user patch and capture the reply.

The only message this script can build is an RQ1 (command 11H), per the booklet
"SX-700 MIDI Implementation" (1996), p. 2 and Example 4 (p. 18):

    F0 41 dev 7A 11  aa bb cc  ss tt uu  sum  F7
    address = 00 10 00 * (N - 1) + 00 04 00  (User Patch N)
    size    = 00 04 4B (587, booklet example) or 00 04 4C (588, what a bulk dump carries)
    sum     = (128 - (aa+bb+cc+ss+tt+uu) % 128) % 128

Default is a DRY RUN: it prints the bytes and sends nothing.
To send, pass --send, the exact output port name, and --confirm with the exact
hex of the message, so only bytes that were shown and approved can go out.
The output port is opened, used for one message, and closed before listening ends.
Every SysEx reply is fsync'd to backups/, made read-only, and given a manifest.
"""
import argparse
import hashlib
import json
import os
import stat
import sys
import time
from datetime import datetime

import mido

mido.set_backend("mido.backends.rtmidi")

ROLAND_ID = 0x41
SIZES = {587: (0x00, 0x04, 0x4B), 588: (0x00, 0x04, 0x4C)}


def build_rq1(patch: int, size: int, device_id: int = 1) -> bytes:
    """patch 1..128 = User patch; patch 0 = the patch now playing (temporary area 20 00 00)."""
    if not 0 <= patch <= 128:
        raise ValueError("user patch must be 1..128 (0 = the patch now playing)")
    if size not in SIZES:
        raise ValueError("size must be 587 or 588")
    if patch == 0:
        addr = (0x20, 0x00, 0x00)
    else:
        a = (patch - 1) * 0x10 + 4                  # in units of 128 bytes
        addr = (a >> 7, a & 0x7F, 0x00)
    body = bytes(addr + SIZES[size])
    cs = (128 - sum(body) % 128) % 128
    msg = bytes([0xF0, 0x41, device_id - 1, 0x7A, 0x11]) + body + bytes([cs, 0xF7])
    # Guard: this tool only ever sends a Roland SX-700 RQ1.
    assert msg[:5] == bytes([0xF0, 0x41, device_id - 1, 0x7A, 0x11]) and msg[-1] == 0xF7 and len(msg) == 13
    assert msg[5] in (0x20,) or msg[5] <= 0x0F
    assert (sum(msg[5:12])) % 128 == 0
    return msg


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--patch", type=int, required=True, help="user patch number 1..128, or 0 for the patch now playing")
    ap.add_argument("--size", type=int, default=587, choices=sorted(SIZES))
    ap.add_argument("--device-id", type=int, default=1)
    ap.add_argument("--send", action="store_true", help="actually send (otherwise dry run)")
    ap.add_argument("--out-port", help="exact output port name (required with --send)")
    ap.add_argument("--confirm", help="exact hex of the message, as approved (required with --send)")
    ap.add_argument("--match", default="", help="substring of input ports to listen on (default: every input port)")
    ap.add_argument("--wait", type=float, default=10, help="seconds to wait for the first reply byte")
    ap.add_argument("--idle", type=float, default=2, help="seconds of silence that end the reply")
    ap.add_argument("--outdir", default="backups")
    args = ap.parse_args()

    msg = build_rq1(args.patch, args.size, args.device_id)
    hexmsg = msg.hex(" ").upper()
    what = "the patch now playing (temporary area)" if args.patch == 0 else f"U{args.patch}"
    print(f"RQ1 for {what}, size {args.size}: {hexmsg}")
    if not args.send:
        print("Dry run: nothing sent.")
        return 0
    if args.confirm is None or args.confirm.upper().split() != hexmsg.split():
        print("Refusing to send: --confirm doesn't match the message bytes exactly.", file=sys.stderr)
        return 2
    if args.out_port not in mido.get_output_names():
        print(f"Refusing to send: output port {args.out_port!r} not found.", file=sys.stderr)
        return 2

    names = [n for n in mido.get_input_names() if args.match in n]
    ins = [mido.open_input(n) for n in names]
    for p in ins:                                   # drop anything already queued
        for _ in p.iter_pending():
            pass
    print(f"Listening on {len(ins)} inputs.", flush=True)

    os.makedirs(args.outdir, exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    path = os.path.join(args.outdir, (f"SX-700_rq1_temporary_size{args.size}_{stamp}.syx" if args.patch == 0
                         else f"SX-700_rq1_U{args.patch:03d}_size{args.size}_{stamp}.syx"))
    fh = None
    msgs, other, ignored = [], {}, {}

    out = mido.open_output(args.out_port)
    try:
        out.send(mido.Message.from_bytes(list(msg)))
        sent_at = time.monotonic()
        print(f"Sent 1 message on {args.out_port}.", flush=True)
    finally:
        out.close()                                 # nothing else can be sent

    last = None
    try:
        while True:
            now = time.monotonic()
            if last is None and now - sent_at > args.wait:
                break
            if last is not None and now - last > args.idle:
                break
            got = False
            for name, p in zip(names, ins):
                for m in p.iter_pending():
                    got = True
                    if m.type != "sysex":
                        other.setdefault(name, {}).setdefault(m.type, 0)
                        other[name][m.type] += 1
                        continue
                    raw = bytes(m.bin())
                    if raw[1] != ROLAND_ID:
                        ignored[name] = ignored.get(name, 0) + 1
                        continue
                    if fh is None:
                        fh = open(path, "xb")
                    fh.write(raw)
                    fh.flush()
                    os.fsync(fh.fileno())
                    msgs.append((name, len(raw), raw[:12].hex(" "), round(time.monotonic() - sent_at, 3)))
                    last = time.monotonic()
            if not got:
                time.sleep(0.002)
    finally:
        for p in ins:
            p.close()
        if fh:
            fh.close()

    if not msgs:
        print(f"No SysEx reply within {args.wait:.0f}s.", flush=True)
        if other:
            print(f"non-SysEx seen: {other}")
        return 1
    data = open(path, "rb").read()
    os.chmod(path, stat.S_IRUSR | stat.S_IRGRP | stat.S_IROTH)
    manifest = {
        "file": os.path.basename(path),
        "captured_at": stamp,
        "request": hexmsg,
        "request_port": args.out_port,
        "ports_with_sysex": sorted({m[0] for m in msgs}),
        "message_count": len(msgs),
        "total_bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "non_sysex_seen": other,
        "ignored_interface_sysex": ignored,
        "messages": [{"port": m[0], "len": m[1], "head": m[2], "t_s": m[3]} for m in msgs],
    }
    with open(path[:-4] + ".manifest.json", "w") as f:
        json.dump(manifest, f, indent=2)
    print(f"Reply: {len(msgs)} SysEx messages, {len(data)} bytes -> {path} (read-only)")
    print(f"sha256 {manifest['sha256']}")
    for m in msgs:
        print(f"  {m[1]:4d} bytes  {m[2]} ...  (+{m[3]} s, {m[0]})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
