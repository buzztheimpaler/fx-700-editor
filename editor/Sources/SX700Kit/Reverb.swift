/// Reverb section: block 0x19C-0x1E4 (booklet 00 03 1C - 00 03 63). Ctl, Type, then up to 16 parameter words.
/// Parameter lists and order: booklet p. 9-10 (same as tools/sx700.py REV_PARAMS).
/// Raw ranges: booklet, except room sizes and Plate type, where the display shows the stored number
/// (U8 Hall2 RSize 8 = "8", U29 Plate type 3 = "3") and the booklet's "1(0)" notation is one off.
public enum Reverb {
    public static let ctlOffset = 0x19C
    public static let typeOffset = 0x1A0
    public static let firstParamOffset = 0x1A4
    public static let slotCount = 16
    /// Display names (Garage shows as "GARGE" on the unit).
    public static let types = ["Room1", "Room2", "Room3", "Hall1", "Hall2", "Garage", "Plate", "NLR"]

    public static let on = ParamSpec(name: "Ctl (on/off)", offset: ctlOffset, range: 0...1, format: .onOff)

    private typealias P = (String, ClosedRange<Int>, ValueFormat)

    private static let revTm: P = ("RevTm", 6...3200, .hundredthsSeconds)
    private static let prDly: P = ("PrDly", 0...200, .milliseconds)
    private static let dnsty: P = ("Dnsty", 0...99, .plain)
    private static let erLvl: P = ("ERLvl", 0...99, .plain)
    private static let rlDns: P = ("RlDns", 0...99, .plain)
    private static let loDFq: P = ("LoDFq", 15...91, .frequency)     // 50 Hz - 4.00 kHz
    private static let loDmp: P = ("LoDmp", 0...48, .gain)           // -36 - 0 dB
    private static let hiDFq: P = ("HiDFq", 91...119, .frequency)    // 4.00 - 20.1 kHz
    private static let hiDmp: P = ("HiDmp", 0...48, .gain)
    private static let hiCut: P = ("HiCut", 39...119, .frequency)    // 200 Hz - 20.1 kHz

    private static func size(_ max: Int) -> P { ("RSize", 1...max, .plain) }

    private static func hall(_ maxSize: Int, release: Bool) -> [P] {
        [revTm, prDly, size(maxSize), dnsty, erLvl] + (release ? [rlDns] : []) + [loDFq, loDmp, hiDFq, hiDmp, hiCut]
    }

    private static let lists: [Int: [P]] = [
        0: [revTm, prDly, ("RSize(m)", 56...326, .tenthsMeters), dnsty, erLvl, rlDns, loDFq, loDmp, hiDFq, hiDmp,
            hiCut, ("GtMod", 0...2, .choices(["Thru", "Duck", "Gate"])), ("GtThr", 0...100, .plain),
            ("GtATm", 1...100, .plain), ("GtHTm", 1...100, .plain), ("GtRTm", 1...100, .plain)],
        1: hall(10, release: false),     // Room2
        2: hall(8, release: true),       // Room3
        3: hall(10, release: false),     // Hall1
        4: hall(8, release: true),       // Hall2
        5: hall(8, release: true),       // Garage
        6: [revTm, prDly, size(6), ("Plate", 1...4, .plain), ("Brill", 0...100, .plain), ("Depth", 0...100, .plain),
            dnsty, erLvl, loDFq, loDmp, hiDFq, hiDmp, hiCut],
        7: [prDly, dnsty, erLvl, ("NLR<>", 0...2, .choices(["L->R", "Norml", "L<-R"])), ("Ratio", 50...120, .percent),
            ("EnvT1", 0...1000, .plain), ("EnvT2", 0...1000, .plain), ("EnvT3", 0...1000, .plain),
            ("EnvT4", 0...1000, .plain), ("EnvL1", 0...100, .plain), ("EnvL2", 0...100, .plain),
            ("EnvL3", 0...100, .plain), ("FbDly", 1...1000, .plain), ("FbLvl", 0...200, .signedOffset100), hiCut],
    ]

    /// Parameters of a reverb type, with their offsets. Empty for an unknown type.
    public static func params(type: Int) -> [ParamSpec] {
        (lists[type] ?? []).enumerated().map { i, p in
            ParamSpec(name: p.0, offset: firstParamOffset + 4 * i, range: p.1, format: p.2,
                      label: type == 6 && p.0 == "Depth" ? "Plate Depth" : nil)
        }
    }

    public static func typeName(_ raw: Int) -> String { types.indices.contains(raw) ? types[raw] : "?" }
}
