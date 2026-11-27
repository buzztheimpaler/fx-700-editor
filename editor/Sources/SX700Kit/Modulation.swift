/// Modulation section: block 0x0DC-0x134 (booklet 00 01 5C - 00 02 33). Ctl, Type, then up to 20 parameter words.
/// Lists and order: booklet p. 6-7 (types 0-9) and the U96 display (type 10, the C1 pitch shifter; not in the
/// booklet). Same names as tools/sx700.py MOD_PARAMS. Ranges: booklet; C1 assumed like 4V-PS.
public enum Modulation {
    public static let ctlOffset = 0x0DC
    public static let typeOffset = 0x0E0
    public static let firstParamOffset = 0x0E4
    /// Display names; type 10 (C1) shows as "4V-PS".
    public static let types = ["Chors", "Flang", "Phase", "2V-HR", "2V-PS", "2BCho", "4V-HR", "4V-PS", "Rotry",
                               "Space", "4V-PS (C1)"]

    public static let on = ParamSpec(name: "Ctl (on/off)", offset: ctlOffset, range: 0...1, format: .onOff)

    private typealias P = (String, ClosedRange<Int>, ValueFormat)

    private static func n(_ name: String, _ r: ClosedRange<Int> = 0...100) -> P { (name, r, .plain) }
    private static func pan(_ name: String) -> P { (name, 0...100, .balance) }
    private static let input: P = ("Input", 0...1, .choices(["Mono", "Stero"]))
    private static let twoLFO = ValueFormat.choices(["Tri", "Sin", "Exp", "Ofw1", "Ofw2"])  // as tools/sx700.py
    private static let phase: P = ("Phase", 0...360, .degrees)
    private static let scale: P = ("Scale", 0...1, .choices(["Major", "Minor"]))
    private static let key: P = ("Key", 0...11, .keyNote)
    private static func invl(_ i: Int) -> P { ("Invl\(i)", 0...28, .interval) }
    private static let detct: P = ("Detct", 0...2, .choices(["Norml", "Lch", "Rch"]))
    private static let hrSrc: P = ("HrSrc", 0...2, .choices(["Gnrl1", "Gnrl2", "Vocal"]))
    private static let psMode: P = ("PsMode", 0...5, .choices(["1", "2", "3", "4", "5", "Mono"]))
    private static let psDetct: P = ("PsDetct", 0...2, .pitchShifterChoice(["Norml", "Lch", "Rch"]))
    private static let psSrc: P = ("PsSrc", 0...2, .pitchShifterChoice(["Gnrl1", "Gnrl2", "Vocal"]))
    private static func pcrm(_ i: Int) -> P { ("PCrm\(i)", 0...48, .semitones) }     // -24 - +24
    private static func fine(_ i: Int) -> P { ("Fine\(i)", 0...100, .fine) }        // -50 - +50
    private static func voices(_ count: Int) -> [P] { (1...count).flatMap { [n("Lvl-\($0)"), pan("Pan-\($0)")] } }
    private static func shifts(_ count: Int) -> [P] { (1...count).flatMap { [pcrm($0), fine($0)] } }
    /// Booklet: "Reserved". Python calls it "TblSrc?". The manual's "Scale Table" source patch (p. 32): the unit writes
    /// the playing patch's number here on loading (U91 read 91; stored 0). Shown, never edited.
    private static let reserved: P = ("TblSrc?", 0...0, .tableSource)

    private static let lists: [Int: [P]] = [
        0: [input, n("Rate"), n("Depth"), ("CH-PD", 0...500, .tenthsMs), ("LFO", 0...1, twoLFO), phase,
            n("XMix"), pan("MPanL"), pan("MPanR")],
        1: [input, n("Rate"), n("Depth"), n("Manu"), ("Resnc±", 0...200, .signedOffset100), ("LFO", 0...4, twoLFO),
            phase, ("MGtMd", 0...2, .choices(["OFF", "E", "D+E"])), n("MGtSp"), n("MGtRt"), n("MGtWd")],
        2: [input, ("PhMode", 0...1, .choices(["4Stag", "8Stag"])), n("Rate", 1...100), n("Depth"), n("Manu"),
            n("Resnc"), phase],
        3: [scale, key, invl(1), invl(2)] + voices(2) + [detct, hrSrc, reserved],
        4: [psMode] + shifts(2) + voices(2) + [psDetct, psSrc],
        5: [input, n("Lo-Rt"), n("Lo-Dp"), ("Lo-PD", 0...500, .tenthsMs), ("LoLFO", 0...1, twoLFO),
            n("Lo-Ph", 0...360), n("Hi-Rt"), n("Hi-Dp"), ("Hi-PD", 0...500, .tenthsMs), ("HiLFO", 0...1, twoLFO),
            n("Hi-Ph", 0...360), ("Xover", 27...91, .frequency), pan("MxLev")],
        6: [scale, key, invl(1), invl(2), invl(3), invl(4)] + voices(4) + [detct, hrSrc, reserved],
        7: [psMode] + shifts(4) + voices(4) + [psDetct, psSrc],
        8: [("Speed", 0...1, .choices(["SLOW", "FAST"])), ("HFast", 500...1000, .hundredthsHz),
            ("RFast", 500...1000, .hundredthsHz), ("HSlow", 5...500, .hundredthsHz), ("RSlow", 5...500, .hundredthsHz),
            n("H-Ris", 1...100), n("R-Ris", 1...100), n("H-Fal", 1...100), n("R-Fal", 1...100),
            ("R:H", 10...90, .balance), ("MicMode", 0...1, .choices(["OfMic", "OnMic"])),
            n("H-Dpt"), n("R-Dpt"), n("H-Trm"), n("R-Trm"), n("Difsn"), ("OD-SW", 0...1, .onOff), n("Gain"),
            n("Drive", 1...100), n("OD-Lv")],
        9: [input, ("SpMode", 0...6, .choices(["1", "2", "3", "4", "1+4", "2+4", "3+4"]))],
        10: [psMode] + shifts(4) + voices(4),
    ]

    public static func params(type: Int) -> [ParamSpec] {
        (lists[type] ?? []).enumerated().map { i, p in
            ParamSpec(name: p.0, offset: firstParamOffset + 4 * i, range: p.1, format: p.2, readOnly: p.0 == "TblSrc?")
        }
    }

    public static func typeName(_ raw: Int) -> String { types.indices.contains(raw) ? types[raw] : "?" }
}
