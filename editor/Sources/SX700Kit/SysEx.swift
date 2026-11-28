// Roland SysEx for the BOSS SX-700 (model ID 7AH).
// Source: "SX-700 MIDI Implementation" booklet (BOSS, 1996) and our own tests (docs/SX-700_sysex_layout.md).

public enum SysEx {
    public static let roland: UInt8 = 0x41
    public static let modelID: UInt8 = 0x7A
    public static let rq1: UInt8 = 0x11
    public static let dt1: UInt8 = 0x12

    /// Roland checksum: address + data + checksum sum to 0 in the low 7 bits.
    public static func checksum<S: Sequence>(_ bytes: S) -> UInt8 where S.Element == UInt8 {
        let sum = bytes.reduce(0) { $0 + Int($1) }
        return UInt8((128 - sum % 128) % 128)
    }

    /// Split a byte stream into F0 ... F7 messages. Bytes outside a message are skipped.
    public static func split(_ blob: [UInt8]) -> [[UInt8]] {
        var out: [[UInt8]] = []
        var cur: [UInt8]? = nil
        for b in blob {
            if b == 0xF0 { cur = [b]; continue }
            guard cur != nil else { continue }
            cur!.append(b)
            if b == 0xF7 { out.append(cur!); cur = nil }
        }
        return out
    }
}

/// A 3-byte, 7-bit Roland address, also usable as one 21-bit number.
public struct Address: Hashable, CustomStringConvertible {
    public let linear: Int
    public init(linear: Int) { self.linear = linear }
    public init(_ a: UInt8, _ b: UInt8, _ c: UInt8) { linear = (Int(a) << 14) | (Int(b) << 7) | Int(c) }
    public var bytes: [UInt8] { [UInt8((linear >> 14) & 0x7F), UInt8((linear >> 7) & 0x7F), UInt8(linear & 0x7F)] }
    public var description: String { bytes.map { String(format: "%02X", $0) }.joined(separator: " ") }

    /// User patch N (1...128), block 0: 00 04 00 + 00 10 00 * (N - 1)  (booklet p. 18).
    public static func userPatch(_ n: Int) -> Address { Address(linear: ((n - 1) * 0x10 + 4) << 7) }
    /// Temporary Patch, bulk area: the patch now playing, including unsaved edits (booklet p. 2).
    public static let temporaryBulk = Address(0x20, 0x00, 0x00)
    /// Temporary Patch, individual area (write only): live edits go to 60 00 00 + parameter offset.
    public static let temporaryIndividual = Address(0x60, 0x00, 0x00)
}

public enum ReadTarget: Equatable, CustomStringConvertible {
    case temporary          // the patch now playing
    case user(Int)          // a stored User patch, 1...128 (read only)

    public var address: Address {
        switch self {
        case .temporary: return .temporaryBulk
        case .user(let n): return .userPatch(n)
        }
    }
    public var description: String {
        switch self {
        case .temporary: return "current patch (temporary area 20 00 00)"
        case .user(let n): return "U\(n)"
        }
    }
}

public enum MessageError: Error, CustomStringConvertible {
    case patchOutOfRange(Int)
    case offsetNotEditable(Int)
    case valueOutOfRange(Int)
    public var description: String {
        switch self {
        case .patchOutOfRange(let n): return "User patch \(n) is outside 1...128"
        case .offsetNotEditable(let o): return String(format: "offset 0x%03X isn't a live-editable word", o)
        case .valueOutOfRange(let v): return "value \(v) doesn't fit 16 bits"
        }
    }
}

/// The only messages this package can build. There is deliberately no builder for stored-patch writes,
/// the system block, or the 61 xx xx commands.
public enum Messages {
    /// Bytes in one patch (4 x 128 + 76). The booklet's example asks for 587; the unit returns 588 either way.
    public static let patchSize = 588

    /// RQ1 data request for one whole patch.
    public static func readPatch(_ target: ReadTarget, deviceID: Int = 1) throws -> [UInt8] {
        if case .user(let n) = target, !(1...128).contains(n) { throw MessageError.patchOutOfRange(n) }
        let size = Address(linear: patchSize).bytes            // 00 04 4C
        let body = target.address.bytes + size
        return [0xF0, SysEx.roland, UInt8(deviceID - 1), SysEx.modelID, SysEx.rq1] + body + [SysEx.checksum(body), 0xF7]
    }

    /// Nibble offsets of the 16-bit parameters a live edit may address: algorithm .. last RSS slot.
    public static let editableWords = 0x022...0x218

