# Stage 4: Logic plugin, research report (2026-11-25)

Question: how do hardware-editor plugins send SysEx to external MIDI ports from inside Logic? Can an Audio Unit
open a CoreMIDI port directly, is there a better route, and what are the catches?

This machine: Logic Pro **12.4**, Xcode installed at `/Applications/Xcode.app` (the active developer directory is
still the Command Line Tools; builds can point at Xcode per command with `DEVELOPER_DIR`, no system change needed).

How sure each finding is: **confirmed** (vendor docs, or consistent across many independent reports), **reported**
(developer or user posts, not from Apple), **unknown** (needs a test on this Mac).

## 1. Logic won't carry a plugin's SysEx to the hardware

- **Plugins can't send MIDI out through Logic's MIDI chain** (reported, consistently over years). The posts say
  plug-ins can't output MIDI in Logic, and that a `MusicDevice` AU can't send MIDI. Some put it down to the AU spec.
  Logic 10.8 reportedly added AU MIDI output for plugins in the MIDI FX slots, described as "clearly a work in
  progress".
- **SysEx is the weak spot.** Developers report that Logic catches SysEx and doesn't pass it to plugins. Users
  report that the External Instrument plugin didn't pass SysEx to hardware; the workaround was an External MIDI
  track or an Environment instrument object. One recent post claims that from **Logic 11.1.2 the External
  Instrument plugin can send SysEx**. That's unverified, and other posts say the opposite.
- **Conclusion:** routing the editor's SysEx *through* Logic is fragile and version-dependent. Don't build on it.

## 2. What existing hardware editors do

