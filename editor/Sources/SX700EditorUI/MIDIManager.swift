import CoreMIDI
import Foundation
#if canImport(SX700Kit)
import SX700Kit
#endif

struct MIDIPort: Identifiable, Hashable {
    let id: MIDIUniqueID
    let name: String
    let endpoint: MIDIEndpointRef
}

/// CoreMIDI wrapper: lists ports, listens to one source, sends SysEx to one destination.
/// Every outgoing message must pass Messages.isAllowedToSend (RQ1, or a DT1 into the temporary 60 xx xx area).
final class MIDIManager {
    private var client = MIDIClientRef()
    private var inPort = MIDIPortRef()
    private var outPort = MIDIPortRef()
    private var connectedSource: MIDIEndpointRef?
    private var sysexBuffer: [UInt8] = []
    private var inSysex = false

    /// Called on the main queue with each complete SysEx message received.
    var onSysex: (([UInt8]) -> Void)?
    /// Called on the main queue when the MIDI setup changes (devices added or removed).
    var onSetupChanged: (() -> Void)?

    init() {
        MIDIClientCreateWithBlock("SX700Editor" as CFString, &client) { [weak self] note in
            if note.pointee.messageID == .msgSetupChanged {
                DispatchQueue.main.async { self?.onSetupChanged?() }
            }
        }
        MIDIOutputPortCreate(client, "SX700Editor out" as CFString, &outPort)
        MIDIInputPortCreateWithBlock(client, "SX700Editor in" as CFString, &inPort) { [weak self] list, _ in
            self?.receive(list)
        }
    }

    static func name(of obj: MIDIObjectRef) -> String {
        var s: Unmanaged<CFString>?
        if MIDIObjectGetStringProperty(obj, kMIDIPropertyDisplayName, &s) == noErr, let s {
            return s.takeRetainedValue() as String
        }
        return "?"
    }

    private static func uniqueID(_ obj: MIDIObjectRef) -> MIDIUniqueID {
        var id: MIDIUniqueID = 0
        MIDIObjectGetIntegerProperty(obj, kMIDIPropertyUniqueID, &id)
        return id
    }

    func sources() -> [MIDIPort] {
        (0..<MIDIGetNumberOfSources()).map { i in
            let e = MIDIGetSource(i)
            return MIDIPort(id: Self.uniqueID(e), name: Self.name(of: e), endpoint: e)
        }
    }

    func destinations() -> [MIDIPort] {
        (0..<MIDIGetNumberOfDestinations()).map { i in
            let e = MIDIGetDestination(i)
            return MIDIPort(id: Self.uniqueID(e), name: Self.name(of: e), endpoint: e)
        }
    }

    func listen(to port: MIDIPort?) {
        if let s = connectedSource { MIDIPortDisconnectSource(inPort, s) }
        connectedSource = nil
        if let port {
            MIDIPortConnectSource(inPort, port.endpoint, nil)
            connectedSource = port.endpoint
        }
    }

    enum SendError: Error { case notAllowed, coreMIDI(OSStatus) }

    func send(_ bytes: [UInt8], to port: MIDIPort) throws {
        guard Messages.isAllowedToSend(bytes) else { throw SendError.notAllowed }
        try sendRaw(bytes, to: port)
    }

    /// Replacing the playing patch (temporary bulk load, End Of Bulk, Sound Change Request) passes its own guard.
    func sendTemporaryLoad(_ bytes: [UInt8], to port: MIDIPort) throws {
        guard TemporaryLoad.isAllowed(bytes) else { throw SendError.notAllowed }
        try sendRaw(bytes, to: port)
    }

    /// Stage 3 messages (select, store, End Of Bulk) pass their own guard.
    func sendWrite(_ bytes: [UInt8], to port: MIDIPort) throws {
        guard Writes.isAllowedWrite(bytes) else { throw SendError.notAllowed }
        try sendRaw(bytes, to: port)
    }

    private func sendRaw(_ bytes: [UInt8], to port: MIDIPort) throws {
        let size = 1024
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 8)
        defer { buffer.deallocate() }
        let list = buffer.assumingMemoryBound(to: MIDIPacketList.self)
        var packet = MIDIPacketListInit(list)
        bytes.withUnsafeBufferPointer { p in
            packet = MIDIPacketListAdd(list, size, packet, 0, bytes.count, p.baseAddress!)
        }
        let status = MIDISend(outPort, port.endpoint, list)
        if status != noErr { throw SendError.coreMIDI(status) }
    }

    /// Reassemble SysEx from packets (it can be split across packets; real-time bytes may be interleaved).
    private func receive(_ list: UnsafePointer<MIDIPacketList>) {
        var done: [[UInt8]] = []
        let dataOffset = MemoryLayout<MIDIPacket>.offset(of: \MIDIPacket.data)!
        for packet in list.unsafeSequence() {
            let count = Int(packet.pointee.length)
            // Read through the pointer: a packet's data can be longer than the 256-byte tuple in the struct.
            let raw = UnsafeRawBufferPointer(start: UnsafeRawPointer(packet).advanced(by: dataOffset), count: count)
            do {
                for b in raw {
                    if b >= 0xF8 { continue }                       // real-time
                    if b == 0xF0 { sysexBuffer = [b]; inSysex = true; continue }
                    guard inSysex else { continue }
                    if b & 0x80 != 0 && b != 0xF7 { inSysex = false; sysexBuffer = []; continue }
                    sysexBuffer.append(b)
                    if b == 0xF7 { done.append(sysexBuffer); sysexBuffer = []; inSysex = false }
                }
            }
        }
        guard !done.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in done.forEach { self?.onSysex?($0) } }
    }
}
