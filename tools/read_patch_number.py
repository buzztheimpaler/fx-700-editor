#!/usr/bin/env python3
"""Send ONE read request for 61 04 00 (2 nibbles: the Exclusive Program Change setting) and print the reply.
A read changes nothing on the unit. Logs to logs/sent_messages.jsonl."""
import json
import os
import sys
import time
from datetime import datetime

import mido

mido.set_backend("mido.backends.rtmidi")
PORT = os.environ.get("SX700_PORT") or sys.exit("Set SX700_PORT to your MIDI interface's port name (tools/list_ports.py lists them).")
MSG = bytes.fromhex("F0 41 00 7A 11 61 04 00 00 00 02 19 F7")


def main() -> int:
    assert sum(MSG[5:12]) % 128 == 0 and MSG[4] == 0x11
    inp = mido.open_input(PORT)
    for _ in inp.iter_pending():
        pass
    out = mido.open_output(PORT)
    out.send(mido.Message.from_bytes(list(MSG)))
    out.close()
    with open("logs/sent_messages.jsonl", "a") as f:
        f.write(json.dumps({"time": datetime.now().isoformat(timespec="seconds"), "port": PORT,
                            "bytes": MSG.hex(" ").upper(), "purpose": "read current patch number (61 04 00), test"}) + "\n")
    got, t0 = [], time.monotonic()
    while time.monotonic() - t0 < 3:
        for m in inp.iter_pending():
            if m.type == "sysex" and bytes(m.bin())[1] == 0x41:
                got.append(bytes(m.bin()))
        time.sleep(0.005)
    inp.close()
    print("sent", MSG.hex(" ").upper())
    print("replies:", [g.hex(" ").upper() for g in got] or "none")
    for g in got:
        if g[4] == 0x12 and list(g[5:8]) == [0x61, 0x04, 0x00]:
            print("value", (g[8] << 4) | g[9])
    return 0


if __name__ == "__main__":
    sys.exit(main())
