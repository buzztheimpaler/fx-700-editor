import AudioToolbox
import AVFAudio
import Foundation

/// FX-700 Editor (for the SX-700) as an Audio Unit: an audio effect that passes audio through untouched, with zero latency and no
/// tail. The editor (EditorModel) belongs to the Audio Unit, not to its window, so closing the window never
/// interrupts a read or a store. The Logic project keeps its settings (ports, device ID); a setting saved from the plugin
/// window's settings menu also keeps the patch shown, and loading that setting offers the patch (never sends it).
public final class EditorAU: AUAudioUnit {
    private var inputBusArray: AUAudioUnitBusArray!
    private var outputBusArray: AUAudioUnitBusArray!

    /// Created on the main thread when the window first opens; kept for the life of the plugin instance.
    var model: EditorModel?
    /// State from the Logic project, waiting for the model to exist.
    var restoredState: Data?
    var restoredOffersPatch = false
    /// Last known editor state, readable from any thread when Logic saves.
    private let stateLock = NSLock()
    private var cachedState: Data?          // settings only (the project)
    private var cachedSettingState: Data?   // settings and patch (a setting saved from the plugin menu)

    // MARK: Logic automation: BYPASS, the five on/offs, Output L/R and Auto 1-8 (see Automation in SX700Kit)

    private static let params = Automation.Param.allCases          // 16, in address order
    /// Address -> slot in the buffers below (0-7 fixed, 8-15 Auto 1-8); plain arithmetic, safe on the render thread.
    @inline(__always) private static func index(_ a: AUParameterAddress) -> Int? {
        a < 8 ? Int(a) : (a >= 100 && a < 108 ? Int(a) - 92 : nil)
    }
    private var tree: AUParameterTree!
    /// Values Logic set (automation events in the render block, or setValue), picked up on the main thread.
    private let incoming = UnsafeMutablePointer<Float>.allocate(capacity: 16)
    private let dirty = UnsafeMutablePointer<UInt8>.allocate(capacity: 16)
    /// Each parameter's current value, as Logic sees it.
    private let values = UnsafeMutablePointer<Float>.allocate(capacity: 16)
    private var ownToken: AUParameterObserverToken?
    private var pollTimer: Timer?
    private var touching = Set<Int>()
    private var releaseWork: [Int: DispatchWorkItem] = [:]
    /// What each parameter controls now, for the value text Logic shows (read from any thread).
    private let specLock = NSLock()
    private var specs: [Automation.Param: ParamSpec] = [:]

