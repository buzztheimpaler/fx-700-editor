#!/usr/bin/env python3
"""Read all 128 Preset patches once (owner's OK, 2026-11-27). Reads only: one RQ1 per patch, the same form as the
tested P001 read (`F0 41 00 7A 11 10 04 00 00 04 4C 1C F7`), at `10 04 00` + `00 10 00` x (N - 1).

Saves every reply to backups/SX-700_presets_<stamp>.syx (+ a manifest), writes the names and algorithms to
backups/SX-700_presets_<stamp>.json, and compares each Preset with the same-numbered User patch in the
factory-reset backup. Each request is logged to logs/sent_messages.jsonl."""
import glob
import hashlib
import json
import os
import sys
import time
from datetime import datetime

import mido

mido.set_backend("mido.backends.rtmidi")
PORT = os.environ.get("SX700_PORT") or sys.exit("Set SX700_PORT to your MIDI interface's port name (tools/list_ports.py lists them).")
CLEAN = next(iter(sorted(glob.glob("backups/*post-factory-reset-clean.syx"))), "backups/post-factory-reset-clean.syx")


def rq1(n: int) -> bytes:
    a = 0x800 + (n - 1) * 0x10 + 4
    body = [a >> 7, a & 0x7F, 0x00, 0x00, 0x04, 0x4C]
    return bytes([0xF0, 0x41, 0x00, 0x7A, 0x11] + body + [(128 - sum(body) % 128) % 128, 0xF7])


def user_data(raw: bytes, n: int) -> bytes:
    """The 588 data bytes of User patch n from a bulk dump."""
    out = b""
    for k in range(5):
        a = (n - 1) * 0x10 + 4 + k
        hi, lo = a >> 7, a & 0x7F
        for m in raw.split(b"\xf7"):
            if len(m) > 8 and m[4] == 0x12 and m[5] == hi and m[6] == lo and m[7] == 0:
                out += m[8:-1]
                break
    return out


def main() -> int:
    assert rq1(1).hex(" ").upper() == "F0 41 00 7A 11 10 04 00 00 04 4C 1C F7"
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    clean = open(CLEAN, "rb").read()
    inp = mido.open_input(PORT)
    out = mido.open_output(PORT)
    allbytes, names, algos, same = b"", [], [], []
    log = open("logs/sent_messages.jsonl", "a")
    t_start = time.monotonic()
    for n in range(1, 129):
        for _ in inp.iter_pending():
            pass
        msg = rq1(n)
        out.send(mido.Message.from_bytes(list(msg)))
        got, t0, last = [], time.monotonic(), time.monotonic()
        while time.monotonic() - t0 < 3 and not (len(got) == 5 or (got and time.monotonic() - last > 0.5)):
            for m in inp.iter_pending():
                if m.type == "sysex" and bytes(m.bin())[1] == 0x41:
                    got.append(bytes(m.bin())); last = time.monotonic()
            time.sleep(0.002)
        log.write(json.dumps({"time": datetime.now().isoformat(timespec="seconds"), "port": PORT,
                              "bytes": msg.hex(" ").upper(), "purpose": f"read preset P{n:03d}",
                              "replies": len(got)}) + "\n")
        data = b"".join(g[8:-2] for g in got)
        if len(got) != 5 or len(data) != 588:
            print(f"P{n:03d}: incomplete reply ({len(got)} messages, {len(data)} bytes); stopping")
            return 1
        allbytes += b"".join(got)
        name = bytes((data[i] << 4) | data[i + 1] for i in range(0, 32, 2)).decode("latin-1")
        algo = (data[0x22] << 4) | data[0x23]   # algorithm word at nibble 0x22 (2 nibbles used)
        names.append(name); algos.append(algo); same.append(data == user_data(clean, n))
        print(f"P{n:03d} {name!r} alg {algo}{'' if same[-1] else '  (differs from factory U%03d)' % n}", flush=True)
        time.sleep(0.05)
    log.close(); inp.close(); out.close()
    syx = f"backups/SX-700_presets_{stamp}.syx"
    open(syx, "wb").write(allbytes)
    json.dump({"source": "RQ1 of each Preset, 2026-11-27", "names": names, "algorithms": algos,
               "same_as_factory_user": same}, open(f"backups/SX-700_presets_{stamp}.json", "w"), indent=1)
    json.dump({"file": syx, "bytes": len(allbytes), "sha256": hashlib.sha256(allbytes).hexdigest(),
               "what": "all 128 Preset patches, RQ1 replies as received (5 DT1 each)"},
              open(f"backups/SX-700_presets_{stamp}.manifest.json", "w"), indent=1)
    print(f"done in {time.monotonic() - t_start:.1f} s; {sum(same)} of 128 identical to the factory User patch; saved {syx}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
