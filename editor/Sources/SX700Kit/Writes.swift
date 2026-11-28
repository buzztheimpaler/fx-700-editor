/// Stage 3: messages that select or store patches. Kept apart from Messages (reads and live edits) and checked by
/// their own guard, so live editing can never produce one of these by accident.
/// Booklet: Table 6 (Exclusive Patch Change, 61 04 00), Table 2.1.1 (User patches, bulk area), Table 2.3 (EOB).
public enum Writes {
    /// End Of Bulk mark: "When using Bulk Dump, be sure to send an EOB (End of Bulk mark) at the end." (p. 3)
    /// The same message ends every front-panel bulk dump.
    public static func endOfBulk(deviceID: Int = 1) -> [UInt8] {
        let body: [UInt8] = [0x1F, 0x7F, 0x7F, 0x00]
        return [0xF0, SysEx.roland, UInt8(deviceID - 1), SysEx.modelID, SysEx.dt1] + body + [SysEx.checksum(body), 0xF7]
    }

    public enum PatchRef: Equatable { case user(Int), preset(Int) }   // 1...128 each

    /// Table 6 index for a patch, tested on the unit (2026-11-25): index = (N - 2) mod 256, with N = 1...128 for
    /// U1-U128 and 129...256 for P1-P128. Seen: 7 = U9, 0 = U2, 255 = U1, 127 = P1; booklet example 152 = P-026.
    /// (Not the Program Change Map numbering, where U1 = 0.)
    public static func selectIndex(_ patch: PatchRef) throws -> Int {
        let n: Int
        switch patch {
        case .user(let k): guard (1...128).contains(k) else { throw MessageError.patchOutOfRange(k) }; n = k
        case .preset(let k): guard (1...128).contains(k) else { throw MessageError.patchOutOfRange(k) }; n = 128 + k
        }
        return (n - 2 + 256) % 256
    }

    public static func selectPatch(_ patch: PatchRef, deviceID: Int = 1) throws -> [UInt8] {
        try selectPatch(index: selectIndex(patch), deviceID: deviceID)
    }

    /// Select by raw Table 6 index (0...255). Prefer selectPatch(_ patch:).
    public static func selectPatch(index: Int, deviceID: Int = 1) throws -> [UInt8] {
        guard (0...255).contains(index) else { throw MessageError.patchOutOfRange(index) }
        let body: [UInt8] = [0x61, 0x04, 0x00, UInt8(index >> 4), UInt8(index & 0xF)]
        return [0xF0, SysEx.roland, UInt8(deviceID - 1), SysEx.modelID, SysEx.dt1] + body + [SysEx.checksum(body), 0xF7]
    }

    /// Store a patch into User slot n (1...128): its 588 bytes as 5 DT1 messages (4 x 128 + 76), exactly as the unit
    /// sends them in a bulk dump, followed by End Of Bulk.
    public static func storePatch(_ patch: Patch, toUser n: Int, deviceID: Int = 1) throws -> [[UInt8]] {
        guard (1...128).contains(n) else { throw MessageError.patchOutOfRange(n) }
        let base = Address.userPatch(n).linear
        var out: [[UInt8]] = []
        for k in 0..<5 {
            let data = Array(patch.nibbles[(k * 128)..<min((k + 1) * 128, Patch.nibbleCount)])
            let body = Address(linear: base + (k << 7)).bytes + data
            out.append([0xF0, SysEx.roland, UInt8(deviceID - 1), SysEx.modelID, SysEx.dt1] + body
                       + [SysEx.checksum(body), 0xF7])
        }
        out.append(endOfBulk(deviceID: deviceID))
        return out
    }