- **They open the MIDI interface themselves.** Third-party editor plugins (codeKnobs and SoundTower-style editors
  for the Prophet Rev2, MidiQuest's plug-in, Ctrlr panels) have their own MIDI In/Out port settings inside the
  plugin, and talk to the synth directly with CoreMIDI (reported, from their user guides and forums). Their usual
  advice is to keep those ports free of other software. On the Mac, CoreMIDI lets several programs share a port,
  so that's a Windows concern more than a Mac one.
- **Some add a companion piece** (a "Control" plugin variant, or a standalone app that does the hardware MIDI) when
  the host gets in the way. A JAX MIDI app's developer, for example, says the standalone app handles Core MIDI
  "outside the sandbox".

## 3. Can an Audio Unit open CoreMIDI directly?

- **AUv2 (component bundle):** it's ordinary code in the host's process, or in Logic's plug-in host process (below).
  Editors and Ctrlr do this. Works (reported).
- **AUv3 (app extension):** it must be sandboxed (confirmed: macOS won't register an unsandboxed extension).
  Ordinary sandboxed Mac apps can use CoreMIDI. Whether an AUv3 extension can create a CoreMIDI client and reach
  hardware **when Logic hosts it is unknown**. I found no Apple statement either way.
- **Logic on Apple silicon loads all Audio Units out of process** (reported, consistently), in `AUHostingService`,
  with no option to load them in process. One plugin's OSC (network) input stopped working there
  (Surge XT issue #8660), so the hosting service's sandbox can block things a normal app may do. **Whether CoreMIDI
  works from inside AUHostingService is the key unknown.** A tiny test plugin settles it in an afternoon.

## 4. Catches, whichever route

| Catch | Why it matters here | Mitigation |
|---|---|---|
| **Logic echoing SysEx back to the unit** | The SX-700's replies arrive on the interface. If Logic has MIDI Thru on a track routed to the interface, it could send a reply DT1 straight back, and the unit loads SysEx at any time | Filter SysEx on Logic's input (Project Settings > MIDI > Input Filter), or keep the SX-700 port off record-enabled tracks. Test it explicitly |
| Out-of-process sandbox | May block CoreMIDI (section 3) | Prove it first with a minimal plugin |
| Two plugin instances on one unit | Both would read and write the same edit buffer | One instance owns the unit; others show read-only |
| Audio thread | CoreMIDI, file I/O and UI must never run on the render thread | All MIDI on the main or a worker queue; the plugin passes audio through untouched |
| Plugin parameters and automation | Logic automation would stream DT1s; the parameter set changes with effect type | Start without automation (the UI drives edits); add a fixed set of automatable parameters later |
| Project recall | Logic saves plugin state, but the unit may hold something else when the project opens | Save the patch in the plugin state; on open, *offer* to send it to the unit's temporary area (confirm, never store) |
| Shared port with Logic | Logic already sends to the interface (other channels, clock) | CoreMIDI merges per destination; our SysEx messages are small (≤ 138 bytes) |
| Signing | AUv3 needs an app + extension built with Xcode; Logic must accept the signature | Local development signing is enough for your own Mac |

## 5. Routes compared

| Route | Pros | Cons |
|---|---|---|
| **A. AUv3 that opens CoreMIDI itself** | Modern; Swift; reuses `SX700Kit` and the SwiftUI views; one install (an app that carries the plugin) | Depends on the unknown in section 3 |
| B. AUv2 that opens CoreMIDI itself | What most editor plugins do; no extension sandbox | Older C-based API; still hosted out of process by Logic on Apple silicon, so the same unknown applies; Apple's direction is AUv3 |
| C. Plugin as a remote control for the standalone editor | The editor app keeps the proven MIDI path; the plugin only shows and sends edits to it | Two programs must run; the plugin↔app link (XPC or an App Group) has its own sandbox rules |
| D. Route through Logic (MIDI FX output → External Instrument → port) | No direct MIDI in the plugin | SysEx support unclear and version-dependent (section 1); can't receive replies, so no reading patches |

## 6. Proposal

**Build route A, but prove the risky part first.**

1. **Spike (small, about a day):** a minimal AUv3 audio-effect plugin (audio passes through untouched) built with
   Xcode, containing only a port picker and one button that sends the already-approved read request for the
   current patch (`F0 41 00 7A 11 20 00 00 00 04 4C 10 F7`) and shows how many bytes came back. Load it in Logic
   12.4 on the SX-700's return channel.
   - If it reads the patch: route A is open.
   - If CoreMIDI is blocked: fall back to route C (the standalone editor owns MIDI; the plugin talks to it). Same
     UI, different transport.
   - The spike also tests the SysEx-echo catch: does anything come back out of Logic to the unit? (The send log
     and a capture on the interface will show it.)
2. **Plugin editor:** move the editor's views into a shared module and host them in the plugin: the same sections,
   live edits, Select and Store (with backup and confirmation) as the standalone app.
3. **Logic integration:** save the patch with the project; on project open, offer to send it to the unit's
   temporary area. Automation of a few common parameters later, if wanted.

Each step that sends anything new to the SX-700 waits for your OK, as before.

## Sources

- Logic and plugin MIDI/SysEx: [Logic Pro Help: AU/VST and SysEx](https://www.logicprohelp.com/forums/topic/80662-au-vst-and-sysex-messages/),
  [Logic doesn't support MIDI output from plug-ins](https://www.logicprohelp.com/forums/topic/106302-logic-doesnt-support-midi-output-from-plug-ins/),
  [Sysex patch storage and retrieval](https://www.logicprohelp.com/forums/topic/145476-sysex-patch-storage-and-retrieval-confusion/),
  [vi-control: SysEx on External Instrument tracks](https://vi-control.net/community/threads/logic-doesnt-allow-sysex-on-external-instrument-plugin-tracks.156182/),
  [Logic Users Group: External MIDI Instrument vs External MIDI track](https://logic-users-group.com/threads/sysex-problem-external-midi-instrument-track-vs-external-midi-track.9873/),
  [KVR: Logic and AU instrument MIDI out](https://www.kvraudio.com/forum/viewtopic.php?p=8798094),
  [KVR: AU MIDI out on Mac](https://www.kvraudio.com/forum/viewtopic.php?p=7669064),
  [CoreAudio list: SysEx not reaching an AU](https://lists.apple.com/archives/coreaudio-api/2017/Jul/msg00020.html)
- Plugins opening MIDI directly: [KVR: AU/VST direct MIDI output](https://www.kvraudio.com/forum/viewtopic.php?t=391352),
  [JUCE: AU plugin sending MIDI](https://forum.juce.com/t/au-plugin-sending-midi/9089),
  [JUCE: MidiOutput not visible in MainStage/Logic](https://forum.juce.com/t/midioutput-device-not-visible-in-mainstage-logic/26136),
  [MidiQuest plug-in setup](https://soundquest.org/Help/MidiQuest13/settings_dialog_plugin_setup_page.htm),
  [Sequential forum: Rev2 editor plugin](https://forum.sequential.com/index.php/topic,6213.msg58440.html),
  [KVR: DSI Prophet Rev2 editor VST/AU](https://www.kvraudio.com/product/dsi-prophet-rev2-editor-vst-au-by-codeknobs),
  [CtrlrX: MIDI device and channel](https://github.com/damiensellier/CtrlrX/wiki/Getting-MIDI-Device-and-Channel),
  [JAX MIDI ModulePlayer](https://apps.apple.com/app/id1628626015)
- AUv3, sandbox, out-of-process: [AUv3 plugin requires sandbox (S-MU2000 PR)](https://github.com/tarboh/S-MU2000/pull/14),
  [Surge XT: OSC ignored out of process in Logic](https://github.com/surge-synthesizer/surge/issues/8660),
  [Logic Pro Help: AUs out of process on Apple silicon](https://www.logicprohelp.com/forums/topic/149092-logic-pro-x-audio-unit-reported-a-problem/page/2/),
  [MacRumors: AUHostingService](https://forums.macrumors.com/threads/native-m1-plugins-are-not-handled-natively-in-logic-pro-auhostingservice.2326554/),
  [Apple: App Sandbox temporary exception entitlements](https://developer.apple.com/library/archive/documentation/Miscellaneous/Reference/EntitlementKeyReference/Chapters/AppSandboxTemporaryExceptionEntitlements.html),
  [Apple forums: AUv3 MIDI output](https://developer.apple.com/forums/thread/79284),
  [JUCE issue: AUv3 MIDI out and auval](https://github.com/juce-framework/JUCE/issues/966)

## 7. Test plugin (built 2026-11-25)

- Source: `editor/Plugin/` (`Extension/PassThroughAU.swift`, `Extension/TestViewController.swift`, `App/main.swift`,
  plists, `sandbox.entitlements`, `build.sh`). Built with Xcode's toolchain from the command line, signed ad hoc,
  sandboxed.
- An AUv3 audio effect (`aufx` `tst1` `SX7E`, "SX-700 Editor: SX-700 Test") that passes audio through untouched.
  Its window opens CoreMIDI, lists the ports, listens on the chosen input, and has one button that sends the
  approved read request `F0 41 00 7A 11 20 00 00 00 04 4C 10 F7`. It can't build or send anything else.
- Registered with macOS by launching `editor/Plugin/build/SX-700 Test.app` once; `auval -v aufx tst1 SX7E` passes
  ("AU VALIDATION SUCCEEDED"). auval doesn't open the plugin's window, so it created no MIDI client and sent nothing.
- **Result in Logic 12.4 (2026-11-25, owner's OK):** loaded as an Audio FX on the SX-700 return channel. The log
  shows it running in its own extension process (`SX700TestExtension`), `MIDIClientCreate: OK`, both ports OK, 20
  sources / 19 destinations visible, listening on the interface. It sent the one approved request, and received 5 DT1 at
  `20 00 00`–`20 04 00` (4 × 128 + 76 bytes, all checksums OK): **COMPLETE, 588 bytes, "ROTARY & RSS"**.
  **CoreMIDI works from an AUv3 plugin inside Logic, so route A is open.**
- **Echo:** Logic's SysEx input filter was ticked, so Logic discards incoming SysEx and has nothing to echo. The
  plugin received exactly the 5 reply messages and nothing more. What Logic sends *out* to the interface can't be seen
  from the Mac (it goes out to the SX-700), so "no echo" rests on the filter, not on a direct observation.

## 8. The editor plugin (built 2026-11-25)

- `editor/Plugin/build_editor.sh` builds **SX-700 Editor Plugin.app** with the AUv3 `aufx` `sxed` `SX7E`
  ("SX-700 Editor: SX-700 Editor") and registers it. The extension compiles the same sources as the standalone app:
  `Sources/SX700Kit` and the new shared module `Sources/SX700EditorUI` (window, model, MIDI).
- **Audio:** pass-through, mono→mono or stereo→stereo only (other layouts are refused), **latency 0, tail 0**.
  `auval -v aufx sxed SX7E`: AU VALIDATION SUCCEEDED (Latency and Tail Time PASS).
- **The editor belongs to the Audio Unit, not the window,** so closing the window never interrupts a read or a store.
- **Send to SX-700 starts off** for every new plugin instance and every project load, and can't be switched while a
  store is running. **Only one editor sends at a time** (a lock file in the plugin's folder).
- **Store journal:** written before a store's first message and cleared when the read-back verifies. If the window
  closes, Logic quits, or the read-back doesn't match, the next open shows an orange warning naming the slot, with
  "Load backup to restore" (which then goes through the normal backup + confirm + verify).
- **Backups and send log** live in the plugin's sandbox folder. The sidebar shows how many backups aren't exported
  yet, with **Export backups and send log…** (choose the project's `backups/` folder; nothing is overwritten) and
  **Show the plugin's folder**.
- **Saved with the Logic project:** ports, device ID, store slot and the patch shown. On reopen the plugin *shows* a
  banner with the saved patch ("Show in editor"); it never sends it.
- **Hardware run in Logic 12.4 (2026-11-25, owner's OK):** U128 selected. From the plugin: Send on, Read current
  patch (`… 20 00 00 …`, ROTARY & RSS), then 63 live edits to OUT_L (`60 00 74`), at most 11 per second, dragged
  100 → 25 → 103 → 100, ending on the stored 100 (the plugin's own send log). The unit's value followed while its
  output-level page was shown. **The unit doesn't jump to the page of the parameter being edited**: the owner had to
  press the level button to watch OUT_L. Nothing was stored. **The plugin works on the hardware.**
- **Hardware run with the restyled window (2026-11-26, owner's OK):** READ, then 133 OUT_L edits (`60 00 74`,
  max 24/s) 100 → 0 → 100, ending on the stored 100. The plugin scaled to fit at Logic's 92% view. Nothing stored.
