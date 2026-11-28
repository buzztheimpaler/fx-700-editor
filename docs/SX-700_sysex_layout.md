# BOSS SX-700 bulk-dump SysEx layout

Working notes for the SX-700 editor. Session date: 2026-11-24. Everything here was learned
**read-only**: the SX-700 was dumped from its front panel and nothing was sent to it.

## How much of this can be trusted

Every field is tagged with how it is known:

| Tag | Meaning |
|---|---|
| **manual** | Stated in the *SX-700 Owner's Manual* (BOSS, 1996, cdn.roland.com/assets/media/pdf/SX-700_OM.pdf). Page cited. |
| **verified** | Observed in the dump **and** checked against independent evidence (all 644 checksums, the factory Patch Name Table on pp. 63-64, or the unit's own display). |
| **verified (display)** | Position *and* scaling read back from the SX-700's own display on U8 (2026-11-24). |
| **inferred** | Fits the manual's parameter lists and ranges and is consistent across all 128 patches, but not independently confirmed. |
| **booklet** | Stated in BOSS's *SX-700 MIDI Implementation* booklet (Feb. 1, 1996, v1.00; `Reference/sx-700-midi-implementation-476614.pdf`), but not yet seen on the display. Page or table cited. |
| **unknown** | Position known, meaning not established. |

### The owner's manual doesn't document the SysEx format, but the booklet does

The owner's manual has no SysEx byte format, model ID, dump-request message or checksum (it points to an
optional "MIDI Implementation" booklet, p. 55). Everything here was first worked out from the captured bytes and
the display. On 2026-11-25 the booklet itself was read: see **"MIDI Implementation booklet"** below. It confirms
almost all of this document, corrects one system-block byte and the low end of the gain scale, fills in every
code table, and documents the request and parameter-change messages. Where the booklet and the display disagree,
this document follows the display and says so.

## What the manual does say (manual)

| Topic | Quote / fact | Page |
|---|---|---|
| Device ID | "[MIDI DEVICE ID] 1 – 32"; "At the factory settings, the device ID is set to '1.'" | 49 |
| SysEx needs ID match | "Even if Omni mode is turned on, system exclusive data is received only if the device ID numbers match" | 49 |
| Dumpable data | "SYSTEM: All data not included in the Patches" / "U1 – U128: The setting contents of Patches U1 – 128" | 51 |
| Dump procedure | [UTILITY] → PARAMETER ◀▶ to `BULK DUMP[WRITE]` → set start/end → [WRITE] | 51 |
| **Receive is always armed** | "Exclusive (SysEx) messages, including bulk load data, can be received at any time." | 52 |
| SysEx in/out | Implementation chart: System Exclusive transmitted **o**, recognized **o** | 57 |
| Patch contents | algorithm, per-effector on/off and settings, output levels, "Control assign (three types)", patch name | 13 |
| Name length | "a name consisting of up to 16 characters" | 21 |
| 19 algorithms | A1–A9, B1–B9, C1 | 24–26 |

**Safety consequence of p. 52:** any SysEx that loops back to the SX-700's MIDI In with a
matching device ID gets loaded. During dumps, keep the cable into the SX-700's MIDI In
unplugged, or make sure the interface doesn't route its input straight back to its output.

## MIDI Implementation booklet (read 2026-11-25)

Source: *SX-700 MIDI Implementation*, BOSS, "Date: Feb. 1. 1996 Version: 1.00", 20 pages, scanned (no text layer),
copy in `Reference/`. Page numbers below are the booklet's own.

### What it confirms

Everything we had proven from the dumps and the display matches the booklet:

- **Format:** "The model ID for SX-700 exclusive messages is 7AH" (p. 2). DT1 = `F0 41 dev 7A 12 aa bb cc data sum F7`,
  device ID 00H–1FH (p. 2). Checksum: the low 7 bits of address + data + checksum sum to zero (p. 20).
- **Address map** (p. 2–3): System `00 00 00`; User patches `00 04 00` + `00 10 00` × (N − 1); End Of Bulk Mark `1F 7F 7F`.
- **Patch layout** (Table 2.2, p. 3–5): every offset in "Patch data" below is the booklet's offset written as
  one number (booklet `00 01 30` = nibble 0x0B0). Name, reserved byte 0x20, algorithm, units, 3 control assigns,
  15 levels, 11 EQ, then the four effect blocks (Modulation 20 parameter slots, Delay 24, Reverb 16, RSS 12) and
  48 one-byte Harmonist scale entries `00 04 1C`–`00 04 4B` (range 00–30H, Table 22: raw − 24 semitones).
  Data is "nibblized", MSB first, 16-bit two's complement (p. 18).
- **Every parameter list** in the Modulation, Delay, Reverb and RSS guides (p. 6–11) matches our lists and order,
  with three exceptions below. Control-assign Mode: "0:"Norml" Normal, 1:"Toggl" Toggle" (p. 4).
- **Frequency label raw 80 = "2.19K"** although the semitone pattern gives 2.12k: confirmed on the U30 and U33 displays
  (2026-11-25), so the unit's table really has it. Also read on the display: raw 82 = "2.38k" (U14), 69 = "1.12k"
  (U95), 24 = "84" (U121). The display writes kilohertz with a **lowercase k** ("2.38k"), as the booklet does. Raw 1 = "23" (pattern: 22) is probably the same kind of quirk; no patch uses it.
