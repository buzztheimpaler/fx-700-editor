import AppKit
import SwiftUI
#if canImport(SX700Kit)
import SX700Kit
#endif

public struct ContentView: View {
    @EnvironmentObject var model: EditorModel

    public init() {}

    /// The smallest size the editor lays itself out at; a smaller window (Logic's plugin window below about 66%)
    /// shows the whole editor scaled down instead of cutting it off.
    static let minSize = CGSize(width: 760, height: 560)

    public var body: some View {
        GeometryReader { g in
            let s = min(1, g.size.width / Self.minSize.width, g.size.height / Self.minSize.height)
            editor
                .frame(width: g.size.width / s, height: g.size.height / s)
                .scaleEffect(s, anchor: .topLeading)
                .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
        .background(Color(white: 0.11))
    }

    private var editor: some View {
        VStack(spacing: 0) {
            ScaledPanel()
            pageArea
            statusBar
        }
        .background(Color(white: 0.11))
        // the knob / LCD state and the log have their own objects, watched only by the panel and the log view
        .environmentObject(model.panel)
        .environmentObject(model.logStore)
        .sheet(isPresented: $model.showUtility) {
            utility.environmentObject(model).environmentObject(model.panel).environmentObject(model.logStore)
        }
        .alert("Store into U\(String(format: "%03d", model.pendingStore?.slot ?? 0))?",
               isPresented: Binding(get: { model.pendingStore != nil }, set: { if !$0 { model.cancelStore() } }),
               presenting: model.pendingStore) { s in
            Button("Store", role: .destructive) { model.confirmStore() }
            Button("Cancel", role: .cancel) { model.cancelStore() }
        } message: { s in
            Text("U\(String(format: "%03d", s.slot)) now holds \"\(s.oldName.trimmingCharacters(in: .whitespaces))\". It will be replaced by "
                 + "\"\(s.newPatch.nameLatin1.trimmingCharacters(in: .whitespaces))\" from the editor.\n\n"
                 + "\(s.changeSummary)\n\nBackup saved: \(s.backupFile.lastPathComponent)")
        }
    }

    // MARK: Utility (the old sidebar): ports, reading stored patches, dump files, backups

    private var utility: some View {
        VStack(spacing: 0) {
            Form {
                Section("MIDI") {
                    Picker("In", selection: $model.inPort) {
                        Text("None").tag(MIDIPort?.none)
                        ForEach(model.sources) { Text($0.name).tag(MIDIPort?.some($0)) }
                    }
                    Picker("Out", selection: $model.outPort) {
                        Text("None").tag(MIDIPort?.none)
                        ForEach(model.destinations) { Text($0.name).tag(MIDIPort?.some($0)) }
                    }
                    Stepper("Device ID \(model.deviceID)", value: $model.deviceID, in: 1...32)
                    Text(model.sendEnabled ? "SEND: live edits, select and store go to the unit." : "READ: only read requests go out (they change nothing on the unit).")
                        .font(.caption).foregroundStyle(model.sendEnabled ? .orange : .secondary)
                }
                Section("Logic automation: Auto 1-8") {
                    ForEach(0..<8, id: \.self) { i in
                        Picker("Auto \(i + 1)", selection: Binding(get: { model.automationSlots[i] },
                                                                  set: { model.assignAutomation(slot: i, to: $0) })) {
                            Text("Not assigned").tag(Automation.Target?.none)
                            // each block: the settings the patch shown has first, then the rest, marked
                            ForEach(Automation.assignable, id: \.block) { group in
                                let has = model.patch.map { p in Set(Automation.params(block: group.block, in: p).map(\.name)) }
                                let inPatch = group.targets.filter { has?.contains($0.target.name) ?? true }
                                let others = group.targets.filter { !(has?.contains($0.target.name) ?? true) }
                                Section(Automation.blockTitle(group.block)) {
                                    ForEach(inPatch, id: \.target) { t in
                                        Text(t.label).tag(Automation.Target?.some(t.target))
                                    }
                                    ForEach(others, id: \.target) { t in
                                        Text(t.label + "  (not in this patch)").tag(Automation.Target?.some(t.target))
                                    }
                                }
                            }
                        }
                    }
                    Text("Always automatable in Logic too: BYPASS, the five effects' on/off, Output Level L and R. "
                         + "Automation reaches the unit only in SEND; a slot whose setting the patch's effect types "
                         + "don't have does nothing. You can also right-click a setting to assign it.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Read a stored patch") {
                    HStack {
                        PatchNumberField(number: $model.userSlot)
                        Spacer()
                        Button("Read") { model.read(.user(model.userSlot)); model.showUtility = false }
                    }
                    Text("Shows a stored User patch without selecting it. Live edits are sent only after the rocker reads "
                         + "(the patch now playing).").font(.caption).foregroundStyle(.secondary)
                }
                if model.host.isPlugin {
                    Section("Backups") {
                        Text(model.unexportedCount == 0 ? "All slot backups are exported."
                             : "\(model.unexportedCount) slot backup(s) are only in the plugin's own folder.")
                            .font(.caption).foregroundStyle(model.unexportedCount == 0 ? Color.secondary : Color.orange)
                        Button("Export backups and send log...") { model.exportBackupsAndLog() }
                        Button("Show the plugin's folder") { model.revealDataFolder() }
                    }
                }
                Section("Log") {
                    logView.frame(height: 150)
                    Text("Every message actually sent is also kept on disk: "
                         + "\((model.host.sentLogURL.path as NSString).abbreviatingWithTildeInPath)")
                        .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                }
                Section("Browse a dump file (offline)") {
                    Button("Open dump file...") { model.openDumpFile() }
                    if let name = model.dumpName {
                        Text(name).font(.caption).lineLimit(2)
                        PatchNumberField(number: $model.dumpPatchNumber)
                    }
                }
            }
            .formStyle(.grouped)
            HStack { Spacer(); Button("Done") { model.showUtility = false }.keyboardShortcut(.defaultAction) }
                .padding(12)
        }
        .frame(width: 520, height: 660)
    }

    // MARK: Status bar at the bottom of the window

    private var statusBar: some View {
        // green while the editor shows the patch playing on the unit; a dump file's name only when one is open
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(model.status).font(.callout)
                .foregroundStyle(model.editsGoToUnit ? Color.green : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)   // wraps instead of being cut off
            Spacer(minLength: 8)
            if case .dumpFile(let name, _)? = model.source {
                Label(name, systemImage: "doc").font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background(Color(white: 0.08))
        .overlay(Rectangle().frame(height: 1).foregroundStyle(Color(white: 0.2)), alignment: .top)
    }

    // MARK: The page under the panel

    private var pageArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let j = model.unfinishedStore {
                    banner(color: .orange,
                           text: "U\(String(format: "%03d", j.slot)) may not hold what was meant to be stored: a store of "
                               + "\"\(j.newName.trimmingCharacters(in: .whitespaces))\" started \(j.started.formatted()) "
                               + "wasn't confirmed (\(j.state)). Its backup is ready: \((j.backupFile as NSString).lastPathComponent)") {
                        Button("Load backup to restore") { model.restoreUnfinishedStore() }
                        Button("Dismiss") { model.dismissUnfinishedStore() }
                    }
                }
                if let p = model.projectPatch {
                    banner(color: .blue, text: "The setting you loaded holds the patch \"\(p.nameLatin1.trimmingCharacters(in: .whitespaces))\". "
                           + "Nothing has been sent to the unit.") {
                        Button("Show in editor") { model.showProjectPatch() }
                        Button("Dismiss") { model.dismissProjectPatch() }
                    }
                }
                if let p = model.patch {
                    if model.editsLocked {
                        Text("READ: the controls are locked so the editor matches the unit. Flip the rocker to SEND to edit live.")
                            .note()
                    }
                    Group {
                    switch model.page {
                    case "COMMON": commonPage(p)
                    case "LEVEL": page("OUTPUT LEVEL") { ForEach(Levels.params) { ParamRow(spec: $0) } }
                    case "EQ": page("EQ") {
                        Toggle("On", isOn: Binding(get: { model.value(EQ.on) == 1 }, set: { model.set(EQ.on, $0 ? 1 : 0) }))
                        ForEach(EQ.params) { ParamRow(spec: $0) }
                    }
                    case "MOD": modulationSection(p)
                    case "DELAY": delaySection(p)
                    case "REVERB": reverbSection(p)
                    case "RSS": rssSection(p)
                    default:
                        Text("Choose a page with the EFFECT PARAMETER buttons, COMMON or LEVEL, or step with ◀ ▶.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    }
                    .disabled(model.editsLocked)
                } else {
                    Text("Flip the rocker to read the patch now playing, SELECT a patch, or open a dump file under UTILITY.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func commonPage(_ p: Patch) -> some View {
        let algo = Tables.algorithms.indices.contains(p.algorithm) ? Tables.algorithms[p.algorithm] : "?"
        let c1 = p.algorithm == 18
        let editable = !c1 && !model.storeBusy && (!model.editsGoToUnit || model.sendEnabled)
        return page("COMMON") {
            // the name column holds "Algorithm" and the A / B rules; then a small menu of algorithm names, and the
            // drawing beside it (it shows the wiring, so the menu needs no descriptions)
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Algorithm")
                    LeftNote(text: Algorithms.notAllowedNote(.a) + ".")
                    LeftNote(text: Algorithms.notAllowedNote(.b) + ".")
                    if c1 { LeftNote(text: "C1: Delay and Modulation combined; fixed here.") }
                }
                .frame(width: LabelColumn.width, alignment: .leading)
                if editable {
                    Picker("", selection: Binding(get: { p.algorithm }, set: { model.setAlgorithm($0) })) {
                        ForEach(0..<18, id: \.self) { a in
                            Text(Tables.algorithms[a]).tag(a)
                                .disabled(Algorithms.conflict(p, algorithm: a) != nil)
                        }
                    }
                    .labelsHidden().fixedSize()
                    .help("The algorithm: how the five effects are wired (drawn on the right)")
                } else {
                    Text(algo)
                }
                // click a box to choose its effect
                AlgorithmDiagram(algorithm: p.algorithm, units: p.units,
                                 onPick: editable && p.units.allSatisfy({ (0...4).contains($0) })
                                    ? { unit, effector in model.placeEffector(effector, inUnit: unit) } : nil)
                    .padding(.leading, 10)
            }
            .padding(.vertical, 4)
            // one line between the algorithm and the three control assigns
            Divider().padding(.vertical, 2)
            ForEach(0..<3, id: \.self) { ControlAssignView(assign: $0, patch: p) }
        }
    }

    private func banner<Buttons: View>(color: Color, text: String, @ViewBuilder buttons: () -> Buttons) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text).font(.callout)
            HStack { buttons() }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(color.opacity(0.6)))
    }

    /// One parameter page, titled in the display's colour.
    private func page<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        let body = content()
        return VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13, weight: .heavy).width(.expanded)).foregroundStyle(LCDView.lit)
            body
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(white: 0.15), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(white: 0.24)))
    }

    private func modulationSection(_ p: Patch) -> some View {
        let type = p.word(Modulation.typeOffset)
        let specs = Modulation.params(type: type)
        let mono = specs.first { $0.name == "PsMode" }.map { p.word($0.offset) == 5 } ?? true
        return page("MODULATION") {
            Toggle("On", isOn: Binding(get: { model.value(Modulation.on) == 1 },
                                       set: { model.set(Modulation.on, $0 ? 1 : 0) }))
            TypePicker(block: "MOD", current: type, name: Modulation.typeName(type))
            ForEach(specs) { spec in
                var notes: [String] = []
                if (type == 3 || type == 6), spec.name.hasPrefix("Invl"), let v = Int(spec.name.dropFirst(4)),
                   Harmonist.showsUser(p, voice: v - 1) {
                    notes.append("The unit shows USER: the scale table no longer matches.")
                }
                if (spec.name == "PsDetct" || spec.name == "PsSrc") && !mono {
                    notes.append("The unit shows \"...\" unless \(Names.param("PsMode")) is Mono.")
                }
                return ParamRow(spec: spec, notes: notes)
            }
            if type == 3 || type == 6 { ScaleTableView(patch: p, fourVoice: type == 6) }
        }
    }

    private func delaySection(_ p: Patch) -> some View {
        let type = p.word(Delay.typeOffset)
        let specs = Delay.params(type: type)
        let tempoSource = specs.first { $0.name == "TpSrc" }.map { p.word($0.offset) } ?? 0
        return page("DELAY") {
            Toggle("On", isOn: Binding(get: { model.value(Delay.on) == 1 }, set: { model.set(Delay.on, $0 ? 1 : 0) }))
            TypePicker(block: "DELAY", current: type, name: Delay.typeName(type),
                       extraNotes: type == 7 && tempoSource != 0 ? ["With a tempo source, C1 uses Tempo × Note, not the stored times."] : [])
            ForEach(specs) { spec in
                ParamRow(spec: spec, notes: Delay.displayDiffersFromStored(spec, tempoSource: tempoSource)
                         ? ["With a tempo source the unit shows delay time ÷ beat."] : [])
            }
        }
    }

    private func rssSection(_ p: Patch) -> some View {
        let type = p.word(RSS.typeOffset)
        return page("RSS") {
            Toggle("On", isOn: Binding(get: { model.value(RSS.on) == 1 }, set: { model.set(RSS.on, $0 ? 1 : 0) }))
            TypePicker(block: "RSS", current: type, name: RSS.typeName(type))
            ForEach(RSS.params(type: type)) { ParamRow(spec: $0) }
        }
    }

    private func reverbSection(_ p: Patch) -> some View {
        let type = p.word(Reverb.typeOffset)
        return page("REVERB") {
            Toggle("On", isOn: Binding(get: { model.value(Reverb.on) == 1 }, set: { model.set(Reverb.on, $0 ? 1 : 0) }))
            TypePicker(block: "REVERB", current: type, name: Reverb.typeName(type))
            ForEach(Reverb.params(type: type)) { ParamRow(spec: $0) }
        }
    }

    // MARK: Log

    private var logView: some View { LogView() }
}

