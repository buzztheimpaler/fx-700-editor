#!/usr/bin/env python3
"""Write one patch into ONE User slot: 5 DT1 messages (4 x 128 + 76 bytes, exactly the bulk-dump format) + End Of Bulk.

THIS CHANGES A STORED PATCH. Default is a DRY RUN that builds the messages, writes them to logs/ for review, shows
what differs from the source, and prints a SHA-256 of all the bytes. Sending needs --send, the port, and
--confirm-sha with that exact SHA-256, so only reviewed bytes go out. Messages go 60 ms apart (booklet asks >= 20 ms).
Every message sent is appended to logs/sent_messages.jsonl.

Source of the patch: --source FILE, an RQ1 reply or a bulk dump containing the patch (--source-slot, default = --slot).
Optional --name renames it (16 characters, ASCII 0x20-0x7E, padded with spaces).

usage:
  store_patch.py --slot 128 --source backups/<backup>.syx --name "SX-700 EDITOR"          (dry run)
  store_patch.py ... --send --out-port "the MIDI interface" --confirm-sha <sha256>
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
EOB = bytes.fromhex("F0 41 00 7A 12 1F 7F 7F 00 63 F7")


def patch_from_file(path: str, slot: int) -> bytes:
    """588 bytes of User patch `slot` (1..128) from any file of SX-700 DT1 messages covering it."""
    msgs = {}
    for raw in sx700.split_messages(open(path, "rb").read()):
        m = sx700.parse_message(raw)
        if not m.checksum_ok:
            raise ValueError(f"bad checksum at {bytes(m.addr).hex(' ')} in {path}")
        msgs[m.addr] = m.data
    data = b"".join(msgs[sx700.patch_block_address(slot - 1, k)] for k in range(5))
    if len(data) != 588:
        raise ValueError(f"U{slot} in {path} is {len(data)} bytes, expected 588")
    return data


def build_store(nibbles: bytes, slot: int, device_id: int = 1) -> list[bytes]:
    if not 1 <= slot <= 128:
        raise ValueError("slot must be 1..128")
    if len(nibbles) != 588:
        raise ValueError("a patch is 588 bytes")
    out = []
    for k in range(5):
        addr = bytes(sx700.patch_block_address(slot - 1, k))
        body = addr + nibbles[k * 128:(k + 1) * 128]
        cs = (128 - sum(body) % 128) % 128
        out.append(bytes([0xF0, 0x41, device_id - 1, 0x7A, 0x12]) + body + bytes([cs, 0xF7]))
    out.append(EOB)
    return out


def with_name(nibbles: bytes, name: str) -> bytes:
    if len(name) > 16 or any(not 0x20 <= ord(c) <= 0x7E for c in name):
        raise ValueError("name must be up to 16 ASCII characters (0x20-0x7E)")
    name = name.ljust(16)
    b = bytearray(nibbles)
    for i, c in enumerate(name.encode("ascii")):
        b[2 * i], b[2 * i + 1] = c >> 4, c & 0xF
    return bytes(b)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--slot", type=int, required=True, help="User slot to write, 1..128")
    ap.add_argument("--source", required=True, help=".syx file holding the patch to write")
    ap.add_argument("--source-slot", type=int, help="slot of the patch in --source (default: --slot)")
    ap.add_argument("--name", help="rename to this (16 chars max)")
    ap.add_argument("--purpose", default="")
    ap.add_argument("--send", action="store_true")
    ap.add_argument("--out-port")
    ap.add_argument("--confirm-sha")
    args = ap.parse_args()

    src = patch_from_file(args.source, args.source_slot or args.slot)
    new = with_name(src, args.name) if args.name else src
    msgs = build_store(new, args.slot)
    blob = b"".join(msgs)
    sha = hashlib.sha256(blob).hexdigest()

    old_name = bytes((src[i] << 4) | src[i + 1] for i in range(0, 32, 2)).decode("latin-1")
    new_name = bytes((new[i] << 4) | new[i + 1] for i in range(0, 32, 2)).decode("latin-1")
    diffs = [i for i in range(588) if src[i] != new[i]]
    print(f"Store into U{args.slot}: source {os.path.basename(args.source)} U{args.source_slot or args.slot} "
          f"{old_name!r} -> {new_name!r}; {len(diffs)} byte(s) differ from the source"
          + (f" (offsets 0x{diffs[0]:03X}-0x{diffs[-1]:03X})" if diffs else ""))
    for m in msgs:
        print(f"  {len(m):3d} bytes  {m[:8].hex(' ').upper()} ... {m[-2:].hex(' ').upper()}")
    print(f"SHA-256 of all {len(blob)} bytes: {sha}")

    if not args.send:
        os.makedirs("logs", exist_ok=True)
        stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
        base = f"logs/pending_store_U{args.slot:03d}_{stamp}"
        open(base + ".syx", "wb").write(blob)
        with open(base + ".txt", "w") as f:
            f.write(f"Store into U{args.slot}, {new_name!r}, SHA-256 {sha}\n")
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
    os.makedirs("logs", exist_ok=True)
    out = mido.open_output(args.out_port)
    try:
        with open("logs/sent_messages.jsonl", "a") as log:
            for m in msgs:
                out.send(mido.Message.from_bytes(list(m)))
                log.write(json.dumps({"time": datetime.now().isoformat(timespec="seconds"), "port": args.out_port,
                                      "bytes": m.hex(" ").upper(),
                                      "purpose": args.purpose or f"store U{args.slot} {new_name!r}"}) + "\n")
                time.sleep(0.06)
    finally:
        out.close()
    print(f"Sent {len(msgs)} messages on {args.out_port}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