- **Code tables** we had read off the display all match: effector numbers (Table 8), control sources (Table 10),
  frequency labels (Table 11, all 19 we'd seen), key notes (Table 13), harmonist intervals (Table 14), tempo
  sources 0–3 (Table 15), note values (Table 16), BPF frequency and Q (Tables 17–18), Panner direction (Table 19),
  azimuth (Table 20, L180…R180 in 6° steps, 0x1E = 0) and elevation (Table 21, −54…+54 in 18° steps).
- **Control-assign targets** (Table 9, p. 12–13): all six codes we'd seen match: 0x1C OUT_L, 0x1D OUT_R,
  0x3C D_Out, 0x92 Depth, 0xA4 Speed (Rotary "Speed Select"), 0xEF BYPAS.

### What it adds

- **Full code tables**, now in `tools/sx700.py`: all 240 control targets (Table 9), the 120-entry frequency label
  table (Table 11), the gain table (Table 12), BPF Q (Table 18), Panner Dir (Table 19), Panner Trig
  `***`/CtlSW/Signl, control sources 2–5 = PtBnd, AfTch, Note#, Veloc.
- **Tempo Source** (Table 15): 0 "…", 1 Manu, 2 CtlSW, 3 MIDI (timing clock), then MIDI CC: **CC = raw − 3**
  (CC1–31, CC64–95). Control sources use **CC = raw − 5** over the same CC ranges (Table 10).
- **Note value 1** (Table 16) is "<" + a 16th-note symbol: shorter than a 1/4 beat. **Confirmed on the U51 display**
  (NoteL and NoteR, 2026-11-25); U51's delays are 100 ms at 120 BPM (1/5 beat). Codes 3, 4, 6 = 1/3, 3/8, 2/3, which we had only inferred.
- **Preset area:** 128 read-only factory patches at `10 04 00` + `00 10 00` × (N − 1) (p. 2–3).
  **Readable (tested 2026-11-27, owner's OK):** RQ1 `F0 41 00 7A 11 10 04 00 00 04 4C 1C F7` returned P001 as five DT1
  at `10 04 00`-`10 08 00` in 0.52 s, byte for byte the same as U1 in the factory-reset backup (" WIDE REVERB").
  **A shorter read isn't shorter:** asking for 0x20 bytes (the name) at `00 04 00` or `10 04 00` still returned the
  whole patch (five messages, 0.52 s), so reading names costs as much as reading whole patches (`tools/name_read_test.py`).
  **All 128 read (2026-11-27, `tools/read_presets.py`, 74 s):** every Preset is byte for byte the same as the
  same-numbered User patch in the factory-reset backup. Saved as `backups/SX-700_presets_20261127-173711.syx`;
  their names and algorithms are built into the editor (`PresetNames.swift`).
- **Gain scale below −12 dB:** see "Corrections" below.

### Corrections to this document

| Item | Before | Booklet | Effect |
|---|---|---|---|
| System byte 3 | Omni Mode (by elimination) | **BYPASS OFF(0)/ON(1)** (Table 1) | Relabelled; confirmed by a dump with BYPASS on (byte 3 = 01). Omni isn't stored in the dump |
| System byte 6 | Rx PRG CHANGE (by elimination) | Rx. Program Change (Table 1) | Now confirmed |
| Gains below raw 24 | (v − 48)/2 dB everywhere | Table 12: **raw 0–24 = −36 … −12 dB in 1 dB steps**, then 0.5 dB steps (48 = 0.0, 72 = +12.0) | Fixed in `gain_db()`. Changes U14/U121/U122 HDpGn 22 (−13.0 → **−14.0 dB**) and U95 LoDmp 17 (−15.5 → **−19.0 dB**). **All four confirmed on the display** (2026-11-25) |
| BPF Q raw 0–5, 7 | guessed 2^(v/2) | Table 18: 1.0, 1.4, 2.0, 2.8, 4.0, 5.6, (8.0), 11.2 | Same values; now sourced |
| Stereo delay slots 17/18 | "not NoteL/NoteR" | NoteL / NoteR (p. 8) | Renamed; the display conflict is below |

### Where the booklet and the display disagree (display wins)

| Item | Booklet | Display / dump |
|---|---|---|
| LCD Contrast | "1(0) – 15(14)" | raw 0F shows "15", 0C shows "12" |
| Quad 3D order | Azmt1 Elev1 RsLv1 Azmt2 Elev2 RsLv2 … (p. 11, same as the owner's manual) | Azmt1 Elev1 Azmt2 Elev2 Azmt3 Elev3 Azmt4 Elev4 RsLv1–4, all 12 read off the U9 display |
| Stereo delay NoteL/NoteR | slots 17/18 | Partly. With TpSrc "…" the display shows the **stored** code: U51 stores 1/1 and shows "<" + 16th note for both (2026-11-25), U19 stores 0/0 and shows "…". With a tempo source it shows **delay time ÷ beat** instead: U26 stores 8/8 (1.0) but shows 3/4 and 1.0 (Dly 375/500 ms at 120 BPM); U119 stores 8/8 and shows 1.0 and 1/2 (598/299 ms at 100 BPM). An editor should keep the stored codes as they are |
| C1 types | Modulation types 0–9, Delay types 0–6 only | C1 patches use Modulation type 10 and Delay type 7, read off the U96 display; the booklet doesn't cover them |
| Harmonist extra slot | "Reserved" | Holds the patch's own number in U3/U4/U5, 0 elsewhere. Unexplained |

### Messages for the editor (documented, **not sent**)

All are DT1 (`12H`) except the data request. Device byte = ID − 1. None of these has been sent to the unit.

| Purpose | Address | Notes |
|---|---|---|
| **Request data (RQ1, `11H`)** | `F0 41 dev 7A 11 aa bb cc ss tt uu sum F7` | **Tested 2026-11-25** (see "RQ1 test" below): the unit answers with the whole patch. Example 4 (p. 18) requests User 99: `F0 41 00 7A 11 0C 24 00 00 04 4B 01 F7` |
| Edit the sound now playing | `60 00 00` + patch offset (Temporary Patch, individual, write only) | **Tested 2026-11-25** (see "Live edit test"). Example 1: EQ Low Gain −12 dB → `F0 41 00 7A 12 60 01 38 00 00 01 08 5E F7` |
| Edit by parameter number | `61 00 00`: 2 nibbles parameter number (Table 9) + 4 nibbles value | Example: `F0 41 00 7A 12 61 00 00 02 02 00 00 01 08 12 F7` |
| Load a whole patch into the temporary area | `20 00 00` (bulk), then Sound Change Request `61 01 00` data `00` | "the data is held until an SCR is received" (p. 18): `F0 41 00 7A 12 61 01 00 00 1E F7` |
| Write a stored User patch | `00 04 00` + `00 10 00` × (N − 1) | Changes memory but not the current sound until a patch change (p. 17–18) |
| Select a patch by SysEx | `61 04 00`, 2 nibbles patch index | **Tested 2026-11-25:** index 7 (`F0 41 00 7A 12 61 04 00 00 07 14 F7`) selected **U9**, so the booklet's "Data = Number − 2" is right and the Program Change Map numbering (U1 = 0) does **not** apply here. Example 2: index 152 = P-026. Probes: index 0 = U2, 255 = U1, 127 = P1. **Rule: index = (N − 2) mod 256**, N = 1–128 for U1–U128 and 129–256 for P1–P128 (so U128 = 126, P128 = 254) |
| Read the current patch number | RQ1 `F0 41 00 7A 11 61 04 00 00 00 02 19 F7` | **Tested 2026-11-26:** the unit answers with a DT1 at `61 04 00`, 2 nibbles: U128 selected → 128 (`08 00`), U008 → 8 (`00 08`). P001 → 129 (`08 01`). So reading gives the **patch number counted from 1: U001-U128 = 1-128, P001-P127 = 129-255** and **P128 = 0** (checked on the unit). This is not the select index (N − 2). The editor asks for it after each READ to show the big patch number |
| Software version (read only) | `61 02 00`–`61 02 07`, 8 ASCII bytes | Needs an RQ1 |
| After a bulk load | End Of Bulk mark `1F 7F 7F` data `00`: `F0 41 00 7A 12 1F 7F 7F 00 63 F7` | "be sure to send an EOB … at the end" (p. 3) |
| Individual parameters | `40 04 00` + … (User, `40` area) | "state the value for one parameter in a packet from F0 to F7, with no excess or lack" (p. 3) |

Timing: Roland one-way transfers put "more than 20m sec" between DT1 messages (p. 20).

### RQ1 test (2026-11-25, with the owner's OK)

Exactly one message was sent to the SX-700, on the MIDI interface's port:

```
F0 41 00 7A 11 0E 54 00 00 04 4B 4F F7      RQ1, User 118, size 00 04 4B (587, the booklet's size)
```

The unit answered within 0.09 s on the MIDI interface's port with **5 DT1 messages** (4 × 128 + 76 data bytes = **588**),
about 0.13 s apart, at `0E 54 00` … `0E 58 00`, all checksums good. They are **byte-for-byte identical**
(headers, addresses, data and checksums) to U118's five messages in the bulk dump of 20261125-173005
(since moved to the Trash; U118 is unchanged in the clean dump).
Saved read-only as `backups/SX-700_rq1_U118_size587_20261125-173926.syx` with a manifest
(SHA-256 `8cd84f845a2583f95715c1388b3aa111041026437f78575a4360105a0513b5a1`).

**587 vs 588:** asking for 587 bytes returns all 588. The unit answers with the whole patch, so the booklet's size
works. A 588 request (`… 00 04 4C 4E F7`) wasn't needed and wasn't sent. An editor can use either; 588 is the
patch's true size. Tools: `tools/rq1_request.py` (dry run by default; sends one RQ1 only with the exact bytes
passed to `--confirm`) and `tools/compare_reply.py`.

### Live edit test (2026-11-25, editor Stage 1, with the owner's OK)

Patch U8 LARGE HALL #1 selected on the unit. Two messages sent on the MIDI interface's port, one at a time:

| # | Bytes | Meaning | Result |
|---|---|---|---|
| 1 | `F0 41 00 7A 12 60 03 24 00 03 02 00 74 F7` | Temporary Patch `60 00 00` + RevTm offset `00 03 24`, value 800 | Reverb time on the unit changed to **8.00** s |
| 2 | `F0 41 00 7A 12 60 03 24 00 01 02 0C 6A F7` | Same address, value 300 | Back to **3.0** s |

What this settles beyond the booklet:

- **Individual DT1s to `60 xx xx` take effect immediately.** No Sound Change Request is needed (the booklet requires
  SCR only after a bulk load to `20 00 00`).
- **The display doesn't follow the edit to its page.** A live edit changes the value on screen only if that
  parameter's page is already showing; the unit doesn't switch pages (seen with OUT_L from the plugin, 2026-11-25).
- **The unit sends nothing back** (nothing arrived on the interface within 2 s of either message), so an editor can't rely
  on an acknowledgement. To confirm a value, read it back.
- Nothing was stored: no WRITE, no stored-patch address. The edit lives in the edit buffer until the patch changes.

Screen checks by the owner:

- **The display follows live edits.** With the reverb page open, RevTm changed on screen 3 → 8 → 3 as each
  message arrived. No page change or refresh needed.
- **No "Change OK?" prompt** when switching patches afterwards. Because the value had been restored to the stored 3.0
  before the switch, this doesn't yet tell us whether a SysEx edit marks the patch as edited (the prompt might
  appear if the value were left changed). The editor shouldn't rely on the unit to warn about unsaved SysEx edits.

The builder `tools/live_edit.py` reproduces booklet Example 1 byte for byte. It can only address 16-bit parameters
inside `60 00 22`–`60 04 1B`, sends only bytes passed to `--confirm`, and logs every message to
`logs/sent_messages.jsonl`.

### Editor app (Stage 2)

The Swift package in `editor/` ports this document's message formats and tables. `SX700Kit` is tested
(`swift test`) against: booklet Example 1, the two Stage 1 messages, the clean dump, the U118 RQ1 reply, and the
Python decoder's readings for every reverb field of all 128 patches (`tools/export_golden.py`,
`editor/Tests/SX700KitTests/Fixtures/golden_patches.json`).

Messages the app can send:

| Message | Bytes | Status |
|---|---|---|
| Read the patch now playing | `F0 41 00 7A 11 20 00 00 00 04 4C 10 F7` | **Works** (2026-11-25, U8 selected): the temporary bulk area answers RQ1 with all 588 bytes, and the editor showed LARGE HALL #1 with the values the display shows. The booklet doesn't say this area can be read |
| Read User *n* | e.g. U8: `F0 41 00 7A 11 00 74 00 00 04 4C 3C F7` | RQ1 tested on U118 (size 587) |
| Live edit, reverb | `F0 41 00 7A 12 60 03 xx n n n n cs F7`, `xx` = `1C` (on/off) … `60` | RevTm (`24`) tested in Stage 1 and from the editor's slider (below) |