    /// DT1 live edit of one 16-bit parameter in the Temporary Patch (the sound now playing). Never stored.
    public static func liveEdit(offset: Int, value: Int, deviceID: Int = 1) throws -> [UInt8] {
        guard editableWords.contains(offset) else { throw MessageError.offsetNotEditable(offset) }
        guard (-32768...32767).contains(value) else { throw MessageError.valueOutOfRange(value) }
        let addr = Address(linear: Address.temporaryIndividual.linear + offset).bytes
        let v = UInt16(bitPattern: Int16(value))
        let nib: [UInt8] = [UInt8((v >> 12) & 0xF), UInt8((v >> 8) & 0xF), UInt8((v >> 4) & 0xF), UInt8(v & 0xF)]
        let body = addr + nib
        let msg = [0xF0, SysEx.roland, UInt8(deviceID - 1), SysEx.modelID, SysEx.dt1] + body + [SysEx.checksum(body), 0xF7]
        precondition(msg[5] == 0x60 && msg.count == 14)
        return msg
    }

    /// DT1 changing the algorithm of the patch playing: a one-byte parameter at 60 00 22, sent as exactly 2 data
    /// nibbles (booklet: one parameter per packet, "no excess or lack"). 0...17 = A1...B9; C1 (18) isn't offered,
    /// since its Delay/Modulation blocks are merged. Tested 2026-11-26 on U8 (A1 -> A2): only the algorithm changed.
    public static func algorithmEdit(_ value: Int, deviceID: Int = 1) throws -> [UInt8] {
        guard (0...17).contains(value) else { throw MessageError.valueOutOfRange(value) }
        let body = Address(linear: Address.temporaryIndividual.linear + 0x22).bytes + [UInt8(value >> 4), UInt8(value & 0xF)]
        return [0xF0, SysEx.roland, UInt8(deviceID - 1), SysEx.modelID, SysEx.dt1] + body + [SysEx.checksum(body), 0xF7]
    }

    /// RQ1 for the current patch number (61 04 00, 2 nibbles). Tested 2026-11-26: the unit answers with the number as
    /// shown: U001-U128 = 1-128, P001-P127 = 129-255, P128 = 0 (P001 and P128 checked).
    public static func readPatchNumber(deviceID: Int = 1) -> [UInt8] {
        let body: [UInt8] = [0x61, 0x04, 0x00, 0x00, 0x00, 0x02]
        return [0xF0, SysEx.roland, UInt8(deviceID - 1), SysEx.modelID, SysEx.rq1] + body + [SysEx.checksum(body), 0xF7]
    }

    /// BYPASS on or off: system setting 02 (booklet Table 1), written through the individual area `40 00 02`.
    /// Tested 2026-11-27 (owner's OK): ON bypassed the unit, OFF undid it, and reading the system block back showed
    /// 1 and then 0 each time.
    public static func bypass(_ on: Bool, deviceID: Int = 1) -> [UInt8] {
        let body: [UInt8] = [0x40, 0x00, 0x02, on ? 1 : 0]
        return [0xF0, SysEx.roland, UInt8(deviceID - 1), SysEx.modelID, SysEx.dt1] + body + [SysEx.checksum(body), 0xF7]
    }

    /// RQ1 for the six system settings at `00 00 00` (Pitch, Bypass Mode, Bypass, Param Help, Contrast, Rx PC).
    /// The unit answers with those six bytes and then more system data (`00 01 00`, `00 02 00`).
    public static func readSystem(deviceID: Int = 1) -> [UInt8] {
        let body: [UInt8] = [0x00, 0x00, 0x00, 0x00, 0x00, 0x06]
        return [0xF0, SysEx.roland, UInt8(deviceID - 1), SysEx.modelID, SysEx.rq1] + body + [SysEx.checksum(body), 0xF7]
    }

    /// The bypass state in a system-block reply, or nil if the message isn't one.
    public static func bypassState(fromReply m: [UInt8]) -> Bool? {
        guard let d = DT1(m), d.checksumOK, d.address == Address(0x00, 0x00, 0x00), d.data.count >= 3 else { return nil }
        return d.data[2] == 1
    }

    /// The patch a patch-number reply names: ("U", n) or ("P", n), or nil if it isn't one.
    public static func patchNumber(fromReply m: [UInt8]) -> (bank: Character, number: Int)? {
        guard let d = DT1(m), d.checksumOK, d.address == Address(0x61, 0x04, 0x00), d.data.count == 2 else { return nil }
        let v = Int(d.data[0]) << 4 | Int(d.data[1])
        switch v {
        case 1...128: return ("U", v)
        case 129...255: return ("P", v - 128)
        case 0: return ("P", 128)
        default: return nil
        }
    }

