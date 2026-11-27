import Foundation

/// Delay section: block 0x134-0x19C (booklet 00 02 34 - 00 03 1B). Ctl, Type, then up to 24 parameter words.
/// Lists and order: booklet p. 8-9 (types 0-6) and the U96 display (type 7, the C1 delay; not in the booklet).
/// Same names as tools/sx700.py DLY_PARAMS. Ranges: booklet; for C1 assumed like 4Tap (not documented).
public enum Delay {
    public static let ctlOffset = 0x134
    public static let typeOffset = 0x138
    public static let firstParamOffset = 0x13C
    /// Display names: type 1 shows as "3 Tap", type 7 (C1) as "4 TAP".
    public static let types = ["Simple", "3Tap", "4Tap", "Stereo", "Quad", "Ducking", "BandPass", "4Tap (C1)"]

    public static let on = ParamSpec(name: "Ctl (on/off)", offset: ctlOffset, range: 0...1, format: .onOff)

    private typealias P = (String, ClosedRange<Int>, ValueFormat)

    private static func dly(_ n: String, max: Int = 14000) -> P { (n, 1...max, .delayTime) }
    private static func pct(_ n: String) -> P { (n, 1...200, .percent) }
    private static func fb(_ n: String) -> P { (n, 0...200, .signedOffset100) }       // -100 - +100
    private static func lvl(_ n: String) -> P { (n, 0...100, .plain) }
    private static func pan(_ n: String) -> P { (n, 0...100, .balance) }
    private static func note(_ n: String) -> P { (n, 0...8, .noteValue) }
    private static let lDpFq: P = ("LDpFq", 15...91, .frequency)    // 50 Hz - 4.00 kHz
    private static let lDpGn: P = ("LDpGn", 16...48, .gain)         // -20 - 0 dB
    private static let hDpFq: P = ("HDpFq", 43...115, .frequency)   // 250 Hz - 16.0 kHz
    private static let hDpGn: P = ("HDpGn", 16...48, .gain)
    private static let tempo: P = ("Tempo", 25...250, .bpm)
    /// 0 "...", 1 Manu, 2 CtlSW, 3 MIDI. The MIDI CC sources (4-34, 67-98) aren't offered yet; none is used.
    private static let tpSrc: P = ("TpSrc", 0...98, .tempoSource)   // menu: tempoSourceCodes

    private static let lists: [Int: [P]] = [
        0: [dly("Delay"), fb("FbLvl"), pan("D_Pan"), lDpFq, lDpGn, hDpFq, hDpGn, tempo, tpSrc, note("Note")],
        1: [dly("Dly-1"), pct("Dly-2 %"), pct("Dly-3 %"), pct("FbDly %"), fb("FbLvl"),
            lvl("D_Lv1"), lvl("D_Lv2"), lvl("D_Lv3"), pan("DPan1"), pan("DPan2"), pan("DPan3"),
            lDpFq, lDpGn, hDpFq, hDpGn, tempo, tpSrc, note("Note1")],
        2: [dly("Dly-1"), dly("Dly-2"), dly("Dly-3"), dly("Dly-4"), dly("FbDly"), fb("FbLvl"),
            lvl("D_Lv1"), lvl("D_Lv2"), lvl("D_Lv3"), lvl("D_Lv4"),
            pan("DPan1"), pan("DPan2"), pan("DPan3"), pan("DPan4"), hDpFq, hDpGn, tempo, tpSrc,
            note("Note1"), note("Note2"), note("Note3"), note("Note4"), note("NoteF")],
        3: [dly("Dly-L", max: 7000), dly("Dly-R", max: 7000), fb("FbLvL"), fb("FbLvR"), lvl("D_LvL"), lvl("D_LvR"),
            pan("DPanL"), pan("DPanR"), ("DpFqL", 43...115, .frequency), ("DpGnL", 16...48, .gain),
            ("DpFqR", 43...115, .frequency), ("DpGnR", 16...48, .gain), fb("XFLvL"), fb("XFLvR"), tempo, tpSrc,
            note("NoteL"), note("NoteR")],
        4: [dly("Dly-1"), dly("Dly-2"), dly("Dly-3"), dly("Dly-4"), fb("FbLv1"), fb("FbLv2"), fb("FbLv3"), fb("FbLv4"),
            lvl("D_Lv1"), lvl("D_Lv2"), lvl("D_Lv3"), lvl("D_Lv4"),
            pan("DPan1"), pan("DPan2"), pan("DPan3"), pan("DPan4"), hDpFq, hDpGn],
        5: [dly("Dly-1"), dly("Dly-2"), dly("Dly-3"), dly("FbDly"), fb("FbLvl"),
            lvl("D_Lv1"), lvl("D_Lv2"), lvl("D_Lv3"), pan("DPan1"), pan("DPan2"), pan("DPan3"), hDpFq, hDpGn,
            ("DckMd", 0...1, .onOff), lvl("DckSs"), lvl("DckDp"), lvl("DckRs"), tempo, tpSrc,
            note("Note1"), note("Note2"), note("Note3"), note("NoteF")],
        6: [dly("Dly-1"), dly("Dly-2"), dly("Dly-3"), dly("Dly-4"), dly("Dly-5"), fb("FbLvl"),
            lvl("D_Lv1"), lvl("D_Lv2"), lvl("D_Lv3"), lvl("D_Lv4"), lvl("D_Lv5"),
            pan("DPan1"), pan("DPan2"), pan("DPan3"), pan("DPan4"), pan("DPan5"),
            ("Freq1", 0...96, .bpfNote), ("Freq2", 0...96, .bpfNote), ("Freq3", 0...96, .bpfNote),
            ("Freq4", 0...96, .bpfNote), ("Freq5", 0...96, .bpfNote),
            ("Q_1_2", 0...9, .bpfQ), ("Q_345", 0...9, .bpfQ), pan("FlMix")],
        7: [dly("Dly-1"), dly("Dly-2"), dly("Dly-3"), dly("Dly-4"), ("FbDly/PsOut", 0...14000, .delayOrPsOut),
            fb("FbLvl"), tempo, tpSrc, note("Note1"), note("Note2"), note("Note3"), note("Note4"), note("NoteF")],
    ]

    public static func params(type: Int) -> [ParamSpec] {
        (lists[type] ?? []).enumerated().map { i, p in
            ParamSpec(name: p.0, offset: firstParamOffset + 4 * i, range: p.1, format: p.2)
        }
    }

    public static func typeName(_ raw: Int) -> String { types.indices.contains(raw) ? types[raw] : "?" }

    /// Stereo delay NoteL/NoteR: with a tempo source the display shows delay time / beat, not the stored code.
    public static func displayDiffersFromStored(_ spec: ParamSpec, tempoSource: Int) -> Bool {
        (spec.name == "NoteL" || spec.name == "NoteR") && tempoSource != 0
    }
}