First hardware test of the editor (2026-11-25, U8 selected, owner's OK for each step):

1. **Read current patch** (`20 00 00`): all 588 bytes came back, and the editor showed LARGE HALL #1 as on the display.
2. **RevTm slider, first build:** only the value at mouse-up was sent (two messages, 800 and 300). The app's
   send timer was in the default run-loop mode, which macOS pauses while a slider is being dragged. Fixed by
   adding the timer to the `.common` modes.
3. **RevTm slider, fixed build:** 89 live edits over about 28 s while dragging 3.0 → 8.2 → 3.0 s, at most 19 per
   second (the 20 ms throttle allows 50), all to `60 03 24`. The unit took every one, and **its display followed
   the slider while dragging** (owner's observation). The drag ended at 298, so one
   message (`… 00 01 02 0C 6A F7`, sent with `tools/live_edit.py`) set it back to exactly 3.00 s.
   One read of U1 (`F0 41 00 7A 11 00 04 00 00 04 4C 2C F7`, read only) was also sent by a click on "Read".

Output levels (`60 00 74`–`60 01 2F`) and EQ (`60 01 30`–`60 01 5B`) use the booklet ranges; the only factory
value outside them is U70's M_OUT = 570. Tested offline against the Python decoder on all 128 patches.

Hardware test (2026-11-25, owner's OK; 353 messages, logged by the app):

| Patch | Read | Edits | Range dragged | Ended on |
|---|---|---|---|---|
| U8 | current patch (`20 00 00`) | 129 to R_OUT (`60 01 20`) | 100 → 20 → 100 | 100 (stored value) |
| U70 | current patch | 174 to HigGn (`60 01 50`) | +10.0 → −7.5 → +10.0 dB | +10.0 (stored value) |
| U8 again | current patch | 47 to R_OUT | 100 → 20 → 100 | 100 |

At most 13 messages per second. The unit took them all, and every drag ended on the stored value, so no restore
message was needed. Owner's observations: the display followed both drags. R_OUT moved one step per value and
HigGn in 0.5 dB steps, which is the gain table's resolution there. The reverb audibly dropped on U8. The third read showed U8's levels and EQ exactly as in the clean dump.

Delay (`60 02 34`–`60 03 1B`): all 8 types, lists as in "Parameter order inside effect blocks"; ranges from the
booklet (C1 assumed like 4Tap). Tempo source offers only "…", Manu, CtlSW and MIDI so far (no factory patch uses a
MIDI CC source). Tested offline against the Python decoder on all 128 patches; no factory value is outside the
ranges.

Hardware test (2026-11-25, owner's OK): U23 MELLOW DELAY (Stereo, no tempo source). One read of the current patch,
then 239 live edits to Dly-L (`60 02 3C`), at most 15 per second, dragged 400 → 193 → 400 ms and ending on the
stored 400 ms, so no restore was needed. The owner heard the left echo move and saw the display follow.
During the delay tests the owner briefly had a **Preset** patch (P-) selected instead of the User one, and reading
and live editing worked the same. That's expected: "Read current patch" and live edits use the temporary area,
which holds whatever patch is playing, User or Preset. Preset memory itself is read-only (booklet p. 2), and
nothing here writes to any stored patch.

Modulation (`60 01 5C`–`60 02 33`): all 11 types, lists as in tools/sx700.py; ranges from the booklet (C1 assumed
like 4V-PS). The harmonists' extra slot ("TblSrc?", booklet "Reserved") is shown but can't be edited. Tested
offline against the Python decoder on all 128 patches; no factory value is outside the ranges.

Hardware test (2026-11-25, owner's OK): U40 MODEL 147 (Rotary). One read of the current patch, then 4 live edits to
Speed (`60 01 64`): FAST, SLOW, FAST, SLOW, ending on the stored SLOW. The unit's display switched each time. On a
snare loop the speed change wasn't audible, probably because a short percussive sound doesn't show a rotary's
speed much (a sustained sound would).

RSS (`60 03 64`–`60 04 1B`): Panner, Single, Dual and Quad 3D (Quad in the display-verified order, not the
booklet's); azimuth and elevation per booklet Tables 20-21. Tested offline against the Python decoder on all 128
patches; no factory value is outside the ranges.

Hardware test (2026-11-25, owner's OK): U1 WIDE REVERB (Dual 3D, RSS on). One read of the current patch, then 52
live edits to Azmt1 (`60 03 6C`), at most 8 per second, dragged R90 → L108 → R90 and ending on the stored R90. The
display followed in 6° steps (90, 84, 78, ...), which is the azimuth table's resolution.

Reverb raw ranges used by the controls: booklet ranges, except RSize (1–10 for Room2/Hall1, 1–8 for
Room3/Hall2/Garage, 1–6 for Plate) and Plate type (1–4). For those the display shows the stored number, so the
booklet's "1(0)" notation is one off. The only factory value outside these ranges is U46's NLR EnvL2 = 760.

### Stage 3: selecting and storing (2026-11-25, owner's OK for each send)

- **Select:** see the messages table ("Select a patch by SysEx"): index = (N − 2) mod 256, tested at four points.
- **Backup of the test slot U128:** RQ1 `F0 41 00 7A 11 0F 74 00 00 04 4C 2D F7` →
  `backups/SX-700_rq1_U128_size588_20261125-223711.syx` (read-only, SHA-256 `7db75184…bba4eac`), identical byte for
  byte to U128 in the clean dump.
- **Write builder:** reproduces the unit's own dump messages for all 128 slots (Swift and Python tests).
- **Rename write: sent and verified.** 5 DT1 to `0F 74 00`–`0F 78 00` + End Of Bulk, 60 ms apart
  (`logs/pending_store_U128_20261125-223721.txt`, SHA-256 `89fac8bf…29ed111a`). No reply from the unit. A read
  back (`backups/SX-700_rq1_U128_size588_20261125-223808.syx`) is **identical to the bytes written**; it differs from
  the backup only in the 22 name bytes and block 1's checksum. **Writing a stored User patch works.**
- **Restore: sent and verified.** The backup's 5 messages + End Of Bulk (`logs/pending_store_U128_20261125-223819.txt`,
  SHA-256 `1d12889d…e6d8319a`). The read back (`backups/SX-700_rq1_U128_size588_20261125-223913.syx`) has the same
  SHA-256 as the backup (`7db75184…bba4eac`) and matches the clean dump byte for byte. U128 is ROTARY & RSS again.
  The owner confirmed the renamed name on the display before the restore.
- **App store run (U128, owner's OK):** Select U128 → read current patch → Store… → backup
  `backups/SX-700_slot-backup_U128_20261125-224546.syx` (identical to the earlier U128 backup) → confirm → 6 messages
  → read back "verified". **The working copy (temporary area) differs from the stored patch in one byte:** offset
  0x020 (booklet: "Reserved", 00 00) reads `20` (an ASCII space) in the temporary area and `00` in stored factory
  patches. Storing what was read from the temporary area therefore wrote `20` there. Pre-reset, the owner's own
  stored patches also had `20` at 0x020, so the unit's front-panel WRITE most likely does the same. U128 differs
  from the clean dump only in that byte until it's restored. The app's confirmation now lists which bytes change.
- **App restore from a backup file (owner's OK):** Open dump file → the slot backup `…_224546.syx` → Store… U128. The
  app first backed up U128 again (`backups/SX-700_slot-backup_U128_20261125-225313.syx`, differing from the factory
  U128 only at 0x020, as expected), then sent 6 messages whose SHA-256 is exactly the approved restore
  (`1d12889d…`), and the read-back verified. **U128 matches the clean dump again.**
- **A write doesn't refresh the patch that's playing.** With U128 selected during the rename, the display kept the
  old name until the owner selected another patch (U127) and came back. This matches the booklet: writing memory
  "does not change" the sound being output until the patch is changed. The unit plays from the temporary area, which
  is loaded when a patch is selected.

### Live name edits don't work (2026-11-26, owner's OK)

The plugin sent the name as one-byte DT1s, one per character, at `60 00 00`-`60 00 18` (2 data nibbles each). Its
NAME box had also dropped the leading space, so 13 characters went out shifted one place: "ROTARY & RSx " to
positions 1-13; then `60 00 16` = "S". A read of the playing patch afterwards
(`backups/SX-700_rq1_temporary_size588_20261126-130344.syx`) showed:

| Nibbles | Stored U128 | Playing patch after the edits | Expected |
|---|---|---|---|
| 0x00-0x17 | " ROTARY & RS" | "ROTARY & RSS" | "ROTARY & RSS" (shifted, from bug 1) |
| 0x18-0x1F | "S   " | `2F 2F 00 00` ("//", then two custom-glyph codes) | " " then the old spaces |
| 0x20-0x21 (reserved) | 00 | 00 | 00 |
| 0x22-0x23 (algorithm) | 0E (B6) | **00 (A1)** | 0E |

So the unit doesn't take one-byte writes into the name area the way it takes 16-bit parameter writes: bytes after
the last character written were changed, including the algorithm. The booklet's individual-area layout for the
name is therefore not "16 one-byte parameters". The plugin no longer sends names live (the send guard refuses
those messages); NAME changes the editor's copy and WRITE stores it. Nothing was stored; after the owner re-selected U128, a read
(`backups/SX-700_rq1_temporary_size588_20261126-130606.syx`) matched the stored U128 again (only the usual reserved
byte 0x020 differs). Untested alternatives: one DT1 carrying all 32 name nibbles at `60 00 00`, or a whole-patch load
into the temporary bulk area `20 00 00` followed by a Sound Change Request.

**Why it failed (booklet p. 3, Table 2.2, read again 2026-11-26):** the name is **one** parameter, offset `00 00 00`,
size `00 00 20H` (all 32 nibbles), and the booklet says individual-parameter packets must "state the value for one
parameter in a packet from F0 to F7, with no excess or lack". Per-character packets broke that rule. A single DT1 with
all 32 name nibbles at `60 00 00` would follow it (test A, not needed: the whole-patch load below works).

### Name test B: whole patch into the playing area + Sound Change Request (2026-11-26, owner's OK)

Sent the playing patch's own 588 bytes with only the name changed (" ROTARY & RSx") as 5 DT1 to `20 00 00`-`20 04 00`,
then `F0 41 00 7A 12 61 01 00 00 1E F7` (SCR), 60 ms apart (`logs/pending_name_bulk_20261126-130841.txt`). **No
effect:** the display kept the old name, and a read afterwards (`backups/SX-700_rq1_temporary_size588_20261126-131100.syx`)
was identical to the read before.

**Test B with End Of Bulk: works (2026-11-26, owner's OK).** The same 5 DT1, then End Of Bulk
`F0 41 00 7A 12 1F 7F 7F 00 63 F7`, then the SCR, 60 ms apart (`logs/pending_name_bulk-eob_20261126-131116.txt`,
SHA-256 `8d5fa8b6…`). A read afterwards (`backups/SX-700_rq1_temporary_size588_20261126-131215.syx`) shows the name
" ROTARY & RSx" and **no other change** (only nibbles 0x18-0x19, the "x"). So the playing patch can be replaced as a
whole: **bulk into `20 00 00`-`20 04 00`, then End Of Bulk, then Sound Change Request.** Without the End Of Bulk the
unit ignores it. Nothing is stored; re-selecting the patch on the unit restores the stored version.
The unit's display kept the old name until the owner moved to another screen and back (LEVEL, then EXIT); then it
showed "RSx". As elsewhere, the unit only redraws a screen when it's entered.

**Renames from the plugin's LCD (2026-11-27, U002).** Four renames in a row ("help", " snarf", " sham", "smell"),
each a whole-patch load as above. A read afterwards gave "smell", so every load landed, including a character typed
in the first cell (under the bank letter). The unit's screen meanwhile showed "sham": **it runs one rename behind**,
apparently drawing the name it held when the next load arrived. Moving to another screen and back shows the real name.

**The unit plays from a patch loaded this way (2026-11-26, owner's OK).** Same method with only the reverb time
changed, 2.70 → 8.00 s (`logs/pending_name_bulk-eob_20261126-131410.txt`, SHA-256 `247f2ac2…`). The read afterwards
(`backups/SX-700_rq1_temporary_size588_20261126-131625.syx`) shows RevTm 800 and nothing else changed, and the owner
heard the longer tail. So **whole-patch load + End Of Bulk + Sound Change Request** changes the sound as well as the
data: the way to make edits that live parameter messages can't (the name, and probably effect types).

### Changing an effect's type over SysEx (2026-11-26, owner's OK)

One live edit of a block's Type word in the playing patch (`60 xx xx`, as any parameter) makes the unit set up the
new type itself; nothing else outside that block changes. Two tests on U8 (Hall2), each followed by a read:

| Change | Message | What the unit did (read back) |
|---|---|---|
| Hall2 → Hall1 | `F0 41 00 7A 12 60 03 20 00 00 00 03 7A F7` | **Kept every shared setting by name** (RevTm 3.00 s, PrDly 79, RSize 8, Dnsty 12, ERLvl 11, LoDFq … HiCut), dropped RlDns (Hall2 only) and regrouped them into Hall1's list |
| Hall1 → NLR | `F0 41 00 7A 12 60 03 20 00 00 00 07 76 F7` | **Fresh values for the whole block**, even for names NLR shares (PrDly 0, Dnsty 60, ERLvl 0, HiCut 20.1 kHz; Ratio 100%, EnvT 100/100/500/100, EnvL 0/100/80, FbDly 800, FbLvl +0): NLR's defaults |

So between closely related types (the Room/Hall family) the unit carries settings over; to a different kind of type
it loads that type's defaults. Either way **the editor doesn't need its own default tables**: send the new type,
then read the playing patch back to show what the unit set. Reads: `backups/SX-700_rq1_temporary_size588_20261126-174318.syx`,
`…174452.syx`. Nothing was stored.

### Changing the algorithm and the effect order (2026-11-26, owner's OK)

Two tests on U8 (A1, units EQ → MOD → DLY → REV → RSS), each followed by a read of the playing patch. Nothing stored.

| Change | Sent | Read back |
|---|---|---|
| Algorithm A1 → A2 | one DT1 `F0 41 00 7A 12 60 00 22 00 01 7D F7`: the algorithm is a one-byte parameter, so **2 data nibbles** (the booklet's one-parameter rule) | only 0x23 changed (0 → 1); **the unit order stayed as it was**. The unit's display showed A2. |
| Units 2 and 3 swapped | the whole patch (5 DT1 to `20 00 00`–`20 04 00`) + End Of Bulk + Sound Change Request, with unit words 0x28 = 1 and 0x2C = 3 (SHA-256 `4c53f007…2350cd`) | only 0x2B (3 → 1) and 0x2F (1 → 3) changed: EQ → DLY → MOD → REV → RSS |

- **Algorithm and order are independent.** The algorithm is the wiring between the five units; the unit words say
  which effect sits in each. The stored patches use most algorithms with several different orders (any permutation).
- **The order goes as a whole patch,** not as two unit-word edits, so the unit never holds the same effect in two
  units in between. The effects' own settings stay where they are (each effect's block has fixed offsets).
- **The unit's display during the whole-patch load:** with the COMMON unit screen showing, the screen went garbled
  ("all wonky"). Turning the patch dial one step and back, **without selecting**, redrew it and it showed the new
  order. Selecting U7 then U8 brought the stored order back. The data read back was right the whole time, so it's
  only the screen. **It happens every time:** the same glitch came up when the plugin made the change, and again
  turning the dial away and back and reopening COMMON showed the right order. The editor can't redraw the unit's
  screen itself (the unit doesn't take page changes over MIDI), so its status line tells the user to do this.
- **C1** (algorithm 18) merges Delay and Modulation (types 10/7), so the editor doesn't offer C1 and doesn't change
  the algorithm or order of C1 patches.

Reads: `backups/SX-700_rq1_temporary_size588_20261126-175516.syx` (after A2), `…175754.syx` (U8 re-selected),
`…175933.syx` (after the swap). Approved order bytes: `logs/pending_name_bulk-eob_20261126-175757.syx`.

### Control assigns over SysEx (2026-11-26, owner's OK)

Two live edits of U8's control assign 1 (target OUT_L, Min 0, Max 100, source "…"), each followed by a read:

| Change | Message | Read back |
|---|---|---|
| C1 Max 100 → 90 | `F0 41 00 7A 12 60 00 40 00 00 05 0A 51 F7` | only 0x40–0x43 changed |
| C1 Source "…" → CC4 (raw 9) | `F0 41 00 7A 12 60 00 44 00 00 00 09 53 F7` | only 0x44–0x47 changed |

The unit's COMMON screen showed both at once (CnMax, CnSrc), as with other live edits. Control-assign words are
ordinary 16-bit parameters.

**Min/Max aren't applied until the controller sends something** (2026-11-26, U8, owner listening): with assigns 1
and 2 (OUT_L, OUT_R) at Min 0 / Max 0, setting both sources to CC4 (`… 60 00 44 00 00 00 09 53 F7`,
`… 60 00 58 00 00 00 09 3F F7`) left the sound playing as before. So assigning a source is safe; the level only
follows once CC4 arrives (not tested: nothing sent CC4).

**Changing the target resets Min and Max to the new target's full range** (the unit does it itself). Seen first by the
owner from the plugin (OUT_L → Depth → OUT_L left CnMax at 199), then confirmed with two live edits of C1's Target
on U8, each read back:

| Change | Message | Min / Max read back |
|---|---|---|
| OUT_L → Depth (146) | `F0 41 00 7A 12 60 00 38 00 00 09 02 5D F7` | 0 / 100 (Depth's range; stored U8 had 0 / 100 for OUT_L) |
| Depth → OUT_L (28) | `F0 41 00 7A 12 60 00 38 00 00 01 0C 5B F7` | 0 / **199** (OUT_L's range; the stored 100 isn't restored) |

Nothing else changed. Both ranges match the editor's tables (OUT_L 0–199, Chorus Depth 0–100). The editor reads the
patch back after a target change, so it shows the reset values. Reads: `…183800.syx`, `…183803.syx`.

**In the editor:** each assign's Target menu lists the Table 9 parameters that exist in the patch's current effect
types (grouped LEVEL, EQ, DELAY, REVERB, MODULATION, RSS, plus Bypass). Min and Max then use that parameter's range
and units. Every effect parameter maps to a target except 2BCho's MxLev. A target change is sent alone and the
patch is read back, to show what the unit does with Min and Max. Sources follow Table 10 (CC = raw − 5, CC1–31 at
6–36 and CC64–95 at 69–100). The Delay TpSrc menu now includes the MIDI CC sources (Table 15, CC = raw − 3, CC1–31 at
4–34 and CC64–95 at 67–98).

### The Harmonist scale table over SysEx (2026-11-26, owner's OK)

Booklet p. 5: 48 one-byte entries at `00 04 1C`–`00 04 4B` (size `00 00 01`, data 00–30H, Table 22: raw − 24 =
−24…+24 semitones). Rows of 12 input notes C…B: 2V-HR "Voice 1V, 1v, 2V, 2v"; 4V-HR "Voice 1–4". Tests on U91
"MINOR CHORD" (2V-HR; table +7 for voice 1 and +3 for voice 2 on every note, intervals stored as +3rd / −3rd):

- **The unit's display shows "USER" for both Invl1 and Invl2 on U91**, though the stored values are 16 and 12.
  USER isn't a code (Table 14 has 00–1C only), so the unit decides it, probably because the table doesn't match
  what the interval would give (U19's table matches its intervals and shows them normally). A voice showing USER
  plays the table.
- **A single table entry can't be changed live.** `F0 41 00 7A 12 60 04 1C 24 5C F7` (entry 0, +7 → +12, built to
  the booklet's 1-byte size) was ignored: no reply, nothing changed in the read-back. The parameter-number edit
  (`61 00 00`) can't reach it either: Table 9 marks [TBL] as not editable.
- **The whole-patch load works:** U91 with entries 0–23 set to raw 36 (+12), as 5 DT1 to `20 00 00`–`20 04 00` +
  End Of Bulk + SCR (SHA-256 `e5f04702…059f1eb6`). The read-back changed exactly those 24 entries, and the owner
  heard the voice-1 fifth become an octave (sent twice, U91 re-selected in between).
- **"TblSrc?" (the reserved slot after HrSrc, 0x10C):** stored 0 in U91, but **91 in the playing patch** after
  selecting U91. The unit writes the patch's own number there on loading, consistent with it naming the patch whose
  user scale is in use (manual: a user scale can be copied from another patch). Still read-only in the editor.
- **V rows are for rising notes, v rows for falling notes** (owner's manual p. 32: V is used when the input is higher
  than the note immediately before, v when it's lower). Checked 2026-11-26 on U91 with Logic's Tuner on the SX-700
  return: 1V = +7, 1v = +4, voice 2 level 0, reverb off, Dirct 0 and **MBalL/MBalR 100** (the modulation block's own
  balance; at U91's 50 the input note leaks through and the tuner reads it). Playing C showed G (+7), then the B
  below showed D# (+4). Earlier listening tests ("always up") were masked by that 50% leak.
- **An interval change rewrites that voice's rows:** Invl1 +3rd → +4th on U91 (`F0 41 00 7A 12 60 01 6C 00 00 01 01
  31 F7`) made the unit write the diatonic +4th in C minor into rows 1V and 1v (+5 on every note, +6 on G#/A♭);
  voice 2's rows didn't change. The display then showed "+ 4th" instead of USER, and the owner heard a fourth.
  So the Harmonist always plays the table; USER only means the table differs from what the interval gives. The
  editor reads the patch back after a Scale/Key/Interval edit on a Harmonist.
- **Copying a scale** (manual p. 32): on the [TBL] Edit screen the NUMBER knob picks a patch to copy the user scale
  from. The "TblSrc?" slot is presumably that patch number.

**In the editor:** the MODULATION page shows the table as a 4 × 12 grid for 2V-HR and 4V-HR, with a menu per entry
and an "all" menu per row. Each change sends the whole patch.
Reads: `…184350.syx` (U91 selected), `…184857.syx` (after the ignored entry edit), `…184958.syx` (after the load).

## Capture

**Current backup (the only bulk dump kept):** the post-factory-reset clean dump.

| Item | Value |
|---|---|
| File | `backups/SX-700_bulk_20261125-174752_post-factory-reset-clean.syx` (read-only, with manifest) |
| SHA-256 | `722a2d3c20cd6fdce8b4569db9ee5e8513f1ded7a43242047d10788a42392951` |
| Size | 81,967 bytes, 644 messages, all checksums good |
| Arrived on | **the MIDI interface's port** (listened on that port only) |
| Front-panel range | SYSTEM > U-128 |
| Taken | 2026-11-25, right after FACT INIT (Utility > FACT INIT > Write) |
| Also kept | `backups/SX-700_rq1_U118_size587_20261125-173926.syx`, the RQ1 reply (U118 didn't change in the reset) |
| Not SX-700 | `backups/not-sx700/interface_own_sysex_*.syx`: the MIDI interface's own SysEx. The capture tools skip SysEx that isn't Roland's (ID 41H). |

**Earlier dumps (moved to the Trash 2026-11-25 at the owner's request).** Most findings in this document were
first made on these, before the factory reset. Same size and layout as the clean dump.

| Dump | SHA-256 | What it was |
|---|---|---|
| 20261124-202151 | `a1e00eee…6268e62` | First dump, the owner's patches as found |
| 20261124-211449 | `6067597a…cc01afce82` | Six Utility settings changed (Device ID 5) to map the system block |
| 20261125-173005 | `82f07743…b7b6e09e` | BYPASS on, to confirm system byte 3 |

**What FACT INIT changed** (clean dump vs 20261125-173005): system byte 3 Bypass 01 → 00 (it had been switched on
for the test) and byte 5 LCD Contrast 15 → **8** (the factory value). Program Change Map unchanged (identity).
13 patches changed:

- The four damaged patches: **U10, U35, U53, U54** (now normal, see "Data health").
- Nine user-edited patches replaced by the factory originals: U1 LOVER → WIDE REVERB, U2 CELLO N ME → BELL REVERB,
  U3 See Tomorrow → CHORUS REVERB, U4 Shade of Blue → 3D FLANGE REV, U5 UNISON + CELLO → 3D PHASE REV,
  U6 DRAGONFLY ! → ROTARY OD, U46 TOD PHASER → NLR PHASER, U87 CZ101 LEAD → SPACE LEAD, U128 ECO SPIRIT → ROTARY & RSS.
  The edited versions existed only in the earlier dumps.

**Pre-reset references:** where this document cites U1, U2, U3, U5, U6, U46, U87 or U128 (for example the control
assigns on U1/U2, the Harmonist on U3/U5, the "leftover" slots), it describes the **pre-reset** patches. Those
findings still hold, but the clean dump and `docs/U*_decoded.txt` now show the factory patches in those slots.
The other 115 patches are identical before and after the reset.

## Message format (observed; checksum verified)

```
F0 41 dd 7A 12 a1 a2 a3 <data ...> cs F7
```

| Byte(s) | Value seen | Notes |
|---|---|---|
| `41` | 41 | Roland's standard MIDI manufacturer ID. |
| `dd` | 00 | Device byte = **MIDI DEVICE ID − 1**. Verified at two points: ID 1 → `00`, ID 5 → `04`. |
| `7A` | 7A | Model ID (observed in every message). |
| `12` | 12 | Command byte. Every message in a dump carries it. |
| `a1 a2 a3` | 3-byte, 7-bit address | `a3` is always 00 in a dump; each message is one 128-byte block. |
| data | 7-bit bytes | 128 bytes per full message; the last block of each patch has 76. |
| `cs` | | **(a1+a2+a3+Σdata+cs) mod 128 = 0**. Verified on **644/644** messages. |

### Address map (observed)

| Address | Size | Content | Confidence |
|---|---|---|---|
| `00 00 00` | 6 bytes | Utility settings: Pitch, Bypass Mode, Bypass (on/off), Param Help, Contrast, Rx PC (see "System block" below) | verified (5 of 6), Rx PC from the booklet |
| `00 01 00`, `00 02 00` | 128 + 128 | Program Change Map: 128 nibble pairs, 8-bit patch index (U-001…U-128 = 0–127, P-001…P-128 = 128–255, booklet Table 1) | verified for entry 1 (`00 00` ↔ display "MIDI# 1 > U-001"); identity map here |
| patch *n* (0–127), block *k* (0–4) | 4×128 + 76 | `a = n*0x10 + 4 + k` → address `(a>>7, a&0x7F, 00)`; U1 = `00 04 00…00 08 00`, U128 = `0F 74 00…0F 78 00` | verified (128 patches in order, names match) |
| `1F 7F 7F` | 1 byte `00` | End-of-dump marker (last message) | observed |

### System block `00 00 00` (mapped 2026-11-24)

Method: two full dumps with six Utility settings changed on the front panel in between, each to a value
that can't be confused with another.

| Setting | Dump 1 (202151, pre-reset) | Dump 2 (211449, pre-reset) |
|---|---|---|
| Standard Pitch | 440 Hz | 442 Hz |
| Bypass Mode | BYPASS | MUTE |
| Parameter Help | ON | OFF |
| LCD Contrast | 15 | 12 |
| MIDI Channel | 15 | 3 |
| MIDI Device ID | 1 | 5 |
| Omni | OFF | OFF (unchanged) |
| Rx PRG CHANGE | ON | ON (unchanged) |

| Byte | Dump 1 → 2 | Setting | Encoding | Confidence |
|---|---|---|---|---|
| 1 | 05 → 07 | Standard Pitch | `435 + v` Hz (435–445) | verified |
| 2 | 00 → 01 | Bypass Mode | 0 = BYPASS, 1 = MUTE | verified |
| 3 | 00 → 00 | **Bypass** (the current bypass state) | 0 = OFF, 1 = ON | **verified**: 01 in a third dump taken with BYPASS on (2026-11-25), matching booklet Table 1. Earlier guessed as Omni by elimination; that was wrong |
| 4 | 01 → 00 | Parameter Help | 1 = ON, 0 = OFF | verified |
| 5 | 0F → 0C | LCD Contrast | as shown | verified. The booklet says "1(0) – 15(14)", i.e. raw = shown − 1; the display says raw = shown |
| 6 | 01 → 01 | Rx PRG CHANGE | 0 = OFF, 1 = ON | booklet Table 1 |

**Switching BYPASS over MIDI (tested 2026-11-27, owner's OK).** One DT1 to the individual system area,
`F0 41 00 7A 12 40 00 02 01 3D F7` (ON) / `F0 41 00 7A 12 40 00 02 00 3E F7` (OFF). ON bypassed the unit (the
owner saw it); OFF undid it. RQ1 `F0 41 00 7A 11 00 00 00 00 00 06 7A F7` reads the six settings back (Bypass 0, then 1
after ON, then 0 after OFF). The reply is the six bytes at `00 00 00` followed by more system data at `00 01 00` and
`00 02 00` (128 bytes each, values 00 00 … 07 0F: apparently the program-change map). No reply to the DT1 itself.

**MIDI Channel, Device ID and Omni are not in the system block.** No byte took 3/2 (channel) or 5/4 (ID).
The Device ID appears only as the message header byte: `00` for ID 1 and `04` for ID 5, so **header = ID − 1**
(verified at two points). MIDI Channel doesn't appear anywhere in the dump. That means loading a
dump never changes the receiving unit's channel or ID.

Between the two dumps, all 128 patches and the Program Change Map were identical. Changing Utility settings
doesn't touch patch data.

**Editor rule:** don't send the `00 00 00` block unless the user explicitly asks to restore Utility
settings. It overwrites Pitch, Bypass Mode, the bypass on/off state, Parameter Help, Contrast and Rx PRG CHANGE.

## Patch data (588 nibbles per patch)

Each data byte holds one **nibble** (0–F). Text and 8-bit values take **2 nibbles, high first**.
Most parameters are **signed 16-bit words, 4 nibbles, most-significant first** (e.g. `0F 0F 0F 0F` = −1).
Offsets below are nibble offsets from the start of the patch's first block.

| Offset | Width | Field | Encoding | Confidence |
|---|---|---|---|---|
| 0x000 | 16 × 2 nib | Name | ASCII, space-padded | verified (names match factory table) |
| 0x020 | 2 nib | ? | 0 in 118 patches, 0x20 in 9 | unknown |
| 0x022 | 2 nib | Algorithm | 0–18 = A1…A9, B1…B9, C1 (manual order pp. 24-26) | **verified** on 9 factory patches |
| 0x024 | 5 words | Effector in units 1–5 | 0=EQ 1=DELAY 2=REVERB 3=MODULATION 4=RSS | **verified** on 9 factory patches |
| 0x038 | 3 × 5 words | Control assign 1–3 | Target, Min, Max, Source, Mode (see "Control assigns" below) | field order verified (U1); Target codes partly known |
| 0x074 | 15 words | Levels | OUT_L OUT_R Dirct MBalL MBalR M_OUT DBalL DBalR D_OUT RBalL RBalR R_OUT 3BalL 3BalR 3_OUT (pp. 17-18 order). Balances = (100 − v):v; Dirct 101 = "Thru"; others as shown | **verified (display, U8)** |
| 0x0B0 | 11 words | EQ | EqCtl LowFq LowGn Low_Q MidFq MidGn Mid_Q HigFq HigGn Hig_Q EQ_Gn (p. 27) | inferred |
| 0x0DC | 22 words | MODULATION | Ctl, Type, then up to 20 params | Type verified |
| 0x134 | 26 words | DELAY | Ctl, Type, then up to 24 params | Type verified |
| 0x19C | 18 words | REVERB | Ctl, Type, then up to 16 params | Type verified |
| 0x1E4 | 14 words | RSS | Ctl, Type, then up to 12 params | Type verified |
| 0x21C | 48 bytes (not nibble-packed) | Harmonist [TBL] user scale (pp. 31–32) | 4 rows (2V: Out[V1] Out[v1] Out[V2] Out[v2]; 4V: Out[V1]…[V4]) × 12 input notes C…B; **raw − 24 = semitones** (−Oct…+Oct = 12…36) | inferred (see "Harmonist" below) |

### Effect-type codes (verified against the factory Patch Name Table, p. 63)

The codes follow the order of the manual's p. 13 effector box.

| Effector | Codes |
|---|---|
| MODULATION | 0 Chors, 1 Flang, 2 Phase, 3 2V-HR, 4 2V-PS, 5 2BCho, 6 4V-HR, 7 4V-PS, 8 Rotry, 9 Space, **10 = C1 D+M** |
| DELAY | 0 Simple, 1 3Tap, 2 4Tap, 3 Stereo, 4 Quad, 5 Ducking, 6 BandPass, **7 = C1 D+M** |
| REVERB | 0 Room1, 1 Room2, 2 Room3, 3 Hall1, 4 Hall2, 5 Garage, 6 Plate, 7 NLR |
| RSS | 0 Paner, 1 Singl, 2 Dual, 3 Quad |

Codes checked directly against the table: Chors, Flang, 2V-HR, 2V-PS, 2BCho, Space; 4Tap, Stereo;
Room1, Hall1, Hall2, Garage; Paner, Dual, Quad. The rest are placed by the manual's ordering.
Codes 10/7 appear only in the five algorithm-C1 patches, where p. 26 merges Delay and Modulation into
"DELAY+MODULATION (4Tap, 4Voices P.Shifter)".

### Parameter order inside effect blocks

After `Ctl` and `Type`, parameters follow the manual's list order. Test: for each type, all slots past
the manual's last parameter must be zero in every patch of that type.

| Type | Patches | Manual params | Last non-zero slot | Result |
|---|---|---|---|---|
| Chors (p. 28) | 48 | 9 | 9 | OK |
| 2BCho (p. 28) | 8 | 13 | 13 | OK |
| 4Tap (p. 37) | 30 | 23 | 23 | OK |
| Stereo delay (p. 37) | 71 | 18 | 18 | OK |
| Room1 (p. 42) | 39 | 16 | 16 | OK |
| Room2 (p. 42) | 22 | 10 | 10 | OK |
| Hall1 (p. 42) | 12 | 10 | 10 | OK |
| Hall2 (p. 43) | 11 | 11 | 11 | OK |
| Garage (p. 43) | 9 | 11 | 11 | OK |
| NLR (p. 43) | 16 | 15 | 15 | OK |
| Paner (p. 45) | 37 | 5 | 5 | OK |
| Quad 3D (p. 46) | 18 | 12 | 12 | OK, but **memory order differs from the manual's listing** (see below; verified on U9) |
| Room3 (p. 42) | 6 | 11 | 16 | Extra values in U1, U6 only: `0 80 100 70 20`, which looks like leftover Room1 Gate settings |
| Plate (p. 43) | 9 | 13 | 16 | Extra values in U128 only (`50 70 20`), probably leftovers |
| Dual 3D (p. 46) | 69 | 6 | 7 | Extra value in U1 only (`28`), probably leftovers |
| Flanger (p. 29) | 15 | 11 | 11 | OK |
| 3Tap (p. 36) | 5 | 18 | 18 | OK |
| Quad delay (p. 38) | 3 | 18 | 18 | OK |
| Ducking (p. 38) | 2 | 23 | 18 | OK (no tempo-synced Ducking patch) |
| Band Pass (p. 39) | 4 | 24 | 24 | OK |
| Rotary (p. 34) | 8 | 20 | 20 | OK |
| 4V-PS (p. 33) | 1 | 19 | 17 | OK |
| 2V-HR (p. 31) | 6 | 10 (+1) | 11 | OK with one extra slot `TblSrc?` (see "Harmonist") |
| 4V-HR (p. 31) | 1 | 16 (+1) | 17 | OK with the same extra slot |
| Phaser (p. 30) | 19 | 7 | 13 | Extras in U1 only: leftovers |
| 2V-PS (p. 33) | 5 | 11 | 20 | Extras in U2 only: leftovers |
| Space Chorus (p. 35) | 8 | 2 | 20 | Extras in U87 only: leftovers |
| Simple delay (p. 36) | 4 | 10 | 17 | Extras in U5, U87 only: leftovers |

Every overflow beyond a manual list was in a user-edited patch (U1–U6, U87, U128, all pre-reset), and every factory patch stays
within its list. The unit apparently doesn't clear the unused slots when an effect type is changed, so an editor
should keep them as they are (round-trip them unchanged).

Ranges seen in the data fit the manual for each type, e.g. Flanger Resonance raw 12–200 (−100…100 as raw − 100;
named `Resnc±` in the decoder because the Phaser's Resonance is 0–100 as-is), LFO 0–4 (Tri Sin Exp Ofw1 Ofw2),
Gate Mode 0–2 (OFF E D+E); Rotary speeds in 1/100 Hz (HFast 500–1000 = 5.00–10.00 Hz); pitch-shifter Pitch
raw − 24 semitones and Fine raw − 50 (U78 "DETUNE CHORUS": 0 semitones with +10 −6 +8 +3 fine). 3Tap Dly-2/Dly-3/FbDly are
percentages of Dly-1 (p. 36). Band Pass Freq looks like a note number with C0 = 0 (U22: F1 F2 F3 F4 F5, octave-spaced).
None of these encodings has been read off the display yet.

The C1 DELAY+MODULATION effect has no parameter list in the manual (p. 26 shows only a diagram). Its lists were
read off the U96 display instead (see "C1 combined effect" below).

### Harmonist (inferred from patch names and scale tables)

- **Interval** = 14 + diatonic scale steps: 7 = −Oct, 12 = 3rd below, 14 = unison, 16 = 3rd above, 21 = +Oct
  (range 0–28 = ±2 octaves, p. 32). Evidence: U5 "UNISON + CELLO" = 14 / 7; U11 and U72 "OCT +1 & −1" = 21 / 7;
  U19 = 12 / 16 with scale tables that are exactly the diatonic 3rd below and above in C major.
- **Key** 0–11 = C…B; **Scale** 0 = Major, 1 = Minor.
- **Scale table** (tail): raw − 24 semitones. U72's table is ±12, U5's is 0 / −12, and U19's is the diatonic 3rds
  (C→E +4, D→F +3 …). It isn't always derived from the intervals: U91's table doesn't match its intervals,
  consistent with p. 32 saying the table only takes effect when the interval shows "USER".
- **`TblSrc?`** (slot after HrSrc): 0 in factory patches, and the patch's own number in user patches U3, U4, U5.
  Probably the patch whose user scale is in use (p. 31: "copy the User Scale for another Patch number").
  The display doesn't show it: on U5 the [TBL] screen reads only "[TBL] Edit". Still unknown.

**Verified on the U5 display (2026-11-24), 2V Harmonist, manual order:** Scale 0 = "Major", Key 4 = "E",
Invl1 14 = "Unison", Invl2 7 = "Oct" with a down arrow (−Oct), Lvl-1 80, Pan-1 50 → "50:50", Lvl-2 40,
Pan-2 55 → "45:55", Detct 0 = "Normal", HrSrc 0 = "Gnrl1". The other Detct/HrSrc codes (Lch, Rch / Gnrl2, Vocal)
follow the manual's list order but haven't been seen on the display.

**Verified on the U3 display (2026-11-24), 4V Harmonist, manual order:** Invl1 0 = two down arrows + "Oct" (−2 octaves,
the bottom of the range), Invl2 7 = one down arrow + "Oct", **Invl3 11 = "−4th"**, Invl4 21 = up arrow + "Oct".
Lvl 25 / 40 / 35 / 25, Pan 50 → "50:50" ×4, Detct 0 = "Normal", HrSrc 0 = "Gnrl1", then the "[TBL] Edit" screen.
So the display names intervals musically: k scale steps from unison shows as the interval |k| + 1 (−3 steps = "−4th"),
with Oct / 2Oct shown as arrows. Intervals between one and two octaves (raw 1–6, 22–27) haven't been seen; no
patch uses them. U3's own scale table matches its intervals voice by voice (−24, −12, diatonic 4th below, +12).

### Control assigns (U1 display, 2026-11-25)

U1's COMMON screens, in order: the algorithm ("B5", matching code 13), the unit assignment ("Unit1 [EQ]  Unit2 [MOD]
Unit3 [RSS] Unit4 [REV] Unit5 [DLY]", matching the stored 0, 3, 4, 2, 1), then for each of the 3 assigns:
`CnTrg`, `CnMin`, `CnMax`, `CnSrc`, `CnMod`. Stored in that same order, 5 words per assign.

| Assign | Raw Target / Min / Max / Source / Mode | Display |
|---|---|---|
| C1 | 28 / 0 / 199 / 9 / 0 | OUT_L / 0 / 199 / C#004 / Norml |
| C2 | 146 / 25 / 75 / 16 / 0 | Depth / 25 / 75 / C#011 / Norml |
| C3 | 239 / 0 / 1 / 89 / 0 | Bypass / off / on / C#084 / Norml |

U2 (2026-11-25): algorithm "B1" (code 9), units DLY REV RSS MOD EQ (stored 1, 2, 4, 3, 0), and

| Assign | Raw Target / Min / Max / Source / Mode | Display |
|---|---|---|
| C1 | 60 / 0 / 100 / 0 / 0 | D_OUT / 0 / 100 / ExPdl / Norml |
| C2 | 29 / 0 / 100 / −1 / 0 | OUT_R / 0 / 100 / … / Norml |
| C3 | 28 / 0 / 100 / −1 / 0 | OUT_L / 0 / 100 / … / Norml |

U120 "CTL TRIG PANNER" (2026-11-25), C1:

| Assign | Raw Target / Min / Max / Source / Mode | Display |
|---|---|---|
| C1 | 164 / 0 / 1 / 1 / 1 | Speed / SLOW / FAST / CtlSW / Toggl |

- **Source:** −1 = "…" (no controller), **0 = "ExPdl"** (U2), **1 = "CtlSW"** (U120). **MIDI CC = raw − 5**
  (9 → C#004, 16 → C#011, 89 → C#084). Codes 2–5 are presumably PtBnd, AfTch, Note#, Veloc in the manual's
  order (p. 19); no patch uses them.
- **Target** is an index into a list the manual doesn't give. Known: **28 = OUT_L, 29 = OUT_R, 60 = D_OUT,
  146 = Depth, 164 = Speed (the Rotary's SLOW/FAST switch), 239 = Bypass**. Every target code used by any patch
  is now mapped. **The full list is booklet Table 9** (240 codes, in `CTRL_TARGETS`).
  It isn't simply the parameter's position in the patch data (OUT_L is word 28 counted from nibble 4, but D_OUT
  would then be 36, not 60). **The full list is booklet Table 9** (240 codes, now `CTRL_TARGETS` in the decoder).
- **Min / Max** are in the target's own units: OUT_L 0–199, Depth 25–75, Bypass 0/1 = "off"/"on",
  Rotary Speed 0/1 = "SLOW"/"FAST".
- **Mode:** 0 = "Norml", 1 = "Toggl" (U120).

### Output levels (verified on the U8 display, 2026-11-24, all 15 fields, manual order pp. 17–18)

| Field | U8 raw → display | Encoding |
|---|---|---|
| OUT_L / OUT_R | 120 / 120 → "120" / "120" | as shown. Factory patches use up to 199 (U40–U44), so the range is wider than 0–100 |
| Dirct | 101 → "Thru" | 0–100 as shown (assumed); **101 = "Thru"** (analog direct out, p. 17) |
| MBalL/R, DBalL/R, RBalL/R, 3BalL/R | 50 → "50:50", 100 → "0:100" | (100 − v):v, like a pan |
| M_OUT, D_OUT, R_OUT, 3_OUT | 100 → "100" | as shown |

**U70 "MONO~STEREO 2" stores M_OUT = 570, and its display shows "100".** Every other M_OUT (35–100) displays as
stored, so the likely reading is an out-of-range stored value that the unit clamps to its maximum. That's one
observation, so it isn't proven. The tools flag any level outside its range (OUT_L/R 0–199, Dirct 0–101, others 0–100).

### Pitch Shifter (verified on the U78 display, 2026-11-24, 4V-PS, manual order)

| Field | Raw | Display | Encoding |
|---|---|---|---|
| Mode | 3 | "4" | 0-based over "1, 2, 3, 4, 5, Mono" (Mono = 5) |
| PCrm1–4 | 24 | "0" | raw − 24 semitones (±24) |
| Fine1–4 | 60 / 44 / 58 / 53 | +10 / −6 / +8 / +3 | raw − 50 |
| Lvl-1–4 | 80 | 80 | as shown |
| Pan-1–4 | 0 / 100 / 25 / 75 | 100:0 / 0:100 / 75:25 / 25:75 | (100 − v):v |
| Detct / PsSrc | 0 / 0 | "…" / "…" | see below |

Detect and PS Source show "…" at raw 0 on U78. **U2 "CELLO N ME" (2V-PS, Mode = Mono) settles it:** Mode 5 = "Mono",
PsDetct 0 = "Normal", PsSrc 1 = "Gnrl2". These are the same codes as the Harmonist (Detect: Norml/Lch/Rch;
Source: Gnrl1/Gnrl2/Vocal). In any mode other than Mono the display shows "…" whatever is stored (p. 34: they
only apply in Mono). U2 also confirms PCrm1 12 → "−12", Fine1 40 → "−10", PCrm2 24 → "0", Fine2 50 → "0",
Lvl 86 / 54, Pan 100:0 / 0:100. The decoder uses its own names here (`PsMode`, `PsDetct`, `PsSrc`).

### Rotary (verified on the U40 display, 2026-11-24, all 20 fields, manual order)

Speed 0 = "SLOW". HFast / RFast / HSlow / RSlow are stored in 1/100 Hz (667 / 797 / 75 / 91 → "6.67" / "7.97" /
"0.75" / "0.91"). H-Ris 95, R-Ris 100, H-Fal 45, R-Fal 100 are stored as shown. **R:H is stored like a pan:**
55 → "45:55". Mic Mode 0 = "OfMic" (named `MicMode` in the decoder). H-Dpt 52, R-Dpt 26, H-Trm 42, R-Trm 25,
Difsn 30 are stored as shown. OD-SW 1 = "ON". Gain 10, Drive 5, OD-Lv 40 are stored as shown.

### Stereo Chorus (verified on the U47 display, 2026-11-24, manual order)

Rate 50, Depth 12 are stored as shown. CH-PD 0 → "0.0" (raw ÷ 10 ms, confirmed on U125: raw 0–500 seen = 0.0–50.0 ms, the
manual's range). LFO 0 = "Tri". Phase 90 → "90". XMix 20 → "20". MPanL/R 30 / 70 →
"70:30" / "30:70". Input wasn't re-read on U47; it's assumed to work like the Flanger's (1 = "Stero").

### C1 combined effect (read off the U96 display, 2026-11-24; the manual has no list)

In algorithm C1 the Modulation block holds type **10**, which the display calls **"4V-PS"**, and the Delay block holds
type **7**, which the display calls **"4 TAP"**. Both use different codes from the normal 4V-PS (7) and 4Tap (2) and
shorter lists:

| Block | Parameters (stored order = display order) | U96 raw → display |
|---|---|---|
| MODULATION (17) | PsMode, PCrm1, Fine1, PCrm2, Fine2, PCrm3, Fine3, PCrm4, Fine4, Lvl-1, Pan-1, Lvl-2, Pan-2, Lvl-3, Pan-3, Lvl-4, Pan-4 (no Detct/PsSrc) | Mode 2 → "3"; PCrm 24/24/24/12 → 0/0/0/−12; Fine 71/59/46/51 → +21/+9/−4/+1; Lvl 90/80/70/40; Pan 0/100/20/80 → 100:0 / 0:100 / 80:20 / 20:80 |
| DELAY (13) | Dly-1, Dly-2, Dly-3, Dly-4, FbDly, FbLvl, Tempo, TpSrc, Note1, Note2, Note3, Note4, NoteF (no levels/pans; those are in the Modulation part) | 5000/4100/2200/460 → 500/410/220/46.0 ms; FbDly 143 → 14.3; FbLvl 1 → −99; Tempo 120; TpSrc 0 → "…"; Notes 0 → "…" |

All five C1 patches (U17, U18, U45, U96, U98) fit these 17- and 13-slot lists with nothing past them. Names fit too:
U17 "FALLIN DOWN" has pitches −1…−4 and U18 "RISE UP" +2…+8.

**U17 display (2026-11-24):** Dly 125 / 250 / 375 / 500, **FbDly raw 0 = "PsOut"** (feedback taken from the pitch-shifter
output; p. 26's diagram labels this switch "FbDly : PsOut"), FbLvl 185 → "85", Tempo 120, TpSrc 1 = "Manu", and
**Note1–4 raw 2 / 5 / 7 / 8 = 1/4 (16th-note symbol) / 1/2 (8th) / 3/4 (dotted 8th) / 1.0 (quarter)**, NoteF 0 = "…".

**Note codes (ascending; p. 41 lists them descending):**

| Raw | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 |
|---|---|---|---|---|---|---|---|---|---|
| Display | … | ? | 1/4 | 1/3? | 3/8? | 1/2 | 2/3? | 3/4 | 1.0 |
| Status | verified | unknown | verified | inferred | inferred | verified | inferred | verified | verified |

Raw 1 doesn't match any value in the manual's note list. The Stereo-delay slots 17/18 hold 8 on U26 and U119, yet
their displayed Notes differ (3/4 and 1.0 on U26; 1.0 and 1/2 on U119), so for the Stereo delay those slots can't
simply be NoteL/NoteR with these codes. That remains open.

**Tempo sync in C1 (U45 display, 2026-11-24):** U45 stores Dly 39.4 / 30.0 / 46.7 / 53.2 ms and FbDly 52.2 ms, but has
TpSrc = Manu, Tempo 120 and all five Notes raw 2. The display shows **Notes "1/4" and every delay time as "125"**
(1/4 of a 500 ms beat). So when a tempo source is set, **the unit uses Tempo × Note and ignores the stored delay
times**. The stored values are just left over (p. 39: "Manu: The delay times set with Tempo and note are used").
A Note of "…" keeps the stored time (U17: NoteF "…", FbDly shows PsOut). The decoder adds an
"effective times (Tempo x Note)" row for C1 patches with a tempo source. The other delay types with Note fields
(Simple, 3Tap, 4Tap, Ducking) probably behave the same. U118 (3Tap, TpSrc CtlSW, Tempo 94, Note1 "1.0") is
consistent with that but doesn't prove it: its stored Dly-1 is already 638.0 ms, which is one beat at 94 BPM
(60000 / 94 = 638.3), and the display shows "638".

### Space Chorus (verified on the U12 display, 2026-11-24)

Input 1 = "Stero". Mode 5 = "2+4", so the Mode list follows the manual's order 1, 2, 3, 4, 1+4, 2+4, 3+4 (0–6; named
`SpMode` in the decoder). With this, every standard Modulation type has been checked on the display.

### Phaser (verified on the U25 display, 2026-11-24, all 7 fields, manual order)

Input 1 = "Stero". Mode 0 = "4Stag" (named `PhMode` in the decoder; 1 = "8Stag" assumed). Rate 20, Depth 32,
Manu 8 are stored as shown. **Resonance 100 → "100"**: the Phaser's Resonance (0–100) is stored as shown, unlike the
Flanger's (raw − 100). Phase 90 → "90".

### Stereo 2-band Chorus (verified on the U125 display, 2026-11-24, all 13 fields, manual order)

Input 1 = "Stero". Lo-Rt 56, Lo-Dp 45, Hi-Rt 8, Hi-Dp 51 are stored as shown. **Pre-delay = raw ÷ 10 ms**: Lo-PD/Hi-PD
200 → "20.0" (this also settles the Chorus CH-PD scale). LoLFO 0 = "Tri", HiLFO 1 = "Sin". Lo-Ph/Hi-Ph 0 → "0".
**Xover uses the shared frequency scale**: 27 → "100" (computed 99 Hz). MxLev 100 → "0:100" (pan-style).

### Flanger (verified on the U13 display, 2026-11-24, all 11 fields, manual order)

Input 1 = "Stereo". Rate 14, Depth 70, Manu 84 are stored as shown. **Resonance is raw − 100**: 150 → "50" (the
manual's range is −100…100; raw 150 can't be the value itself). LFO 3 = "Ofw1", which confirms the order
Tri, Sin, Exp, Ofw1, Ofw2. Phase 90 → "90". Gate Mode 0 = "OFF". MGtSp 20, MGtRt 20, MGtWd 50 are stored as shown.

### Band Pass delay (verified on the U22 display, 2026-11-24, all 24 fields, manual order)

Dly-1…5 = raw ÷ 10 ms (800 → "80.0" … 4000 → "400"). FbLvl = raw − 100 (120 → "20"). D_Lv1…5 are stored as shown.
DPan1…5 = (100 − v):v. **Freq1…5 = note number with C0 = 0**: 17 → "F(1)", 29 → "F(2)" … 65 → "F(5)". With
Parameter Help OFF the unit reportedly shows Hz instead (p. 40); not checked. FlMix 100 → "0:100".
**Q_1_2 / Q_345: a label table, raw 0–9.** Confirmed: raw 6 → "8.0" (U117), 8 → "16.0" (U22), 9 → "24.0" (U48).
Raw 9 isn't 2^4.5 = 22.6, so the unit shows labels from a table rather than computing a formula. The lower
entries probably follow the same halving pattern (0 → 1.0 … 4 → 4.0, 5 → 5.6?, 7 → 11?) but aren't confirmed,
and no patch uses raw 0–5 or 7. FlMix also matched on U117 (50 → "50:50") and U48 (80 → "20:80").

**Quad 3D order (verified on the U9 display, 2026-11-24).** The manual lists Azmt1, Elev1, RsLv1, Azmt2, … per position.
Across 18 Quad patches, slots 1–8 instead alternate azimuth (0–60) and elevation (0–6), and slots 9–12 hold
levels (60–100). So the stored order is **Azmt1 Elev1 Azmt2 Elev2 Azmt3 Elev3 Azmt4 Elev4 RsLv1 RsLv2 RsLv3 RsLv4**.
The U9 display matched all 12 values decoded in this order: L72 +18 R72 +18 L84 +18 R84 +18 / 60 60 80 80.
Memory order and manual order can differ. Don't assume manual order elsewhere until a type has been
checked on the display.

All effect types in the manual are now transcribed (pp. 27–46), and the C1 lists were read off the display.
No slot decodes as `param N` any more.

### Value encodings

Confirmed on the unit's display (U8, U9, U70, U26; 2026-11-24):

| Encoding | Evidence |
|---|---|
| On/off: 0 = OFF, 1 = ON | U8 Ctl fields 0,0,0,1,0; only the REVERB button is lit |
| Reverb time: `v / 100` s | 300 → display "3.0" |
| Reverb PrDly, RSize, Dnsty, ERLvl, RlDns: stored as shown | 79, 8, 12, 11, 99 match the display exactly |
| Damp gain: `(v − 48) / 2` dB from raw 24 up; below that `v − 36` dB (booklet Table 12; U14/U121/U122 22 → "−14.0", U95 17 → "−19.0" on the display) | LoDmp/HiDmp 47 → "−0.5" |
| **Frequency: `1000 × 2^((v − 67) / 12)` Hz** (one semitone per step) | 37 → "177", 103 → "8,000", 114 → "15.1k" |
| RSS azimuth: `(v − 30) × 6`°, positive = R, negative = L (range 0–60 = L180…R180) | U8 45 → "R90", 15 → "L90"; U9 18 → "L72", 42 → "R72", 16 → "L84", 44 → "R84" |
| RSS elevation: `(v − 3) × 18`° (range 0–6 = −54…+54) | U8 3 → "0"; U9 4 → "+18" |
| RSS levels stored as shown | U8 100 / 100; U9 60 / 60 / 80 / 80 |
| EQ order (p. 27 manual order) and EqCtl | U70: all 11 EQ fields match |
| EQ gain: `(v − 48) / 2` dB | U70 48 → "0", 31 → "−8.5", 68 → "+10", 54 → "+3.0" |
| EQ Q: `v / 10`; raw 2 = "Shelv" (Low/High only) | U70 3 → "0.3", 10 → "1", 100 → "10.0"; U8 Low_Q 2 → "SHELV" |
| EQ frequencies use the shared frequency scale | U70 39 → "200", 67 → "1000", 114 → "15.1K" |
| Dual 3D order: Azmt1 Azmt2 Elev1 Elev2 RsLv1 RsLv2 (manual order) | U8 |
| Quad 3D order: Azmt1 Elev1 … Azmt4 Elev4 RsLv1–4 (**not** manual order) | U9 |
| Stereo delay order: slots 1–16 = Dly-L … TpSrc in manual order (p. 37) | U26: all 16 match |
| Delay time: `v / 10` ms | U26 3750 → "375", 5000 → "500" |
| Delay feedback / cross-feedback: `v − 100` | U26 56 → "−44", 60 → "−40", 100 → "0" |
| Delay level as shown; pan `v` → "(100−v):(v)" | U26 50 / 50; 0 → "100:0", 100 → "0:100" |
| Delay damp: shared frequency scale; gain as the damp gain above | U26 89 → "3.56K"; 43 → "−2.5", 44 → "−2.0" |
| Tempo: BPM as-is; TpSrc 0 = "…", 1 = "Manu", **2 = "CtlSW", 3 = "MIDI"** | U26 120, 1 → "Manual"; U19/U20 0 → "…"; U118 94, 2 → "CtlSW"; U119 100, 3 → "MIDI" |
| Third check of all Stereo-delay fields | U119: 5980/2990 → "598"/"299", XF 63/67 → "−37"/"−33", DpFq 103 → "8.00K", DpGn 48 → "0.0"; all match |
| Second check of all 18 Stereo-delay fields | U19/U20 (identical delay settings): 1310/1820 → "131"/"182", XF 132 → "32", DpFq 84 → "2.67K", DpGn 43/45 → "−2.5"/"−1.5"; all match |

**Stereo delay slots 17–18 are not the Note settings.** U26 stores 8 / 8 there, yet its display shows
NoteL "3/4" and NoteR "1.0". Those equal delay time ÷ beat length (375 ms and 500 ms at 120 BPM, 500 ms per beat),
so the displayed Note may be computed from the delay time. Hypothesis only; U119 (598.0 / 299.0 ms at 100 BPM,
slots also 8 / 8) is the next test. Only U26, U51 (1 / 1) and U119 (8 / 8) have non-zero values in these slots.
On U19/U20 the slots are 0 / 0 and both Notes show "…".
U119 (slots 8 / 8, 100 BPM = 600 ms per beat): NoteL "1.0" (598 ms ≈ 1.0 beat), NoteR "1/2" (299 ms ≈ 0.5 beat).

| Patch | TpSrc | Slots 17/18 | Delay L / R | Beats (time ÷ beat) | Displayed NoteL / NoteR |
|---|---|---|---|---|---|
| U26 | Manu | 8 / 8 | 375 / 500 ms @120 | 0.75 / 1.00 | 3/4 / 1.0 |
| U119 | MIDI | 8 / 8 | 598 / 299 ms @100 | 0.997 / 0.498 | 1.0 / 1/2 |
| U19 | … | 0 / 0 | 131 / 182 ms @120 | 0.26 / 0.36 | … / … |

Settled 2026-11-25 with the booklet and U51: slots 17/18 are NoteL/NoteR (booklet p. 8, Table 16 codes).
With TpSrc "…" the display shows the stored code (U51: 1 / 1 → "<" + 16th note; U19: 0 / 0 → "…"). With a tempo
source (U26 Manu, U119 MIDI) it shows the delay time ÷ beat instead, rounded to a note value, and the stored 8 / 8
isn't what appears. Why the unit does that is still unknown, so an editor should keep slots 17/18 unchanged.

| Patch | TpSrc | Stored NoteL / NoteR | Displayed |
|---|---|---|---|
| U51 | … | 1 / 1 | "<" + 16th note / same |

Every Dual, Panner and Quad azimuth field (and Panner Start) across all 128 patches stays within 0–60,
and every elevation field within 0–6.

The frequency formula also lands on every range endpoint printed in the manual:
39 = 198 Hz ("200"), 43 = 250 Hz, 15 = 50 Hz, 79 = 2.0k, 91 = 4.00k, 115 = 16.0k, 119 = 20.1k.
Across all 128 patches, the EQ HigFq field (2.0k–20.1k per p. 27) holds exactly 79–119.
**The unit shows frequency labels from a table, not a rounded formula.** Raw 78 shows "1.88K" though the formula
gives 1887.7 Hz, and 119 shows "20.1k" (formula 20.16k). An editor should use this table. Labels read off the
display so far (`FREQ_LABELS` in `tools/sx700.py`; anything else decodes as "≈" + the formula):

| Raw | 15 | 23 | 27 | 37 | 39 | 55 | 67 | 78 | 79 | 84 | 89 | 91 | 95 | 103 | 106 | 107 | 111 | 114 | 119 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Display | 50 | 80 | 100 | 177 | 200 | 500 | 1000 | 1.88K | 2.00K | 2.67K | 3.56K | 4.00K | 5.04K | 8.00K | 9.51K | 10.1K | 12.7K | 15.1K | 20.1K |

Fields using this scale: LowFq MidFq HigFq LoDFq HiDFq HiCut DpFqL DpFqR HDpFq LDpFq Xover.

**Delay times are stored in 0.1 ms and displayed with one decimal below 100 ms ("46.0", "80.0") and whole ms from
100 up ("125", "500")**. No stored value at or above 100 ms has a tenths digit, so the step there is 1 ms.

Still open:

- ~~TpSrc raw 2~~ = "CtlSW" (U118). What Stereo-delay slots 17–18 hold.
- ~~Levels above 100~~ Settled on U8 (see "Output levels" above). U70's M_OUT = 570 displays as "100".

### Delay, reverb and 3D Panner types (second round, 2026-11-24)

Every value matched the decoder unless noted.

| Patch | Types read | New facts |
|---|---|---|
| U11 4TAP DELAY | 4Tap delay, Hall1, 3D Panner | Delay display format (see above). HiCut 119 = "20.1K". Panner Speed 7 = "7", **Dir 5 = "CW"**, Start 30 = "0", Elev 3 = "0", **Trig 0 = "…"** |
| U21 SPIRAL | 3Tap delay, NLR | **3Tap Dly-2 / Dly-3 / FbDly are % of Dly-1** (33 → "33%"). NLR<> 2 = "L<-R"?, Ratio 80 → "80%", FbLvl 144 → "44", HiCut 106 = "9.51K" |
| U50 RICH REFLECTION | Quad delay, Room2 | HDpFq 78 = "1.88K" (label table, see above). LoDFq 23 = "80". HiCut 111 = "12.7K" |
| U63 DUCKING REVERB | Ducking delay, Room3 | DckMd 1 = "ON" |
| U116 SIMPLE DLY~REV | Simple delay, Room1 | **Room1 RSize is in 0.1 m** (320 → "32.0"; range 5.6–32.6 m), unlike the other types' 1–10. **GtMod 0 = "Thru"** |
| U15 GARAGE | Garage | Type shows "GARGE". LoDFq 15 = "50", HiCut 107 = "10.1K" |
| U29 METAL GARAGE | Plate | **Plate type 3 → "3"** (stored as shown, 1–4). HiDFq 91 = "4.00K" |

With these, every effect type used by any of the 128 patches has been read on the display. Single 3D is the only type
no patch uses. Panner (U11, U120): **Dir 5 = "CW", 8 = "CCW 2"** (with a space), which fits the symmetric list
CW 5…CW 1, CW, CCW, CCW 1…CCW 5; the other Dir codes are assumed from it. **Trig 0 = "…", 1 = "CtlSW"**; no patch
uses any other Trig code.

## Worked example: U8 "LARGE HALL #1"

Full decode: `docs/U8_LARGE_HALL_1_decoded.txt` (made by `tools/decode_patch.py`).
The manual's factory table (p. 63) shows 008 LARGE HALL #1 as
EQ → Chors → Stero → Hall2 → Dual in series. The dump agrees: algorithm 0 = **A1** (series);
units EQ, MODULATION, DELAY, REVERB, RSS; types Chors / Stereo / Hall2 / Dual. Highlights:

| Parameter | Raw | Reading |
|---|---|---|
| Algorithm | 0 | A1 |
| EqCtl / MdCtl / DlCtl / RvCtl / RsCtl | 0 / 0 / 0 / **1** / 0 | only Reverb ON (**confirmed**: only REVERB lit) |
| Hall2 RevTm / PrDly / RSize / Dnsty / ERLvl / RlDns | 300 / 79 / 8 / 12 / 11 / 99 | 3.00 s / 79 ms / 8 / 12 / 11 / 99 (**confirmed**) |
| Hall2 LoDFq / LoDmp / HiDFq / HiDmp / HiCut | 37 / 47 / 103 / 47 / 114 | 177 Hz / −0.5 dB / 8.00 kHz / −0.5 dB / 15.1 kHz (**confirmed**) |
| Dual 3D Azmt1 / Azmt2 / Elev1 / Elev2 / RsLv1 / RsLv2 | 45 / 15 / 3 / 3 / 100 / 100 | R90 / L90 / 0 / 0 / 100 / 100 (**confirmed**) |
| EQ LowFq / MidFq / HigFq / Low_Q / Mid_Q | 39 / 67 / 91 / 2 / 10 | 200 / 1.00 kHz / 4.00 kHz / Shelv / 1.0 (Shelv confirmed on U8; scales on U70) |
| Chorus Rate / Depth / Phase | 50 / 50 / 90 | 90° |
| Delay L / R | 2000 / 2500 | 200.0 / 250.0 ms |
| Delay pans | 0 / 100 | hard L / hard R |
| Delay Tempo | 120 | 120 BPM |
| Levels OUT_L / OUT_R / Dirct | 120 / 120 / 101 | 120 / 120 / **Thru** (**confirmed**; all 15 level fields match) |

## Unit behaviour observed on the front panel

- **Changing an effect type in an edit loads that type's default values** (2026-11-24, one observation). On U47 the
  Mod Type was switched away from Chorus and back without WRITE. The display then showed Rate 50, Depth 50, CH-PD 0.0,
  Tri, Phase 0, XMix 0, Pan 100:0 / 0:100. U47 stores 50 / 12 / 0 / Tri / 90 / 20 / 70:30 / 30:70, and six
  factory patches (U77, U103, U109, U111, U113, U114) store exactly the values shown, so those are the Chorus defaults.
  An editor that changes a type should therefore expect the unit to reset that effector's parameters.
  (Slots past the new type's list are not cleared; see the leftovers in U1–U6, U87, U128.)
- To see a patch's stored values again after an edit: select another patch, press NUMBER, then at "Change OK?"
  press NUMBER again to discard the edit (p. 21), and return to the patch.

## Data health of this unit

**After FACT INIT (2026-11-25), the four damaged patches are normal.** Clean-dump decodes are in `docs/`.

| Patch | Before the reset | Now |
|---|---|---|
| U10 | " PHASE CHO…": name, algorithm and units were garbage (garbled on the display too) | " PHASE CHORUS", B1, sensible units, controls and levels (OUT_L/R 100, M_OUT 50) |
| U35 BATHROOM | Modulation type = −1082 | Chorus; Dly-4 34.2 ms, FbDly 18.7 ms |
| U53 LIVE HOUSE | Impossible words at 0x1C0–0x1E4 (RSS on/off = −664) | Room1 damps, HiDFq 17.9k, HiCut 20.1k, gate in range, RSS on |
| U54 FLYING BIRD | Impossible words at 0x18C–0x1B8 (Reverb type = 18626) | Reverb on, Plate |

**Factory quirks that survive a reset** (so they're BOSS's data, not damage):

| Patch | Finding |
|---|---|
| U70 MONO~STEREO 2 | M_OUT = 570 (range 0–100); the display shows "100", so the unit clamps it |
| U46 NLR PHASER | NLR EnvL2 = 760 (booklet range 0–100); not yet looked at on the display |
| U118 TEMPO DLY·CtlSW | One byte 0xA5 in the name, an LCD glyph |

Every message in the clean dump passed its checksum. The damage was most likely memory corruption (the manual,
p. 65, mentions a lithium backup battery); the reset rewrote those patches.

## Open questions to settle next

1. ~~Lit buttons on U8~~ Done 2026-11-24: on/off confirmed. Hall2 order, time, damp and frequency scales confirmed.
2. ~~MIDI DEVICE ID~~ ~~System block~~ Done: header = ID − 1 (IDs 1 and 5); system block mapped by a two-dump
   comparison. Byte 3 is the bypass on/off state and byte 6 Rx PRG CHANGE (booklet Table 1).
3. ~~Dual 3D azimuth/elevation~~ ~~EQ (U70, U8 Shelv)~~ ~~Stereo delay (U26, U19, U119)~~ Done. Still to read off
   the display: delay Note slots 17/18 (raw 8 vs 1 vs 0). (~~U70 M_OUT~~ reads "100".)
4. ~~Quad 3D order~~ Done on U9: all 12 values match; elevation step of 18° confirmed. Decode in
   `docs/U9_LARGE_HALL_2_decoded.txt`.
5. ~~Transcribe remaining effect pages~~ ~~Display-check every effect type~~ Done 2026-11-24: every type used by
   any patch (all Modulation incl. C1, all Delay incl. C1, all Reverb, Panner/Dual/Quad 3D) matches the display.
   Single 3D isn't used by any patch.
6. ~~Control assigns on U1, U2, U120~~ ~~Panner Dir 8 / Trig 1~~ Done 2026-11-25: every target, source and mode
   code used by any patch matches the display. The full Target list is booklet Table 9.
   ~~U118 TpSrc raw 2~~ = "CtlSW". The 3Tap type name shows as "3 Tap".
7. ~~Get the "MIDI Implementation" booklet~~ Read 2026-11-25 (see "MIDI Implementation booklet").
8. ~~RQ1 for one patch~~ Done 2026-11-25: U118 came back identical to the dump; a 587 request returns all 588 bytes.
   ~~Stereo-delay NoteL/NoteR~~ Settled with U51.

## Tools (listen/parse only, except `rq1_request.py` (one RQ1) and `live_edit.py` (one temporary-area DT1))

```
.venv/bin/python tools/list_ports.py
.venv/bin/python tools/capture_dump.py            # then start the dump on the SX-700
.venv/bin/python tools/validate_dump.py backups/<file>.syx
.venv/bin/python tools/decode_patch.py backups/<file>.syx U8 [--all]
.venv/bin/python tools/rq1_request.py --patch 118                 # dry run: prints the RQ1 bytes only
.venv/bin/python tools/live_edit.py --offset 0x1A4 --value 300     # dry run: prints one temporary-area DT1
.venv/bin/python tools/compare_reply.py <reply>.syx <dump>.syx U118
```
