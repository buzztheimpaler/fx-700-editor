import Foundation

/// Logic automation (owner's choices, 2026-11-28): a fixed set of parameters that are always there, plus eight slots
/// ("Auto 1"-"Auto 8") the owner assigns in the plugin to any setting by name. Automation never changes the patch,
/// and only reaches the unit in SEND (the editor decides that). A setting that the current effect types don't have
/// does nothing.
public enum Automation {
    /// The Audio Unit parameters, by address. The addresses never change (Logic keeps automation by address).
    public enum Param: Int, CaseIterable, Sendable {
        case bypass = 0, eqOn = 1, modOn = 2, delayOn = 3, reverbOn = 4, rssOn = 5, outL = 6, outR = 7
        case auto1 = 100, auto2, auto3, auto4, auto5, auto6, auto7, auto8

        /// 0-7 for Auto 1-8, nil for the fixed parameters.
        public var slot: Int? { rawValue >= 100 ? rawValue - 100 : nil }
        public var identifier: String {
            switch self {
            case .bypass: return "bypass"
            case .eqOn: return "eqOn"
            case .modOn: return "modOn"
            case .delayOn: return "delayOn"
            case .reverbOn: return "reverbOn"
            case .rssOn: return "rssOn"
            case .outL: return "outputL"
            case .outR: return "outputR"
            default: return "auto\(rawValue - 99)"
            }
        }
        public var displayName: String {
            switch self {
            case .bypass: return "BYPASS"
            case .eqOn: return "EQ On"
            case .modOn: return "Modulation On"
            case .delayOn: return "Delay On"
            case .reverbOn: return "Reverb On"
            case .rssOn: return "RSS On"
            case .outL: return "Output Level L"
            case .outR: return "Output Level R"
            default: return "Auto \(rawValue - 99)"
            }
        }
        /// On/off parameters (BYPASS and the five effects).
        public var isSwitch: Bool { rawValue <= 5 }
        /// The value range Logic sees: 0/1 for switches, the raw range for the output levels, 0-1 for the slots
        /// (spread over whatever range the assigned setting has).
        public var auRange: ClosedRange<Float> {
            switch self {
            case .outL, .outR: return 0...199
            default: return 0...1
            }
        }
    }

    /// What a slot controls: a setting by its effect block and its LCD name, so it follows the patch's effect types.
    public struct Target: Codable, Hashable, Sendable {
        public let block: String        // "LEVEL", "EQ", "MOD", "DELAY", "REVERB", "RSS"
        public let name: String         // ParamSpec.name
        public init(block: String, name: String) { self.block = block; self.name = name }
    }

    public static let blocks = ["LEVEL", "EQ", "MOD", "DELAY", "REVERB", "RSS"]
    public static func blockTitle(_ b: String) -> String {
        ["LEVEL": "Output Level", "EQ": "EQ", "MOD": "Modulation", "DELAY": "Delay", "REVERB": "Reverb", "RSS": "RSS"][b] ?? b
    }

    /// The settings of one block in patch p (its current effect type).
    public static func params(block: String, in p: Patch) -> [ParamSpec] {
        switch block {
        case "LEVEL": return Levels.params
        case "EQ": return EQ.params
        case "MOD": return Modulation.params(type: p.word(Modulation.typeOffset))
        case "DELAY": return Delay.params(type: p.word(Delay.typeOffset))
        case "REVERB": return Reverb.params(type: p.word(Reverb.typeOffset))
        case "RSS": return RSS.params(type: p.word(RSS.typeOffset))
        default: return []
        }
    }

    /// A block's settings for every effect type it has.
    static func allTypeLists(_ b: String) -> [[ParamSpec]] {
        switch b {
        case "LEVEL": return [Levels.params]
        case "EQ": return [EQ.params]
        case "MOD": return (0...10).map { Modulation.params(type: $0) }
        case "DELAY": return (0...7).map { Delay.params(type: $0) }
        case "REVERB": return (0...7).map { Reverb.params(type: $0) }
        case "RSS": return (0...3).map { RSS.params(type: $0) }
        default: return []
        }
    }

    /// Every setting a slot can be assigned to, by block, each with its full name (first use of a name wins).
    public static let assignable: [(block: String, targets: [(target: Target, label: String)])] = {
        blocks.map { b in
            var seen = Set<String>(), out: [(Target, String)] = []
            for s in allTypeLists(b).joined() where !s.readOnly && !seen.contains(s.name) {
                seen.insert(s.name); out.append((Target(block: b, name: s.name), s.label))
            }
            return (b, out.map { (target: $0.0, label: $0.1) })
        }
    }()

    /// The setting a target controls in patch p, or nil if p's effect types don't have it.
    public static func spec(_ t: Target, in p: Patch) -> ParamSpec? {
        params(block: t.block, in: p).first { $0.name == t.name && !$0.readOnly }
    }

    /// A target's setting in the first effect type that has it: for showing values when no patch is shown yet
    /// (a project just opened, before the unit is read).
    public static func anySpec(_ t: Target) -> ParamSpec? {
        allTypeLists(t.block).joined().first { $0.name == t.name && !$0.readOnly }
    }

    /// What a parameter shows values as: the setting in patch p, or with no patch shown, the setting in the first
    /// effect type that has it (the fixed parameters don't depend on the patch).
    public static func displaySpec(_ param: Param, slots: [Target?], in p: Patch?) -> ParamSpec? {
        if let p { return spec(param, slots: slots, in: p) }
        if let i = param.slot { return slots.indices.contains(i) ? slots[i].flatMap(anySpec) : nil }
        return param == .bypass ? nil : spec(param, slots: slots, in: Patch(nibbles: Array(repeating: 0, count: Patch.nibbleCount)))
    }

    /// The setting a parameter controls in patch p (nil for BYPASS, an empty slot, or a setting p doesn't have).
    public static func spec(_ param: Param, slots: [Target?], in p: Patch) -> ParamSpec? {
        switch param {
        case .bypass: return nil
        case .eqOn: return EQ.on
        case .modOn: return Modulation.on
        case .delayOn: return Delay.on
        case .reverbOn: return Reverb.on
        case .rssOn: return RSS.on
        case .outL: return Levels.params[0]
        case .outR: return Levels.params[1]
        default:
            guard let i = param.slot, slots.indices.contains(i), let t = slots[i] else { return nil }
            return spec(t, in: p)
        }
    }

    /// Logic's value -> the raw value for a setting.
    public static func raw(fromAU v: Float, param: Param, spec: ParamSpec) -> Int {
        let r = spec.range
        if param.slot != nil {
            let t = min(max(Double(v), 0), 1)
            return r.lowerBound + Int((t * Double(r.upperBound - r.lowerBound)).rounded())
        }
        return min(max(Int(v.rounded()), r.lowerBound), r.upperBound)
    }

    /// A setting's raw value -> Logic's value.
    public static func au(fromRaw raw: Int, param: Param, spec: ParamSpec) -> Float {
        let r = spec.range
        if param.slot != nil {
            guard r.upperBound > r.lowerBound else { return 0 }
            return Float(Double(min(max(raw, r.lowerBound), r.upperBound) - r.lowerBound) / Double(r.upperBound - r.lowerBound))
        }
        return Float(raw)
    }

    /// The parameters that move when a setting (by nibble offset) changes in patch p: for recording a move made in
    /// the plugin.
    public static func params(forOffset offset: Int, slots: [Target?], in p: Patch) -> [Param] {
        Param.allCases.filter { $0 != .bypass && spec($0, slots: slots, in: p)?.offset == offset }
    }
}
