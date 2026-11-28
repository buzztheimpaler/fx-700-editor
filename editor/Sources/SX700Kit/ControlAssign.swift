import Foundation
/// Control assigns 1-3 (COMMON): five 16-bit words each at 0x038 + (assign x 5 + field) x 4, in the order
/// Target, Min, Max, Source, Mode (verified on the U1 display). Live edits of these words work like any other
/// parameter (tested 2026-11-26 on U8: Max and Source changed at once, nothing else moved).
public enum ControlAssign {
    public static let fieldNames = ["Target", "Min", "Max", "Source", "Mode"]
    public static func offset(assign: Int, field: Int) -> Int { 0x038 + (assign * 5 + field) * 4 }

    /// Booklet Table 9 (parameter numbers 0x00-0xEF), as in tools/sx700.py. Bracketed names tell duplicates apart.
    public static let targetNames: [String] = [
        "UNIT1", "UNIT2", "UNIT3", "UNIT4", "UNIT5", "C1Trg", "C1Min", "C1Max", "C1Src", "C1Mod", "C2Trg", "C2Min",
        "C2Max", "C2Src", "C2Mod", "C3Trg", "C3Min", "C3Max", "C3Src", "C3Mod", "DBalL", "DBalR", "MBalL", "MBalR",
        "RBalL", "RBalR", "3BalL", "3BalR", "OUT_L", "OUT_R", "DIRCT", "EqCtl", "EQ_Gn", "LowFq", "LowGn", "Low_Q",
        "MidFq", "MidGn", "Mid_Q", "HigFq", "HigGn", "Hig_Q", "DlCtl", "DlTyp", "Delay", "Dly-L", "Dly-R", "Dly-1",
        "Dly-2", "Dly-3", "Dly-4", "Dly-5", "FbDly", "FbLvl", "FbLvL", "FbLvR", "FbLv1", "FbLv2", "FbLv3", "FbLv4",
        "D_OUT", "D_LvL", "D_LvR", "D_Lv1", "D_Lv2", "D_Lv3", "D_Lv4", "D_Lv5", "LDpFq", "LDpGn", "HDpFq", "HDpGn",
        "DpFqL", "DpFqR", "DpGnL", "DpGnR", "D_Pan", "DPanL", "DPanR", "DPan1", "DPan2", "DPan3", "DPan4", "DPan5",
        "XFLvL", "XFLvR", "Tempo", "TpSrc", "Note", "NoteL", "NoteR", "Note1", "Note2", "Note3", "Note4", "NoteF",
        "DckMd", "DckSs", "DckDp", "DckRs", "Freq1", "Freq2", "Freq3", "Freq4", "Freq5", "Q_1_2", "Q_345", "FlMix",
        "RvCtl", "RvTyp", "RSize", "PrDly", "HiCut", "RevTm", "Dnsty", "ERLvl", "RlDns", "LoDFq", "LoDmp", "HiDFq",
        "HiDmp", "R_Out", "Plate", "Brill", "Depth(Plate)", "NLR<>", "EnvT1", "EnvT2", "EnvT3", "EnvT4", "EnvL1",
        "EnvL2", "EnvL3", "Ratio", "FbLvl(NLR)", "FbDly(NLR)", "GtMod", "GtThr", "GtATm", "GtHTm", "GtRTm", "MdCtl",
        "MdTyp", "Rate", "Lo-Rt", "Hi-Rt", "Depth", "Lo-Dp", "Hi-Dp", "CH-PD", "Lo-PD", "Hi-PD", "LFO", "LoLFO",
        "HiLFO", "Phase", "Lo-Ph", "Hi-Ph", "XMix", "MPanL", "MPanR", "Xover", "Input", "M_Out", "Speed", "HFast",
        "RFast", "HSlow", "RSlow", "H-Ris", "R-Ris", "H-Fal", "R-Fal", "R:H", "Mode(Rotary)", "Mode(Phaser)",
        "Mode(PS)", "Mode(Space)", "H-Dpt", "R-Dpt", "H-Trm", "R-Trm", "OD-SW", "Gain", "Drive", "OD-Lv", "Difsn",
        "Manu", "Resnc", "Detct", "Scale", "Key", "Invl1", "Invl2", "Invl3", "Invl4", "Fine1", "Fine2", "Fine3",
        "Fine4", "Lvl-1", "Lvl-2", "Lvl-3", "Lvl-4", "Pan-1", "Pan-2", "Pan-3", "Pan-4", "[TBL]", "PCrm1", "PCrm2",
        "PCrm3", "PCrm4", "MGtMd", "MGtSp", "MGtRt", "MGtWd", "RsCtl", "RsTyp", "Speed(RSS)", "Dir", "Start", "Trig",
        "Azmt", "Azmt1", "Azmt2", "Azmt3", "Azmt4", "Elev", "Elev1", "Elev2", "Elev3", "Elev4", "3_Out", "RsLv1",
        "RsLv2", "RsLv3", "RsLv4", "HRSrc/PsSrc", "Bypass"
    ]
    /// Parameters the booklet marks as not assignable (UNIT1-5, C1Trg ... C3Mod, the four Type words, [TBL]).
    public static let notTargetable: Set<Int> = Set(0...19).union([43, 109, 142, 208, 218])