    /// Characters the patch name may hold (the unit's LCD shows printable ASCII; booklet: name "16 characters").
    public static func isNameCharacter(_ c: Character) -> Bool {
        guard let a = c.asciiValue else { return false }
        return (0x20...0x7E).contains(a)
    }

    /// DT1 live edit of one character of the patch name in the Temporary Patch: the name is 16 one-byte parameters
    /// at 60 00 00, 60 00 02, ... 60 00 1E (2 nibbles each, booklet Table 2.2). Never stored.
    public static func liveNameCharacter(index: Int, byte: UInt8, deviceID: Int = 1) throws -> [UInt8] {
        guard (0..<16).contains(index) else { throw MessageError.offsetNotEditable(index * 2) }
        guard (0x20...0x7E).contains(byte) else { throw MessageError.valueOutOfRange(Int(byte)) }
        let addr = Address(linear: Address.temporaryIndividual.linear + index * 2).bytes
        let body = addr + [byte >> 4, byte & 0xF]
        return [0xF0, SysEx.roland, UInt8(deviceID - 1), SysEx.modelID, SysEx.dt1] + body + [SysEx.checksum(body), 0xF7]
    }

    /// Last line of defence before anything is transmitted: an SX-700 RQ1, a 16-bit DT1 into the 60 xx xx area, or
    /// the one-byte algorithm DT1 at 60 00 22.
    public static func isAllowedToSend(_ m: [UInt8]) -> Bool {
        guard m.count >= 11, m.first == 0xF0, m.last == 0xF7, m[1] == SysEx.roland, m[3] == SysEx.modelID else {
            return false
        }
        guard SysEx.checksum(m[5..<(m.count - 2)]) == m[m.count - 2] else { return false }
        if m[4] == SysEx.rq1 {
            if m.count == 13 && Array(m[5...10]) == [0x61, 0x04, 0x00, 0x00, 0x00, 0x02] { return true }   // patch number
            return m.count == 13 && (m[5] == 0x20 || m[5] <= 0x0F)
        }
        if m[4] == SysEx.dt1 {
            if m.count == 14 { return m[5] == 0x60 }
            // the algorithm (algorithmEdit): 60 00 22, A1...B9 only
            if m.count == 12 && Array(m[5...7]) == [0x60, 0x00, 0x22] { return m[8] <= 0x0F && m[9] <= 0x0F && Int(m[8]) << 4 | Int(m[9]) <= 17 }
            // BYPASS (bypass): system 02 through 40 00 02, OFF or ON only
            if m.count == 11 && Array(m[5...7]) == [0x40, 0x00, 0x02] { return m[8] <= 1 }
            // One-byte name-character DT1s (liveNameCharacter) are NOT allowed out: tested 2026-11-26, the unit
            // garbled the bytes after the name and changed the playing patch's algorithm (see the layout doc).
        }
        return false
    }
}

/// A received DT1 message.
public struct DT1 {
    public let deviceByte: UInt8
    public let address: Address
    public let data: [UInt8]
    public let checksumOK: Bool

    public init?(_ m: [UInt8]) {
        guard m.count >= 11, m[0] == 0xF0, m.last == 0xF7, m[1] == SysEx.roland, m[3] == SysEx.modelID,
              m[4] == SysEx.dt1 else { return nil }
        deviceByte = m[2]
        address = Address(m[5], m[6], m[7])
        data = Array(m[8..<(m.count - 2)])
        checksumOK = SysEx.checksum(m[5..<(m.count - 2)]) == m[m.count - 2]
    }
}

/// Collects the DT1 replies to one patch read and says when all 588 bytes have arrived.
public struct PatchAssembler {
    public let base: Address
    private var bytes: [UInt8?]
    public private(set) var badChecksums = 0

    public init(base: Address) {
        self.base = base
        bytes = Array(repeating: nil, count: Messages.patchSize)
    }

    /// Returns true if the message belonged to this patch.
    @discardableResult
    public mutating func add(_ msg: DT1) -> Bool {
        let start = msg.address.linear - base.linear
        guard start >= 0, start < Messages.patchSize else { return false }
        if !msg.checksumOK { badChecksums += 1; return true }
        for (i, b) in msg.data.enumerated() where start + i < Messages.patchSize { bytes[start + i] = b }
        return true
    }

    public var received: Int { bytes.compactMap { $0 }.count }
    public var isComplete: Bool { received == Messages.patchSize }
    public var patch: Patch? { isComplete ? Patch(nibbles: bytes.map { $0! }) : nil }
}
