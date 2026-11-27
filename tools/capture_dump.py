#!/usr/bin/env python3
"""Passively capture an SX-700 front-panel Bulk Dump.

LISTEN-ONLY: this script opens MIDI *input* ports and never opens an output.
It sends nothing to any device.

It listens on every input port whose name contains --match (default:
every input port), so you can find out which port carries the SX-700's MIDI Out.
Every SysEx message is appended to the backup .syx file and fsync'd the
moment it arrives, so nothing is lost if the script is interrupted.
When the dump finishes (no SysEx for --idle seconds) the .syx file is made
read-only and a JSON manifest with sizes and a SHA-256 is written beside it.
"""
import argparse
import hashlib
import json
import os
import re
import stat
import sys
import time
from datetime import datetime

import mido

mido.set_backend("mido.backends.rtmidi")

# SysEx from other makers (anything but Roland, ID 41H), such as a MIDI
# interface's own messages, is skipped so it
# can't start or end a capture.
ROLAND_ID = 0x41


def slug(s: str) -> str:
    return re.sub(r"[^A-Za-z0-9]+", "-", s).strip("-")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--match", default="", help="substring of input port names to listen on (default: every input port)")
    ap.add_argument("--exact", help="listen only on the input port with exactly this name")
    ap.add_argument("--label", help="short label added to the file name and manifest")
    ap.add_argument("--outdir", default="backups")
    ap.add_argument("--wait", type=float, default=1200, help="seconds to wait for the dump to start")
    ap.add_argument("--idle", type=float, default=5, help="seconds of silence that end the dump")
    args = ap.parse_args()

    if args.exact:
        names = [n for n in mido.get_input_names() if n == args.exact]
    else:
        names = [n for n in mido.get_input_names() if args.match in n]
    if not names:
        print(f"No input ports matching {args.match!r}", file=sys.stderr)
        return 2
    ports = [mido.open_input(n) for n in names]  # inputs only
    print(f"Listening (input only) on {len(ports)} ports: {', '.join(names)}", flush=True)
    print(f"Waiting up to {args.wait:.0f}s for the SX-700 bulk dump...", flush=True)

    os.makedirs(args.outdir, exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    syx_path = None
    fh = None
    msgs = []          # (port, length, first bytes)
    other = {}         # non-SysEx message counts per port
    ignored = {}       # non-Roland SysEx counts per port
    t0 = time.monotonic()
    last = None

    try:
        while True:
            now = time.monotonic()
            if last is None and now - t0 > args.wait:
                print("Timed out waiting for SysEx; nothing captured.", flush=True)
                return 1
            if last is not None and now - last > args.idle:
                break
            got = False
            for name, p in zip(names, ports):
                for m in p.iter_pending():
                    got = True
                    if m.type != "sysex":
                        other.setdefault(name, {}).setdefault(m.type, 0)
                        other[name][m.type] += 1
                        continue
                    raw = bytes(m.bin())  # includes F0 ... F7
                    if raw[1] != ROLAND_ID:
                        # Not Roland's (e.g. a MIDI interface's own messages): not from the SX-700.
                        ignored[name] = ignored.get(name, 0) + 1
                        print(f"  (ignored non-Roland SysEx on {name}, {len(raw)} bytes)", flush=True)
                        continue
                    if fh is None:
                        syx_path = os.path.join(args.outdir, f"SX-700_bulk_{stamp}_{slug(name)}" + (f"_{slug(args.label)}" if args.label else "") + ".syx")
                        fh = open(syx_path, "xb")  # never overwrite an existing backup
                        print(f"SysEx started on port: {name}", flush=True)
                    fh.write(raw)
                    fh.flush()
                    os.fsync(fh.fileno())
                    msgs.append((name, len(raw), raw[:12].hex(" ")))
                    last = time.monotonic()
                    if len(msgs) % 25 == 0:
                        print(f"  {len(msgs)} messages...", flush=True)
            if not got:
                time.sleep(0.002)
    finally:
        for p in ports:
            p.close()
        if fh:
            fh.close()

    data = open(syx_path, "rb").read()
    os.chmod(syx_path, stat.S_IRUSR | stat.S_IRGRP | stat.S_IROTH)  # read-only backup
    manifest = {
        "file": os.path.basename(syx_path),
        "captured_at": stamp,
        "label": args.label,
        "ports_with_sysex": sorted({m[0] for m in msgs}),
        "message_count": len(msgs),
        "total_bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "length_histogram": {str(k): sum(1 for m in msgs if m[1] == k) for k in sorted({m[1] for m in msgs})},
        "non_sysex_seen": other,
        "ignored_interface_sysex": ignored,
        "messages": [{"port": m[0], "len": m[1], "head": m[2]} for m in msgs],
    }
    with open(syx_path[:-4] + ".manifest.json", "w") as f:
        json.dump(manifest, f, indent=2)
    print(f"DONE: {len(msgs)} SysEx messages, {len(data)} bytes -> {syx_path} (read-only)", flush=True)
    print(f"sha256 {manifest['sha256']}", flush=True)
    print(f"length histogram {manifest['length_histogram']}", flush=True)
    if other:
        print(f"non-SysEx messages also seen: {other}", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