struct ParamRow: View {
    @EnvironmentObject var model: EditorModel
    let spec: ParamSpec
    var notes: [String] = []      // shown under the name, in the label column

    var body: some View {
        let raw = model.value(spec)
        let allNotes = (spec.readOnly ? ["Set on the unit ([TBL] Edit, NUMBER knob)."] : []) + notes
        VStack(alignment: .leading, spacing: 3) {
            row(raw)
            ForEach(allNotes, id: \.self) { LeftNote(text: $0) }
        }
        .contextMenu { automationMenu }
    }

    /// Right-click: automate this setting in Logic as one of Auto 1-8.
    @ViewBuilder private var automationMenu: some View {
        if !spec.readOnly, let p = model.patch,
           let block = Automation.blocks.first(where: { b in Automation.params(block: b, in: p).contains { $0.offset == spec.offset } }) {
            let target = Automation.Target(block: block, name: spec.name)
            ForEach(0..<8, id: \.self) { i in
                let current = model.automationSlots[i]
                Button((current == target ? "✓ " : "") + "Automate as Auto \(i + 1)"
                       + (current != nil && current != target ? "  (replaces \(Self.label(current!)))" : "")) {
                    model.assignAutomation(slot: i, to: current == target ? nil : target)
                }
            }
        }
    }

