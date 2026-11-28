#!/usr/bin/env python3
"""Name-read test (owner's OK, 2026-11-27): send the three approved read requests, one at a time, and report
each reply, its timing, and the patch name in it. Reads change nothing on the unit. Logged to logs/sent_messages.jsonl.

  p1-full   F0 41 00 7A 11 10 04 00 00 04 4C 1C F7   P001, whole patch (can Presets be read?)
  u1-name   F0 41 00 7A 11 00 04 00 00 00 20 5C F7   U001, name only (does a short read work?)
  p1-name   F0 41 00 7A 11 10 04 00 00 00 20 4C F7   P001, name only"""
import json
import os
import sys
import time
from datetime import datetime

import mido

mido.set_backend("mido.backends.rtmidi")
PORT = os.environ.get("SX700_PORT") or sys.exit("Set SX700_PORT to your MIDI interface's port name (tools/list_ports.py lists them).")
APPROVED = [
    ("p1-full", "F0 41 00 7A 11 10 04 00 00 04 4C 1C F7"),
    ("u1-name", "F0 41 00 7A 11 00 04 00 00 00 20 5C F7"),
    ("p1-name", "F0 41 00 7A 11 10 04 00 00 00 20 4C F7"),
]


def name_from(replies: list[bytes]) -> str | None:
    """The name: the first 32 data nibbles of a reply that starts at a patch's first address."""
    for r in replies:
        if r[4] == 0x12 and r[7] == 0x00 and r[6] == 0x04:
            nib = r[8:-2][:32]
            if len(nib) == 32:
                return bytes((nib[i] << 4) | nib[i + 1] for i in range(0, 32, 2)).decode("latin-1")
    return None


def main() -> int:
    for label, hexmsg in APPROVED:
        msg = bytes.fromhex(hexmsg)
        assert msg[4] == 0x11 and sum(msg[5:-1]) % 128 == 0, label
        inp = mido.open_input(PORT)
        for _ in inp.iter_pending():
            pass
        out = mido.open_output(PORT)
        t0 = time.monotonic()
        out.send(mido.Message.from_bytes(list(msg)))
        out.close()
        got, times, last = [], [], t0
        while time.monotonic() - max(last, t0) < 1.0 and time.monotonic() - t0 < 4:
            for m in inp.iter_pending():
                if m.type == "sysex" and bytes(m.bin())[1] == 0x41:
                    got.append(bytes(m.bin())); last = time.monotonic(); times.append(last - t0)
            time.sleep(0.002)
        inp.close()
        with open("logs/sent_messages.jsonl", "a") as f:
            f.write(json.dumps({"time": datetime.now().isoformat(timespec="seconds"), "port": PORT,
                                "bytes": msg.hex(" ").upper(), "purpose": f"name read test: {label}",
                                "received_after": [g.hex(" ").upper() for g in got]}) + "\n")
        print(f"{label}: sent {hexmsg}")
        if not got:
            print("   no reply")
        for g, t in zip(got, times):
            print(f"   {len(g):4d} bytes at {g[5]:02X} {g[6]:02X} {g[7]:02X}  (+{t:.3f} s)")
        n = name_from(got)
        print(f"   name: {n!r}" if n is not None else "   name: -")
        time.sleep(0.3)
    return 0


if __name__ == "__main__":
    sys.exit(main())