    public static func targetName(_ code: Int) -> String { targetNames.indices.contains(code) ? targetNames[code] : "?" }

    /// Booklet Table 10: -1 = "..." (none), 0-5 the unit's own controllers, then MIDI CC with CC = raw - 5
    /// (CC1-31 at 6-36, CC64-95 at 69-100). Seen on the display: -1, 0, 1, 9 (C#004), 16 (C#011), 89 (C#084).
    public static let sourceCodes: [Int] = Array(-1...5) + Array(6...36) + Array(69...100)
    public static func sourceName(_ raw: Int) -> String {
        let fixed = [-1: "...", 0: "ExPdl", 1: "CtlSW", 2: "PtBnd", 3: "AfTch", 4: "Note#", 5: "Veloc"]
        if let s = fixed[raw] { return s }
        return (6...36).contains(raw) || (69...100).contains(raw) ? String(format: "C#%03d", raw - 5) : "?"
    }
    public static let modes = ["Norml", "Toggl"]

    public enum Group: String, CaseIterable { case level = "LEVEL", eq = "EQ", delay = "DELAY", reverb = "REVERB",
                                              modulation = "MODULATION", rss = "RSS", other = "OTHER" }

    /// The section of Table 9 a code belongs to. Each effect's output level (D_OUT, R_Out, M_Out, 3_Out) sits in
    /// that effect's section but is the LEVEL page's parameter.
    public static func group(_ code: Int) -> Group {
        switch code {
        case 20...30: return .level
        case 31...41: return .eq
        case 42...107: return .delay
        case 108...140: return .reverb
        case 141...216, 238: return .modulation
        case 217...237: return .rss
        default: return .other
        }
    }

    /// Names the editor's tables use where Table 9 spells them differently.
    private static let aliases: [String: [String]] = [
        "D_OUT": ["D_OUT"], "R_Out": ["R_OUT"], "M_Out": ["M_OUT"], "3_Out": ["3_OUT"], "DIRCT": ["Dirct"],
        "Depth(Plate)": ["Depth"], "FbLvl(NLR)": ["FbLvl"], "FbDly(NLR)": ["FbDly"],
        "FbDly": ["FbDly/PsOut", "FbDly", "FbDly %"], "Dly-2": ["Dly-2", "Dly-2 %"], "Dly-3": ["Dly-3", "Dly-3 %"],
        "RSize": ["RSize", "RSize(m)"], "Detct": ["Detct", "PsDetct"],
        "Mode(Phaser)": ["PhMode"], "Mode(PS)": ["PsMode"], "Mode(Space)": ["SpMode"], "Mode(Rotary)": ["MicMode"],
        "Speed(RSS)": ["PanSpd"], "HRSrc/PsSrc": ["HrSrc", "PsSrc"], "Resnc": ["Resnc", "Resnc±"],
    ]

    /// The parameter a target code points at in this patch (its range and how it's shown), or nil when that
    /// parameter isn't in the patch's current effect types. Bypass is 0/1.
    /// The targets a patch can use, by section, in menu order. Which targets exist depends only on the four effect
    /// types, so the list is worked out once per combination and kept (the COMMON page redraws often, e.g. while
    /// the knob browses, and checking all 240 targets each time made it lag).
    public static func targetMenu(for p: Patch) -> [(group: Group, codes: [Int])] {
        let key = [Delay.typeOffset, Reverb.typeOffset, Modulation.typeOffset, RSS.typeOffset].map { p.word($0) }
        menuLock.lock(); defer { menuLock.unlock() }
        if let cached = menuCache[key] { return cached }
        let menu: [(group: Group, codes: [Int])] = Group.allCases.compactMap { g in
            let codes = (0..<240).filter { group($0) == g && spec(forTarget: $0, in: p) != nil }
            return codes.isEmpty ? nil : (g, codes)
        }
        menuCache[key] = menu
        return menu
    }
    private static let menuLock = NSLock()
    nonisolated(unsafe) private static var menuCache: [[Int]: [(group: Group, codes: [Int])]] = [:]

    public static func spec(forTarget code: Int, in p: Patch) -> ParamSpec? {
        guard targetNames.indices.contains(code), !notTargetable.contains(code) else { return nil }
        let name = targetNames[code]
        if code == 239 { return ParamSpec(name: "Bypass", offset: -1, range: 0...1, format: .choices(["off", "on"])) }
        let candidates: [ParamSpec]
        switch code {
        case 60, 121, 163, 233: candidates = Levels.params
        case 31: return EQ.on
        case 42: return Delay.on
        case 108: return Reverb.on
        case 141: return Modulation.on
        case 217: return RSS.on
        default:
            switch group(code) {
            case .level: candidates = Levels.params
            case .eq: candidates = EQ.params
            case .delay: candidates = Delay.params(type: p.word(Delay.typeOffset))
            case .reverb: candidates = Reverb.params(type: p.word(Reverb.typeOffset))
            case .modulation: candidates = Modulation.params(type: p.word(Modulation.typeOffset))
            case .rss: candidates = RSS.params(type: p.word(RSS.typeOffset))
            case .other: return nil
            }
        }
        let wanted = (aliases[name] ?? [name]).map { $0.uppercased() }
        return candidates.first { wanted.contains($0.name.uppercased()) && !$0.readOnly }
    }
}