    private static func label(_ t: Automation.Target) -> String {
        Automation.assignable.first { $0.block == t.block }?.targets.first { $0.target == t }?.label ?? t.name
    }

    private func row(_ raw: Int) -> some View {
        let outside = !spec.range.contains(raw)
        let menu = spec.format.menuCodes ?? (spec.format.isChoice && spec.range.count <= 16 ? Array(spec.range) : nil)
        return HStack {
            Text(spec.label).lineLimit(1).frame(width: LabelColumn.width, alignment: .leading).help(spec.name)
            if spec.readOnly {
                Text(spec.format.display(raw))
                Spacer()
            } else if let codes = menu {
                Picker("", selection: Binding(get: { raw }, set: { model.set(spec, $0) })) {
                    ForEach(codes.contains(raw) ? codes : [raw] + codes, id: \.self) { Text(spec.format.display($0)).tag($0) }
                }
                .labelsHidden().frame(width: 120)
                Spacer()
            } else {
            Slider(value: Binding(get: { Double(min(max(raw, spec.range.lowerBound), spec.range.upperBound)) },
                                  set: { model.set(spec, Int($0.rounded())) }),
                   in: Double(spec.range.lowerBound)...Double(spec.range.upperBound))   // no step: avoids tick marks
            }
            // a menu already shows its value; repeat it only if it's outside the range
            Text((menu != nil || spec.readOnly) && !outside ? "" : spec.format.display(raw) + (outside ? "  (stored \(raw), outside \(spec.range.lowerBound)–\(spec.range.upperBound))" : ""))
                .font(.body.monospaced()).frame(width: 230, alignment: .trailing)
                .foregroundStyle(outside ? .orange : .primary)
        }
    }
}

