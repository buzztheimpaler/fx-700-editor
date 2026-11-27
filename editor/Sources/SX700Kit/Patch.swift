import Foundation

/// One patch: 588 bytes, mostly nibbles (bytes = 2 nibbles, words = 4 nibbles, MSB first), plus the 48 raw bytes
/// of the Harmonist scale table at 0x21C. Offsets are the booklet's offsets as one number (00 01 30 = 0x0B0).
public struct Patch: Equatable {
    public static let nibbleCount = Messages.patchSize
    public var nibbles: [UInt8]

    public init(nibbles: [UInt8]) {
        precondition(nibbles.count == Patch.nibbleCount)
        self.nibbles = nibbles
    }

    public func byte(_ o: Int) -> Int { Int(nibbles[o]) << 4 | Int(nibbles[o + 1]) }

    /// Signed 16-bit word at nibble offset o.
    public func word(_ o: Int) -> Int {
        let v = Int(nibbles[o]) << 12 | Int(nibbles[o + 1]) << 8 | Int(nibbles[o + 2]) << 4 | Int(nibbles[o + 3])
        return v & 0x8000 != 0 ? v - 0x10000 : v
    }

    public mutating func setWord(_ o: Int, _ value: Int) {
        let v = UInt16(bitPattern: Int16(value))
        nibbles[o] = UInt8((v >> 12) & 0xF); nibbles[o + 1] = UInt8((v >> 8) & 0xF)
        nibbles[o + 2] = UInt8((v >> 4) & 0xF); nibbles[o + 3] = UInt8(v & 0xF)
    }

    public var name: String {
        String(decoding: stride(from: 0, to: 0x20, by: 2).map { UInt8(byte($0)) }, as: UTF8.self)
    }
    /// Latin-1 like the Python decoder (U118 has an LCD glyph, 0xA5).
    public var nameLatin1: String {
        String(bytes: stride(from: 0, to: 0x20, by: 2).map { UInt8(byte($0)) }, encoding: .isoLatin1) ?? name
    }
    public var algorithm: Int { byte(0x22) }

    /// The 16 name bytes (latin-1 / LCD codes as stored).
    public var nameBytes: [UInt8] { stride(from: 0, to: 0x20, by: 2).map { UInt8(byte($0)) } }

    /// Sets the name: up to 16 printable ASCII characters, padded with spaces. Returns the indexes that changed.
    @discardableResult
    public mutating func setName(_ name: String) -> [Int] {
        let chars = Array(name.prefix(16)).map { $0.asciiValue ?? 0x20 } + Array(repeating: 0x20, count: max(0, 16 - name.count))
        var changed: [Int] = []
        for (i, b) in chars.prefix(16).enumerated() where nameBytes[i] != b {
            nibbles[2 * i] = b >> 4; nibbles[2 * i + 1] = b & 0xF
            changed.append(i)
        }
        return changed
    }
    public var units: [Int] { stride(from: 0x24, to: 0x38, by: 4).map { word($0) } }

    /// Harmonist [TBL] user scale: 48 plain bytes at 0x21C (not nibbles), 0...48 = -24...+24 semitones (booklet
    /// Table 22). Rows of 12 input notes C...B: 2V-HR Voice 1V, 1v, 2V, 2v; 4V-HR Voice 1-4 (booklet p. 5).
    public static let scaleTableOffset = 0x21C
    public func scaleEntry(_ i: Int) -> Int { Int(nibbles[Patch.scaleTableOffset + i]) }
    public mutating func setScaleEntry(_ i: Int, _ raw: Int) {
        precondition((0..<48).contains(i) && (0...48).contains(raw))
        nibbles[Patch.scaleTableOffset + i] = UInt8(raw)
    }

    public mutating func setAlgorithm(_ value: Int) {
        nibbles[0x22] = UInt8((value >> 4) & 0xF); nibbles[0x23] = UInt8(value & 0xF)
    }

    /// Puts `effector` (Table 8 code) into unit `unit` (0...4); the unit that held it gets the one it replaces, so the
    /// order stays a permutation. Returns false if nothing changed.
    @discardableResult
    public mutating func placeEffector(_ effector: Int, inUnit unit: Int) -> Bool {
        let u = units
        guard u.indices.contains(unit), u[unit] != effector, let other = u.firstIndex(of: effector) else { return false }
        setWord(0x24 + 4 * other, u[unit])
        setWord(0x24 + 4 * unit, effector)
        return true
    }
}

/// A front-panel bulk dump (System + U1-U128). Read only.
public struct BulkDump {
    public private(set) var messages: [DT1] = []
    private var byAddress: [Address: DT1] = [:]

    public init(bytes: [UInt8]) {
        for m in SysEx.split(bytes) {
            if let d = DT1(m) { messages.append(d); byAddress[d.address] = d }
        }
    }

    public var badChecksums: Int { messages.filter { !$0.checksumOK }.count }

    /// User patch n (1...128), or nil if a block is missing.
    public func patch(_ n: Int) -> Patch? {
        var nib: [UInt8] = []
        let base = Address.userPatch(n).linear
        for k in 0..<5 {
            guard let m = byAddress[Address(linear: base + (k << 7))] else { return nil }
            nib += m.data
        }
        return nib.count == Patch.nibbleCount ? Patch(nibbles: nib) : nil
    }
}