    /// Guard for this module's messages: a DT1 whose address lies in the User patch bulk area (00 04 00 - 0F 7F 7F),
    /// the End Of Bulk mark, or a patch select. Rejects the system block, the Preset area, the temporary area and
    /// everything else.
    public static func isAllowedWrite(_ m: [UInt8]) -> Bool {
        guard m.count >= 11, m.first == 0xF0, m.last == 0xF7, m[1] == SysEx.roland, m[3] == SysEx.modelID,
              m[4] == SysEx.dt1 else { return false }
        guard SysEx.checksum(m[5..<(m.count - 2)]) == m[m.count - 2] else { return false }
        let a = Address(m[5], m[6], m[7]).linear
        if m.count == 11 && m[5...8] == [0x1F, 0x7F, 0x7F, 0x00] { return true }            // EOB
        if m.count == 12 && m[5...7] == [0x61, 0x04, 0x00] { return m[8] <= 0x0F && m[9] <= 0x0F }   // select
        // Data must lie inside one User patch's 588 bytes (slots are 00 10 00 apart; the gaps aren't patch data).
        let first = Address.userPatch(1).linear, slotStride = 0x10 << 7
        let length = m.count - 10
        guard a >= first, length >= 1, length <= 128 else { return false }
        let slot = (a - first) / slotStride, within = (a - first) % slotStride
        return slot < 128 && within + length <= Messages.patchSize
    }
}

/// Replacing the patch now playing in one go: the whole patch into the temporary bulk area (20 00 00 - 20 04 00),
/// then End Of Bulk, then a Sound Change Request. Tested 2026-11-26: without End Of Bulk the unit ignores it; with it,
/// the playing patch becomes exactly the bytes sent, and the sound follows (an audible reverb-time change).
/// Nothing is stored. Used for edits a single parameter message can't make (the name).
public enum TemporaryLoad {
    public static let soundChangeRequest: [UInt8] = [0xF0, SysEx.roland, 0x00, SysEx.modelID, SysEx.dt1,
                                                     0x61, 0x01, 0x00, 0x00, 0x1E, 0xF7]

    public static func messages(for patch: Patch, deviceID: Int = 1) -> [[UInt8]] {
        var out: [[UInt8]] = []
        for k in 0..<5 {
            let data = Array(patch.nibbles[(k * 128)..<min((k + 1) * 128, Patch.nibbleCount)])
            let body = Address(0x20, UInt8(k), 0x00).bytes + data
            out.append([0xF0, SysEx.roland, UInt8(deviceID - 1), SysEx.modelID, SysEx.dt1] + body
                       + [SysEx.checksum(body), 0xF7])
        }
        out.append(Writes.endOfBulk(deviceID: deviceID))
        let scrBody: [UInt8] = [0x61, 0x01, 0x00, 0x00]
        out.append([0xF0, SysEx.roland, UInt8(deviceID - 1), SysEx.modelID, SysEx.dt1] + scrBody
                   + [SysEx.checksum(scrBody), 0xF7])
        return out
    }

    /// Guard for these messages only: a DT1 block inside the temporary bulk area's 588 bytes, End Of Bulk, or SCR.
    public static func isAllowed(_ m: [UInt8]) -> Bool {
        guard m.count >= 11, m.first == 0xF0, m.last == 0xF7, m[1] == SysEx.roland, m[3] == SysEx.modelID,
              m[4] == SysEx.dt1, SysEx.checksum(m[5..<(m.count - 2)]) == m[m.count - 2] else { return false }
        if m.count == 11 && Array(m[5...8]) == [0x1F, 0x7F, 0x7F, 0x00] { return true }     // End Of Bulk
        if m.count == 11 && Array(m[5...8]) == [0x61, 0x01, 0x00, 0x00] { return true }     // Sound Change Request
        let length = m.count - 10
        guard m[5] == 0x20, m[7] == 0x00, m[6] <= 0x04, length >= 1, length <= 128 else { return false }
        return Int(m[6]) * 128 + length <= Messages.patchSize
    }
}

/// The order the knob steps through every patch, endlessly: U001...U128, P001...P128, then U001 again.
public enum PatchOrder {
    /// U001-U128 = 0-127, P001-P128 = 128-255.
    public static func index(_ ref: Writes.PatchRef) -> Int {
        switch ref { case .user(let n): return n - 1; case .preset(let n): return 127 + n }
    }
    /// The patch at any index, wrapping in both directions (256 = U001, -1 = P128).
    public static func ref(at i: Int) -> Writes.PatchRef {
        let j = ((i % 256) + 256) % 256
        return j < 128 ? .user(j + 1) : .preset(j - 127)
    }
}