/// A patch number shown the way the unit shows it ("U008", "P026"), with arrows, and typeable: "U123", "p5" or "123".
/// Without `isPreset` it's User only.
struct PatchNumberField: View {
    @Binding var number: Int
    var isPreset: Binding<Bool>? = nil
    var showStepper = true
    @State private var text = ""
    @FocusState private var focused: Bool

    private var preset: Bool { isPreset?.wrappedValue ?? false }
    private var label: String { (preset ? "P" : "U") + String(format: "%03d", number) }

    var body: some View {
        HStack(spacing: 4) {
            TextField("", text: $text, prompt: Text("U001"))
                .labelsHidden()
                .multilineTextAlignment(.leading)
                .font(.body.monospaced())
                .frame(width: 62)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(commit)
                .onChange(of: focused) { f in if !f { commit() } }
            if showStepper { Stepper("", value: $number, in: 1...128).labelsHidden() }
        }
        .fixedSize()
        .onAppear { text = label }
        .onChange(of: number) { _ in text = label }
        .onChange(of: preset) { _ in text = label }
    }

    private func commit() {
        var t = text.trimmingCharacters(in: .whitespaces).uppercased()
        var wantPreset = preset
        if t.hasPrefix("U") { wantPreset = false; t.removeFirst() } else if t.hasPrefix("P") { wantPreset = true; t.removeFirst() }
        t = t.replacingOccurrences(of: "-", with: "")
        guard let n = Int(t), (1...128).contains(n), !(wantPreset && isPreset == nil) else { text = label; return }
        isPreset?.wrappedValue = wantPreset
        number = n
        text = label
    }
}