    public override init(componentDescription: AudioComponentDescription,
                         options: AudioComponentInstantiationOptions = []) throws {
        try super.init(componentDescription: componentDescription, options: options)
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        inputBusArray = AUAudioUnitBusArray(audioUnit: self, busType: .input, busses: [try AUAudioUnitBus(format: format)])
        outputBusArray = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [try AUAudioUnitBus(format: format)])
        maximumFramesToRender = 4096
        setUpParameters()
    }

    deinit {
        pollTimer?.invalidate()
        incoming.deallocate(); dirty.deallocate(); values.deallocate()
    }

    public override var parameterTree: AUParameterTree? {
        get { tree }
        set { }
    }

    private func setUpParameters() {
        for i in 0..<16 { incoming[i] = 0; dirty[i] = 0; values[i] = 0 }
        let list = Self.params.map { p in
            AUParameterTree.createParameter(withIdentifier: p.identifier, name: p.displayName,
                                            address: AUParameterAddress(p.rawValue),
                                            min: p.auRange.lowerBound, max: p.auRange.upperBound,
                                            unit: p.isSwitch ? .boolean : .generic, unitName: nil,
                                            flags: [.flag_IsReadable, .flag_IsWritable], valueStrings: nil,
                                            dependentParameters: nil)
        }
        tree = AUParameterTree.createTree(withChildren: list)
        let incoming = incoming, dirty = dirty, values = values
        tree.implementorValueObserver = { param, value in
            guard let i = Self.index(param.address) else { return }
            values[i] = value; incoming[i] = value; dirty[i] = 1
        }
        tree.implementorValueProvider = { param in
            guard let i = Self.index(param.address) else { return 0 }
            return values[i]
        }
        tree.implementorStringFromValueCallback = { [weak self] param, valuePtr in
            let v = valuePtr?.pointee ?? param.value
            guard let p = Automation.Param(rawValue: Int(param.address)) else { return "" }
            if p == .bypass { return v >= 0.5 ? "on" : "off" }
            guard let self else { return "" }
            self.specLock.lock(); let spec = self.specs[p]; self.specLock.unlock()
            guard let spec else { return p.slot != nil ? "(not in this patch)" : "-" }
            let text = spec.format.display(Automation.raw(fromAU: v, param: p, spec: spec))
            return p.slot != nil ? "\(spec.label): \(text)" : text
        }
        ownToken = tree.token(byAddingParameterObserver: { _, _ in })
    }

    /// Connects the editor: its values go to Logic (and moves made in the plugin are recorded), and Logic's
    /// automation goes to the editor (which sends it to the unit only in SEND). Main thread.
    @MainActor func attach(_ m: EditorModel) {
        m.onAutomatable = { [weak self] p, v, gesture in self?.publish(p, v, gesture: gesture) }
        m.onAutomationSpecs = { [weak self] s in
            guard let self else { return }
            self.specLock.lock(); let changed = self.specs != s; self.specs = s; self.specLock.unlock()
            // Logic keeps the value text it last showed (a slot newly assigned, a patch with other effect types, a
            // dump opened with the same values): tell it every parameter changed, so it asks again
            if changed {
                self.willChangeValue(forKey: "allParameterValues")
                self.didChangeValue(forKey: "allParameterValues")
            }
        }
        m.refreshAutomation()
        for i in 0..<16 { dirty[i] = 0 }        // values restored with the project don't count as automation
        pollTimer?.invalidate()
        let t = Timer(timeInterval: 0.02, repeats: true) { [weak self, weak m] _ in
            MainActor.assumeIsolated {
                guard let self, let m else { return }
                for i in 0..<16 where self.dirty[i] != 0 {
                    self.dirty[i] = 0
                    m.applyAutomation(Self.params[i], value: self.incoming[i])
                }
            }
        }
        RunLoop.main.add(t, forMode: .common)
        pollTimer = t
    }

    /// A value from the editor. A move made in the plugin goes to Logic as a touch, values while moving, and a
    /// release half a second after the last move, so Touch / Latch / Write can record it; any other change (a patch
    /// read, say) just updates the value Logic shows.
    @MainActor private func publish(_ p: Automation.Param, _ v: Float, gesture: Bool) {
        guard let i = Self.index(AUParameterAddress(p.rawValue)),
              let param = tree.parameter(withAddress: AUParameterAddress(p.rawValue)) else { return }
        if !gesture {
            if abs(values[i] - v) > 0.00001 { param.setValue(v, originator: ownToken) }
            return
        }
        if !touching.contains(i) {
            touching.insert(i)
            param.setValue(v, originator: ownToken, atHostTime: 0, eventType: .touch)
        }
        param.setValue(v, originator: ownToken, atHostTime: 0, eventType: .value)
        releaseWork[i]?.cancel()
        let w = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.touching.remove(i)
                param.setValue(self.values[i], originator: self.ownToken, atHostTime: 0, eventType: .release)
            }
        }
        releaseWork[i] = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: w)
    }

    public override var inputBusses: AUAudioUnitBusArray { inputBusArray }
    public override var outputBusses: AUAudioUnitBusArray { outputBusArray }
    public override var canProcessInPlace: Bool { true }
    /// Pass-through needs as many output channels as input channels: mono -> mono, stereo -> stereo.
    public override var channelCapabilities: [NSNumber]? { [1, 1, 2, 2] }
    /// Audio passes straight through: no delay, nothing after the input stops.
    public override var latency: TimeInterval { 0 }
    public override var tailTime: TimeInterval { 0 }

    /// Refuse any layout the pass-through can't do correctly (different channel counts in and out, or more than 2).
    public override func allocateRenderResources() throws {
        let i = inputBusses[0].format.channelCount, o = outputBusses[0].format.channelCount
        guard i == o, (1...2).contains(i) else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(kAudioUnitErr_FormatNotSupported))
        }
        try super.allocateRenderResources()
    }

    public override var internalRenderBlock: AUInternalRenderBlock {
        let incoming = incoming, dirty = dirty, values = values
        return { _, timestamp, frameCount, _, outputData, eventList, pullInputBlock in
            // automation from Logic arrives here as parameter events: keep the latest value of each for the main
            // thread (no locks or allocation on the render thread)
            var ev = eventList
            while let e = ev {
                let type = e.pointee.head.eventType
                if type == .parameter || type == .parameterRamp {
                    let pe = e.pointee.parameter
                    if let i = Self.index(pe.parameterAddress) { values[i] = pe.value; incoming[i] = pe.value; dirty[i] = 1 }
                }
                ev = UnsafePointer(e.pointee.head.next)
            }
            guard let pull = pullInputBlock else { return kAudioUnitErr_NoConnection }
            var flags = AudioUnitRenderActionFlags()
            return pull(&flags, timestamp, frameCount, 0, outputData)
        }
    }

    /// Call on the main thread whenever the editor's state changes: keeps both forms readable from any thread.
    @MainActor func cacheState(from m: EditorModel) {
        let settings = m.projectState(includePatch: false), withPatch = m.projectState(includePatch: true)
        stateLock.lock(); cachedState = settings; cachedSettingState = withPatch; stateLock.unlock()
    }

    private static let stateKey = "SX700EditorState"

    /// Settings saved from the plugin window's settings menu (Save Setting, Copy): settings plus the patch shown.
    public override var fullState: [String: Any]? {
        get { state(includePatch: true) }
        set { restore(newValue, offerPatch: true) }
    }

    /// The Logic project: settings only, so opening a project never offers a patch.
    public override var fullStateForDocument: [String: Any]? {
        get { state(includePatch: false) }
        set { restore(newValue, offerPatch: false) }
    }

    private func state(includePatch: Bool) -> [String: Any] {
        if Thread.isMainThread, let m = model { MainActor.assumeIsolated { cacheState(from: m) } }
        stateLock.lock(); let d = includePatch ? cachedSettingState : cachedState; stateLock.unlock()
        var s = super.fullState ?? [:]
        if let d { s[Self.stateKey] = d }
        return s
    }

    private func restore(_ newValue: [String: Any]?, offerPatch: Bool) {
        super.fullState = newValue
        guard let d = newValue?[Self.stateKey] as? Data else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let m = self.model { m.restoreProjectState(d, offerPatch: offerPatch) }
            else { self.restoredState = d; self.restoredOffersPatch = offerPatch }
        }
    }
}
