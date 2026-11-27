/// RSS (3D sound) section: block 0x1E4-0x21C (booklet 00 03 64 - 00 04 1B). Ctl, Type, then up to 12 words.
/// Lists: booklet p. 11, except Quad 3D, whose stored order (Azmt1 Elev1 Azmt2 Elev2 ... RsLv1-4) was read off
/// the U9 display and differs from the booklet's. Same names as tools/sx700.py RSS_PARAMS.
public enum RSS {
    public static let ctlOffset = 0x1E4
    public static let typeOffset = 0x1E8
    public static let firstParamOffset = 0x1EC
    public static let types = ["Paner", "Singl", "Dual", "Quad"]

    public static let on = ParamSpec(name: "Ctl (on/off)", offset: ctlOffset, range: 0...1, format: .onOff)

    private typealias P = (String, ClosedRange<Int>, ValueFormat)

    private static func azmt(_ n: String) -> P { (n, 0...60, .azimuth) }     // L180 - R180, 6 degree steps
    private static func elev(_ n: String) -> P { (n, 0...6, .elevation) }    // -54 - +54, 18 degree steps
    private static func lvl(_ n: String) -> P { (n, 0...100, .plain) }

    private static let lists: [Int: [P]] = [
        0: [("PanSpd", 1...10, .plain),
            ("Dir", 0...11, .choices(["CW 5", "CW 4", "CW 3", "CW 2", "CW 1", "CW",
                                      "CCW", "CCW 1", "CCW 2", "CCW 3", "CCW 4", "CCW 5"])),
            azmt("Start"), elev("Elev"), ("Trig", 0...2, .choices(["...", "CtlSW", "Signl"]))],
        1: [azmt("Azmt"), elev("Elev")],
        2: [azmt("Azmt1"), azmt("Azmt2"), elev("Elev1"), elev("Elev2"), lvl("RsLv1"), lvl("RsLv2")],
        3: [azmt("Azmt1"), elev("Elev1"), azmt("Azmt2"), elev("Elev2"), azmt("Azmt3"), elev("Elev3"),
            azmt("Azmt4"), elev("Elev4"), lvl("RsLv1"), lvl("RsLv2"), lvl("RsLv3"), lvl("RsLv4")],
    ]

    public static func params(type: Int) -> [ParamSpec] {
        (lists[type] ?? []).enumerated().map { i, p in
            ParamSpec(name: p.0, offset: firstParamOffset + 4 * i, range: p.1, format: p.2)
        }
    }

    public static func typeName(_ raw: Int) -> String { types.indices.contains(raw) ? types[raw] : "?" }
}