/// The effect's type: a menu when the type can be changed (the patch playing, in SEND), else just its name.
/// One control assign (COMMON): Target, Min, Max, Source, Mode. Min and Max use the target's own range and units
/// when its parameter is in the patch's current effect types.
struct ControlAssignView: View {
    @EnvironmentObject var model: EditorModel
    let assign: Int
    let patch: Patch

    private func spec(_ field: Int, _ range: ClosedRange<Int>, _ format: ValueFormat) -> ParamSpec {
        ParamSpec(name: ControlAssign.fieldNames[field], offset: ControlAssign.offset(assign: assign, field: field),
                  range: range, format: format)
    }

    var body: some View {
        let o = { ControlAssign.offset(assign: assign, field: $0) }
        let target = patch.word(o(0)), source = patch.word(o(3)), mode = patch.word(o(4))
        let tspec = ControlAssign.spec(forTarget: target, in: patch)
        let canSendTarget = !model.editsGoToUnit || model.sendEnabled
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("Control \(assign + 1)").frame(width: LabelColumn.width, alignment: .leading)
                if canSendTarget {
                    Picker("", selection: Binding(get: { target }, set: { model.setControlTarget(assign: assign, to: $0) })) {
                        if tspec == nil { Text(Names.param(ControlAssign.targetName(target)) + " (not in this patch)").tag(target) }
                        ForEach(ControlAssign.targetMenu(for: patch), id: \.group) { section in
                            Section(section.group.rawValue) {
                                ForEach(section.codes, id: \.self) { Text(Names.param(ControlAssign.targetName($0))).tag($0) }
                            }
                        }
                    }
                    .labelsHidden().frame(width: 190)
                } else {
                    Text(Names.param(ControlAssign.targetName(target)))
                }
                Text("from").foregroundStyle(.secondary).fixedSize()
                let codes = ControlAssign.sourceCodes
                Picker("", selection: Binding(get: { source }, set: { model.set(spec(3, -1...100, .plain), $0) })) {
                    ForEach(codes.contains(source) ? codes : [source] + codes, id: \.self) { Text(Names.value(ControlAssign.sourceName($0))).tag($0) }
                }
                .labelsHidden().frame(width: 120)
                Text("mode").foregroundStyle(.secondary).fixedSize()
                Picker("", selection: Binding(get: { mode }, set: { model.set(spec(4, 0...1, .plain), $0) })) {
                    ForEach(0..<2, id: \.self) { Text(Names.value(ControlAssign.modes[$0])).tag($0) }
                    if !(0...1).contains(mode) { Text("? (\(mode))").tag(mode) }
                }
                .labelsHidden().frame(width: 100)
            }
            if source != -1 {          // Min and Max only matter once a controller is assigned
                if let t = tspec {
                    ParamRow(spec: spec(1, t.range, t.format))
                    ParamRow(spec: spec(2, t.range, t.format))
                } else {
                    LeftNote(text: "Min \(patch.word(o(1))), Max \(patch.word(o(2))): the target isn't in this patch's effect types.")
                }
            }
        }
    }
}

