import Foundation

/// Code tables. Same content as tools/sx700.py; sources are noted there and in docs/SX-700_sysex_layout.md.
public enum Tables {
    public static let algorithms = (1...9).map { "A\($0)" } + (1...9).map { "B\($0)" } + ["C1"]
    public static let effectors = [0: "EQ", 1: "DELAY", 2: "REVERB", 3: "MODULATION", 4: "RSS"]

    /// Booklet Table 11 (EQ/Damp frequency), raw 0x00-0x77, as the unit labels them. Raw 80 "2.19k" breaks the
    /// semitone pattern but is what the display shows (U30, U33).
    public static let frequencyLabels: [String] = """
        20 23 24 25 27 28 30 32 34 36 38 40 42 45 47 50
        53 56 59 63 67 71 75 80 84 89 94 100 106 112 118 126
        133 141 150 158 167 177 188 200 211 223 236 250 265 281 298 315
        334 354 375 397 421 446 472 500 530 562 595 630 668 708 750 794
        841 891 944 1.00k 1.06k 1.12k 1.19k 1.26k 1.33k 1.42k 1.49k 1.58k 1.68k 1.78k 1.88k 2.00k
        2.19k 2.24k 2.38k 2.52k 2.67k 2.83k 2.99k 3.17k 3.36k 3.56k 3.77k 4.00k 4.24k 4.49k 4.75k 5.04k
        5.34k 5.65k 5.99k 6.35k 6.73k 7.12k 7.55k 8.00k 8.46k 8.98k 9.51k 10.1k 10.6k 11.3k 11.9k 12.7k
        13.4k 14.2k 15.1k 16.0k 16.9k 17.9k 19.0k 20.1k
        """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map { t in
            t.hasSuffix("k") ? "\(t.dropLast()) kHz" : "\(t) Hz"
        }

    public static func frequency(_ raw: Int) -> String {
        if frequencyLabels.indices.contains(raw) { return frequencyLabels[raw] }
        let f = 1000.0 * pow(2.0, Double(raw - 67) / 12.0)
        if f < 1000 { return "≈" + String(format: "%.0f Hz", f) }
        return "≈" + String(format: f < 10000 ? "%.2f kHz" : "%.1f kHz", f / 1000)
    }

    /// Booklet Table 12: raw 0 = -36 dB in 1 dB steps to 24 = -12, then 0.5 dB steps (48 = 0, 72 = +12).
    public static func gain(_ raw: Int) -> String {
        guard (0...72).contains(raw) else { return "?" }
        let db = raw < 24 ? Double(raw - 36) : Double(raw - 48) / 2
        return String(format: "%+.1f dB", db)
    }
}

/// How a raw value is shown. Mirrors describe() in tools/sx700.py for the parameters ported so far.
public enum ValueFormat: Equatable {
    case plain                       // shown as stored
    case onOff
    case hundredthsSeconds           // RevTm: 300 = "3.00 s"
    case milliseconds                // PrDly: 79 = "79 ms"
    case tenthsMeters                // Room1 RSize: 320 = "32.0 m"
    case frequency                   // Table 11
    case gain                        // Table 12
    case percent
    case signedOffset100             // raw - 100, "+20"
    case choices([String])           // index = raw
    case number                      // the number itself ("100")
    case balance                     // "(100 - v):v", e.g. 30 = "70:30"
    case directLevel                 // 0-100, 101 = "Thru"
    case level100                    // 0-100; above 100 the unit shows "100" (U70 M_OUT 570)
    case eqQ(shelf: Bool)            // v / 10; raw 2 = "Shelv" on the Low and High bands
    case delayTime                   // 0.1 ms steps: "46.0 ms" below 100 ms, "125 ms" from 100 ms up
    case delayOrPsOut                // C1 FbDly: 0 = "PsOut", else a delay time
    case bpm
    case tempoSource                 // booklet Table 15
    case noteValue                   // booklet Table 16
    case bpfNote                     // Band Pass delay frequency: note number, C0 = 0
    case bpfQ                        // booklet Table 18
    case tenthsMs                    // 0.0-50.0 ms in 0.1 ms steps (chorus pre-delays)
    case degrees                     // "90 deg"
    case hundredthsHz                // rotary speeds: 500 = "5.00 Hz"
    case semitones                   // raw - 24, "+7 semi"
    case fine                        // raw - 50, "+9"
    case interval                    // harmonist interval, diatonic steps around 14
    case keyNote                     // C ... B
    case pitchShifterChoice([String])  // shown only in Mode = Mono (U2, U78); text notes that
    case azimuth                     // booklet Table 20: 30 = "0", 6 degrees per step, R positive
    case elevation                   // booklet Table 21: 3 = "0", 18 degrees per step
    case tableSource                 // Harmonist "Scale Table" source patch: 0 = none stored, else the patch number

    /// Values offered in a menu instead of a slider (the valid codes have gaps). Booklet Table 15: tempo source
    /// 0 "...", 1 Manu, 2 CtlSW, 3 MIDI clock, then MIDI CC with CC = raw - 3 (CC1-31 at 4-34, CC64-95 at 67-98).
    public var menuCodes: [Int]? {
        if case .tempoSource = self { return Array(0...34) + Array(67...98) }
        return nil
    }

    /// Few named choices (on/off, mode names, key notes): shown as a menu over the parameter's range.
    public var isChoice: Bool {
        switch self {
        case .onOff, .choices, .keyNote, .pitchShifterChoice: return true
        default: return false
        }
    }

    public static let keyNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

