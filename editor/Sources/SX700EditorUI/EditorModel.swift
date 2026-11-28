import AppKit
import CryptoKit
import Foundation
#if canImport(SX700Kit)
import SX700Kit
#endif

enum PatchSource: Equatable, CustomStringConvertible {
    case unit(ReadTarget)                 // read from the SX-700 with RQ1
    case dumpFile(String, Int)            // read from a .syx file on disk (file name, patch number)

    var description: String {
        switch self {
        case .unit(let t): return "SX-700, \(t)"
        case .dumpFile(let f, let n): return "\(f), U\(n)"
        }
    }
}

/// A store waiting for the user's confirmation. The target slot has already been backed up.
struct PendingStore: Identifiable {
    let id = UUID()
    let slot: Int
    let newPatch: Patch
    let oldName: String
    let backupFile: URL
    /// Patch offsets whose byte changes compared with what's in the slot now.
    let changedOffsets: [Int]

    var changeSummary: String {
        if changedOffsets.isEmpty { return "No bytes change: the slot already holds exactly this." }
        let reservedOnly = changedOffsets.allSatisfy { (0x20...0x21).contains($0) }
        let list = changedOffsets.prefix(8).map { String(format: "0x%03X", $0) }.joined(separator: ", ")
        return "\(changedOffsets.count) byte(s) change (\(list)\(changedOffsets.count > 8 ? ", ..." : ""))."
            + (reservedOnly ? " Only the reserved byte at 0x020 differs (the working copy holds 20, stored factory patches 00)." : "")
    }
}

/// Where this copy of the editor keeps its files. The plugin is sandboxed, so it keeps everything in its own
/// container and offers an export into the project's backups/ folder.
public struct EditorHost {
    public let isPlugin: Bool
    /// The standalone app opened on a dump file (how screenshots are taken): no background reads from the unit.
    var isScreenshotRun: Bool { !isPlugin && CommandLine.arguments.contains("--dump") }
    public let backupDir: URL
    public let sentLogURL: URL
    /// Journal of the store in progress: survives the window closing or Logic quitting mid-store.
    public let journalURL: URL
    public let lockURL: URL
    public let exportRecordURL: URL

    public static var standalone: EditorHost {
        let fm = FileManager.default, home = fm.homeDirectoryForCurrentUser
        let args = CommandLine.arguments
        let support = home.appendingPathComponent("Library/Application Support/SX700Editor")
        var backups = support.appendingPathComponent("backups")
        if let i = args.firstIndex(of: "--backup-dir"), i + 1 < args.count { backups = URL(fileURLWithPath: args[i + 1]) }
        else if fm.fileExists(atPath: home.appendingPathComponent("SX-700 Editor/backups").path) {
            backups = home.appendingPathComponent("SX-700 Editor/backups")
        }
        return EditorHost(isPlugin: false, backupDir: backups,
                          sentLogURL: home.appendingPathComponent("Library/Logs/SX700Editor/sent_messages.jsonl"),
                          journalURL: support.appendingPathComponent("store_journal.json"),
                          lockURL: support.appendingPathComponent("owner.lock"),
                          exportRecordURL: support.appendingPathComponent("exported.json"))
    }

    /// Inside the plugin's sandbox container (~/Library/Containers/<extension id>/Data/Library/Application Support).
    public static var plugin: EditorHost {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SX700Editor")
        return EditorHost(isPlugin: true, backupDir: support.appendingPathComponent("backups"),
                          sentLogURL: support.appendingPathComponent("sent_messages.jsonl"),
                          journalURL: support.appendingPathComponent("store_journal.json"),
                          lockURL: support.appendingPathComponent("owner.lock"),
                          exportRecordURL: support.appendingPathComponent("exported.json"))
    }
}

/// Written before a store's first message and cleared once the read-back verifies.
struct StoreJournal: Codable, Equatable {
    var slot: Int
    var backupFile: String          // full path
    var newName: String
    var started: Date
    var state: String               // "writing", "mismatch"
}

/// The knob, the LCD's blink and typing, and the patch being selected: watched only by the front panel, so turning
/// the knob or the blink redraws the panel and not the page below it (COMMON's menus made that lag).
@MainActor public final class PanelState: ObservableObject {
    @Published var selectIsPreset = false
    @Published var selectNumber = 1
    @Published var blinkOn = true
    @Published var lcdEntry: EditorModel.LCDEntry?
    @Published var selectingRef: Writes.PatchRef?
    /// Bumped when a patch name has been read (the LCD may show it).
    @Published var namesVersion = 0
}

/// The activity log: watched only by the log view, so background reads don't redraw the pages.
@MainActor public final class LogStore: ObservableObject {
    @Published var entries: [LogEntry] = []
}

struct LogEntry: Identifiable {
    let id = UUID()
    let time = Date()
    let text: String
}

/// App state. Live editing sends only RQ1 reads and temporary-area edits (Messages.isAllowedToSend).
/// Patch select and storing into a User slot (Stage 3) go through Writes and their own guard (Writes.isAllowedWrite),
/// and a store always backs up the target slot first and asks for confirmation.
@MainActor
public final class EditorModel: ObservableObject {
    public let host: EditorHost
    @Published var sources: [MIDIPort] = []
    @Published var destinations: [MIDIPort] = []
    @Published var inPort: MIDIPort? {
        didSet { midi.listen(to: inPort); if let n = inPort?.name { UserDefaults.standard.set(n, forKey: Self.inPortKey) } }
    }
    @Published var outPort: MIDIPort? {
        didSet { if let n = outPort?.name { UserDefaults.standard.set(n, forKey: Self.outPortKey) } }
    }
    private static let inPortKey = "lastInPort", outPortKey = "lastOutPort"
    /// The rocker: SEND (true) = live editing, select and store go to the unit. READ (false, the default) = only
    /// read requests go out, which change nothing on the unit, and the sliders for the unit's patch are locked.
    @Published var sendEnabled = false {
        didSet {
            guard sendEnabled != oldValue else { return }
            if sendEnabled && !acquireOwnership() {
                sendEnabled = false
                status = "Another FX-700 Editor window is already in SEND. This one stays in READ."
                note(status)
            } else if !sendEnabled {
                pending.removeAll(); pendingOrder.removeAll()     // nothing half-sent keeps going out in READ
                releaseOwnership()
                status = "READ: reading the patch now playing. The editor only reads from the unit."
                read(.temporary)
            } else {
                status = "SEND: reading the patch now playing; then changes go to the unit as you make them."
                read(.temporary)
            }
        }
    }

    /// In READ the sliders for the patch playing are locked, so the editor can't drift from the unit.
    /// (A dump file's patch can still be edited in the editor; nothing about it is sent.)
    var editsLocked: Bool { !sendEnabled && editsGoToUnit }
    @Published var deviceID = 1
    @Published var userSlot = 1
    @Published private(set) var patch: Patch? {
        didSet { onStateChange?(); pushAutomationValues() }   // keeps the plugin's saved state and Logic's values current
    }
    @Published private(set) var source: PatchSource?
    @Published private(set) var status = "READ. Flip the rocker to read the patch now playing (SEND to edit it live). MIDI ports and dump files are under UTILITY."
    var log: [LogEntry] { logStore.entries }
    @Published var dumpPatchNumber = 1 { didSet { showDumpPatch() } }
    @Published private(set) var dumpName: String?
    /// Open sections in the editor. All open by default; `--sections DELAY,EQ` opens only those.
    /// The page shown under the front panel: LEVEL, EQ, MOD, DELAY, REVERB, RSS or COMMON (`--sections NAME`).
    @Published var page = "REVERB"
    static let pages = ["COMMON", "LEVEL", "EQ", "MOD", "DELAY", "REVERB", "RSS"]
    @Published var showUtility = false
    /// Which stored patch the editor shows, when known (for the LCD's big patch number).
    @Published private(set) var shownRef: Writes.PatchRef? {
        didSet {   // the knob follows the patch shown
            switch shownRef {
            case .user(let n): selectIsPreset = false; selectNumber = n
            case .preset(let n): selectIsPreset = true; selectNumber = n
            case nil: break
            }
            updateBlink()
        }
    }
    private var pendingSelectRef: Writes.PatchRef?