/// The Harmonist [TBL] user scale: for each voice row, the pitch (semitones) added to each input note C...B.
struct ScaleTableView: View {
    @EnvironmentObject var model: EditorModel
    let patch: Patch
    let fourVoice: Bool

    private static let notes = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    private var rows: [String] { fourVoice ? ["Voice 1", "Voice 2", "Voice 3", "Voice 4"] : ["Voice 1 ↑ rising", "Voice 1 ↓ falling", "Voice 2 ↑ rising", "Voice 2 ↓ falling"] }
    private func label(_ raw: Int) -> String { raw == 24 ? "0" : String(format: "%+d", raw - 24) }
    private var canSend: Bool { !model.editsGoToUnit || model.sendEnabled }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Divider().padding(.vertical, 2)
            Text("Scale Table: semitones added to each note you play").font(.headline)
            Grid(alignment: .center, horizontalSpacing: 3, verticalSpacing: 3) {
                GridRow {
                    Text("").gridColumnAlignment(.leading)
                    ForEach(Self.notes, id: \.self) { Text($0).frame(width: 66) }
                    Text("")
                }
                ForEach(0..<4, id: \.self) { r in
                    GridRow {
                        Text(rows[r])
                        ForEach(0..<12, id: \.self) { c in
                            let i = r * 12 + c, raw = patch.scaleEntry(i)
                            Picker("", selection: Binding(get: { raw }, set: { model.setScaleEntries([i], to: $0) })) {
                                ForEach((0...48).reversed(), id: \.self) { v in Text(label(v)).tag(v) }
                            }
                            .labelsHidden().pickerStyle(.menu).frame(width: 66)
                            .disabled(!canSend)
                        }
                        Menu("Whole row") {
                            ForEach((0...48).reversed(), id: \.self) { v in
                                Button(label(v)) { model.setScaleEntries(Array(r * 12..<(r + 1) * 12), to: v) }
                            }
                        }
                        .menuStyle(.button).fixedSize().disabled(!canSend)
                        .help("Set every note in this row")
                    }
                }
            }
            Text("The Harmonist plays this table. Changing Scale, Key or an Interval rewrites that voice's rows."
                 + (fourVoice ? "" : " Rising rows follow a higher note, falling rows a lower one."))
                .note()
        }
    }
}

