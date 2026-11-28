import Foundation
import Testing
@testable import SX700Kit

/// editor/Tests/SX700KitTests/ -> project root
private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
/// The clean factory-reset bulk dump, found by its name's ending (backups/ stays on the owner's Mac, not in the repo).
private let cleanDump: URL = {
    let dir = root.appendingPathComponent("backups")
    let name = (try? FileManager.default.contentsOfDirectory(atPath: dir.path))?
        .first { $0.hasSuffix("post-factory-reset-clean.syx") } ?? "post-factory-reset-clean.syx"
    return dir.appendingPathComponent(name)
}()
/// Tests that compare against dumps read from the unit run only where backups/ is present (the owner's Mac).
private let hasPrivateBackups = FileManager.default.fileExists(atPath: cleanDump.path)
private let rq1Reply = root.appendingPathComponent("backups/SX-700_rq1_U118_size587_20261125-173926.syx")
private let golden = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("Fixtures/golden_patches.json")

private func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02X", $0) }.joined(separator: " ") }
private func bytes(_ s: String) -> [UInt8] { s.split(separator: " ").map { UInt8($0, radix: 16)! } }

// MARK: - Messages against the booklet and the messages already sent to the unit

@Test func liveEditMatchesBookletExample1() throws {
    // Booklet p. 17: EQ Low Gain (00 01 38) = 18H in the temporary area.
    #expect(hex(try Messages.liveEdit(offset: 0x0B8, value: 0x18)) == "F0 41 00 7A 12 60 01 38 00 00 01 08 5E F7")
}

@Test func liveEditMatchesStage1Messages() throws {
    #expect(hex(try Messages.liveEdit(offset: 0x1A4, value: 800)) == "F0 41 00 7A 12 60 03 24 00 03 02 00 74 F7")
    #expect(hex(try Messages.liveEdit(offset: 0x1A4, value: 300)) == "F0 41 00 7A 12 60 03 24 00 01 02 0C 6A F7")
}

@Test func readPatchMessages() throws {
    #expect(hex(try Messages.readPatch(.user(118))) == "F0 41 00 7A 11 0E 54 00 00 04 4C 4E F7")
    #expect(hex(try Messages.readPatch(.user(99))) == "F0 41 00 7A 11 0C 24 00 00 04 4C 00 F7")
    #expect(hex(try Messages.readPatch(.temporary)) == "F0 41 00 7A 11 20 00 00 00 04 4C 10 F7")
    #expect(throws: MessageError.self) { try Messages.readPatch(.user(0)) }
    #expect(throws: MessageError.self) { try Messages.readPatch(.user(129)) }
}