    // Stage 3: select and store
    public let panel = PanelState()
    public let logStore = LogStore()
    var selectIsPreset: Bool {
        get { panel.selectIsPreset }
        set { guard patchShownOrExplain() else { return }; panel.selectIsPreset = newValue; knobMoved() }
    }
    var selectNumber: Int {
        get { panel.selectNumber }
        set { panel.selectNumber = newValue; knobMoved() }
    }
    @Published var storeSlot = 128
    @Published var pendingStore: PendingStore?
    @Published private(set) var storeBusy = false
    /// A store that didn't finish (window closed, Logic quit, or the read-back didn't match).
    @Published private(set) var unfinishedStore: StoreJournal?
    /// Plugin: backups and log lines not yet copied into the project's backups/ folder.
    @Published private(set) var unexportedCount = 0
    /// Patch saved with the Logic project, offered on reopen (never sent automatically).
    @Published private(set) var projectPatch: Patch?
    var backupDir: URL { host.backupDir }
    /// The plugin asks for this whenever Logic saves the project.
    public var onStateChange: (() -> Void)?

    private let midi = MIDIManager()
    private var assembler: PatchAssembler?
    private var readTarget: ReadTarget?
    private var readTimeout: DispatchWorkItem?
    /// The read in progress is a background name read, which the patch you're pointing at may interrupt.
    private var readIsBackground = false
    /// Set for reads that feed the store flow instead of the editor.
    private var readCompletion: ((Patch) -> Void)?
    private var dump: BulkDump?

    /// Live-edit throttle: the newest value per parameter waits here; one message goes out per tick.
    /// 20 ms is the gap Roland's one-way transfer procedure asks for between DT1 messages (booklet p. 20).
    static let sendInterval: TimeInterval = 0.020
    private var pending: [Int: Int] = [:]
    private var pendingOrder: [Int] = []
    private var timer: Timer?

    private var sentLog: URL { host.sentLogURL }
    private var lockFD: Int32 = -1

    deinit {
        timer?.invalidate()
        if lockFD >= 0 { flock(lockFD, LOCK_UN); close(lockFD) }
    }

    public init(host: EditorHost) {
        self.host = host
        for dir in [host.backupDir, host.sentLogURL.deletingLastPathComponent(), host.journalURL.deletingLastPathComponent()] {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        midi.onSysex = { [weak self] m in self?.received(m) }
        midi.onSetupChanged = { [weak self] in self?.refreshPorts() }
        refreshPorts()
        // Default to the ports chosen last time, if present (a Logic project's own ports replace these).
        let saved = UserDefaults.standard
        inPort = sources.first { $0.name == saved.string(forKey: Self.inPortKey) }
        outPort = destinations.first { $0.name == saved.string(forKey: Self.outPortKey) }
        // .common run-loop modes: a timer in the default mode doesn't fire while the mouse is dragging a slider
        // (the run loop is in event-tracking mode), so edits would only go out on mouse-up.
        let t = Timer(timeInterval: Self.sendInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.flushOne() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        loadJournal()
        refreshUnexported()
        guard !host.isPlugin else { return }
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--sections"), i + 1 < args.count {
            let first = String(args[i + 1].uppercased().split(separator: ",").first ?? "REVERB")
            let map = ["LEVELS": "LEVEL", "OUTPUT LEVELS": "LEVEL", "MODULATION": "MOD"]
            page = map[first] ?? first
        }
        if let i = args.firstIndex(of: "--dump"), i + 1 < args.count {
            let patch = args.firstIndex(of: "--patch").flatMap { j in j + 1 < args.count ? Int(args[j + 1]) : nil }
            openDump(at: URL(fileURLWithPath: args[i + 1]), patch: patch)
        }
        // Screenshot hook: point the knob at another patch (browsing). Turning the knob never sends anything.
        if let i = args.firstIndex(of: "--browse"), i + 1 < args.count, let n = Int(args[i + 1]), (1...128).contains(n) {
            selectNumber = n
        }
        // Screenshot hooks: start typing on the display (nothing is sent until Return).
        if args.contains("--type-number") { beginNumberEntry() }
        if let i = args.firstIndex(of: "--type-name"), i + 1 < args.count, let c = Int(args[i + 1]) {
            beginNameEntry(cursor: c)
            if args.contains("--cursor-phase") { blinkOn = false }
        }
        // Test hook: show in the log what a store would send. Sending is always off at launch, so this can't write.
        if args.contains("--dry-run-store") {
            precondition(!sendEnabled)
            beginStore()
            selectOnUnit()
        }
    }

    func refreshPorts() {
        sources = midi.sources()
        destinations = midi.destinations()
        if let p = inPort, !sources.contains(p) { inPort = nil }
        if let p = outPort, !destinations.contains(p) { outPort = nil }
    }

    /// Live edits only make sense when the controls show the patch that's playing.
    var editsGoToUnit: Bool { source == .unit(.temporary) }

    // MARK: Reading

    /// `quiet`: a background read (patch names) that leaves the status line alone, even if the unit doesn't answer.
    func read(_ target: ReadTarget, quiet: Bool = false, then completion: ((Patch) -> Void)? = nil) {
        let msg: [UInt8]
        do { msg = try Messages.readPatch(target, deviceID: deviceID) } catch { note("\(error)"); return }
        guard transmit(msg, purpose: "read \(target)") else { return }
        assembler = PatchAssembler(base: target.address)
        readTarget = target
        readCompletion = completion
        readIsBackground = quiet
        if !quiet { status = "Reading \(target)..." }
        readTimeout?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let a = self.assembler else { return }
                let problem = a.received == 0
                    ? "The SX-700 didn't answer. Check it's on and on its normal screen, the MIDI cables both ways, and Device ID 1."
                    : "Only part of the reply arrived within 3 s (\(a.received) of \(Messages.patchSize) bytes). Try again."
                if quiet { self.nameSweepFailures += 1 } else { self.status = problem }
                self.note((quiet ? "(name read) " : "") + problem)
                self.assembler = nil
                self.selectingRef = nil
                if self.readCompletion != nil {
                    self.readCompletion = nil
                    if self.storeBusy {          // (a browsing read has nothing to stop)
                        self.storeBusy = false
                        self.note("store stopped: nothing was written")
                    }
                }
            }
        }
        readTimeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    private func received(_ m: [UInt8]) {
        if let on = Messages.bypassState(fromReply: m) {
            bypassOn = on
            onAutomatable?(.bypass, on ? 1 : 0, false)
            if status.hasPrefix("BYPASS") { status = on ? "BYPASS is on (the unit passes the sound through)." : "BYPASS is off." }
            return
        }
        // the rest of the system data that follows the six settings: not used
        if let d = DT1(m), d.address.bytes[0] == 0, (1...2).contains(d.address.bytes[1]), d.address.bytes[2] == 0 { return }
        if let (bank, n) = Messages.patchNumber(fromReply: m) {
            shownRef = bank == "U" ? .user(n) : .preset(n)
            note("the unit is on \(bank)\(String(format: "%03d", n))")
            return
        }
        guard let d = DT1(m), var a = assembler, let target = readTarget else {
            note("received \(m.count) bytes (not part of a read): \(Self.hex(Array(m.prefix(12))))...")
            return
        }
        guard a.add(d) else { note("received DT1 at \(d.address), not for this read"); return }
        assembler = a
        if a.badChecksums > 0 { note("bad checksum in reply at \(d.address)") }
        if let p = a.patch {
            readTimeout?.cancel()
            assembler = nil
            if let done = readCompletion {
                readCompletion = nil
                note("received \(Messages.patchSize) bytes for \(target)")
                done(p)
                return
            }
            patch = p
            source = .unit(target)
            startNameSweep()            // the unit answers: read every User patch's name in the background, once
            if target == .temporary, let ref = pendingSelectRef {      // just selected: unedited, so remember its name
                browseNames[Self.key(ref)] = (p.algorithm, Self.nameBytes(p))
            }
            switch target {
            case .user(let n): shownRef = .user(n)
            case .temporary: shownRef = pendingSelectRef
            }
            pendingSelectRef = nil
            selectingRef = nil
            onStateChange?()
            if target == .temporary {      // also ask which patch it is, for the display's big number
                transmit(Messages.readPatchNumber(deviceID: deviceID), purpose: "read current patch number")
                transmit(Messages.readSystem(deviceID: deviceID), purpose: "read system settings (BYPASS)")
            }
            pending.removeAll(); pendingOrder.removeAll()
            status = "Read \(target): \"\(p.nameLatin1.trimmingCharacters(in: .whitespaces))\""
            note("received \(Messages.patchSize) bytes for \(target)")
        }
    }