struct TypePicker: View {
    @EnvironmentObject var model: EditorModel
    let block: String
    let current: Int
    let name: String
    var extraNotes: [String] = []

    var body: some View {
        let choices = model.typeChoices(block: block)
        let editable = model.editsGoToUnit && model.sendEnabled && choices.contains(current)
        let notes = [editable ? "Shared settings carry over."
                     : choices.isEmpty ? "C1 types can't be changed here."
                     : "Change the type in SEND, on the patch playing."] + extraNotes
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text("Effect Type").frame(width: LabelColumn.width, alignment: .leading)
                if editable {
                    Picker("", selection: Binding(get: { current }, set: { model.setType(block: block, to: $0) })) {
                        ForEach(choices, id: \.self) { Text(Names.type(block: block, $0)).tag($0) }
                    }
                    .labelsHidden().frame(width: 230)
                } else {
                    Text(Names.type(block: block, current))
                }
            }
            ForEach(notes, id: \.self) { LeftNote(text: $0) }
        }
    }
}

/// A note about a control: an info icon, readable size, its own colour and a tinted box, so it can't be mistaken
/// for a setting or a value.
struct NoteStyle: ViewModifier {
    static let tint = Color(red: 0.45, green: 0.72, blue: 1.0)
    func body(content: Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "info.circle.fill").foregroundStyle(Self.tint)
            content.foregroundStyle(Color(red: 0.78, green: 0.88, blue: 1.0)).fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Self.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Self.tint.opacity(0.35)))
    }
}

extension View {
    func note() -> some View { modifier(NoteStyle()) }
}

/// A note that belongs to one row: it sits under that row's name, inside the label column, so it stays out of the
/// way of the controls.
struct LeftNote: View {
    let text: String
    var body: some View {
        Text(text).note().frame(width: LabelColumn.width, alignment: .leading)
    }
}

/// Width of the name column on every page (full names from the manual).
enum LabelColumn { static let width: CGFloat = 230 }

/// The algorithm's wiring, as in the manual (pp. 24-26): input, the five units by number with the effect each holds,
/// side-by-side branches, output.
/// The effect choices for one box of the algorithm drawing, as a real Mac menu shown at the mouse (a coloured dot
/// per effect, a checkmark on the current one).
@MainActor enum EffectMenu {
    private final class Target: NSObject {
        let pick: (Int) -> Void
        init(_ pick: @escaping (Int) -> Void) { self.pick = pick }
        @objc func chosen(_ item: NSMenuItem) { pick(item.tag) }
    }
    private static var target: Target?          // kept alive while the menu is open

    static func show(current: Int, choices: [(Int, String, NSColor)], pick: @escaping (Int) -> Void) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let t = Target(pick)
        target = t
        for (code, name, color) in choices {
            let item = NSMenuItem(title: name, action: #selector(Target.chosen(_:)), keyEquivalent: "")
            item.target = t
            item.tag = code
            item.state = code == current ? .on : .off
            item.image = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { r in
                color.setFill(); NSBezierPath(ovalIn: r.insetBy(dx: 1, dy: 1)).fill(); return true
            }
            menu.addItem(item)
        }
        menu.popUp(positioning: menu.item(withTag: current), at: NSEvent.mouseLocation, in: nil)
    }
}

struct AlgorithmDiagram: View {
    let algorithm: Int
    let units: [Int]            // effector code in units 1...5
    /// When set, each effect box is a button: click it to pick the effect for that place (unit index 0-4, effector
    /// code). The effect that was there moves to the box the picked one came from.
    var onPick: ((Int, Int) -> Void)? = nil

