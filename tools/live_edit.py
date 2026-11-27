#!/usr/bin/env python3
"""Send ONE live edit (DT1) to the SX-700's Temporary Patch, i.e. the sound now playing. Never stores anything.

Booklet "SX-700 MIDI Implementation" (1996), p. 2 and Example 1 (p. 17):
    address = 60 00 00 (Temporary Patch, individual, write only) + parameter offset (Table 2.2)
    data    = the 16-bit value as 4 nibbles, MSB first (two's complement for negatives)
    F0 41 dev 7A 12  aa bb cc  n1 n2 n3 n4  sum  F7

Guards: only 16-bit parameters inside the temporary individual area (60 00 22 .. 60 04 1B) can be addressed,
so this tool can't reach stored User patches (00..0F / 40..4F), the system block, or the 61 xx xx commands.
Default is a DRY RUN. Sending needs --send, the exact port, and --confirm with the exact message hex.
Every message sent is appended to logs/sent_messages.jsonl.
"""
import argparse
import json
import os
import sys
import time
from datetime import datetime

import mido

mido.set_backend("mido.backends.rtmidi")

TEMP_BASE = 0x60 << 14          # 60 00 00 as a 21-bit address
FIRST_WORD, LAST_WORD = 0x022, 0x218   # algorithm .. last RSS slot (nibble offsets)


def build_algorithm(value: int, device_id: int = 1) -> bytes:
    """The algorithm is a one-byte parameter at 00 00 22 (2 nibbles, booklet Table 2.2: 00H-12H, A1 ... C1).
    One parameter per packet, "no excess or lack", so it gets exactly 2 data nibbles."""
    if not 0 <= value <= 0x12:
        raise ValueError("algorithm must be 0..18 (A1 ... C1)")
    a = TEMP_BASE + 0x22
    body = bytes(((a >> 14) & 0x7F, (a >> 7) & 0x7F, a & 0x7F, value >> 4, value & 0xF))
    cs = (128 - sum(body) % 128) % 128
    msg = bytes([0xF0, 0x41, device_id - 1, 0x7A, 0x12]) + body + bytes([cs, 0xF7])
    assert msg[5:8] == bytes([0x60, 0x00, 0x22]) and len(msg) == 12 and sum(msg[5:11]) % 128 == 0
    return msg


def build_table_entry(index: int, value: int, device_id: int = 1) -> bytes:
    """One entry of the Harmonist [TBL] user scale: 48 one-byte parameters at 00 04 1C ... 00 04 4B, stored as plain
    bytes (not nibbles), range 00H-30H (booklet Table 22: raw - 24 = semitones). One parameter per packet, so
    exactly 1 data byte."""
    if not 0 <= index < 48 or not 0 <= value <= 0x30:
        raise ValueError("table index 0..47, value 0..48 (raw - 24 = semitones)")
    a = TEMP_BASE + 0x21C + index
    body = bytes(((a >> 14) & 0x7F, (a >> 7) & 0x7F, a & 0x7F, value))
    cs = (128 - sum(body) % 128) % 128
    msg = bytes([0xF0, 0x41, device_id - 1, 0x7A, 0x12]) + body + bytes([cs, 0xF7])
    assert msg[5] == 0x60 and len(msg) == 11 and sum(msg[5:10]) % 128 == 0
    return msg


def build_dt1(offset: int, value: int, device_id: int = 1) -> bytes:
    if not FIRST_WORD <= offset <= LAST_WORD:
        raise ValueError(f"offset 0x{offset:03X} is outside the patch's word parameters")
    if not -32768 <= value <= 32767:
        raise ValueError("value must fit 16 bits")
    a = TEMP_BASE + offset
    addr = ((a >> 14) & 0x7F, (a >> 7) & 0x7F, a & 0x7F)
    v = value & 0xFFFF
    nib = ((v >> 12) & 0xF, (v >> 8) & 0xF, (v >> 4) & 0xF, v & 0xF)
    body = bytes(addr + nib)
    cs = (128 - sum(body) % 128) % 128
    msg = bytes([0xF0, 0x41, device_id - 1, 0x7A, 0x12]) + body + bytes([cs, 0xF7])
    assert msg[5] == 0x60 and msg[4] == 0x12 and len(msg) == 14 and sum(msg[5:13]) % 128 == 0
    return msg


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--offset", type=lambda s: int(s, 0), help="nibble offset, e.g. 0x1A4 (RevTm)")
    ap.add_argument("--algorithm", type=int, help="instead of --offset: set the algorithm, 0..18 (A1 ... C1)")
    ap.add_argument("--table", type=int, help="instead of --offset: Harmonist scale table entry 0..47 (with --value raw 0..48)")
    ap.add_argument("--value", type=int, help="raw value, e.g. 800 for 8.00 s")
    ap.add_argument("--purpose", default="", help="note for the log")
    ap.add_argument("--device-id", type=int, default=1)
    ap.add_argument("--send", action="store_true")
    ap.add_argument("--out-port")
    ap.add_argument("--in-port", help="listen here for 2 s after sending (anything received is logged)")
    ap.add_argument("--confirm")
    args = ap.parse_args()

    if args.algorithm is not None:
        msg = build_algorithm(args.algorithm, args.device_id)
        print(f"DT1 temporary patch, algorithm {args.algorithm}: {msg.hex(' ').upper()}")
    elif args.table is not None:
        msg = build_table_entry(args.table, args.value, args.device_id)
        print(f"DT1 temporary patch, scale table entry {args.table} = {args.value} ({args.value - 24:+d} semitones): "
              f"{msg.hex(' ').upper()}")
    else:
        msg = build_dt1(args.offset, args.value, args.device_id)
        print(f"DT1 temporary patch, offset 0x{args.offset:03X}, value {args.value}: {msg.hex(' ').upper()}")
    hexmsg = msg.hex(" ").upper()
    if not args.send:
        print("Dry run: nothing sent.")
        return 0
    if args.confirm is None or args.confirm.upper().split() != hexmsg.split():
        print("Refusing to send: --confirm doesn't match the message bytes exactly.", file=sys.stderr)
        return 2
    if args.out_port not in mido.get_output_names():
        print(f"Refusing to send: output port {args.out_port!r} not found.", file=sys.stderr)
        return 2

    inp = mido.open_input(args.in_port) if args.in_port else None
    if inp:
        for _ in inp.iter_pending():
            pass
    out = mido.open_output(args.out_port)
    try:
        out.send(mido.Message.from_bytes(list(msg)))
    finally:
        out.close()
    print(f"Sent 1 message on {args.out_port}.")
    received = []
    if inp:
        t0 = time.monotonic()
        while time.monotonic() - t0 < 2:
            for m in inp.iter_pending():
                received.append(bytes(m.bin()).hex(" "))
            time.sleep(0.005)
        inp.close()
        print(f"Received in the next 2 s: {received or 'nothing'}")

    os.makedirs("logs", exist_ok=True)
    with open("logs/sent_messages.jsonl", "a") as f:
        f.write(json.dumps({"time": datetime.now().isoformat(timespec="seconds"), "port": args.out_port,
                            "bytes": hexmsg, "purpose": args.purpose, "received_after": received}) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
