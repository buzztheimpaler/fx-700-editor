import AppKit
import CoreAudioKit
import CoreMIDI

/// Stage 4 test: can this plugin, running inside Logic's plug-in host, open CoreMIDI and read the SX-700?
/// It can send exactly ONE kind of message, the approved "read current patch" request, and only when the button is
/// clicked. It shows the bytes before sending and everything it receives.
@objc(AudioUnitViewController)
public final class AudioUnitViewController: AUViewController, AUAudioUnitFactory {
    /// The only message this plugin can send (approved by the owner, 2026-11-25).
    static let approvedRequest: [UInt8] = [0xF0, 0x41, 0x00, 0x7A, 0x11, 0x20, 0x00, 0x00, 0x00, 0x04, 0x4C, 0x10, 0xF7]

    private var audioUnit: AUAudioUnit?
    private var client = MIDIClientRef()
    private var inPort = MIDIPortRef()
    private var outPort = MIDIPortRef()
    private var clientStatus: OSStatus = -1
    private var sources: [MIDIEndpointRef] = []
    private var destinations: [MIDIEndpointRef] = []
    private var connectedSource: MIDIEndpointRef?
    private var sysex: [UInt8] = []
    private var inSysex = false
    private var assembler: PatchAssembler?

    private let outPopup = NSPopUpButton()
    private let inPopup = NSPopUpButton()
    private let sendButton = NSButton(title: "Send read request", target: nil, action: nil)
    private let logView = NSTextView()

    public func createAudioUnit(with componentDescription: AudioComponentDescription) throws -> AUAudioUnit {
        let au = try PassThroughAU(componentDescription: componentDescription, options: [])
        audioUnit = au
        return au
    }