    private static let names = [0: "EQ", 1: "Delay", 2: "Reverb", 3: "Modulation", 4: "RSS"]
    private static let colors: [Int: Color] = [0: .teal, 1: .orange, 2: .purple, 3: .pink, 4: .green]
    private let line = Color(white: 0.6)

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            if algorithm == 18 {
                io("IN"); wire(); box("EQ", 0); wire(); box("Delay + Mod", 1); wire()
                parallel([[AnyView(box("Reverb", 2))], [AnyView(box("RSS", 4))]]); wire(); io("OUT")
            } else if let l = Algorithms.layout(algorithm) {
                if let s = l.split {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 0) { io("IN L"); wire(); chain(s.left.map(Algorithms.Node.unit)); fill() }
                        HStack(spacing: 0) { io("IN R"); wire(); chain(s.right.map(Algorithms.Node.unit)); fill() }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    bracket()
                    if !l.chain.isEmpty { wire(); chain(l.chain) }
                    wire(); io("OUT")
                } else {
                    io("IN"); wire(); chain(l.chain); wire(); io("OUT")
                }
            }
        }
        .fixedSize()
    }

    private func chain(_ nodes: [Algorithms.Node]) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(Array(nodes.enumerated()), id: \.offset) { i, n in
                if i > 0 { wire() }
                node(n)
            }
        })
    }

    private func node(_ n: Algorithms.Node) -> AnyView {
        switch n {
        case .unit(let k):
            let e = units.indices.contains(k - 1) ? units[k - 1] : -1
            guard let onPick else { return AnyView(box(Self.names[e] ?? "?", e)) }
            return AnyView(
                Button {
                    // a real Mac menu at the mouse: it highlights the choice under the pointer at once
                    EffectMenu.show(current: e, choices: [0, 3, 1, 2, 4].map {
                        ($0, Self.names[$0] ?? "?", NSColor(Self.colors[$0] ?? .gray))
                    }) { choice in if choice != e { onPick(k - 1, choice) } }
                } label: { box(Self.names[e] ?? "?", e, menu: true) }
                    .buttonStyle(.plain)
                    .help("Choose the effect for this place; the effect already there swaps with it"))
        case .parallel(let branches):
            return AnyView(parallel(branches.map { [chain($0)] }))
        }
    }

    private func parallel(_ branches: [[AnyView]]) -> some View {
        HStack(spacing: 0) {
            bracket()
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(branches.enumerated()), id: \.offset) { _, b in
                    HStack(spacing: 0) {
                        wire(10)
                        ForEach(Array(b.enumerated()), id: \.offset) { _, v in v }
                        fill()
                    }
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            bracket()
        }
    }

    /// The vertical line where branches split or join (spans the branches' middles).
    private func bracket() -> some View {
        Rectangle().fill(line).frame(width: 2).padding(.vertical, 14)
    }

    private func wire(_ w: CGFloat = 14) -> some View { Rectangle().fill(line).frame(width: w, height: 2) }
    /// A wire that stretches so every branch reaches the line where they join.
    private func fill() -> some View { Rectangle().fill(line).frame(minWidth: 14, maxWidth: .infinity).frame(height: 2) }

    private func io(_ t: String) -> some View {
        Text(t).font(.caption.weight(.semibold)).foregroundStyle(.secondary).fixedSize().padding(.trailing, 2)
    }

    /// `menu`: the box opens a menu, shown by a down arrow after the name.
    private func box(_ t: String, _ effector: Int, menu: Bool = false) -> some View {
        HStack(spacing: 6) {
            Text(t).font(.callout.weight(.medium)).lineLimit(1).fixedSize()
            if menu { Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).opacity(0.85) }
        }
            .padding(.horizontal, 8).frame(height: 28)
            .background((Self.colors[effector] ?? .gray).opacity(0.25), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke((Self.colors[effector] ?? .gray).opacity(0.9), lineWidth: 1.5))
    }
}

/// The activity log (UTILITY): the only view that watches the log, so new lines don't redraw anything else.
struct LogView: View {
    @EnvironmentObject var logStore: LogStore
    var body: some View {
        ScrollViewReader { proxy in
            List(logStore.entries) { e in
                Text(e.text).font(.caption.monospaced()).textSelection(.enabled).id(e.id)
            }
            .onChange(of: logStore.entries.count) { _ in
                if let last = logStore.entries.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
    }
}
