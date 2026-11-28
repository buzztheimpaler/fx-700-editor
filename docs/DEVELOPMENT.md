# SX-700 Editor (groundwork)

Groundwork for a Mac editor (later an Audio Unit for Logic Pro) for the BOSS SX-700.
Nothing has ever been stored on the SX-700. Messages sent so far (all with the owner's OK, logged in `logs/sent_messages.jsonl` from Stage 1 on): one RQ1 data request and two live edits to the temporary patch (2026-11-25).

## What's here

| Path | What it is |
|---|---|
| `backups/` | **`SX-700_bulk_20261125-174752_…_post-factory-reset-clean.syx`**: the clean backup (SYSTEM + U1–U128) taken right after FACT INIT, read-only with manifest. Also the U118 RQ1 reply. `not-sx700/` holds the MIDI interface's own SysEx, which isn't SX-700 data |
| `docs/SX-700_sysex_layout.md` | The SysEx/data layout, with how each field is known (manual / verified on the display / inferred / unknown) |
| `docs/Stage4_Logic_plugin_research.md` | How a Logic plugin can reach the SX-700: findings, catches, routes and the proposal |
| `docs/U*_decoded.txt` | Decodes from the clean dump of the patches checked on the display (U1–U5 now show the factory patches) |
| `editor/Plugin/` | The Logic plugin (AUv3): `./build_editor.sh` builds and registers `build/SX-700 Editor Plugin.app` (Audio Units > SX-700 Editor > SX-700 Editor). `./build.sh` builds the earlier SX-700 Test plugin |
| `editor/Sources/SX700EditorUI/` | The editor window and model, shared by the standalone app and the plugin |
| `editor/` | **The Mac editor** (Swift package): `SX700Kit` (SysEx, patch model, parameter tables; to be shared with the Logic plugin) and the `SX700Editor` SwiftUI app. See "Editor app" below |
| `tools/export_golden.py` | Exports the Python decoder's readings as JSON, so the Swift port can be tested against them |
| `tools/list_ports.py` | Lists MIDI ports. The SX-700's dump arrives on the MIDI interface's port |
| `tools/capture_dump.py` | Listen-only capture: run it, then start Bulk Dump on the SX-700 front panel |
| `tools/sx700.py` | Parser and decoder library |
| `tools/validate_dump.py` | Checks a dump (checksums, layout, damaged patches, Utility settings) |
| `Reference/` | The BOSS *SX-700 MIDI Implementation* booklet (1996) |
| `tools/rq1_request.py` | Sends ONE RQ1 data request for a user patch (dry run unless given `--send` and the exact bytes) and saves the reply |
| `tools/select_patch.py` | Sends ONE patch-select message (dry run unless given `--send` and the exact bytes) |
| `tools/store_patch.py` | Writes ONE patch into ONE User slot (5 DT1 + End Of Bulk). Dry run writes the bytes to `logs/` for review; sending needs the SHA-256 of those bytes |
| `tools/live_edit.py` | Sends ONE live edit (DT1) to the temporary patch, the sound now playing (dry run unless given `--send` and the exact bytes). Can't address stored patches |
| `logs/sent_messages.jsonl` | Every message `live_edit.py` has sent |
| `tools/compare_reply.py` | Compares an RQ1 reply with the same patch in a bulk dump |
| `tools/decode_patch.py` | `decode_patch.py backups/<file>.syx U8` prints one patch with readable values |

## Setup

```
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
```

## Editor app (Stage 2)

Needs only the Command Line Tools (Swift 6.1); full Xcode isn't required until the Logic plugin.

```
cd editor
swift test                 # SX700Kit tests: booklet examples, send guard, clean dump, all 128 patches vs Python
swift run SX700Editor      # opens the app
```

- **Ports:** pick MIDI In and Out (defaults to the MIDI interface's port both ways).
- **Send to SX-700** is **off** at launch: every message is built and shown in the log but not transmitted.
- **Read current patch** sends one RQ1 for the temporary area (`20 00 00`), the patch now playing. **Read U*n***
  reads a stored patch. **Open dump file** browses a `.syx` offline (read only).
- **Sections** (collapsible; `--sections DELAY,EQ` opens only those): output levels, EQ, modulation (all 11
  types), delay (all 8 types), reverb (all 8 types) and RSS (all 4 types), with the unit's labels. Each effect's
  on/off and every parameter can be edited; changing an effect's type isn't supported yet.
- **Live edits** go only to the temporary area (`60 xx xx`), at most one message per 20 ms (the newest value of
  each control wins), and only when the controls show the patch read with "Read current patch".
- **Never stores anything.** `SX700Kit` has no builder for stored-patch writes, and every outgoing message must
  pass `Messages.isAllowedToSend` (an RQ1, or a DT1 into `60 xx xx`). Sent messages are logged to
  `~/Library/Logs/SX700Editor/sent_messages.jsonl`.

## Where we left off (2026-11-27)

**Public release (2026-11-28):** GitHub repo `buzztheimpaler/fx-700-editor`, **public since 2026-11-28**;
Release v0.1.0 with `FX-700-Editor-0.1.0.dmg` (Apple Silicon, ad hoc signed, built by
`editor/release/make_release.sh 0.1.0`). History was rewritten to drop backups/, logs/, Reference/ (the Roland PDF),
docs/display-reference/ and docs/screenshots/; the old history is `backups/git-history-before-public-20261128.bundle`.
App and plugin are now named FX-700 Editor (bundle IDs and AU codes unchanged). Push with
`git -c 'credential.helper=!gh auth git-credential' push`.

**Plugin window at 50% (2026-11-28, the owner's note; plugin rebuilt, auval passes):** on Harmonist patches the page was cut off
on both sides below about 86%: the Scale Table (about 1050 points wide) held the page wider than the window. The table
now scrolls sideways on its own. The scale-down below 760 x 560 is now AppKit's (ScaledEditorView, bounds larger
than the frame) instead of SwiftUI's scaleEffect. Checked in the app after live resizes (`--resize-to WxH`).

**Start of next session, in order:**
1. **Try Logic automation in Logic** (built and registered 2026-11-28, auval passes with 16 parameters; nothing
   tried in Logic yet). Open the plugin window once per session (the editor is created with the window, so
   automation does nothing until it has been opened). Check, in SEND:
   - the plugin's automation list in Logic: BYPASS, EQ / Modulation / Delay / Reverb / RSS On, Output Level L / R,
     Auto 1-8;
   - assign Auto 1 (UTILITY > "Logic automation: Auto 1-8", or right-click a setting), draw automation for it and
     for an on/off, play: the unit should follow; in READ nothing is sent;
   - Latch or Touch: move a control in the plugin while playing; Logic should record it;
   - values shown in Logic (e.g. "Reverb Time: 3.00 s"; "(not in this patch)" when the effect type lacks it).
   - **Rebuilt, auval passes (2026-11-28, from the owner's offline check):** the Auto 1-8 menus list the settings the patch
     shown has first and mark the rest "(not in this patch)" (Delay Time exists only in the Single delay type; U001
     uses the L/R delay); with a dump file shown, the knob push, a typed number and a drag show that User patch from
     the file instead of trying to select it on the unit (READ on the rocker goes back to the unit).
   - **Rebuilt, auval passes (2026-11-28, the owner's second offline check: recording works, the patch switch updates Logic):**
     Logic kept old value text ("(not in this patch)") after a dump was opened or a slot assigned until the parameter
     was picked again. The plugin now tells Logic all values changed (`allParameterValues`) whenever what a parameter
     controls changes, and gives the new settings before the new values. Logic's lane labels redrawing only once its
     main window is in front looks like Logic's own redraw. **Checked by the owner:** changing what Auto 2 is assigned to redraws Logic's lane labels at once.
   - **Rebuilt, auval passes (2026-11-28, the owner's third check):** a project just reopened has no patch shown until the unit
     is read (projects keep settings only), so every Auto lane said "(not in this patch)". With no patch shown, the
     value text now uses the assigned setting as the first effect type that has it ("Delay Time L: 350 ms"); once a
     patch is shown it follows that patch as before. 38 tests.
   - **Rebuilt, auval passes (2026-11-28, the owner's note):** below about 66% (760 x 560) Logic's plugin window cut the editor
     off. Smaller windows now show the whole editor scaled down (checked in the app at 575 x 410); the Control rows'
     "from" no longer wraps. App testing option `--window-height N` added.
   - **Rebuilt, auval passes (2026-11-28, the owner's note):** before anything is shown (the display says FX-700 Editor),
     clicking or dragging the display, the knob and USER / PRESET no longer choose a patch; the footer says to press
     READ on the rocker or open a dump file first. **Checked in Logic by the owner.** Also checked: the no-patch
     value text and the scaled-down window (both worked).
2. Then perhaps a patch librarian.

**Logic automation (2026-11-28, owner's choices):** a fixed set (BYPASS, the five effects' on/off, Output Level L
and R) plus eight slots Auto 1-8 assigned in the plugin to any setting by block and name, so they follow the effect
types (a slot whose setting the patch lacks does nothing). Automation never changes the patch and reaches the unit
only in SEND, as live edits through the usual 20 ms queue (BYPASS as its tested DT1). Moves made in the plugin go to
Logic as touch / value / release, so Touch, Latch and Write record them. Slot assignments are saved with the project.
Code: `SX700Kit/Automation.swift` (mapping, tested), `EditorModel` ("Logic automation" section),
`Plugin/EditorExtension/EditorAU.swift` (parameter tree; automation events read in the render block into a
lock-free buffer, applied on the main thread every 20 ms). 37 tests.

**2026-11-28:** the owner checked the previous build in Logic (no lag on COMMON, far patches' names jump the
background queue, green footer: all good). The knob and the LCD-number drag now cycle endlessly through all 256
patches (U001...U128, P001...P128, U001...), USER / PRESET following the bank; plugin rebuilt, auval, 36 tests.

Earlier on 2026-11-27, also done and in that build: effect boxes in the algorithm drawing open a native menu
(Effect order row, box numbers and menu descriptions removed; algorithm menu narrow, drawing beside it); NAME
toggles naming (lit while naming); the SEND/READ rocker reads again when its pressed side is pressed; the blink
waits for the knob to rest a beat. 35 tests.

**Patch names (2026-11-27, code done, 34 tests):** all 128 Presets read once (identical to the factory User
patches) and built in; the plugin reads every User patch's name in the background after its first successful read
(quietly, never while another read or a store is under way, stopping after three unanswered reads).

**2026-11-27, second batch (done, 33 tests, plugin rebuilt, auval). Checked in Logic by the owner:** BYPASS in
SEND, typing a patch number or a name on the LCD, the knob push selecting what was typed, dragging the LCD number,
the blinking while browsing, and names appearing (blank until read, no "PUSH TO SELECT"). All worked.
- MIDI: the unit stopped answering because the MIDI interface had stopped passing MIDI; unplugging and replugging
  it fixed it. Try that first if reads go unanswered.
- **BYPASS works** (owner's OK, `tools/bypass_test.py`): ON `F0 41 00 7A 12 40 00 02 01 3D F7` bypassed the unit
  (owner saw it), OFF `… 00 3E F7` undid it; reading the system block (`F0 41 00 7A 11 00 00 00 00 00 06 7A F7`)
  showed Bypass 1, then 0. The plugin's BYPASS button now sends it (SEND only) and reads the state back.
- Renames from the LCD all land (read back "smell" on U002); the unit's own screen runs one rename behind.
- Panel: knob browses with the LCD showing the patch and the name row blinking (98 per minute) until pushed;
  type a number or a name on the LCD; drag the number; SELECT removed; USER/PRESET above the knob; one label size
  (13.2 pt) set by "◀ PARAMETER ▶" spanning its buttons; the title reads "FX-700 STUDIO EFFECTS EDITOR" and spans
  the bezel; the window is 1150 wide.

**Pick up here (details):**
0. **2026-11-27, the owner's UI notes (done, plugin rebuilt, 32 tests, auval):** the manual's full names everywhere (parameters, types, sources, values); notes in their own style (icon, colour, box, bigger text); darker LCD background; scale-table cells are dropdowns; "Scale Table From" (was TblSrc?) shows the source patch; the project no longer keeps a patch (a setting saved from the plugin's own settings menu does, and loading it offers the patch); pushing the knob reloads the patch shown or selects the number; RELOAD replaced by BYPASS (not active: needs a test, booklet Table 1 BYPASS at system offset 00 00 02); algorithm diagrams from the manual pp. 24-26 on COMMON; menus follow the A/B algorithm type rules (manual p. 26). **Open:** the unit stopped answering MIDI on 2026-11-27 (no reply to reads from the plugin or the Python tools): check power, cables, interface routing, Device ID.
0b. **Earlier plan:** (a) the owner's notes on the UI after the 2026-11-26 review (menus, USER note, one-row
   control assigns; screenshots `docs/screenshots/after_review_*.png`); (b) **Logic automation**: SX-700 settings as
   plugin parameters Logic can automate (decide which settings, send rate, what happens on a patch change).
   Then perhaps a patch librarian. Every item below is done. The plugin was rebuilt with the review changes
   (31 tests, auval) and everything is committed in git. Unit: U8 may still hold the control-assign test
   (assigns 1-2 Max 0, source CC4) until re-selected; nothing was stored.
1. **Effect type changes: built and tried in Logic 2026-11-26.** The owner stepped U8's reverb through Room1-Plate
   (16 type changes `60 03 20`, each followed by the two reads; nothing else sent, nothing stored). The owner
   confirmed the number of controls and what they do changed with each type, some settings carrying over and some
   not, as found in the tests. Note: after re-selecting a patch on the unit, the editor still shows the old copy
   until RELOAD (the unit doesn't announce patch changes). Tested on the unit: one live edit of a block's
   Type word makes the unit set up the new type itself (related types keep shared settings, others get defaults;
   layout doc, "Changing an effect's type"). The editor now has a Type menu on each effect page (the patch playing,
   in SEND; not for C1 patches): it sends the type and reads the patch back. Plugin rebuilt, auval passes.
   (Old note:) **Effect type changes** (biggest missing feature). Now possible with the tested whole-patch load (temporary bulk
   + End Of Bulk + Sound Change Request): change the type in the editor's copy, fill in that type's default values,
   send the patch. Open question: the defaults the unit loads for each type (seen once: Chorus on U47); read them off
   the unit or take them from factory patches. First hardware test needs the owner's OK.
2. **Algorithm and effect order: tested on the unit, built and tried in Logic 2026-11-26.** The algorithm is one
   2-nibble live edit at `60 00 22`; the order goes as the whole patch (so no effect is ever in two units). Tests on
   U8 changed only what they should (layout doc, "Changing the algorithm and the effect order"). The COMMON page now
   has an algorithm menu (A1-B9) and one menu per unit; choosing an effect swaps it with the unit that had it. Not
   for C1 patches. The unit's COMMON screen can look garbled after an order change until it's redrawn (turn the
   patch dial one step and back). **Tried from the plugin in Logic 2026-11-26** (run twice on U8): it sent exactly the A2 message and the whole-patch swap (block 0 differs from the approved test only by the algorithm), End Of Bulk and SCR; nothing else. The owner confirmed the unit showed the new algorithm and order. U8 re-selected afterwards, read back identical to the stored U8.
   **Control assigns and MIDI CC tempo sources: tested on the unit, built and tried in Logic 2026-11-26.** Live
   edits of the assign words work like any parameter (layout doc, "Control assigns over SysEx"). COMMON now shows
   all three assigns (Target, Min, Max, Source, Mode); TpSrc offers the CC sources. **Tried from the plugin in Logic 2026-11-26:** it sent only the expected target, source and TpSrc edits. Found: changing the target resets Min and Max to the new target's full range (confirmed by test; the editor reads back, so it shows this).
   **Harmonist scale table: tested on the unit, built and tried in Logic 2026-11-26** (one cell, Voice 2V C = +5, and one row, Voice 1V all = +12: each sent as one whole-patch load, read back exactly, nothing else sent). The unit ignores single table edits, so the editor sends the whole patch; heard working on U91 (layout doc, "The Harmonist scale table"). The MODULATION page shows a 4 x 12 grid for 2V-HR and 4V-HR. Settled 2026-11-26: the V rows are for rising notes and the v rows for falling ones (manual p. 32, checked with Logic's Tuner); an interval/key/scale change rewrites that voice's rows, so the editor reads back afterwards; a control assign's Min/Max aren't applied until its CC arrives.
3. **Small checks:** ~~P128 reads as patch number 0~~ checked 2026-11-26; ~~WRITE from the redesigned plugin~~ checked 2026-11-26
   (U128: backup identical to the factory U128, store sent, read-back verified, no unfinished-store journal; U128 now
   differed from the clean backup only in the reserved byte 0x020; then restored exactly from the Mac with the
   approved Stage 3 restore, SHA-256 `1d12889d…`, read back identical to the clean dump). Previously: WRITE (store) from the plugin with the new look
   hasn't been run on the unit since the redesign (it was tested in the app in Stage 3).
4. **Housekeeping:** ~~git~~ done 2026-11-26: the folder is a local git repository (branch `main`, no remote; commits use a placeholder name set only in this repo; `.venv` and build folders are ignored). The plugin's slot
   backup and send log were copied into `backups/plugin/` on 2026-11-26 (later ones: UTILITY > Export).

Where things stand: the plugin (SX-700 Editor, in Logic) reads, edits live in SEND, renames, selects, stores with
backup and confirmation, and shows the patch number. It's built and validated (32 tests, auval). Every stored patch
on the unit matches the clean backup (U128 restored exactly after the WRITE check, read back identical); U8 is selected.

**Done**
- **Restyle:** the window looks like the SX-700's front panel (no logo): the yellow-green 16x2 dot-matrix display
  with its dot grid and backlight glow, showing the bank letter, the big outlined patch number, "Type A 1" and the
  patch name; EFFECT PARAMETER buttons lit red when the effect is on; COMMON / LEVEL / NAME / EXIT / WRITE;
  NUMBER / VALUE with SELECT and ◀ ▶ PARAMETER; READ; UTILITY (ports, reading a stored patch, dump files,
  backups); and a SEND rocker where the power switch is (off at launch). The big digits 0-9 and the U/P letter
  were read dot for dot from `docs/display-reference/` (`Sources/SX700EditorUI/LCDFont.swift`). Screenshots:
  `docs/screenshots/` (before; after in the standalone app; and `after_plugin_in_Logic.png`, the plugin in Logic
  12.4 with the new look, Send off, nothing read yet).
- **Plugin hardware run (old look):** in Logic 12.4 the plugin read the current patch and sent 63 live OUT_L edits
  (100 → 25 → 103 → 100), ending on the stored 100. Nothing stored. Details in `docs/Stage4_Logic_plugin_research.md`.
- **SX-700 Test plugin removed** with the owner's OK (unregistered, app moved to the Trash). Its source and
  `editor/Plugin/build.sh` remain.

**Still to do**
- **Plugin window fit: done 2026-11-26.** The front panel scales to fit (seen in Logic at 92%, nothing cut off),
  the status line wraps, and the first line reads "SEND is off (dry run). MIDI ports and dump files are under
  UTILITY." The single screw on the EFFECT PARAMETER strip was removed at the owner's request (the real panel has
  six; none are drawn). Screenshot: `docs/screenshots/after_plugin_in_Logic.png`.
- **Look and feel changes: done 2026-11-26** (not yet tried by hand; screenshot
  `docs/screenshots/after_knob_rocker_U008_level.png`):
  1. The EFFECT PARAMETER plate is a parallelogram (both ends slanted the same way).
  2. and 3. The log is no longer in the window; it's under UTILITY > Log (with the path of the send log on disk).
     Pages get the full height (all 15 LEVEL rows show).
  4. A NUMBER / VALUE knob like the unit's: drag up/right or scroll to step the patch number (nothing is sent);
     push (a click without turning) selects it on the unit. The U/P toggle, the typeable U### field and a SELECT
     button stay. Open question for the owner: keep SELECT, or rely on pushing the knob only.
  5. SEND looks like the unit's power rocker in a square housing, with no markings: top pressed in = sending,
     bottom pressed in = dry run; a red pilot light next to SEND when it's on.
- **Look and feel, round 2: done 2026-11-26** (owner's notes; screenshot `docs/screenshots/after_round2_U008_level.png`):
  the status line moved to a bar at the bottom of the window; COMMON and LEVEL light up red when their page is shown
  (the green marker stays only under the EFFECT PARAMETER buttons, where red already means "effect on"); the
  EFFECT PARAMETER buttons sit in the same columns as COMMON / LEVEL / NAME / EXIT / WRITE (plate widened to fit);
  "NUMBER / VALUE, ENTER (PUSH)" sits under the knob as on the unit; a USER | PRESET switch shows both banks with
  the chosen one lit; the rocker has no I / O marks.
- **Look and feel, round 3: done 2026-11-26** (screenshot `docs/screenshots/after_round3_U008_level.png`): the knob
  cluster follows the unit's photo: a smooth knob (no notches) with "NUMBER / VALUE, ENTER (PUSH)" under it and the
  two PARAMETER buttons directly below, with "◀ PARAMETER ▶" under them. All second-row buttons (COMMON ... WRITE,
  PARAMETER, SELECT, UTILITY) are on one line, and READ is level with the EFFECT PARAMETER buttons, where BYPASS
  is on the unit. USER | PRESET is centred over the number field, between the knob and READ. The SEND rocker is tipped on
  its pivot so it reads as a rocker.
- **SEND / READ rocker: done 2026-11-26** (owner's decision; screenshot
  `docs/screenshots/after_send_read_rocker_U008.png`). Replaces SEND / dry run:
  - **READ (down, the default at launch):** only read requests (RQ1) go out; they change nothing on the unit. The
    controls for the unit's patch are locked, so the editor can't drift from the unit. Edits, SELECT and WRITE are
    refused with a message saying they need SEND. A dump file's patch can still be edited in the editor (nothing
    about it is sent).
  - **SEND (up):** live edits go to the unit as you make them, SELECT works, and WRITE works (still with its slot
    backup and confirmation). Only one editor can be in SEND at a time.
  - Button sizes and spacing: in the app's own screenshots every second-row button (including the PARAMETER pair)
    is 40 x 15 pt, and neighbouring buttons are the same distance apart in every row (41 px at 2x); if Logic shows
    otherwise, it's an older build still loaded (reopen or re-insert the plugin).
- **Look and feel, round 4: done 2026-11-26** (`docs/screenshots/after_round4_panel_right.png`): every panel label
  is one size (`Panel.labelFont`; the EFFECT PARAMETER title and the SX-700 lettering excepted); the knob is a
  little smaller so it and its two label lines fit above the second row; the rocker runs from the top of READ's
  button to the bottom of UTILITY's, with SEND on READ's label line and READ on the PARAMETER label line, both
  centred over the rocker, and the pilot LED centred above SEND. The knob is one smooth body filling its full size
  (no dark ring around a smaller cap), with the red dot near its edge. The rocker has the knob's finish
  (`Panel.knobFinish`, one gradient from the top left), with the pressed-in half shaded.
- **Look and feel, final round: done 2026-11-26** (`docs/screenshots/rocker_read_and_send.png`): the rocker is one
  untilted, concave piece: the pushed-in end sinks to the bezel's dark grey (`Panel.bezel`) and the other end rises
  into the light, with the knob's left-to-right shading. The bezel is flat dark grey, and both the bezel and the
  rocker have the same black edge and drop shadow as the panel's buttons. `--preview-send` (standalone app only)
  draws the rocker in SEND for screenshots without switching SEND on.
- **Round 5 (2026-11-26, in the code; plugin not yet rebuilt, tests not yet run, by the owner's choice until the look
  is final):** every flip of the rocker reads the patch now playing (READ and SEND alike; reading changes nothing),
  so the separate READ button is gone and its spot is empty. EFFECT PARAMETER buttons: red backlight = effect on,
  the name glows green = its page is shown (the green underline is gone); COMMON / LEVEL stay red when shown. The
  backlight shows through the middle of a button only, leaving an unlit rim, as in the photos. The panel is laid out
  at its own size and centred, so the margin left of the display equals the margin right of the switch (measured
  equal at two window widths). Screenshots: `docs/screenshots/round5_panel.png`, `round5_backlight_zoom.png`.
- **Round 6 (2026-11-26, same status):** the page-shown cue is plain green text in the page headers' colour (no
  glow), for the EFFECT PARAMETER buttons and for COMMON / LEVEL, which no longer light red (they don't light on the
  unit). The red backlight is a little smaller, leaving a slightly wider unlit rim.
  Screenshot: `docs/screenshots/round6_labels_and_backlight.png`.
- **Plugin hardware run with the new look: done 2026-11-26** (owner's OK). From the plugin in Logic: SEND on, READ
  (`F0 41 00 7A 11 20 00 00 00 04 4C 10 F7`, "ROTARY & RSS", Type B 6, MOD/REVERB/RSS lit), then 133 live OUT_L
  edits (`60 00 74`, at most 24 per second) dragged 100 → 0 → 100, ending on the stored 100. Nothing stored.
  Screenshot: `docs/screenshots/plugin_in_Logic_after_read.png`. The display shows no patch number after a plain
  READ, as designed (the number is only known after SELECT or reading a stored patch).
- **Features not yet in the editor:** changing an effect's type, the MIDI CC tempo sources, editing the control
  assigns, the patch name (NAME is shown but disabled), the algorithm and unit order, and the Harmonist scale
  table. Each effect's on/off switch is in the editor but hasn't been sent to the unit yet.

Every section of a patch works in the editor (`editor/`) and has been tested on the hardware:

| Section | Offline test (all 128 patches vs Python) | Hardware test (live drag, ended on the stored value) |
|---|---|---|
| Output levels | ✓ | R_OUT on U8: reverb audibly dropped |
| EQ | ✓ | HigGn on U70: display in 0.5 dB steps |
| Modulation (11 types) | ✓ | Rotary Speed on U40: SLOW/FAST on the display |
| Delay (8 types) | ✓ | Dly-L on U23: left echo moved |
| Reverb (8 types) | ✓ | RevTm on U8: display followed the drag |
| RSS (4 types) | ✓ | Azmt1 on U1: display in 6° steps |

- "Read current patch" (RQ1 to `20 00 00`) reads whatever patch is playing, User or Preset. Live edits go to the
  temporary area only, one message per 20 ms at most. Nothing has been stored on the unit.
- **Unit state when we stopped:** U128 selected; every stored patch matches the clean dump (U128 was written and restored during Stage 3).
- **Stage 3 (done 2026-11-25, test slot U128):** selecting and storing work, on the unit and in the app.
  - **Select by SysEx:** index = (N − 2) mod 256 (U1 = 255, U2 = 0, P1 = 127), tested at four points.
  - **Write a User slot:** 5 DT1 + End Of Bulk. U128 was backed up, renamed " SX-700 EDITOR" (read back exactly as
    written, name confirmed on the display), then restored from the backup (read back identical to the backup and
    the clean dump). **U128 is ROTARY & RSS again; no other stored patch was touched.**
  - **In the app (built, dry-run checked, not yet run on the unit):** "Patches on the unit" has **Select** (User or
    Preset, then reads it into the editor) and **Store…** into a User slot: it reads and saves a backup of the slot
    (read-only, with a manifest, in `backups/`), asks for confirmation, writes, then reads back and reports
    "verified" or a mismatch. "Open dump file" now also opens a single-slot backup, so a backup can be stored back.
  - **App run on U128 (owner's OK):** select, backup, confirm and store all worked, and the read-back verified. The
    store carried the working copy's reserved byte 0x020 = `20` (factory patches hold `00`), so U128 differs from
    the clean dump in that one byte. It was then restored in the app from its backup file (same bytes as the
    approved restore, read-back verified), so **U128 matches the clean dump again**.
  - Patch numbers in the app now show as on the unit (U008, P026), and can be typed ("U123", "p5" or "123").

To pick up:

```
cd editor
swift test                 # 22 tests, all passing
swift run SX700Editor      # starts in READ (only read requests go out)
cd Plugin && ./build_editor.sh   # builds and registers the Logic plugin
```

Before any hardware test: connect the SX-700's MIDI In and keep any loopback in the interface's routing off.
Logic Pro can stay open (the owner runs an audio loop through the unit) as long as nothing in it sends MIDI to
the MIDI interface; that's how all the hardware tests so far were run.

### History

Done: message format and checksum, address map, system block, every effect type, output levels, EQ, frequency
labels, note codes, tempo-sync behaviour and control assigns. All checked against the display, and cross-checked
against the BOSS "MIDI Implementation" booklet (`Reference/`). One RQ1 data request (U118) matched the dump
byte for byte.

**Factory reset (2026-11-25):** the owner ran FACT INIT, which repaired U10, U35, U53 and U54 and also replaced the
edited patches U1–U6, U46, U87 and U128 with the factory ones. A clean dump was taken; the three pre-reset dumps
were moved to the Trash at the owner's request. U70's M_OUT 570 and U118's name glyph are factory data.

Editor plan (each stage waits for the owner's OK):
1. ~~Stage 1, first live edit~~ Done: U8 reverb time 3.00 → 8.00 → 3.00 s via `60 03 24`, no SCR needed, no reply from the unit.
2. ~~Stage 2: standalone Mac editor~~ Done (see above).
3. ~~Stage 3: patch select and User-slot writes~~ Done (see above).
4. Stage 4: Logic plugin. Research done (`docs/Stage4_Logic_plugin_research.md`); proposal awaiting approval. Xcode is installed.

Safety: the SX-700 loads bulk SysEx at any time (manual p. 52). Keep the cable into its MIDI In unplugged during dumps.
