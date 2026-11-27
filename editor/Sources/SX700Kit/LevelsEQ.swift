/// Output levels (booklet 00 00 74 - 00 01 2F) and EQ (00 01 30 - 00 01 5B). Order and ranges: booklet
/// [LEVEL PARAMETER GUIDE] and [EQ PARAMETER GUIDE] (p. 6); all fields display-checked on U8 (levels) and U70 (EQ).
public enum Levels {
    public static let firstOffset = 0x074

    private static let list: [(String, ClosedRange<Int>, ValueFormat)] = [
        ("OUT_L", 0...199, .number), ("OUT_R", 0...199, .number), ("Dirct", 0...101, .directLevel),
        ("MBalL", 0...100, .balance), ("MBalR", 0...100, .balance), ("M_OUT", 0...100, .level100),
        ("DBalL", 0...100, .balance), ("DBalR", 0...100, .balance), ("D_OUT", 0...100, .level100),
        ("RBalL", 0...100, .balance), ("RBalR", 0...100, .balance), ("R_OUT", 0...100, .level100),
        ("3BalL", 0...100, .balance), ("3BalR", 0...100, .balance), ("3_OUT", 0...100, .level100),
    ]

    public static let params: [ParamSpec] = list.enumerated().map { i, p in
        ParamSpec(name: p.0, offset: firstOffset + 4 * i, range: p.1, format: p.2)
    }
}

public enum EQ {
    public static let ctlOffset = 0x0B0
    public static let on = ParamSpec(name: "EqCtl", offset: ctlOffset, range: 0...1, format: .onOff)

    private static let list: [(String, ClosedRange<Int>, ValueFormat)] = [
        ("LowFq", 39...79, .frequency),     // 200 Hz - 2.00 kHz
        ("LowGn", 24...72, .gain),          // -12 - +12 dB
        ("Low_Q", 2...100, .eqQ(shelf: true)),
        ("MidFq", 39...103, .frequency),    // 200 Hz - 8.00 kHz
        ("MidGn", 24...72, .gain),
        ("Mid_Q", 3...100, .eqQ(shelf: false)),
        ("HigFq", 79...119, .frequency),    // 2.00 - 20.1 kHz
        ("HigGn", 24...72, .gain),
        ("Hig_Q", 2...100, .eqQ(shelf: true)),
        ("EQ_Gn", 24...72, .gain),
    ]

    /// The 10 parameters after EqCtl.
    public static let params: [ParamSpec] = list.enumerated().map { i, p in
        ParamSpec(name: p.0, offset: ctlOffset + 4 + 4 * i, range: p.1, format: p.2)
    }
}
