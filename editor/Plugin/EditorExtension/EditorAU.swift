import AudioToolbox
import AVFAudio
import Foundation

/// SX-700 Editor as an Audio Unit: an audio effect that passes audio through untouched, with zero latency and no
/// tail. The editor (EditorModel) belongs to the Audio Unit, not to its window, so closing the window never
/// interrupts a read or a store. Its settings and the patch shown are saved with the Logic project.
public final class EditorAU: AUAudioUnit {
    private var inputBusArray: AUAudioUnitBusArray!
    private var outputBusArray: AUAudioUnitBusArray!

    /// Created on the main thread when the window first opens; kept for the life of the plugin instance.
    var model: EditorModel?
    /// State from the Logic project, waiting for the model to exist.
    var restoredState: Data?
    /// Last known editor state, readable from any thread when Logic saves.
    private let stateLock = NSLock()
    private var cachedState: Data?

    public override init(componentDescription: AudioComponentDescription,
                         options: AudioComponentInstantiationOptions = []) throws {
        try super.init(componentDescription: componentDescription, options: options)
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 2)!
        inputBusArray = AUAudioUnitBusArray(audioUnit: self, busType: .input, busses: [try AUAudioUnitBus(format: format)])
        outputBusArray = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [try AUAudioUnitBus(format: format)])
        maximumFramesToRender = 4096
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
        return { _, timestamp, frameCount, _, outputData, _, pullInputBlock in
            guard let pull = pullInputBlock else { return kAudioUnitErr_NoConnection }
            var flags = AudioUnitRenderActionFlags()
            return pull(&flags, timestamp, frameCount, 0, outputData)
        }
    }

    func cacheState(_ data: Data?) {
        stateLock.lock(); cachedState = data; stateLock.unlock()
    }

    private static let stateKey = "SX700EditorState"

    public override var fullState: [String: Any]? {
        get {
            if Thread.isMainThread, let m = model { cacheState(MainActor.assumeIsolated { m.projectState() }) }
            var s = super.fullState ?? [:]
            stateLock.lock(); let d = cachedState; stateLock.unlock()
            if let d { s[Self.stateKey] = d }
            return s
        }
        set {
            super.fullState = newValue
            guard let d = newValue?[Self.stateKey] as? Data else { return }
            cacheState(d)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if let m = self.model { m.restoreProjectState(d) } else { self.restoredState = d }
            }
        }
    }
}
