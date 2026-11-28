# FX-700 Editor

**An unofficial, free editor for the BOSS SX-700 Studio Effects Processor**, for macOS: a standalone app and a
Logic Pro plugin (Audio Unit) that look and work like the unit's front panel.

> FX-700 Editor is not made, endorsed or supported by BOSS or Roland. "BOSS", "Roland" and "SX-700" are trademarks
> of Roland Corporation, used here only to say which hardware this editor works with.

![The FX-700 Editor](docs/images/editor.png)

## ⚠️ Back up your SX-700 first

**This software writes to your hardware.** Live edits change the patch that's playing, renaming changes a stored
name, and **WRITE stores a patch over one of your User patches**. Before you use it, record a **Bulk Dump** of
your unit so you can always get your patches back:

1. Start a SysEx recorder on your Mac: any SysEx librarian app, or this project's `tools/capture_dump.py` (see
   [Python tools](#python-tools)).
2. On the SX-700: **UTILITY**, then PARAMETER ◀ ▶ to **BULK DUMP**, choose all User patches, and press **WRITE**.
3. Keep the `.syx` file somewhere safe.

The editor also backs up a User slot by itself before it writes to it. Still, take a full backup first. You use
this software at your own risk (see the [license](LICENSE)).

## What it does

- **Front panel**: the display, the NUMBER / VALUE knob, the EFFECT PARAMETER buttons, BYPASS and USER / PRESET,
  drawn like the unit. Click the patch number to type one, drag it, or turn the knob (it runs through U001-U128
  and P001-P128). Click the name to rename.
- **Every setting on one page per effect**: EQ, Modulation, Delay, Reverb, RSS, Common (algorithm, effect types,
  control assignments) and Level, with the values shown in real units (ms, Hz, dB, notes).
- **SEND / READ rocker**: in READ nothing is sent that changes anything; in SEND your edits play live on the unit.
- **Store** a patch into a User slot (the slot is backed up first, and you confirm before anything is written).
- **Logic Pro automation**: BYPASS, each effect's on/off and the output levels, plus eight slots (Auto 1-8) you
  assign to any setting. Automation only reaches the unit in SEND and never stores anything.
- **Offline**: open a `.syx` bulk dump to browse your patches without the unit.

![A Reverb page](docs/images/reverb.png)

## Requirements

- An Apple Silicon Mac with macOS 13 Ventura or later.
- A MIDI interface connected **both ways** to the SX-700: your interface's MIDI Out to the SX-700's MIDI In, and
  the SX-700's MIDI Out back to your interface. The editor reads the unit, so it needs both directions.
- For the plugin: Logic Pro (or another host that loads Audio Unit v3 effects).
- Set the editor's **Device ID** (in UTILITY) to the SX-700's device ID (1 unless you changed it).

## Install

Download the `.dmg` from the [Releases](../../releases) page.

**FX-700 Editor isn't signed by Apple** (that needs a paid developer account), so macOS warns you the first time
you open it. That's expected. Here's how to open it anyway:

1. Open the `.dmg` and drag **FX-700 Editor** and **FX-700 Editor Plugin** onto the **Applications** folder.
2. In Applications, double-click **FX-700 Editor Plugin**. macOS says it can't verify the app: click **Done**
   (not Move to Trash).
3. Open **System Settings → Privacy & Security**, scroll down to the message about **FX-700 Editor Plugin**, and
   click **Open Anyway**. Enter your password, then click **Open Anyway** again.
4. The app says the Audio Unit is installed. Quit it.
5. Do steps 2-3 for **FX-700 Editor** too if you want the standalone editor.
6. In Logic Pro, on an audio or aux track, add an Audio FX: **Audio Units → FX-700 → FX-700 Editor**. If it isn't
   listed, open **Logic Pro → Settings → Plug-in Manager** and click **Reset & Rescan Selection**.

If macOS still refuses to open it, run this in Terminal, then try step 2 again:

```bash
xattr -dr com.apple.quarantine "/Applications/FX-700 Editor Plugin.app"
```

The plugin passes audio through untouched. It's there so the editor lives in your Logic project and Logic can
automate the unit.

## First steps

1. Open the editor (the app, or the plugin window in Logic) and click **UTILITY**. Choose your MIDI interface's
   ports for **In** and **Out**, and check the **Device ID**.
2. Press **READ** on the rocker. The editor reads the patch playing on the unit and the footer turns green.
3. Browse and look around safely in READ. To edit live, flip the rocker to **SEND**.

## Build it yourself

You need Xcode (for the Audio Unit) and its command-line tools.

```bash
git clone https://github.com/buzztheimpaler/fx-700-editor.git
```

```bash
cd fx-700-editor/editor && swift build && swift test
```

```bash
swift run SX700Editor
```

The Logic plugin (builds, signs ad hoc for your Mac and registers it with macOS):

```bash
editor/Plugin/build_editor.sh
```

The release disk image (`dist/FX-700-Editor-VERSION.dmg`):

```bash
editor/release/make_release.sh 0.1.0
```

## Python tools

`tools/` has the Python scripts used to work out the SX-700's SysEx: capturing a bulk dump, decoding patches,
reading patches. Some of them **send to the unit**, so read each script before running it.

```bash
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
```

```bash
.venv/bin/python tools/capture_dump.py --match "YOUR INTERFACE NAME"
```

## How it works

The SX-700's SysEx (patch layout, addresses, what can be read and written) is documented in
[docs/SX-700_sysex_layout.md](docs/SX-700_sysex_layout.md), and the development notes are in
[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## License

[MIT](LICENSE). Free to use, change and share. No warranty: you use it at your own risk.
