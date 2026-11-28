#!/usr/bin/env python3
"""BYPASS test (owner's OK, 2026-11-27): send ONE of the four approved messages and print any reply.

  read  F0 41 00 7A 11 00 00 00 00 00 06 7A F7   read the 6 system settings (changes nothing)
  on    F0 41 00 7A 12 40 00 02 01 3D F7         Bypass (system 02) -> ON, individual area 40
  off   F0 41 00 7A 12 40 00 02 00 3E F7         Bypass -> OFF

Only these exact bytes can be sent. Each send is logged to logs/sent_messages.jsonl."""
import json
import os
import sys
import time
from datetime import datetime

import mido

mido.set_backend("mido.backends.rtmidi")
PORT = os.environ.get("SX700_PORT") or sys.exit("Set SX700_PORT to your MIDI interface's port name (tools/list_ports.py lists them).")
APPROVED = {
    "read": "F0 41 00 7A 11 00 00 00 00 00 06 7A F7",
    "on": "F0 41 00 7A 12 40 00 02 01 3D F7",
    "off": "F0 41 00 7A 12 40 00 02 00 3E F7",
}


def main() -> int:
    if len(sys.argv) != 2 or sys.argv[1] not in APPROVED:
        print("usage: bypass_test.py read|on|off"); return 2
    step = sys.argv[1]
    msg = bytes.fromhex(APPROVED[step])
    assert sum(msg[5:-2]) % 128 == 0 or sum(msg[5:-1]) % 128 == 0, "checksum"
    inp = mido.open_input(PORT)
    for _ in inp.iter_pending():
        pass
    out = mido.open_output(PORT)
    out.send(mido.Message.from_bytes(list(msg)))
    out.close()
    got, t0 = [], time.monotonic()
    while time.monotonic() - t0 < 2:
        for m in inp.iter_pending():
            if m.type == "sysex" and bytes(m.bin())[1] == 0x41:
                got.append(bytes(m.bin()))
        time.sleep(0.005)
    inp.close()
    with open("logs/sent_messages.jsonl", "a") as f:
        f.write(json.dumps({"time": datetime.now().isoformat(timespec="seconds"), "port": PORT,
                            "bytes": msg.hex(" ").upper(), "purpose": f"bypass test: {step}",
                            "received_after": [g.hex(" ").upper() for g in got]}) + "\n")
    print("sent   ", msg.hex(" ").upper())
    print("replies", [g.hex(" ").upper() for g in got] or "none")
    for g in got:
        if g[4] == 0x12 and list(g[5:8]) == [0, 0, 0]:
            data = list(g[8:-2])
            names = ["Pitch", "Bypass Mode", "Bypass", "Param Help", "Contrast", "Rx PC"]
            print("system:", ", ".join(f"{n}={v}" for n, v in zip(names, data)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