    // MARK: Offline dump browsing (read only)

    func openDumpFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = []
        panel.allowsOtherFileTypes = true
        panel.message = "Choose an SX-700 bulk dump (.syx). It is only read."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openDump(at: url)
    }

    /// Also used by the launch arguments `--dump <file.syx> [--patch <n>]`.
    func openDump(at url: URL, patch: Int? = nil) {
        guard let data = try? Data(contentsOf: url) else { status = "Couldn't read \(url.lastPathComponent)."; return }
        if let patch, (1...128).contains(patch) { dumpPatchNumber = patch }
        let d = BulkDump(bytes: [UInt8](data))
        // A bulk dump holds all 128; a slot backup or RQ1 reply holds one.
        guard let first = (1...128).first(where: { d.patch($0) != nil }) else {
            status = "That file doesn't contain any SX-700 User patch."; return
        }
        if d.patch(dumpPatchNumber) == nil { dumpPatchNumber = first }
        dump = d
        dumpName = url.lastPathComponent
        note("opened \(url.lastPathComponent): \(d.messages.count) messages, \(d.badChecksums) bad checksums")
        showDumpPatch()
    }

    private func showDumpPatch() {
        guard let d = dump, let name = dumpName, let p = d.patch(dumpPatchNumber) else { return }
        patch = p
        source = .dumpFile(name, dumpPatchNumber)
        shownRef = .user(dumpPatchNumber)
        pending.removeAll(); pendingOrder.removeAll()
        status = "Showing U\(dumpPatchNumber) from the file. Edits here aren't sent: they'd go to whatever is playing."
    }

    // MARK: Live editing

    func value(_ spec: ParamSpec) -> Int { patch?.word(spec.offset) ?? 0 }

    /// Changes an effect's type on the unit: one live edit of the block's Type word; the unit then sets up the new
    /// type itself (keeps shared settings between related types, loads defaults otherwise; tested 2026-11-26), and the
    /// editor reads the patch back to show what the unit chose. Only for the patch playing, in SEND. Types that need
    /// algorithm C1 (Modulation 10, Delay 7) aren't offered, and C1 patches can't change type here.
    func setType(block: String, to type: Int) {
        guard let p = patch, editsGoToUnit, sendEnabled, !storeBusy else { return }
        let offsets = ["MOD": Modulation.typeOffset, "DELAY": Delay.typeOffset, "REVERB": Reverb.typeOffset, "RSS": RSS.typeOffset]
        guard let o = offsets[block], p.word(o) != type else { return }
        guard let msg = try? Messages.liveEdit(offset: o, value: type, deviceID: deviceID) else { return }
        pending.removeAll(); pendingOrder.removeAll()
        guard transmit(msg, purpose: String(format: "change %@ type to %d (0x%03X)", block, type, o)) else { return }
        status = "Changed the \(block.lowercased()) type; reading what the unit set up..."
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            MainActor.assumeIsolated { self?.read(.temporary) }
        }
    }

    /// Changes the algorithm: one 2-nibble live edit at 60 00 22 (tested 2026-11-26; the unit order stays as it is).
    /// C1 isn't offered and C1 patches can't change here (their Delay and Modulation are merged).
    func setAlgorithm(_ value: Int) {
        guard var p = patch, !editsLocked, p.algorithm != 18, p.algorithm != value, (0...17).contains(value),
              Algorithms.conflict(p, algorithm: value) == nil else { return }
        p.setAlgorithm(value)
        guard editsGoToUnit else { patch = p; status = "Algorithm changed in the editor's copy (it isn't the patch playing)."; return }
        guard !storeBusy, let msg = try? Messages.algorithmEdit(value, deviceID: deviceID) else { return }
        guard transmit(msg, purpose: "change algorithm to \(Tables.algorithms[value])") else { return }
        patch = p
        status = "Algorithm \(Tables.algorithms[value]) (not stored; WRITE stores it). The unit's screen updates when it's redrawn."
    }

    /// Changes the effect order: puts an effect into a unit and moves the one it replaces to where that effect was.
    /// Sent as the whole patch (TemporaryLoad), so no unit ever holds the same effect twice. Tested 2026-11-26 (U8,
    /// units 2 and 3 swapped): only the two unit words changed. The unit's COMMON screen may look garbled until it's
    /// redrawn (turning the patch dial one step and back, without selecting, redrew it).
    func placeEffector(_ effector: Int, inUnit unit: Int) {
        guard var p = patch, !editsLocked, !storeBusy, p.algorithm != 18, p.placeEffector(effector, inUnit: unit) else { return }
        patch = p
        let order = p.units.map { Tables.effectors[$0] ?? "?" }.joined(separator: " → ")
        guard editsGoToUnit else { status = "Order changed in the editor's copy (it isn't the patch playing): \(order)"; return }
        pending.removeAll(); pendingOrder.removeAll()      // any queued live edits are already in `p`
        storeBusy = true
        status = "Sending the new order to the unit..."
        sendLoadSequence(TemporaryLoad.messages(for: p, deviceID: deviceID), purpose: "effect order \(order) (load playing patch)") { [weak self] ok in
            guard let self else { return }
            self.storeBusy = false
            self.status = ok ? "Order \(order) on the unit (not stored; WRITE stores it). If the unit's screen looks garbled, "
                               + "turn its patch dial one step and back to redraw it."
                             : "The order change stopped part way. Push the NUMBER/VALUE knob to reload what the unit holds."
        }
    }

    /// Changes a control assign's target (assign 0...2): one live edit of its Target word, then a read of the playing
    /// patch, so the editor shows whatever the unit does with Min and Max. Off the unit, only the editor's copy.
    func setControlTarget(assign: Int, to code: Int) {
        guard var p = patch, !editsLocked, (0..<3).contains(assign) else { return }
        let o = ControlAssign.offset(assign: assign, field: 0)
        guard p.word(o) != code, !ControlAssign.notTargetable.contains(code) else { return }
        guard editsGoToUnit else { p.setWord(o, code); patch = p; return }
        guard sendEnabled, !storeBusy, let msg = try? Messages.liveEdit(offset: o, value: code, deviceID: deviceID) else { return }
        pending.removeAll(); pendingOrder.removeAll()
        guard transmit(msg, purpose: String(format: "control assign %d target = %@ (%d)", assign + 1,
                                            ControlAssign.targetName(code), code)) else { return }
        status = "Changed control assign \(assign + 1)'s target; reading what the unit set..."
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            MainActor.assumeIsolated { self?.read(.temporary) }
        }
    }

    /// Changes Harmonist scale-table entries (raw 0...48 = -24...+24 semitones). The unit ignores live edits of the
    /// table (tested 2026-11-26), so the whole patch goes (TemporaryLoad), as tested on U91 the same day.
    func setScaleEntries(_ indices: [Int], to raw: Int) {
        guard var p = patch, !editsLocked, !storeBusy, (0...48).contains(raw) else { return }
        let changed = indices.filter { (0..<48).contains($0) && p.scaleEntry($0) != raw }
        guard !changed.isEmpty else { return }
        for i in changed { p.setScaleEntry(i, raw) }
        patch = p
        guard editsGoToUnit else { status = "Scale table changed in the editor's copy (it isn't the patch playing)."; return }
        pending.removeAll(); pendingOrder.removeAll()
        storeBusy = true
        status = "Sending the scale table to the unit..."
        let what = String(format: "scale table %d entr%@ = %+d semi", changed.count, changed.count == 1 ? "y" : "ies", raw - 24)
        sendLoadSequence(TemporaryLoad.messages(for: p, deviceID: deviceID), purpose: what + " (load playing patch)") { [weak self] ok in
            guard let self else { return }
            self.storeBusy = false
            self.status = ok ? "Scale table on the unit (not stored; WRITE stores it). It's what the Harmonist plays "
                               + "for a voice whose interval shows USER."
                             : "The table change stopped part way. Push the NUMBER/VALUE knob to reload what the unit holds."
        }
    }

    /// Type codes offered for a block: the ones the patch's algorithm family allows (manual p. 26). C1: none.
    func typeChoices(block: String) -> [Int] {
        guard let p = patch, p.algorithm != 18 else { return [] }
        return Algorithms.allowedTypes(block: block, family: Algorithms.family(p.algorithm))
    }

    func set(_ spec: ParamSpec, _ newValue: Int) {
        guard !spec.readOnly, var p = patch else { return }
        let v = min(max(newValue, spec.range.lowerBound), spec.range.upperBound)
        guard p.word(spec.offset) != v else { return }
        p.setWord(spec.offset, v)
        patch = p
        if pending[spec.offset] == nil { pendingOrder.append(spec.offset) }
        pending[spec.offset] = v
        if !automationApplying {          // a move made in the plugin: Logic may record it
            for param in Automation.params(forOffset: spec.offset, slots: automationSlots, in: p) {
                if let s = Automation.spec(param, slots: automationSlots, in: p) {
                    onAutomatable?(param, Automation.au(fromRaw: v, param: param, spec: s), true)
                }
            }
        }
    }

    // MARK: Logic automation (owner's choices 2026-11-28: BYPASS, the five on/offs, Output L/R and Auto 1-8 assigned
    // in the plugin; automation never changes the patch; moves made in the plugin can be recorded)

    /// What Auto 1-8 control. Saved with the project.
    @Published var automationSlots: [Automation.Target?] = Array(repeating: nil, count: 8) {
        didSet { onStateChange?(); pushAutomationValues() }
    }
    /// The plugin listens: (parameter, Logic's value, true for a move made in the plugin, which Logic may record).
    public var onAutomatable: ((Automation.Param, Float, Bool) -> Void)?
    /// The plugin keeps the settings each parameter controls now, to show values in Logic.
    public var onAutomationSpecs: (([Automation.Param: ParamSpec]) -> Void)?
    private var automationApplying = false

    func assignAutomation(slot: Int, to target: Automation.Target?) {
        guard automationSlots.indices.contains(slot) else { return }
        automationSlots[slot] = target
    }

    /// A parameter's value for Logic, from the patch shown (nil if it controls nothing now).
    public func automationValue(_ param: Automation.Param) -> Float? {
        if param == .bypass { return bypassOn ? 1 : 0 }
        guard let p = patch, let s = Automation.spec(param, slots: automationSlots, in: p) else { return nil }
        return Automation.au(fromRaw: p.word(s.offset), param: param, spec: s)
    }

    /// From Logic's automation: a live edit of the patch playing, only in SEND and never during a store. Settings the
    /// current effect types don't have are ignored.
    public func applyAutomation(_ param: Automation.Param, value: Float) {
        guard editsGoToUnit, sendEnabled, !storeBusy else { return }
        if param == .bypass {
            let on = value >= 0.5
            guard on != bypassOn else { return }
            if transmit(Messages.bypass(on, deviceID: deviceID), purpose: "BYPASS \(on ? "on" : "off") (automation)") {
                bypassOn = on
            }
            return
        }
        guard let p = patch, let s = Automation.spec(param, slots: automationSlots, in: p) else { return }
        let raw = Automation.raw(fromAU: value, param: param, spec: s)
        guard p.word(s.offset) != raw else { return }
        automationApplying = true
        set(s, raw)
        automationApplying = false
    }

    /// Tells the plugin every parameter's value (not to be recorded) and what each controls now.
    private func pushAutomationValues() {
        guard onAutomatable != nil || onAutomationSpecs != nil else { return }
        // what each parameter controls first, so the value text Logic asks for with each new value is already right
        var specs: [Automation.Param: ParamSpec] = [:]
        for param in Automation.Param.allCases {
            if let s = Automation.displaySpec(param, slots: automationSlots, in: patch) { specs[param] = s }
        }
        onAutomationSpecs?(specs)
        for param in Automation.Param.allCases {
            if let v = automationValue(param) { onAutomatable?(param, v, false) }
        }
    }

    /// Ask for the values again (the plugin, once it's listening).
    public func refreshAutomation() { pushAutomationValues() }

    /// Renames the patch. If the editor shows the patch playing (and SEND is on), the whole patch goes to the unit's
    /// playing area, then End Of Bulk and a Sound Change Request (TemporaryLoad, tested 2026-11-26). Per-character
    /// name messages are never used: they garbled the playing patch. Nothing is stored; WRITE stores it.
    func setName(_ text: String) {
        guard var p = patch, !editsLocked else { return }
        let clean = String(text.filter(Messages.isNameCharacter).prefix(16))
        guard !p.setName(clean).isEmpty else { return }
        patch = p
        guard editsGoToUnit else { status = "Renamed in the editor's copy (it isn't the patch playing)."; return }
        // any live edits still queued are already in `p`, which goes out whole
        pending.removeAll(); pendingOrder.removeAll()
        storeBusy = true
        status = "Sending the renamed patch to the unit..."
        sendLoadSequence(TemporaryLoad.messages(for: p, deviceID: deviceID), purpose: "rename (load playing patch)") { [weak self] ok in
            guard let self else { return }
            self.storeBusy = false
            self.status = ok ? "Renamed on the unit (not stored; WRITE stores it). The unit shows the new name when "
                               + "its patch screen is redrawn (e.g. LEVEL, then EXIT)."
                             : "The rename stopped part way. Push the NUMBER/VALUE knob to reload what the unit holds."
        }
    }

    private func sendLoadSequence(_ msgs: [[UInt8]], purpose: String, done: @escaping (Bool) -> Void) {
        guard let first = msgs.first else { done(true); return }
        guard sendEnabled, let out = outPort else { note("not sent (READ or no port), \(purpose)"); done(false); return }
        do { try midi.sendTemporaryLoad(first, to: out) } catch { note("BLOCKED or failed, \(purpose): \(error)"); done(false); return }
        note("sent on \(out.name), \(purpose): \(Self.hex(Array(first.prefix(12))))... (\(first.count) bytes)")
        appendSentLog(first, purpose: purpose, port: out.name)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
            MainActor.assumeIsolated { self?.sendLoadSequence(Array(msgs.dropFirst()), purpose: purpose, done: done) }
        }
    }

    private func flushOne() {
        guard !pendingOrder.isEmpty, !storeBusy else { return }
        let offset = pendingOrder.removeFirst()
        guard let v = pending.removeValue(forKey: offset) else { return }
        let msg: [UInt8]
        let label: String
        if offset < 0 {             // a name character
            let i = -offset - 1
            do { msg = try Messages.liveNameCharacter(index: i, byte: UInt8(v), deviceID: deviceID) } catch { note("\(error)"); return }
            label = "live edit name[\(i + 1)] = \"\(Character(UnicodeScalar(UInt8(v))))\""
        } else {
            do { msg = try Messages.liveEdit(offset: offset, value: v, deviceID: deviceID) } catch { note("\(error)"); return }
            label = String(format: "live edit 0x%03X = %d", offset, v)
        }
        if !editsGoToUnit {
            note("not sent (\(label)): the controls show \(source?.description ?? "no patch"), not the patch playing")
            return
        }
        // The unit rewrites a Harmonist voice's scale table when its Scale, Key or Interval changes (tested 2026-11-26
        // on U91: Invl1 +3rd -> +4th rewrote rows 1V and 1v), so read the patch back to show the new table.
        if transmit(msg, purpose: label), let t = patch?.word(Modulation.typeOffset), t == 3 || t == 6,
           (0x0E4...(t == 3 ? 0x0F0 : 0x0F8)).contains(offset) {
            rereadAfterHarmonistEdit()
        }
    }

    private var harmonistReread: DispatchWorkItem?
    /// One read, 0.6 s after the last Scale/Key/Interval edit (not during a drag).
    private func rereadAfterHarmonistEdit() {
        harmonistReread?.cancel()
        let w = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.pendingOrder.isEmpty, !self.storeBusy, self.editsGoToUnit else { return }
                self.status = "The unit rewrites the scale table for Scale/Key/Interval changes; reading it..."
                self.read(.temporary)
            }
        }
        harmonistReread = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w)
    }

    // MARK: Front panel

    func stepPage(_ delta: Int) {
        guard let i = Self.pages.firstIndex(of: page) else { page = "LEVEL"; return }
        page = Self.pages[(i + delta + Self.pages.count) % Self.pages.count]
    }

    /// Whether an effect is switched on in the patch shown (lights its button, as on the unit).
    func effectOn(_ page: String) -> Bool {
        guard let p = patch else { return false }
        switch page {
        case "EQ": return p.word(EQ.ctlOffset) == 1
        case "MOD": return p.word(Modulation.ctlOffset) == 1
        case "DELAY": return p.word(Delay.ctlOffset) == 1
        case "REVERB": return p.word(Reverb.ctlOffset) == 1
        case "RSS": return p.word(RSS.ctlOffset) == 1
        default: return false
        }
    }

    /// What the LCD shows: the unit's main screen for the patch in the editor. While the knob points at another
    /// patch (browsing, as on the unit) it shows that patch, and the name row blinks: `nameVisible` is the blink phase.
    func lcd(blinkOn: Bool = true) -> LCDScreen {
        var s = baseLCD(nameVisible: lcdEntry == nil ? blinkOn : true)
        switch lcdEntry {
        case .number(let digits, let preset, _)?:
            s.setBank(preset ? "P" : "U")
            s.setBigDigits(blinkOn ? Array(digits) : [])          // the number blinks while it's being typed
        case .name(let chars, let cursor)?:
            s.setLine2(chars, cursorShownAt: blinkOn ? nil : cursor)
        case nil: break
        }
        return s
    }

    // MARK: Typing on the LCD (click the number or the name)

    enum LCDEntry: Equatable {
        /// `fresh`: nothing typed yet, so the first digit (or Delete) replaces the whole number.
        case number(digits: String, preset: Bool, fresh: Bool)
        case name(chars: [Character], cursor: Int)
    }
    enum LCDKey: Equatable { case text(String), backspace, forwardDelete, left, right, enter, escape }

    private(set) var lcdEntry: LCDEntry? {
        get { panel.lcdEntry }
        set { panel.lcdEntry = newValue; updateBlink() }
    }

    /// Before anything is shown (the display says FX-700 Editor), no patch can be chosen: the unit has to be read
    /// (READ on the rocker) or a dump file opened first.
    private func patchShownOrExplain() -> Bool {
        if patch != nil { return true }
        status = "Nothing is shown yet: press READ on the rocker to read the unit, or open a dump file in UTILITY."
        return false
    }

    func beginNumberEntry() {
        guard patchShownOrExplain() else { return }
        lcdEntry = .number(digits: String(format: "%03d", selectNumber), preset: selectIsPreset, fresh: true)
        status = "Type the patch number (U or P picks the bank), then Return. Esc cancels."
    }

    func beginNameEntry(cursor: Int? = nil) {
        guard let p = patch else { return }
        guard !editsLocked else { status = "Flip the rocker to SEND to rename the patch playing."; return }
        let chars = Array(p.nameLatin1.padding(toLength: 16, withPad: " ", startingAt: 0).prefix(16))
        let end = min(15, (chars.lastIndex(where: { $0 != " " }) ?? -1) + 1)
        lcdEntry = .name(chars: chars, cursor: cursor.map { min(max($0, 0), 15) } ?? end)
        status = "Type the name (16 characters, ← → move the cursor), then Return to rename. Esc cancels."
    }

    /// NAME on the panel: starts typing the name on the display, or, pressed again while naming, leaves naming
    /// without renaming (Return or a knob push renames).
    var isNaming: Bool { if case .name = lcdEntry { return true } else { return false } }
    /// The rocker's side that's already down, pressed again: read the patch now playing again (changes nothing).
    func readAgain() {
        guard !storeBusy else { return }
        status = "Reading the patch now playing again..."
        read(.temporary)
    }

    func toggleNameEntry() {
        if case .name = lcdEntry { cancelLCDEntry(); status = "Left naming; the name wasn't changed." }
        else { beginNameEntry() }
    }

    func cancelLCDEntry() {
        guard lcdEntry != nil else { return }
        lcdEntry = nil
        status = "Typing on the display cancelled."
    }

    /// One key while typing on the display. Returns false for keys it doesn't use (they go on to Logic).
    func lcdKey(_ key: LCDKey) -> Bool {
        switch lcdEntry {
        case nil:
            return false
        case .number(var digits, var preset, var fresh)?:
            switch key {
            case .text(let s):
                for c in s.uppercased() {
                    if c == "U" { preset = false }
                    else if c == "P" { preset = true }
                    else if c.isASCII, c.isNumber {
                        if fresh { digits = ""; fresh = false }
                        if digits.count < 3 { digits.append(c) }
                    }
                }
            case .backspace, .forwardDelete:
                if fresh || key == .forwardDelete { digits = "" } else if !digits.isEmpty { digits.removeLast() }
                fresh = false
            case .enter:
                guard let n = Int(digits), (1...128).contains(n) else {
                    status = "Type a number from 1 to 128, then Return."; return true
                }
                lcdEntry = nil
                selectIsPreset = preset
                selectNumber = n
                knobPush()                          // the same as turning the knob there and pushing it
                return true
            case .escape:
                cancelLCDEntry(); return true
            case .left, .right:
                return true
            }
            lcdEntry = .number(digits: digits, preset: preset, fresh: fresh)
            return true
        case .name(var chars, var cursor)?:
            switch key {
            case .text(let s):
                for c in s where Messages.isNameCharacter(c) {
                    chars[cursor] = c
                    cursor = min(cursor + 1, 15)
                }
            case .backspace:
                if cursor > 0 { cursor -= 1 }
                chars[cursor] = " "
            case .forwardDelete:
                chars[cursor] = " "
            case .left: cursor = max(cursor - 1, 0)
            case .right: cursor = min(cursor + 1, 15)
            case .enter:
                lcdEntry = nil
                let text = String(chars)
                if text != patch?.nameLatin1.padding(toLength: 16, withPad: " ", startingAt: 0) {
                    // keep leading spaces (factory names start with one); trailing ones are padding
                    setName(String(text.reversed().drop(while: { $0 == " " }).reversed()))
                } else {
                    status = "The name didn't change."
                }
                return true
            case .escape:
                cancelLCDEntry(); return true
            }
            lcdEntry = .name(chars: chars, cursor: cursor)
            return true
        }
    }

    private func baseLCD(nameVisible: Bool) -> LCDScreen {
        if isBrowsing {
            return otherPatchScreen(knobRef, nameVisible: nameVisible, unknownName: "                ")   // blank until its name is read
        }
        if let sel = selectingRef, sel == knobRef, sel != shownRef {     // selected, its read on the way: steady
            return otherPatchScreen(sel, nameVisible: true, unknownName: "                ")
        }
        guard let p = patch else { return .text(" FX-700  EDITOR", sendEnabled ? "      SEND" : "      READ") }
        var bank: Character?, number: Int?
        switch shownRef {
        case .user(let n): bank = "U"; number = n
        case .preset(let n): bank = "P"; number = n
        case nil: break
        }
        let algo = Tables.algorithms.indices.contains(p.algorithm) ? Tables.algorithms[p.algorithm] : nil
        let name = stride(from: 0, to: 0x20, by: 2).map { UInt8(p.byte($0)) }
        return .patchScreen(bank: bank, number: number, algorithm: algo, nameBytes: name)
    }

    // MARK: Ownership (only one editor sends to the unit at a time)

    private func acquireOwnership() -> Bool {
        guard lockFD < 0 else { return true }
        let fd = open(host.lockURL.path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { return true }              // can't lock: don't block the user
        if flock(fd, LOCK_EX | LOCK_NB) != 0 { close(fd); return false }
        lockFD = fd
        return true
    }

    private func releaseOwnership() {
        guard lockFD >= 0 else { return }
        flock(lockFD, LOCK_UN); close(lockFD); lockFD = -1
    }

    // MARK: Store journal

    private func writeJournal(_ j: StoreJournal) {
        if let data = try? JSONEncoder().encode(j) { try? data.write(to: host.journalURL, options: .atomic) }
    }

    private func markJournal(_ state: String) {
        guard let data = try? Data(contentsOf: host.journalURL),
              var j = try? JSONDecoder().decode(StoreJournal.self, from: data) else { return }
        j.state = state
        writeJournal(j)
        unfinishedStore = j
    }

    private func clearJournal() {
        try? FileManager.default.removeItem(at: host.journalURL)
        unfinishedStore = nil
    }

    private func loadJournal() {
        guard let data = try? Data(contentsOf: host.journalURL),
              let j = try? JSONDecoder().decode(StoreJournal.self, from: data) else { return }
        unfinishedStore = j
        note("a store into U\(j.slot) started \(j.started) wasn't confirmed (\(j.state)); backup: \(j.backupFile)")
    }

    /// Loads the unfinished store's backup into the editor and starts the normal store flow (backup, confirm, verify).
    func restoreUnfinishedStore() {
        guard let j = unfinishedStore else { return }
        openDump(at: URL(fileURLWithPath: j.backupFile), patch: j.slot)
        storeSlot = j.slot
        status = "Loaded the backup of U\(j.slot). Click Store... to put it back (you'll confirm first)."
    }

    func dismissUnfinishedStore() {
        note("unfinished-store warning for U\(unfinishedStore?.slot ?? 0) dismissed")
        clearJournal()
    }

    // MARK: Export (plugin: copy backups and the send log into the project's backups/ folder)

    private func exportCandidates() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: host.backupDir, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "syx" || $0.lastPathComponent.hasSuffix(".manifest.json") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func exportedNames() -> Set<String> {
        guard let d = try? Data(contentsOf: host.exportRecordURL), let a = try? JSONDecoder().decode([String].self, from: d) else { return [] }
        return Set(a)
    }

    func refreshUnexported() {
        let done = exportedNames()
        unexportedCount = exportCandidates().filter { $0.pathExtension == "syx" && !done.contains($0.lastPathComponent) }.count
    }

    func exportBackupsAndLog() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Export here"
        panel.message = "Choose the project's backups folder (SX-700 Editor/backups). Existing files are never overwritten."
        let suggested = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("SX-700 Editor/backups")
        if FileManager.default.fileExists(atPath: suggested.path) { panel.directoryURL = suggested }
        guard panel.runModal() == .OK, let dir = panel.url else { return }
        var copied = 0, skipped = 0
        var done = exportedNames()
        for f in exportCandidates() {
            let target = dir.appendingPathComponent(f.lastPathComponent)
            if FileManager.default.fileExists(atPath: target.path) { skipped += 1; done.insert(f.lastPathComponent); continue }
            if (try? FileManager.default.copyItem(at: f, to: target)) != nil { copied += 1; done.insert(f.lastPathComponent) }
        }
        // The send log is copied under a dated name so earlier exports are never overwritten.
        if FileManager.default.fileExists(atPath: sentLog.path) {
            let stamp = { let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"; return f.string(from: Date()) }()
            try? FileManager.default.copyItem(at: sentLog, to: dir.appendingPathComponent("plugin_sent_messages_\(stamp).jsonl"))
        }
        if let d = try? JSONEncoder().encode(Array(done).sorted()) { try? d.write(to: host.exportRecordURL) }
        refreshUnexported()
        status = "Exported \(copied) file(s) to \(dir.path) (\(skipped) already there), plus the send log."
        note(status)
    }

    func revealDataFolder() { NSWorkspace.shared.activateFileViewerSelecting([host.backupDir]) }

    // MARK: Project state (saved with the Logic project by the plugin)

    private struct ProjectState: Codable {
        var inPort: String?
        var outPort: String?
        var deviceID: Int
        var storeSlot: Int
        var patch: [UInt8]?
        var automationSlots: [Automation.Target?]?        // Auto 1-8 (projects saved before 2026-11-28: none)
    }

    /// What the plugin saves: port names, device ID and store slot; with `includePatch` (a setting the user saves
    /// from the plugin window's settings menu) also the patch shown. The Logic project itself keeps no patch.
    public func projectState(includePatch: Bool = false) -> Data? {
        try? JSONEncoder().encode(ProjectState(inPort: inPort?.name, outPort: outPort?.name, deviceID: deviceID,
                                               storeSlot: storeSlot, patch: includePatch ? patch?.nibbles : nil,
                                               automationSlots: automationSlots))
    }

    /// Restores ports and settings. A patch (only in a setting the user saved and now loads) is offered, never sent;
    /// `offerPatch` false (opening a project) ignores any patch, e.g. in projects saved by earlier versions.
    public func restoreProjectState(_ data: Data, offerPatch: Bool = true) {
        guard let st = try? JSONDecoder().decode(ProjectState.self, from: data) else { return }
        if let n = st.inPort, let p = sources.first(where: { $0.name == n }) { inPort = p }
        if let n = st.outPort, let p = destinations.first(where: { $0.name == n }) { outPort = p }
        deviceID = st.deviceID
        storeSlot = st.storeSlot
        if let a = st.automationSlots, a.count == 8 { automationSlots = a }
        if offerPatch, let b = st.patch, b.count == Patch.nibbleCount {
            projectPatch = Patch(nibbles: b)
            note("the loaded setting has a patch: \"\(Patch(nibbles: b).nameLatin1)\" (not sent)")
        }
    }

    /// Shows the project's saved patch in the editor. Sends nothing; to hear it, store it or edit live after a read.
    func showProjectPatch() {
        guard let p = projectPatch else { return }
        patch = p
        source = .dumpFile("saved with this project", 0)
        shownRef = nil
        pending.removeAll(); pendingOrder.removeAll()
        status = "Showing the patch saved with this project. Nothing was sent."
    }

    func dismissProjectPatch() { projectPatch = nil }

    // MARK: Select and store (Stage 3)

    var selectLabel: String { (selectIsPreset ? "P" : "U") + String(format: "%03d", selectNumber) }

    // MARK: Browsing with the knob (as on the unit: the number changes, the name row blinks until the knob is pushed)

    /// The patch the knob points at.
    var knobRef: Writes.PatchRef { selectIsPreset ? .preset(selectNumber) : .user(selectNumber) }
    /// The knob points at a different patch from the one shown, and it hasn't been selected yet.
    var isBrowsing: Bool { shownRef != nil && knobRef != shownRef && knobRef != selectingRef }
    /// A patch just selected (pushed / Return / drag released) whose read hasn't arrived yet: the display shows it
    /// steady, not blinking.
    private(set) var selectingRef: Writes.PatchRef? {
        get { panel.selectingRef }
        set { panel.selectingRef = newValue; updateBlink() }
    }
    /// The unit blinks the name row 98 times a minute (counted by the owner), on and off equally.
    static let blinkHalfPeriod: TimeInterval = 60.0 / 98.0 / 2

    /// Names and algorithms of patches seen so far: stored User patches read while browsing, and any patch (Preset
    /// too) right after it was selected. Keyed "U8", "P2".
    private var browseNames: [String: (algorithm: Int, name: [UInt8])] = [:]
    private var browseWork: DispatchWorkItem?
    private static func key(_ ref: Writes.PatchRef) -> String {
        switch ref { case .user(let n): return "U\(n)"; case .preset(let n): return "P\(n)" }
    }
    private static func nameBytes(_ p: Patch) -> [UInt8] { stride(from: 0, to: 0x20, by: 2).map { UInt8(p.byte($0)) } }

    private func browseInfo(_ ref: Writes.PatchRef) -> (algorithm: Int, name: [UInt8])? {
        if case .user(let n) = ref, case .dumpFile = source, let p = dump?.patch(n) {
            return (p.algorithm, Self.nameBytes(p))
        }
        if case .preset(let n) = ref, (1...128).contains(n) {          // Presets never change: read once, built in
            return (PresetNames.algorithms[n - 1], PresetNames.names[n - 1])
        }
        return browseNames[Self.key(ref)]
    }

    /// The display for a patch that isn't the one shown: its number, and its name and algorithm when known.
    private func otherPatchScreen(_ ref: Writes.PatchRef, nameVisible: Bool, unknownName: String) -> LCDScreen {
        let info = browseInfo(ref)
        let algo = info.flatMap { Tables.algorithms.indices.contains($0.algorithm) ? Tables.algorithms[$0.algorithm] : nil }
        let name = info?.name ?? Array(unknownName.utf8)
        var bank: Character = "U", number = 0
        switch ref { case .user(let n): number = n; case .preset(let n): bank = "P"; number = n }
        return .patchScreen(bank: bank, number: number, algorithm: algo,
                            nameBytes: nameVisible ? name : Array(repeating: 0x20, count: 16))
    }

    // Every User patch's name, read once in the background after the first successful read from the unit (a
    // whole-patch RQ1 each, about 0.6 s, so about 75 s for all 128). It only asks when nothing else is being read
    // or stored, and stops after three unanswered reads (it starts again with the next successful read).
    private var nameSweepTimer: Timer?
    private var nameSweepDone = false
    private var nameSweepFailures = 0
    private func startNameSweep() {
        nameSweepFailures = 0
        guard !nameSweepDone, nameSweepTimer == nil, !host.isScreenshotRun else { return }
        let t = Timer(timeInterval: 0.7, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.nameSweepTick() } }
        RunLoop.main.add(t, forMode: .common)
        nameSweepTimer = t
    }
    private func nameSweepTick() {
        guard let n = (1...128).first(where: { browseNames[Self.key(.user($0))] == nil }) else {
            nameSweepTimer?.invalidate(); nameSweepTimer = nil; nameSweepDone = true
            note("all 128 User patch names read")
            return
        }
        if nameSweepFailures >= 3 {
            nameSweepTimer?.invalidate(); nameSweepTimer = nil
            note("name reads stopped: the unit didn't answer (they start again after the next successful read)")
            return
        }
        guard assembler == nil, !storeBusy, outPort != nil else { return }      // busy: try at the next tick
        read(.user(n), quiet: true) { [weak self] p in
            guard let self else { return }
            self.nameSweepFailures = 0
            self.browseNames[Self.key(.user(n))] = (p.algorithm, Self.nameBytes(p))
            self.panel.namesVersion += 1
        }
    }

    // Dragging the display's number up or down (like turning the knob); letting go selects, like pushing it.
    private var dragBase: Int?
    func dragNumber(by up: CGFloat) {
        guard patchShownOrExplain() else { return }
        if lcdEntry != nil { lcdEntry = nil }
        if dragBase == nil { dragBase = knobIndex }
        setKnobIndex(dragBase! + Int((up / 6).rounded(.towardZero)))     // one patch per 6 points, endless
    }

    /// The knob's place among all 256 patches: U001-U128 = 0-127, P001-P128 = 128-255.
    var knobIndex: Int { PatchOrder.index(knobRef) }
    /// Turning the knob (or dragging the LCD number): endless, U128 runs on into P001 and P128 back into U001, and
    /// the reverse; USER / PRESET follows the bank.
    func stepKnob(by steps: Int) { if patchShownOrExplain() { setKnobIndex(knobIndex + steps) } }
    private func setKnobIndex(_ i: Int) {
        let preset: Bool, n: Int
        switch PatchOrder.ref(at: i) { case .user(let u): (preset, n) = (false, u); case .preset(let p): (preset, n) = (true, p) }
        guard preset != panel.selectIsPreset || n != panel.selectNumber else { return }
        panel.selectIsPreset = preset
        panel.selectNumber = n
        knobMoved()
    }
    func endNumberDrag() {
        guard dragBase != nil else { return }
        dragBase = nil
        if knobRef != shownRef { knobPush() }
    }

    /// After the knob stops on a User patch whose name isn't known, read that stored patch (RQ1, read only) for its
    /// name and algorithm.
    private(set) var blinkOn: Bool {
        get { panel.blinkOn }
        set { panel.blinkOn = newValue }
    }
    private var blinkTimer: Timer?

    /// Run the blink while browsing; stop it (name shown) otherwise.
    /// `restart`: the knob (or a drag) just moved: start the blink over with the name showing, so it only begins to
    /// blink once the knob rests for a beat, as on the unit (fast turning shows every name steadily).
    private func updateBlink(restart: Bool = false) {
        if isBrowsing || lcdEntry != nil {
            if restart { blinkTimer?.invalidate(); blinkTimer = nil }
            guard blinkTimer == nil else { return }
            blinkOn = true
            let t = Timer(timeInterval: Self.blinkHalfPeriod, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.blinkOn.toggle() }
            }
            RunLoop.main.add(t, forMode: .common)       // keeps blinking while a menu is open
            blinkTimer = t
        } else {
            blinkTimer?.invalidate(); blinkTimer = nil
            if !blinkOn { blinkOn = true }
        }
    }

    private func knobMoved() {
        updateBlink(restart: true)
        browseWork?.cancel()
        guard isBrowsing, case .user(let n) = knobRef, browseInfo(knobRef) == nil, case .unit = source else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                // the patch you're pointing at goes first: it may interrupt a background name read (that patch is
                // simply read again later), but not a read you asked for or a store
                guard let self, self.isBrowsing, self.knobRef == .user(n), !self.storeBusy,
                      self.assembler == nil || self.readIsBackground
                else { return }
                self.read(.user(n)) { [weak self] p in
                    guard let self else { return }
                    self.browseNames[Self.key(.user(n))] = (p.algorithm, Self.nameBytes(p))
                    self.panel.namesVersion += 1
                    self.status = self.isBrowsing ? "\(self.selectLabel): push the knob to select it." : self.status
                }
            }
        }
        browseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)   // soon after the knob or a drag pauses
    }

    /// Select a patch on the unit, then read it so the controls show what's playing.
    /// The NUMBER/VALUE knob's push (ENTER): reloads the patch shown when the number is the patch now playing,
    /// otherwise selects the number on the unit (and reads it).
    func knobPush() {
        // pushing the knob while typing on the display is the same as Return (selects the number / renames)
        if lcdEntry != nil { _ = lcdKey(.enter); return }
        guard patchShownOrExplain() else { return }
        let ref: Writes.PatchRef = selectIsPreset ? .preset(selectNumber) : .user(selectNumber)
        if editsGoToUnit, shownRef == ref {
            status = "Reloading \(selectLabel) from the unit..."
            read(.temporary)
        } else {
            selectOnUnit()
        }
    }

    /// BYPASS on the panel: the unit's Bypass (system setting 02, sent through `40 00 02`; tested 2026-11-27). The
    /// light shows what the unit last reported: it's read back after each press and with every READ of the patch.
    /// (The unit doesn't announce its own BYPASS button, so a press there shows here at the next read.)
    @Published private(set) var bypassOn = false
    func toggleBypass() {
        let want = !bypassOn
        guard transmit(Messages.bypass(want, deviceID: deviceID), purpose: "BYPASS \(want ? "on" : "off")") else {
            if !sendEnabled { status = "BYPASS needs SEND: flip the rocker to SEND first." }
            return
        }
        onAutomatable?(.bypass, want ? 1 : 0, true)          // a press in the plugin: Logic may record it
        status = "BYPASS \(want ? "on" : "off"): checking the unit..."
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.transmit(Messages.readSystem(deviceID: self.deviceID), purpose: "read system settings (BYPASS)")
            }
        }
    }

    func selectOnUnit() {
        // SELECT while typing a number on the display: the same as Return
        if case .number = lcdEntry { _ = lcdKey(.enter); return }
        guard patchShownOrExplain() else { return }
        pendingSelectRef = nil
        let ref: Writes.PatchRef = selectIsPreset ? .preset(selectNumber) : .user(selectNumber)
        // a dump file is shown: the knob, a typed number and a drag browse the file (the rocker's READ goes back to
        // the unit); nothing is sent
        if case .dumpFile = source, dump != nil {
            if case .user(let n) = ref, dump?.patch(n) != nil {
                dumpPatchNumber = n                              // shows it (didSet)
            } else {
                status = "\(selectLabel) isn't in \(dumpName ?? "the file"). Press READ on the rocker to go back to the unit."
            }
            return
        }
        guard let msg = try? Writes.selectPatch(ref, deviceID: deviceID) else { return }
        guard transmitWrite(msg, purpose: "select \(selectLabel)") else { return }
        selectingRef = ref          // the display stops blinking: the patch is chosen, its read is on the way
        status = "Selected \(selectLabel); reading it..."
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            MainActor.assumeIsolated {
                self?.pendingSelectRef = ref
                self?.read(.temporary)
            }
        }
    }

    /// Step 1 of a store: back up the target slot (RQ1), then ask for confirmation. Nothing is written yet.
    func beginStore() {
        guard let p = patch else { note("no patch to store"); return }
        let n = storeSlot
        browseNames[Self.key(.user(n))] = nil            // its name may change
        guard let msgs = try? Writes.storePatch(p, toUser: n, deviceID: deviceID),
              let rq1 = try? Messages.readPatch(.user(n), deviceID: deviceID) else { return }
        guard sendEnabled else {
            note("not sent (READ), store into U\(n): back up U\(n) with \(Self.hex(rq1)), then \(msgs.count) messages:")
            msgs.forEach { note("  \(Self.hex(Array($0.prefix(8)))) ... \(Self.hex(Array($0.suffix(2)))) (\($0.count) bytes)") }
            status = "WRITE needs SEND: flip the rocker to SEND first."
            return
        }
        storeBusy = true
        status = "Backing up U\(n) before storing..."
        read(.user(n)) { [weak self] old in
            guard let self else { return }
            do {
                let url = try self.saveBackup(old, slot: n)
                self.note("backup of U\(n) \"\(old.nameLatin1)\" saved: \(url.path)")
                let changed = (0..<Patch.nibbleCount).filter { old.nibbles[$0] != p.nibbles[$0] }
                self.pendingStore = PendingStore(slot: n, newPatch: p, oldName: old.nameLatin1, backupFile: url,
                                                 changedOffsets: changed)
                self.status = "Backed up U\(n). Confirm to store."
            } catch {
                self.note("backup of U\(n) couldn't be saved (\(error)); nothing was written")
                self.storeBusy = false
            }
        }
    }

    func cancelStore() {
        if let s = pendingStore { note("store into U\(s.slot) cancelled; nothing written (backup kept)") }
        pendingStore = nil
        storeBusy = false
        status = "Store cancelled."
    }

    /// Step 2: write the patch (5 DT1 + End Of Bulk, 60 ms apart), then read the slot back and compare.
    func confirmStore() {
        guard let s = pendingStore, let msgs = try? Writes.storePatch(s.newPatch, toUser: s.slot, deviceID: deviceID)
        else { cancelStore(); return }
        pendingStore = nil
        status = "Storing into U\(s.slot)..."
        // Journal first: if the window closes or Logic quits before the read-back verifies, the next open flags the slot.
        writeJournal(StoreJournal(slot: s.slot, backupFile: s.backupFile.path, newName: s.newPatch.nameLatin1,
                                  started: Date(), state: "writing"))
        sendSequence(msgs, purpose: "store U\(s.slot)") { [weak self] ok in
            guard let self else { return }
            guard ok else {
                self.storeBusy = false
                self.markJournal("stopped part way")
                self.note("store into U\(s.slot) stopped part way; restore from \(s.backupFile.lastPathComponent)")
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                MainActor.assumeIsolated {
                    self.read(.user(s.slot)) { back in
                        self.storeBusy = false
                        if back == s.newPatch {
                            self.clearJournal()
                            self.status = "Stored into U\(s.slot) and verified. The unit plays the new version once U\(s.slot) is selected again."
                            self.note("verified: U\(s.slot) reads back exactly as written")
                        } else {
                            self.markJournal("read-back mismatch")
                            self.status = "U\(s.slot) doesn't read back as written. Backup: \(s.backupFile.lastPathComponent)"
                            self.note("MISMATCH after storing U\(s.slot); backup at \(s.backupFile.path)")
                        }
                    }
                }
            }
        }
    }

    private func sendSequence(_ msgs: [[UInt8]], purpose: String, done: @escaping (Bool) -> Void) {
        guard let first = msgs.first else { done(true); return }
        guard transmitWrite(first, purpose: purpose) else { done(false); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
            MainActor.assumeIsolated { self?.sendSequence(Array(msgs.dropFirst()), purpose: purpose, done: done) }
        }
    }

    /// Writes the slot's 5 messages (the unit's own dump format) read-only, with a manifest.
    private func saveBackup(_ p: Patch, slot n: Int) throws -> URL {
        try FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
        let stamp = { let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"; return f.string(from: Date()) }()
        let url = backupDir.appendingPathComponent(String(format: "SX-700_slot-backup_U%03d_%@.syx", n, stamp))
        let bytes = try Writes.storePatch(p, toUser: n, deviceID: deviceID).prefix(5).flatMap { $0 }
        try Data(bytes).write(to: url, options: .withoutOverwriting)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: url.path)
        let sha = SHA256.hash(data: Data(bytes)).map { String(format: "%02x", $0) }.joined()
        let manifest: [String: Any] = ["file": url.lastPathComponent, "slot": "U\(n)", "name": p.nameLatin1,
                                       "sha256": sha, "bytes": bytes.count,
                                       "made_by": "SX700Editor, before storing into this slot"]
        let json = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
        try json.write(to: url.deletingPathExtension().appendingPathExtension("manifest.json"))
        refreshUnexported()
        return url
    }

    @discardableResult
    private func transmitWrite(_ msg: [UInt8], purpose: String) -> Bool {
        guard Writes.isAllowedWrite(msg) else { note("BLOCKED \(purpose): \(Self.hex(Array(msg.prefix(12))))..."); return false }
        guard sendEnabled else {
            note("not sent (READ), \(purpose): \(Self.hex(Array(msg.prefix(12))))...")
            status = "\(purpose.prefix(1).uppercased() + purpose.dropFirst()) needs SEND: flip the rocker to SEND first."
            return false
        }
        guard let out = outPort else { note("no output port selected"); return false }
        do { try midi.sendWrite(msg, to: out) } catch { note("send failed (\(purpose)): \(error)"); return false }
        note("sent on \(out.name), \(purpose): \(Self.hex(Array(msg.prefix(12))))... (\(msg.count) bytes)")
        appendSentLog(msg, purpose: purpose, port: out.name)
        return true
    }

    // MARK: Output

    @discardableResult
    private func transmit(_ msg: [UInt8], purpose: String) -> Bool {
        guard Messages.isAllowedToSend(msg) else { note("BLOCKED \(purpose): \(Self.hex(msg))"); return false }
        // READ lets read requests (RQ1, which change nothing) out; everything else needs SEND.
        guard sendEnabled || msg[4] == SysEx.rq1 else {
            note("not sent (READ), \(purpose): \(Self.hex(msg))")
            status = "READ: edits aren't sent. Flip the rocker to SEND to edit the unit live."
            return false
        }
        guard let out = outPort else { note("no output port selected"); return false }
        do {
            try midi.send(msg, to: out)
        } catch {
            note("send failed (\(purpose)): \(error)")
            return false
        }
        note("sent on \(out.name), \(purpose): \(Self.hex(msg))")
        appendSentLog(msg, purpose: purpose, port: out.name)
        return true
    }

    private func appendSentLog(_ msg: [UInt8], purpose: String, port: String) {
        // JSONSerialization escapes quotes and backslashes (a name edit's purpose can contain either)
        let entry: [String: String] = ["time": ISO8601DateFormatter().string(from: Date()), "port": port,
                                       "bytes": Self.hex(msg), "purpose": purpose]
        guard let json = try? JSONSerialization.data(withJSONObject: entry, options: [.sortedKeys]),
              let line = String(data: json, encoding: .utf8).map({ $0 + "\n" }) else { return }
        if let h = try? FileHandle(forWritingTo: sentLog) {
            h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
        } else {
            try? Data(line.utf8).write(to: sentLog)
        }
    }

    func note(_ s: String) {
        logStore.entries.append(LogEntry(text: s))
        if logStore.entries.count > 300 { logStore.entries.removeFirst(logStore.entries.count - 300) }
    }

    static func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02X", $0) }.joined(separator: " ") }
}