    public static let noteValues = ["...", "<1/4", "1/4", "1/3", "3/8", "1/2", "2/3", "3/4", "1.0"]
    public static let bpfQs = ["1.0", "1.4", "2.0", "2.8", "4.0", "5.6", "8.0", "11.2", "16.0", "24.0"]
    private static let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

    private static func ms(_ raw: Int) -> String {
        raw < 1000 ? String(format: "%.1f ms", Double(raw) / 10) : "\(raw / 10) ms"
    }

    public func text(_ raw: Int) -> String {
        switch self {
        case .tenthsMs: return String(format: "%.1f ms", Double(raw) / 10)
        case .degrees: return "\(raw) deg"
        case .hundredthsHz: return String(format: "%.2f Hz", Double(raw) / 100)
        case .semitones: return String(format: "%+d semi", raw - 24)
        case .fine: return String(format: "%+d", raw - 50)
        case .interval:
            let k = raw - 14
            let special = [0: "unison", 7: "+Oct", -7: "-Oct", 14: "+2Oct", -14: "-2Oct"]
            if let s = special[k] { return s }
            if abs(k) < 7 { return (k > 0 ? "+" : "-") + ["2nd", "3rd", "4th", "5th", "6th", "7th"][abs(k) - 1] }
            return String(format: "%+d steps", k)
        case .keyNote: return Self.keyNames.indices.contains(raw) ? Self.keyNames[raw] : "?"
        case .pitchShifterChoice(let c):
            return (c.indices.contains(raw) ? c[raw] : "?") + " (shows ... unless Mode=Mono)"
        case .azimuth:
            let d = (raw - 30) * 6
            return d == 0 ? "0" : (d > 0 ? "R\(d)" : "L\(-d)")
        case .elevation: return raw == 3 ? "0" : String(format: "%+d", (raw - 3) * 18)
        case .tableSource: return ""     // as the Python decoder (plain)
        case .delayTime: return Self.ms(raw)
        case .delayOrPsOut: return raw == 0 ? "PsOut" : Self.ms(raw)
        case .bpm: return "\(raw) BPM"
        case .tempoSource:
            switch raw {
            case 0: return "..."
            case 1: return "Manu"
            case 2: return "CtlSW"
            case 3: return "MIDI"
            case 4...34, 67...98: return String(format: "C#%03d", raw - 3)
            default: return "?"
            }
        case .noteValue: return Self.noteValues.indices.contains(raw) ? Self.noteValues[raw] : "?"
        case .bpfNote:
            guard raw >= 0 else { return "?" }
            return "\(Self.noteNames[raw % 12])\(raw / 12) (" + String(format: "%.1f", 16.35 * pow(2, Double(raw) / 12)) + " Hz)"
        case .bpfQ: return Self.bpfQs.indices.contains(raw) ? Self.bpfQs[raw] : "?"
        case .plain: return ""
        case .number: return "\(raw)"
        case .balance: return "\(100 - raw):\(raw)"
        case .directLevel: return raw == 101 ? "Thru" : "\(raw)"
        case .level100: return raw > 100 ? "100 (raw \(raw) out of range; unit shows 100)" : "\(raw)"
        case .eqQ(let shelf): return shelf && raw == 2 ? "Shelv" : String(format: "%.1f", Double(raw) / 10)
        case .onOff: return raw == 0 ? "OFF" : raw == 1 ? "ON" : "?"
        case .hundredthsSeconds: return String(format: "%.2f s", Double(raw) / 100)
        case .milliseconds: return "\(raw) ms"
        case .tenthsMeters: return String(format: "%.1f m", Double(raw) / 10)
        case .frequency: return Tables.frequency(raw)
        case .gain: return Tables.gain(raw)
        case .percent: return "\(raw)%"
        case .signedOffset100: return String(format: "%+d", raw - 100)
        case .choices(let c): return c.indices.contains(raw) ? c[raw] : "?"
        }
    }

    /// What a control should show: the formatted text with the manual's words, or the number for plain values.
    public func display(_ raw: Int) -> String {
        if case .tableSource = self {   // as the patch-number read numbers patches: 1-128 User, 129-255 Preset
            switch raw {
            case 0: return "This patch"
            case 1...128: return String(format: "U%03d", raw)
            case 129...255: return String(format: "P%03d", raw - 128)
            default: return "\(raw)"
            }
        }
        return Names.value(lcdDisplay(raw))
    }

    /// As the LCD shows it.
    public func lcdDisplay(_ raw: Int) -> String {
        if case .level100 = self, raw > 100 { return "100" }   // what the unit shows; the row adds the stored value
        if case .pitchShifterChoice(let c) = self { return c.indices.contains(raw) ? c[raw] : "?" }
        let t = text(raw)
        return t.isEmpty ? "\(raw)" : t
    }
}

public struct ParamSpec: Identifiable, Equatable {
    public let name: String
    public let offset: Int              // nibble offset of the 16-bit word
    public let range: ClosedRange<Int>  // raw range
    public let format: ValueFormat
    /// Shown but not editable (e.g. a slot the booklet calls "Reserved").
    public var readOnly: Bool = false
    public var id: Int { offset }
    /// The manual's full name, shown in the editor (`name` is the LCD's abbreviation, kept as the key).
    public var label: String

    public init(name: String, offset: Int, range: ClosedRange<Int>, format: ValueFormat, readOnly: Bool = false,
                label: String? = nil) {
        self.name = name; self.offset = offset; self.range = range; self.format = format; self.readOnly = readOnly
        self.label = label ?? Names.param(name)
    }
}