    public override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 420))
        buildUI()
        startMIDI()
    }

    // MARK: UI

    private func buildUI() {
        let title = NSTextField(labelWithString: "SX-700 Test: can this plugin reach the SX-700 through CoreMIDI?")
        title.font = .boldSystemFont(ofSize: 13)
        let bytes = NSTextField(labelWithString: "The only message this plugin can send:  " + Self.hex(Self.approvedRequest)
                                + "\n(read the current patch, temporary area 20 00 00, 588 bytes; changes nothing)")
        bytes.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        bytes.lineBreakMode = .byWordWrapping
        bytes.maximumNumberOfLines = 3
        outPopup.target = self; outPopup.action = #selector(portsChanged)
        inPopup.target = self; inPopup.action = #selector(portsChanged)
        sendButton.target = self; sendButton.action = #selector(sendClicked)
        let outRow = NSStackView(views: [NSTextField(labelWithString: "Out:"), outPopup])
        let inRow = NSStackView(views: [NSTextField(labelWithString: "In:  "), inPopup])
        logView.isEditable = false
        logView.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        let scroll = NSScrollView()
        scroll.documentView = logView
        scroll.hasVerticalScroller = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        logView.autoresizingMask = [.width]
        logView.isVerticallyResizable = true
        let stack = NSStackView(views: [title, bytes, outRow, inRow, sendButton, scroll])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: view.topAnchor),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -24),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 180),
        ])
    }

    private func log(_ s: String) {
        DispatchQueue.main.async {
            self.logView.textStorage?.append(NSAttributedString(string: s + "\n", attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular), .foregroundColor: NSColor.labelColor]))
            self.logView.scrollToEndOfDocument(nil)
        }
    }

    // MARK: MIDI

    private func startMIDI() {
        log("process: \(ProcessInfo.processInfo.processName) (pid \(ProcessInfo.processInfo.processIdentifier))")
        clientStatus = MIDIClientCreateWithBlock("SX700 Test plugin" as CFString, &client) { _ in }
        log("MIDIClientCreate: \(clientStatus == noErr ? "OK" : "FAILED, status \(clientStatus)")")
        guard clientStatus == noErr else { sendButton.isEnabled = false; return }
        let o = MIDIOutputPortCreate(client, "out" as CFString, &outPort)
        let i = MIDIInputPortCreateWithBlock(client, "in" as CFString, &inPort) { [weak self] list, _ in self?.receive(list) }
        log("output port: \(o == noErr ? "OK" : "status \(o)"), input port: \(i == noErr ? "OK" : "status \(i)")")
        sources = (0..<MIDIGetNumberOfSources()).map { MIDIGetSource($0) }
        destinations = (0..<MIDIGetNumberOfDestinations()).map { MIDIGetDestination($0) }
        log("sees \(sources.count) MIDI sources and \(destinations.count) destinations")
        outPopup.addItems(withTitles: destinations.map(Self.name))
        inPopup.addItems(withTitles: sources.map(Self.name))
        if let k = destinations.firstIndex(where: { Self.name($0) == "the MIDI interface" }) { outPopup.selectItem(at: k) }
        if let k = sources.firstIndex(where: { Self.name($0) == "the MIDI interface" }) { inPopup.selectItem(at: k) }
        portsChanged()
        log("nothing has been sent")
    }

    @objc private func portsChanged() {
        if let s = connectedSource { MIDIPortDisconnectSource(inPort, s) }
        connectedSource = nil
        let k = inPopup.indexOfSelectedItem
        if sources.indices.contains(k) {
            let st = MIDIPortConnectSource(inPort, sources[k], nil)
            connectedSource = sources[k]
            log("listening on \(Self.name(sources[k])): \(st == noErr ? "OK" : "status \(st)")")
        }
    }

    @objc private func sendClicked() {
        let k = outPopup.indexOfSelectedItem
        guard clientStatus == noErr, destinations.indices.contains(k) else { log("no output port"); return }
        let msg = (try? Messages.readPatch(.temporary)) ?? []
        guard msg == Self.approvedRequest else { log("REFUSED: built bytes differ from the approved request"); return }
        assembler = PatchAssembler(base: .temporaryBulk)
        let size = 256
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 8)
        defer { buffer.deallocate() }
        let list = buffer.assumingMemoryBound(to: MIDIPacketList.self)
        var packet = MIDIPacketListInit(list)
        msg.withUnsafeBufferPointer { p in packet = MIDIPacketListAdd(list, size, packet, 0, msg.count, p.baseAddress!) }
        let st = MIDISend(outPort, destinations[k], list)
        log("sent on \(Self.name(destinations[k])): \(Self.hex(msg))  status \(st == noErr ? "OK" : "\(st)")")
    }

    private func receive(_ list: UnsafePointer<MIDIPacketList>) {
        let dataOffset = MemoryLayout<MIDIPacket>.offset(of: \MIDIPacket.data)!
        for packet in list.unsafeSequence() {
            let raw = UnsafeRawBufferPointer(start: UnsafeRawPointer(packet).advanced(by: dataOffset),
                                             count: Int(packet.pointee.length))
            for b in raw {
                if b >= 0xF8 { continue }
                if b == 0xF0 { sysex = [b]; inSysex = true; continue }
                guard inSysex else { continue }
                if b & 0x80 != 0 && b != 0xF7 { inSysex = false; continue }
                sysex.append(b)
                if b == 0xF7 { let m = sysex; inSysex = false; DispatchQueue.main.async { self.handle(m) } }
            }
        }
    }

    private func handle(_ m: [UInt8]) {
        guard let d = DT1(m) else { log("received \(m.count) bytes: \(Self.hex(Array(m.prefix(12))))..."); return }
        log("received DT1 at \(d.address), \(d.data.count) data bytes, checksum \(d.checksumOK ? "OK" : "BAD")")
        guard var a = assembler, a.add(d) else { return }
        assembler = a
        if let p = a.patch {
            log("COMPLETE: 588 bytes, patch \"\(p.nameLatin1.trimmingCharacters(in: .whitespaces))\". CoreMIDI works from this plugin.")
            assembler = nil
        }
    }

    // MARK: helpers

    static func name(_ e: MIDIEndpointRef) -> String {
        var s: Unmanaged<CFString>?
        if MIDIObjectGetStringProperty(e, kMIDIPropertyDisplayName, &s) == noErr, let s { return s.takeRetainedValue() as String }
        return "?"
    }

    static func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02X", $0) }.joined(separator: " ") }
}