@Test func liveEditRefusesOtherAddresses() {
    #expect(throws: MessageError.self) { try Messages.liveEdit(offset: 0x000, value: 0x41) }   // name
    #expect(throws: MessageError.self) { try Messages.liveEdit(offset: 0x21C, value: 24) }    // scale table
    #expect(throws: MessageError.self) { try Messages.liveEdit(offset: 0x1A4, value: 70000) }
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func nameCharacterEdits() throws {
    // 'S' (53H) as the first character: 60 00 00, nibbles 05 03; checksum: 60+00+00+05+03 = 104; 128-104 = 24 = 18H
    #expect(hex(try Messages.liveNameCharacter(index: 0, byte: 0x53)) == "F0 41 00 7A 12 60 00 00 05 03 18 F7")
    // last character at 60 00 1E
    #expect(hex(try Messages.liveNameCharacter(index: 15, byte: 0x20)).hasPrefix("F0 41 00 7A 12 60 00 1E 02 00"))
    // not allowed out: on the unit these garbled the bytes after the name (2026-11-26)
    #expect(!Messages.isAllowedToSend(try Messages.liveNameCharacter(index: 7, byte: 0x41)))
    #expect(throws: MessageError.self) { try Messages.liveNameCharacter(index: 16, byte: 0x41) }
    #expect(throws: MessageError.self) { try Messages.liveNameCharacter(index: 0, byte: 0x1F) }
    // the guard refuses a 2-nibble DT1 outside the name, at an odd offset, or with a non-printable byte
    for m in ["F0 41 00 7A 12 60 00 20 05 03 F7", "F0 41 00 7A 12 60 00 01 05 03 F7", "F0 41 00 7A 12 60 00 00 0F 0F F7"] {
        let b = bytes(m)
        let fixed = Array(b.dropLast(1)) + [SysEx.checksum(b[5..<(b.count - 1)]), 0xF7]
        #expect(!Messages.isAllowedToSend(fixed), "\(m)")
    }
    var p = try #require(try loadDump().patch(128))
    #expect(p.setName(" ROTARY & RSS") == [])                 // same text (trailing spaces padded): nothing changes
    #expect(p.setName("SX-700 EDITOR") == Array(0...12).filter { " ROTARY & RSS   ".utf8.map { $0 }[$0] != "SX-700 EDITOR   ".utf8.map { $0 }[$0] })
    #expect(p.nameLatin1 == "SX-700 EDITOR   ")
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func temporaryLoadMatchesTheApprovedTest() throws {
    // The owner-approved test that worked on the unit: the playing U128 renamed " ROTARY & RSx" (SHA-256 8d5fa8b6...).
    let rq = SysEx.split([UInt8](try Data(contentsOf: root.appendingPathComponent(
        "backups/SX-700_rq1_temporary_size588_20261126-131100.syx"))))
    var a = PatchAssembler(base: .temporaryBulk)
    for m in rq { a.add(DT1(m)!) }
    var p = try #require(a.patch)
    p.setName(" ROTARY & RSx")
    let built = TemporaryLoad.messages(for: p).flatMap { $0 }
    let approved = [UInt8](try Data(contentsOf: root.appendingPathComponent(
        "logs/pending_name_bulk-eob_20261126-131116.syx")))
    #expect(built == approved)
    for m in TemporaryLoad.messages(for: p) {
        #expect(TemporaryLoad.isAllowed(m))
        #expect(!Messages.isAllowedToSend(m))       // never through the live-edit path
    }
    // refuses anything else
    #expect(!TemporaryLoad.isAllowed(try Messages.liveEdit(offset: 0x1A4, value: 800)))
    #expect(!TemporaryLoad.isAllowed(try Writes.storePatch(p, toUser: 128)[0]))
    #expect(!TemporaryLoad.isAllowed(try Writes.selectPatch(index: 7)))
}

@Test func algorithmEditMatchesTheTest() throws {
    // sent 2026-11-26 with the owner's OK: U8 A1 -> A2; the read-back showed only the algorithm changed
    #expect(hex(try Messages.algorithmEdit(1)) == "F0 41 00 7A 12 60 00 22 00 01 7D F7")
    for v in 0...17 { #expect(Messages.isAllowedToSend(try Messages.algorithmEdit(v))) }
    #expect(throws: MessageError.self) { try Messages.algorithmEdit(18) }      // C1 not offered
    #expect(!Messages.isAllowedToSend(bytes("F0 41 00 7A 12 60 00 22 01 02 7B F7")))   // C1 by hand
    #expect(!Messages.isAllowedToSend(bytes("F0 41 00 7A 12 60 00 00 02 00 1E F7")))   // a name character
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func effectOrderMatchesTheApprovedTest() throws {
    // The owner-approved order test that worked on the unit: U8 units 2 and 3 swapped (SHA-256 4c53f007...).
    let rq = SysEx.split([UInt8](try Data(contentsOf: root.appendingPathComponent(
        "backups/SX-700_rq1_temporary_size588_20261126-175754.syx"))))
    var a = PatchAssembler(base: .temporaryBulk)
    for m in rq { a.add(DT1(m)!) }
    var p = try #require(a.patch)
    #expect(p.units == [0, 3, 1, 2, 4])
    let unchanged = p.placeEffector(3, inUnit: 1)       // already there
    let swapped = p.placeEffector(1, inUnit: 1)         // DELAY into unit 2: MOD moves to unit 3
    #expect(!unchanged && swapped)
    #expect(p.units == [0, 1, 3, 2, 4])
    let approved = [UInt8](try Data(contentsOf: root.appendingPathComponent(
        "logs/pending_name_bulk-eob_20261126-175757.syx")))
    #expect(TemporaryLoad.messages(for: p).flatMap { $0 } == approved)
    p.setAlgorithm(1)
    #expect(p.algorithm == 1 && p.units == [0, 1, 3, 2, 4])
}

@Test func patchNumberRead() throws {
    #expect(hex(Messages.readPatchNumber()) == "F0 41 00 7A 11 61 04 00 00 00 02 19 F7")
    #expect(Messages.isAllowedToSend(Messages.readPatchNumber()))
    // replies seen on the unit 2026-11-26
    #expect(Messages.patchNumber(fromReply: bytes("F0 41 00 7A 12 61 04 00 08 00 13 F7"))! == ("U", 128))
    #expect(Messages.patchNumber(fromReply: bytes("F0 41 00 7A 12 61 04 00 00 08 13 F7"))! == ("U", 8))
    #expect(Messages.patchNumber(fromReply: bytes("F0 41 00 7A 12 61 04 00 08 01 12 F7"))! == ("P", 1))
    #expect(Messages.patchNumber(fromReply: bytes("F0 41 00 7A 12 61 04 00 00 00 1B F7"))! == ("P", 128))
    #expect(Messages.patchNumber(fromReply: bytes("F0 41 00 7A 12 20 00 00 08 01 57 F7")) == nil)
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func sendGuardRejectsWritesAndCommands() throws {
    let rejected = [
        "F0 41 00 7A 12 01 67 20 00 00 00 06 72 F7",      // booklet Ex. 3: write to stored User 15
        "F0 41 00 7A 12 61 01 00 00 1E F7",                // Sound Change Request
        "F0 41 00 7A 12 61 04 00 09 08 0A F7",             // exclusive program change
        "F0 41 00 7A 12 1F 7F 7F 00 63 F7",                // end of bulk
        "F0 41 00 7A 12 61 00 00 02 02 00 00 01 08 12 F7", // parameter-number edit (not used yet)
        "F0 41 00 7A 12 60 03 24 00 03 02 00 75 F7",       // bad checksum
    ]
    for m in rejected { #expect(!Messages.isAllowedToSend(bytes(m)), "\(m)") }
    #expect(Messages.isAllowedToSend(try Messages.liveEdit(offset: 0x1A4, value: 800)))
    #expect(Messages.isAllowedToSend(try Messages.readPatch(.temporary)))
    #expect(Messages.isAllowedToSend(try Messages.readPatch(.user(128))))
}

// MARK: - Parsing against the clean dump, the RQ1 reply and the Python decoder

private func loadDump() throws -> BulkDump { BulkDump(bytes: [UInt8](try Data(contentsOf: cleanDump))) }

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func cleanDumpParses() throws {
    let d = try loadDump()
    #expect(d.messages.count == 644)        // system, map, 128 x 5 patch blocks, end marker (also a DT1)
    #expect(d.badChecksums == 0)
    #expect(d.patch(8)?.nameLatin1 == " LARGE HALL #1  ")
    #expect(d.patch(10)?.nameLatin1 == " PHASE CHORUS   ")
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func assemblerRebuildsU118FromRQ1Reply() throws {
    var a = PatchAssembler(base: .userPatch(118))
    for m in SysEx.split([UInt8](try Data(contentsOf: rq1Reply))) { a.add(DT1(m)!) }
    #expect(a.isComplete && a.badChecksums == 0)
    #expect(a.patch == (try loadDump()).patch(118))
}

private struct Golden: Decodable {
    struct Row: Decodable { let offset: Int; let group: String; let name: String; let raw: Int; let reading: String }
    struct P: Decodable { let patch: Int; let name: String; let algorithm: Int; let units: [Int]; let rows: [Row] }
    let patches: [P]
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func reverbMatchesPythonDecoderOnAll128Patches() throws {
    let g = try JSONDecoder().decode(Golden.self, from: Data(contentsOf: golden))
    let d = try loadDump()
    var checked = 0
    for gp in g.patches {
        let p = try #require(d.patch(gp.patch))
        #expect(p.nameLatin1 == gp.name)
        #expect(p.algorithm == gp.algorithm)
        #expect(p.units == gp.units)
        let rows = Dictionary(uniqueKeysWithValues: gp.rows.filter { $0.group == "REVERB" }.map { ($0.offset, $0) })
        #expect(Reverb.on.format.text(p.word(Reverb.ctlOffset)) == rows[Reverb.ctlOffset]?.reading)
        let type = p.word(Reverb.typeOffset)
        #expect(Reverb.typeName(type) == rows[Reverb.typeOffset]?.reading)
        let specs = Reverb.params(type: type)
        #expect(!specs.isEmpty, "U\(gp.patch) type \(type)")
        for s in specs {
            let row = try #require(rows[s.offset])
            #expect(row.name == s.name, "U\(gp.patch) 0x\(String(s.offset, radix: 16))")
            #expect(row.raw == p.word(s.offset))
            #expect(s.format.text(row.raw) == row.reading, "U\(gp.patch) \(s.name) raw \(row.raw)")
            checked += 1
        }
    }
    #expect(checked > 1500)
}

// MARK: - Stage 3: select and store

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func storeBuilderReproducesTheUnitsOwnDumpForEverySlot() throws {
    let raw = SysEx.split([UInt8](try Data(contentsOf: cleanDump)))
    let byAddress = Dictionary(uniqueKeysWithValues: raw.map { (Address($0[5], $0[6], $0[7]), $0) })
    let d = try loadDump()
    for n in 1...128 {
        let msgs = try Writes.storePatch(try #require(d.patch(n)), toUser: n)
        #expect(msgs.count == 6)
        for (k, m) in msgs.prefix(5).enumerated() {
            #expect(m == byAddress[Address(linear: Address.userPatch(n).linear + (k << 7))], "U\(n) block \(k)")
            #expect(Writes.isAllowedWrite(m) && !Messages.isAllowedToSend(m), "U\(n) block \(k)")
        }
        #expect(msgs[5] == raw.last)        // the dump ends with the same End Of Bulk message
    }
    #expect(hex(Writes.endOfBulk()) == "F0 41 00 7A 12 1F 7F 7F 00 63 F7")      // booklet Example 5
}

@Test func selectMatchesBookletExample2() throws {
    #expect(hex(try Writes.selectPatch(index: 152)) == "F0 41 00 7A 12 61 04 00 09 08 0A F7")
    #expect(hex(try Writes.selectPatch(index: 7)) == "F0 41 00 7A 12 61 04 00 00 07 14 F7")
    #expect(Writes.isAllowedWrite(try Writes.selectPatch(index: 7)))
    #expect(!Messages.isAllowedToSend(try Writes.selectPatch(index: 7)))
    #expect(throws: MessageError.self) { try Writes.selectPatch(index: 256) }
}

@Test func selectIndexRuleMatchesTheUnit() throws {
    // Observed on the unit 2026-11-25: 7 -> U9, 0 -> U2, 255 -> U1, 127 -> P1. Booklet Example 2: 152 -> P-026.
    let cases: [(Writes.PatchRef, Int)] = [(.user(9), 7), (.user(2), 0), (.user(1), 255), (.preset(1), 127),
                                           (.preset(26), 152), (.user(128), 126), (.preset(128), 254)]
    for (p, i) in cases { #expect(try Writes.selectIndex(p) == i, "\(p)") }
    #expect(hex(try Writes.selectPatch(.user(128))) == "F0 41 00 7A 12 61 04 00 07 0E 06 F7")
    #expect(throws: MessageError.self) { try Writes.selectIndex(.user(0)) }
}

@Test func writeGuardRejectsEverythingElse() throws {
    let rejected = [
        "F0 41 00 7A 12 00 00 00 05 00 00 01 0F 01 6C F7",  // system block
        "F0 41 00 7A 12 00 01 00 00 00 7F F7",              // program change map
        "F0 41 00 7A 12 10 04 00 00 00 6C F7",              // preset area (read only)
        "F0 41 00 7A 12 60 03 24 00 03 02 00 74 F7",        // temporary area (live edit)
        "F0 41 00 7A 12 20 00 00 00 00 60 F7",              // temporary bulk area
        "F0 41 00 7A 12 61 01 00 00 1E F7",                 // sound change request
        "F0 41 00 7A 12 00 09 00 00 77 F7",                 // gap after U1's 588 bytes (00 08 4C onward)
        "F0 41 00 7A 11 0E 54 00 00 04 4C 4E F7",           // RQ1 isn't a write
    ]
    for m in rejected {
        let b = bytes(m)
        let fixed = Array(b.dropLast(2)) + [SysEx.checksum(b[5..<(b.count - 2)]), 0xF7]   // valid checksum
        #expect(!Writes.isAllowedWrite(fixed), "\(m)")
    }
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func levelsAndEQMatchPythonDecoderOnAll128Patches() throws {
    let g = try JSONDecoder().decode(Golden.self, from: Data(contentsOf: golden))
    let d = try loadDump()
    var checked = 0
    for gp in g.patches {
        let p = try #require(d.patch(gp.patch))
        for (group, specs) in [("LEVEL", Levels.params), ("EQ", [EQ.on] + EQ.params)] {
            let rows = Dictionary(uniqueKeysWithValues: gp.rows.filter { $0.group == group }.map { ($0.offset, $0) })
            #expect(rows.count == specs.count, "U\(gp.patch) \(group)")
            for s in specs {
                let row = try #require(rows[s.offset], "U\(gp.patch) \(group) 0x\(String(s.offset, radix: 16))")
                #expect(row.name == s.name)
                #expect(row.raw == p.word(s.offset))
                #expect(s.format.text(row.raw) == row.reading, "U\(gp.patch) \(s.name) raw \(row.raw)")
                checked += 1
            }
        }
    }
    #expect(checked == 128 * 26)
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func levelAndEQValuesFitTheRanges() throws {
    let d = try loadDump()
    var outside: [String] = []
    for n in 1...128 {
        let p = try #require(d.patch(n))
        for s in Levels.params + [EQ.on] + EQ.params where !s.range.contains(p.word(s.offset)) {
            outside.append("U\(n) \(s.name)=\(p.word(s.offset))")
        }
    }
    #expect(outside == ["U70 M_OUT=570"], "\(outside)")
}

@Test func levelAndEQLiveEditAddresses() throws {
    // Booklet offsets: Output Level L 00 00 74, Delay Output Level 00 01 14, EQ on/off 00 01 30,
    // EQ High Gain 00 01 50, EQ Total Gain 00 01 58.
    #expect(Levels.params.first?.offset == 0x074 && Levels.params[8].name == "D_OUT" && Levels.params[8].offset == 0x094)
    #expect(Address(linear: Address.temporaryIndividual.linear + Levels.params[8].offset).description == "60 01 14")
    #expect(EQ.on.offset == 0x0B0 && EQ.params[7].name == "HigGn" && EQ.params[7].offset == 0x0D0)
    #expect(hex(try Messages.liveEdit(offset: 0x0D0, value: 56)) == "F0 41 00 7A 12 60 01 50 00 00 03 08 44 F7")
    // checksum by hand: 60+01+50+00+00+03+08 = 188; 188 mod 128 = 60; 128 - 60 = 68 = 44h
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func delayMatchesPythonDecoderOnAll128Patches() throws {
    let g = try JSONDecoder().decode(Golden.self, from: Data(contentsOf: golden))
    let d = try loadDump()
    var checked = 0
    for gp in g.patches {
        let p = try #require(d.patch(gp.patch))
        let rows = Dictionary(uniqueKeysWithValues: gp.rows.filter { $0.group == "DELAY" }.map { ($0.offset, $0) })
        #expect(Delay.on.format.text(p.word(Delay.ctlOffset)) == rows[Delay.ctlOffset]?.reading)
        let type = p.word(Delay.typeOffset)
        #expect(Delay.typeName(type) == rows[Delay.typeOffset]?.reading)
        let specs = Delay.params(type: type)
        #expect(!specs.isEmpty, "U\(gp.patch) type \(type)")
        for s in specs {
            let row = try #require(rows[s.offset])
            #expect(row.name == s.name, "U\(gp.patch) 0x\(String(s.offset, radix: 16))")
            #expect(row.raw == p.word(s.offset))
            #expect(s.format.text(row.raw) == row.reading, "U\(gp.patch) \(s.name) raw \(row.raw)")
            checked += 1
        }
        // Every slot past the list is reported by Python as unused for this type.
        for (o, row) in rows where o >= Delay.firstParamOffset + 4 * specs.count {
            #expect(row.name == "(unused for this type)", "U\(gp.patch) 0x\(String(o, radix: 16)) \(row.name)")
        }
    }
    #expect(checked > 1800)
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func modulationMatchesPythonDecoderOnAll128Patches() throws {
    let g = try JSONDecoder().decode(Golden.self, from: Data(contentsOf: golden))
    let d = try loadDump()
    var checked = 0
    for gp in g.patches {
        let p = try #require(d.patch(gp.patch))
        let rows = Dictionary(uniqueKeysWithValues: gp.rows.filter { $0.group == "MODULATION" }.map { ($0.offset, $0) })
        #expect(Modulation.on.format.text(p.word(Modulation.ctlOffset)) == rows[Modulation.ctlOffset]?.reading)
        let type = p.word(Modulation.typeOffset)
        #expect(Modulation.typeName(type) == rows[Modulation.typeOffset]?.reading)
        let specs = Modulation.params(type: type)
        #expect(!specs.isEmpty, "U\(gp.patch) type \(type)")
        for s in specs {
            let row = try #require(rows[s.offset])
            #expect(row.name == s.name, "U\(gp.patch) 0x\(String(s.offset, radix: 16))")
            #expect(row.raw == p.word(s.offset))
            #expect(s.format.text(row.raw) == row.reading, "U\(gp.patch) \(s.name) raw \(row.raw)")
            checked += 1
        }
        for (o, row) in rows where o >= Modulation.firstParamOffset + 4 * specs.count {
            #expect(row.name == "(unused for this type)", "U\(gp.patch) 0x\(String(o, radix: 16)) \(row.name)")
        }
    }
    #expect(checked > 1000)
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func modulationValuesFitTheRanges() throws {
    let d = try loadDump()
    var outside: [String] = []
    for n in 1...128 {
        let p = try #require(d.patch(n))
        for s in Modulation.params(type: p.word(Modulation.typeOffset)) where !s.range.contains(p.word(s.offset)) {
            outside.append("U\(n) \(s.name)=\(p.word(s.offset))")
        }
    }
    #expect(outside == [], "\(outside)")
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func rssMatchesPythonDecoderOnAll128Patches() throws {
    let g = try JSONDecoder().decode(Golden.self, from: Data(contentsOf: golden))
    let d = try loadDump()
    var checked = 0
    for gp in g.patches {
        let p = try #require(d.patch(gp.patch))
        let rows = Dictionary(uniqueKeysWithValues: gp.rows.filter { $0.group == "RSS" }.map { ($0.offset, $0) })
        #expect(RSS.on.format.text(p.word(RSS.ctlOffset)) == rows[RSS.ctlOffset]?.reading)
        let type = p.word(RSS.typeOffset)
        #expect(RSS.typeName(type) == rows[RSS.typeOffset]?.reading)
        let specs = RSS.params(type: type)
        #expect(!specs.isEmpty, "U\(gp.patch) type \(type)")
        for s in specs {
            let row = try #require(rows[s.offset])
            #expect(row.name == s.name, "U\(gp.patch) 0x\(String(s.offset, radix: 16))")
            #expect(row.raw == p.word(s.offset))
            #expect(s.format.text(row.raw) == row.reading, "U\(gp.patch) \(s.name) raw \(row.raw)")
            checked += 1
        }
        for (o, row) in rows where o >= RSS.firstParamOffset + 4 * specs.count {
            #expect(row.name == "(unused for this type)", "U\(gp.patch) 0x\(String(o, radix: 16)) \(row.name)")
        }
    }
    #expect(checked > 600)
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func rssValuesFitTheRanges() throws {
    let d = try loadDump()
    var outside: [String] = []
    for n in 1...128 {
        let p = try #require(d.patch(n))
        for s in RSS.params(type: p.word(RSS.typeOffset)) where !s.range.contains(p.word(s.offset)) {
            outside.append("U\(n) \(s.name)=\(p.word(s.offset))")
        }
    }
    #expect(outside == [], "\(outside)")
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func delayValuesFitTheRanges() throws {
    let d = try loadDump()
    var outside: [String] = []
    for n in 1...128 {
        let p = try #require(d.patch(n))
        for s in Delay.params(type: p.word(Delay.typeOffset)) where !s.range.contains(p.word(s.offset)) {
            outside.append("U\(n) \(s.name)=\(p.word(s.offset))")
        }
    }
    #expect(outside == [], "\(outside)")
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func reverbValuesInFactoryPatchesFitTheRanges() throws {
    // Every factory patch's reverb values should be inside the ranges the controls allow, except known quirks.
    let d = try loadDump()
    var outside: [String] = []
    for n in 1...128 {
        let p = try #require(d.patch(n))
        for s in Reverb.params(type: p.word(Reverb.typeOffset)) where !s.range.contains(p.word(s.offset)) {
            outside.append("U\(n) \(s.name)=\(p.word(s.offset))")
        }
    }
    #expect(outside == ["U46 EnvL2=760"], "\(outside)")
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func controlAssigns() throws {
    // the two live edits sent 2026-11-26 with the owner's OK (U8 assign 1 Max 90, Source CC4); both read back exactly
    #expect(hex(try Messages.liveEdit(offset: ControlAssign.offset(assign: 0, field: 2), value: 90))
            == "F0 41 00 7A 12 60 00 40 00 00 05 0A 51 F7")
    #expect(hex(try Messages.liveEdit(offset: ControlAssign.offset(assign: 0, field: 3), value: 9))
            == "F0 41 00 7A 12 60 00 44 00 00 00 09 53 F7")
    #expect(ControlAssign.offset(assign: 2, field: 4) == 0x070)
    // sources (Table 10; -1, 0, 1, 9, 16, 89 seen on the display)
    #expect([-1, 0, 1, 9, 16, 89].map(ControlAssign.sourceName) == ["...", "ExPdl", "CtlSW", "C#004", "C#011", "C#084"])
    #expect(ControlAssign.sourceName(37) == "?" && ControlAssign.sourceCodes.count == 7 + 31 + 32)
    // targets seen on the display: names, and the parameter each points at
    #expect([28, 29, 60, 146, 164, 239].map(ControlAssign.targetName) == ["OUT_L", "OUT_R", "D_OUT", "Depth", "Speed", "Bypass"])
    let dump = try loadDump()
    let u8 = try #require(dump.patch(8))
    #expect(ControlAssign.spec(forTarget: 28, in: u8)?.range == 0...199)          // OUT_L
    #expect(ControlAssign.spec(forTarget: 60, in: u8)?.name == "D_OUT")
    #expect(ControlAssign.spec(forTarget: 239, in: u8)?.range == 0...1)
    #expect(ControlAssign.spec(forTarget: 43, in: u8) == nil)                     // DlTyp isn't assignable
    let u120 = try #require(dump.patch(120))                                      // C1 Speed (Rotary SLOW/FAST)
    #expect(u120.word(ControlAssign.offset(assign: 0, field: 0)) == 164)
    #expect(ControlAssign.spec(forTarget: 164, in: u120)?.name == "Speed")
    // every effect parameter has a target, except 2BCho's MxLev
    var p = u8
    var missing: [String] = []
    for (off, n, params) in [(Modulation.typeOffset, 10, Modulation.params(type:)), (Delay.typeOffset, 7, Delay.params(type:)),
                             (Reverb.typeOffset, Reverb.types.count, Reverb.params(type:)), (RSS.typeOffset, RSS.types.count, RSS.params(type:))]
            as [(Int, Int, (Int) -> [ParamSpec])] {
        for t in 0..<n {
            p.setWord(off, t)
            let hit = Set((0..<240).compactMap { ControlAssign.spec(forTarget: $0, in: p)?.offset })
            missing += params(t).filter { !hit.contains($0.offset) && !$0.readOnly }.map(\.name)
        }
    }
    #expect(missing == ["MxLev"])
}

@Test func tempoSourceCCs() {
    let f = ValueFormat.tempoSource
    #expect([0, 1, 2, 3, 4, 34, 67, 98].map(f.text) == ["...", "Manu", "CtlSW", "MIDI", "C#001", "C#031", "C#064", "C#095"])
    #expect(f.text(35) == "?" && f.menuCodes?.count == 4 + 31 + 32)
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func scaleTableMatchesTheApprovedTest() throws {
    // The owner-approved test that worked on the unit (heard: the fifth became an octave): U91 "MINOR CHORD" with
    // voice 1's rows (entries 0-23) set from +7 to +12 semitones, sent as the whole patch (SHA-256 e5f04702...).
    let rq = SysEx.split([UInt8](try Data(contentsOf: root.appendingPathComponent(
        "backups/SX-700_rq1_temporary_size588_20261126-184857.syx"))))
    var a = PatchAssembler(base: .temporaryBulk)
    for m in rq { a.add(DT1(m)!) }
    var p = try #require(a.patch)
    #expect((0..<24).allSatisfy { p.scaleEntry($0) == 31 } && (24..<48).allSatisfy { p.scaleEntry($0) == 27 })
    for i in 0..<24 { p.setScaleEntry(i, 36) }
    let approved = [UInt8](try Data(contentsOf: root.appendingPathComponent(
        "logs/pending_name_bulk-eob_20261126-184926.syx")))
    let msgs = TemporaryLoad.messages(for: p)
    #expect(msgs.flatMap { $0 } == approved)
    #expect(msgs.allSatisfy(TemporaryLoad.isAllowed))
    // a single-entry table DT1 (which the unit ignores) is never sent
    #expect(!Messages.isAllowedToSend(bytes("F0 41 00 7A 12 60 04 1C 24 5C F7")))
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func harmonistUserDisplay() throws {
    let dump = try loadDump()
    // U91 "MINOR CHORD": table +7 / +3 against intervals +3rd / -3rd; the unit showed USER for both voices
    let u91 = try #require(dump.patch(91))
    #expect(Harmonist.showsUser(u91, voice: 0) && Harmonist.showsUser(u91, voice: 1))
    // tables that match their intervals (U19 3rds in C major, U72 and U11 octaves)
    for n in [11, 19, 72] {
        let p = try #require(dump.patch(n))
        #expect(!Harmonist.showsUser(p, voice: 0) && !Harmonist.showsUser(p, voice: 1), "U\(n)")
    }
    // the table the unit wrote on U91 for Invl1 +4th (read back 2026-11-26) matches, and the display showed "+ 4th"
    let rq = SysEx.split([UInt8](try Data(contentsOf: root.appendingPathComponent(
        "backups/SX-700_rq1_temporary_size588_20261126-190622.syx"))))
    var a = PatchAssembler(base: .temporaryBulk)
    for m in rq { a.add(DT1(m)!) }
    let after = try #require(a.patch)
    #expect(!Harmonist.showsUser(after, voice: 0) && Harmonist.showsUser(after, voice: 1))
    #expect(Harmonist.offset(degree: 5, interval: 17, scale: 1) == 6)          // A♭ up a 4th in C minor = D
}

@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func algorithmRules() throws {
    // every unit appears exactly once in every layout
    func units(_ n: [Algorithms.Node]) -> [Int] {
        n.flatMap { node -> [Int] in
            switch node { case .unit(let k): return [k]; case .parallel(let b): return b.flatMap(units) }
        }
    }
    for a in 0...17 {
        let l = try #require(Algorithms.layout(a))
        #expect((units(l.chain) + (l.split.map { $0.left + $0.right } ?? [])).sorted() == [1, 2, 3, 4, 5], "\(a)")
    }
    // the stored patches all fit their own algorithm (U1-U128 from the clean dump)
    let dump = try loadDump()
    for n in 1...128 {
        let p = try #require(dump.patch(n))
        if p.algorithm != 18 { #expect(Algorithms.conflict(p, algorithm: p.algorithm) == nil, "U\(n)") }
    }
    // U120 uses the Rotary, which only B algorithms allow
    let u120 = try #require(dump.patch(120))          // Rotary: B only
    #expect(Algorithms.conflict(u120, algorithm: 0) != nil && Algorithms.conflict(u120, algorithm: 9) == nil)
}

/// BYPASS: the exact bytes approved and tested on the unit on 2026-11-27, the send guard, and a real system reply.
@Test func bypassMatchesTheTest() {
    #expect(Messages.bypass(true) == bytes("F0 41 00 7A 12 40 00 02 01 3D F7"))
    #expect(Messages.bypass(false) == bytes("F0 41 00 7A 12 40 00 02 00 3E F7"))
    #expect(Messages.readSystem() == bytes("F0 41 00 7A 11 00 00 00 00 00 06 7A F7"))
    #expect(Messages.isAllowedToSend(Messages.bypass(true)))
    #expect(Messages.isAllowedToSend(Messages.bypass(false)))
    #expect(Messages.isAllowedToSend(Messages.readSystem()))
    // any other value, or another system setting, stays blocked
    let two: [UInt8] = [0x40, 0x00, 0x02, 0x02]
    #expect(!Messages.isAllowedToSend([0xF0, 0x41, 0x00, 0x7A, 0x12] + two + [SysEx.checksum(two), 0xF7]))
    let mode: [UInt8] = [0x40, 0x00, 0x01, 0x01]
    #expect(!Messages.isAllowedToSend([0xF0, 0x41, 0x00, 0x7A, 0x12] + mode + [SysEx.checksum(mode), 0xF7]))
    // the unit's reply to readSystem with BYPASS off (2026-11-27): Pitch 5, Mode 0, Bypass 0, Help 1, Contrast 8, Rx PC 1
    let off = bytes("F0 41 00 7A 12 00 00 00 05 00 00 01 08 01 71 F7")
    #expect(Messages.bypassState(fromReply: off) == false)
    var on = off; on[10] = 1; on[14] = SysEx.checksum(on[5..<14])
    #expect(Messages.bypassState(fromReply: on) == true)
    #expect(Messages.bypassState(fromReply: Messages.bypass(true)) == nil)
}

/// The built-in Preset names (read from the unit 2026-11-27): 128 names of 16 bytes, and, as found then, the same as
/// the factory User patches in the factory-reset backup (names and algorithms).
@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func presetNamesMatchTheFactoryUsers() throws {
    #expect(PresetNames.names.count == 128 && PresetNames.algorithms.count == 128)
    #expect(PresetNames.names.allSatisfy { $0.count == 16 })
    #expect(String(decoding: PresetNames.names[0], as: UTF8.self) == " WIDE REVERB    ")
    let d = try loadDump()
    for n in 1...128 {
        let p = try #require(d.patch(n))
        #expect(p.nameBytes == PresetNames.names[n - 1], "P\(n) name")
        #expect(p.algorithm == PresetNames.algorithms[n - 1], "P\(n) algorithm")
    }
}

/// The cached Control target menu lists exactly the targets a full check of all 240 finds, for every patch.
@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func controlTargetMenuMatchesFullCheck() throws {
    let d = try loadDump()
    for n in 1...128 {
        let p = try #require(d.patch(n))
        let menu = ControlAssign.targetMenu(for: p)
        let direct = ControlAssign.Group.allCases.compactMap { g -> (ControlAssign.Group, [Int])? in
            let codes = (0..<240).filter { ControlAssign.group($0) == g && ControlAssign.spec(forTarget: $0, in: p) != nil }
            return codes.isEmpty ? nil : (g, codes)
        }
        #expect(menu.map(\.group) == direct.map(\.0), "U\(n) sections")
        #expect(menu.map(\.codes) == direct.map(\.1), "U\(n) codes")
    }
}

/// The knob's endless order: U128 runs on into P001, P128 back into U001, and the same going down.
@Test func knobCyclesThroughAll256() {
    #expect(PatchOrder.ref(at: 0) == .user(1))
    #expect(PatchOrder.ref(at: 127) == .user(128))
    #expect(PatchOrder.ref(at: 128) == .preset(1))
    #expect(PatchOrder.ref(at: 255) == .preset(128))
    #expect(PatchOrder.ref(at: 256) == .user(1))                      // P128 + 1
    #expect(PatchOrder.ref(at: -1) == .preset(128))                   // U001 - 1
    #expect(PatchOrder.ref(at: PatchOrder.index(.user(128)) + 1) == .preset(1))
    #expect(PatchOrder.ref(at: PatchOrder.index(.preset(1)) - 1) == .user(128))
    #expect(PatchOrder.ref(at: 256 * 3 + 5) == .user(6))               // fast drags wrap more than once
    for i in 0..<256 { #expect(PatchOrder.index(PatchOrder.ref(at: i)) == i) }
}

/// Logic automation: the fixed parameters, slot targets that follow the effect types, and value conversion.
@Test(.enabled(if: hasPrivateBackups, "needs the private backups/ folder")) func automationMapping() throws {
    let d = try loadDump()
    let u8 = try #require(d.patch(8))                     // LARGE HALL #1: Hall 2 reverb
    #expect(Automation.Param.allCases.count == 16)
    #expect(Set(Automation.Param.allCases.map(\.identifier)).count == 16)
    #expect(Automation.spec(.eqOn, slots: [], in: u8) == EQ.on)
    #expect(Automation.spec(.outL, slots: [], in: u8)?.name == "OUT_L")
    #expect(Automation.spec(.bypass, slots: [], in: u8) == nil)
    // a slot on Reverb Time finds it in a reverb that has it, and an empty slot controls nothing
    let revTime = try #require(Automation.assignable.first { $0.block == "REVERB" }?.targets.first)
    var slots: [Automation.Target?] = Array(repeating: nil, count: 8)
    slots[0] = revTime.target
    let s = try #require(Automation.spec(.auto1, slots: slots, in: u8))
    #expect(s.name == revTime.target.name)
    #expect(Automation.spec(.auto2, slots: slots, in: u8) == nil)
    // slot values: 0...1 across the setting's range, round trip exact for every raw value
    for raw in s.range {
        let v = Automation.au(fromRaw: raw, param: .auto1, spec: s)
        #expect((0...1).contains(v))
        #expect(Automation.raw(fromAU: v, param: .auto1, spec: s) == raw)
    }
    // fixed parameters use raw values, clamped
    #expect(Automation.raw(fromAU: 250, param: .outL, spec: Levels.params[0]) == 199)
    #expect(Automation.raw(fromAU: 1, param: .eqOn, spec: EQ.on) == 1)
    // a move of Output Level L is recorded on Output Level L, and on a slot assigned to the same setting
    slots[1] = Automation.Target(block: "LEVEL", name: "OUT_L")
    #expect(Automation.params(forOffset: Levels.params[0].offset, slots: slots, in: u8) == [.outL, .auto2])
    // every assignable target exists in at least one patch's current types, or at least for some type
    #expect(Automation.assignable.map(\.block) == Automation.blocks)
    #expect(Automation.assignable.allSatisfy { !$0.targets.isEmpty })
}

/// With no patch shown (a project just opened, before a read), slots still show their setting's values.
@Test func automationDisplayWithoutPatch() {
    let slots: [Automation.Target?] = [Automation.Target(block: "DELAY", name: "Delay"),
                                       Automation.Target(block: "DELAY", name: "Dly-L"), nil, nil, nil, nil, nil, nil]
    #expect(Automation.displaySpec(.auto1, slots: slots, in: nil)?.label == "Delay Time")
    #expect(Automation.displaySpec(.auto2, slots: slots, in: nil)?.label == "Delay Time L")
    #expect(Automation.displaySpec(.auto3, slots: slots, in: nil) == nil)
    #expect(Automation.displaySpec(.bypass, slots: slots, in: nil) == nil)
    #expect(Automation.displaySpec(.reverbOn, slots: slots, in: nil) == Reverb.on)
    #expect(Automation.displaySpec(.outL, slots: slots, in: nil) == Levels.params[0])
}
