#!/usr/bin/env python3
"""Send ONE patch-select message (booklet Table 6: DT1 to 61 04 00, 2-nibble patch number). Stores nothing.

    F0 41 dev 7A 12 61 04 00 n1 n2 sum F7

Which number means which patch is what the first test settles: Program Change Map numbering (U1 = 0, P1 = 128) or
the booklet text's "Number - 2". Default is a DRY RUN; sending needs --send, the port, and --confirm with the exact hex.
Every message sent is appended to logs/sent_messages.jsonl.
"""
import argparse
import json
import os
import sys
from datetime import datetime

import mido

mido.set_backend("mido.backends.rtmidi")


def build_select(index: int, device_id: int = 1) -> bytes:
    if not 0 <= index <= 255:
        raise ValueError("index must be 0..255")
    body = bytes([0x61, 0x04, 0x00, index >> 4, index & 0xF])
    cs = (128 - sum(body) % 128) % 128
    return bytes([0xF0, 0x41, device_id - 1, 0x7A, 0x12]) + body + bytes([cs, 0xF7])


def main() -> int:
    ap = argparse.ArgumentParser()
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--index", type=int, help="raw Table 6 index 0..255")
    g.add_argument("--patch", help="U1..U128 or P1..P128; index = (N - 2) mod 256, N = 1..256 (tested on the unit)")
    ap.add_argument("--purpose", default="")
    ap.add_argument("--send", action="store_true")
    ap.add_argument("--out-port")
    ap.add_argument("--confirm")
    args = ap.parse_args()
    if args.patch:
        kind, num = args.patch[0].upper(), int(args.patch[1:])
        if kind not in "UP" or not 1 <= num <= 128:
            print("--patch must be U1..U128 or P1..P128", file=sys.stderr)
            return 2
        args.index = ((num if kind == "U" else 128 + num) - 2) % 256
    msg = build_select(args.index)
    hexmsg = msg.hex(" ").upper()
    print(f"Select patch index {args.index}: {hexmsg}")
    if not args.send:
        print("Dry run: nothing sent.")
        return 0
    if args.confirm is None or args.confirm.upper().split() != hexmsg.split():
        print("Refusing to send: --confirm doesn't match the message bytes exactly.", file=sys.stderr)
        return 2
    if args.out_port not in mido.get_output_names():
        print(f"Refusing to send: output port {args.out_port!r} not found.", file=sys.stderr)
        return 2
    out = mido.open_output(args.out_port)
    try:
        out.send(mido.Message.from_bytes(list(msg)))
    finally:
        out.close()
    print(f"Sent 1 message on {args.out_port}.")
    os.makedirs("logs", exist_ok=True)
    with open("logs/sent_messages.jsonl", "a") as f:
        f.write(json.dumps({"time": datetime.now().isoformat(timespec="seconds"), "port": args.out_port,
                            "bytes": hexmsg, "purpose": args.purpose or f"select index {args.index}"}) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
