/// The manual's / booklet's full names for what the unit's 16x2 LCD abbreviates (booklet parameter guides, pp. 6-11;
/// Table 9 descriptions, pp. 12-13). Display only: the LCD names stay the editor's internal keys.
public enum Names {
    public static let params: [String: String] = [
        // Levels (booklet LEVEL PARAMETER GUIDE)
        "OUT_L": "Output Level L", "OUT_R": "Output Level R", "Dirct": "Direct Level",
        "MBalL": "Modulation Balance L", "MBalR": "Modulation Balance R", "M_OUT": "Modulation Output Level",
        "DBalL": "Delay Balance L", "DBalR": "Delay Balance R", "D_OUT": "Delay Output Level",
        "RBalL": "Reverb Balance L", "RBalR": "Reverb Balance R", "R_OUT": "Reverb Output Level",
        "3BalL": "RSS Balance L", "3BalR": "RSS Balance R", "3_OUT": "RSS Output Level",
        // EQ
        "EqCtl": "EQ On/Off", "LowFq": "Low Frequency", "LowGn": "Low Gain", "Low_Q": "Low Q",
        "MidFq": "Middle Frequency", "MidGn": "Middle Gain", "Mid_Q": "Middle Q",
        "HigFq": "High Frequency", "HigGn": "High Gain", "Hig_Q": "High Q", "EQ_Gn": "Total Gain",
        // Modulation
        "Ctl (on/off)": "Effect On/Off", "Input": "Input Mode", "Rate": "Rate", "Depth": "Depth", "CH-PD": "Pre Delay",
        "LFO": "LFO Waveform", "Phase": "Phase", "XMix": "Cross Mix Level", "MPanL": "Pan L", "MPanR": "Pan R",
        "Manu": "Manual", "Resnc": "Resonance", "Resnc±": "Resonance", "MGtMd": "Gate Mode", "MGtSp": "Gate Slope",
        "MGtRt": "Gate Rate", "MGtWd": "Gate Width", "PhMode": "Phaser Type",
        "Scale": "Scale", "Key": "Key", "Detct": "Pitch Detect Channel", "HrSrc": "Harmonist Source",
        "TblSrc?": "Scale Table From", "PsMode": "Pitch Shifter Mode", "PsDetct": "Pitch Detect Channel",
        "PsSrc": "Input Source",
        "Lo-Rt": "Low Band Rate", "Lo-Dp": "Low Band Depth", "Lo-PD": "Low Band Pre Delay", "LoLFO": "Low LFO Waveform",
        "Lo-Ph": "Low Phase", "Hi-Rt": "High Band Rate", "Hi-Dp": "High Band Depth", "Hi-PD": "High Band Pre Delay",
        "HiLFO": "High LFO Waveform", "Hi-Ph": "High Phase", "Xover": "Crossover Frequency", "MxLev": "Mix Level",
        "Speed": "Speed Select", "HFast": "Horn Speed (Fast)", "RFast": "Rotor Speed (Fast)",
        "HSlow": "Horn Speed (Slow)", "RSlow": "Rotor Speed (Slow)", "H-Ris": "Horn Rise Time", "R-Ris": "Rotor Rise Time",
        "H-Fal": "Horn Fall Time", "R-Fal": "Rotor Fall Time", "R:H": "Rotor : Horn Mix Balance",
        "MicMode": "Mic Setting Mode", "H-Dpt": "Horn Depth", "R-Dpt": "Rotor Depth", "H-Trm": "Horn Tremolo",
        "R-Trm": "Rotor Tremolo", "Difsn": "Diffusion", "OD-SW": "Overdrive On/Off", "Gain": "Overdrive Gain",
        "Drive": "Overdrive Drive", "OD-Lv": "Overdrive Level", "SpMode": "Space Mode",
        // Delay
        "Delay": "Delay Time", "FbLvl": "Feedback Level", "D_Pan": "Delay Pan", "LDpFq": "Low Damp Frequency",
        "LDpGn": "Low Damp Gain", "HDpFq": "High Damp Frequency", "HDpGn": "High Damp Gain", "Tempo": "Tempo",
        "TpSrc": "Tempo Source", "Note": "Delay Time as Note", "Dly-L": "Delay Time L", "Dly-R": "Delay Time R",
        "Dly-2 %": "Delay Time 2 (% of Time 1)", "Dly-3 %": "Delay Time 3 (% of Time 1)",
        "FbDly %": "Feedback Delay Time (% of Time 1)", "FbDly": "Feedback Delay Time",
        "FbDly/PsOut": "Feedback Delay Time / Pitch Shifter Out", "FbLvL": "Feedback Level L", "FbLvR": "Feedback Level R",
        "D_LvL": "Delay Level L", "D_LvR": "Delay Level R", "DPanL": "Delay Pan L", "DPanR": "Delay Pan R",
        "DpFqL": "High Damp Frequency L", "DpGnL": "High Damp Gain L", "DpFqR": "High Damp Frequency R",
        "DpGnR": "High Damp Gain R", "XFLvL": "Cross Feedback Level L", "XFLvR": "Cross Feedback Level R",
        "NoteL": "Delay Time L as Note", "NoteR": "Delay Time R as Note", "NoteF": "Feedback Time as Note",
        "DckMd": "Ducking Mode", "DckSs": "Ducking Sensitivity", "DckDp": "Ducking Depth", "DckRs": "Ducking Rise Time",
        "Q_1_2": "BPF 1/2 Q", "Q_345": "BPF 3/4/5 Q", "FlMix": "BPF Mix Balance",
        // Reverb
        "RevTm": "Reverb Time", "PrDly": "Pre Delay", "RSize": "Room Size", "RSize(m)": "Room Size", "Dnsty": "Density",
        "ERLvl": "Early Reflection Level", "RlDns": "Release Density", "LoDFq": "Low Damp Frequency",
        "LoDmp": "Low Damp Gain", "HiDFq": "High Damp Frequency", "HiDmp": "High Damp Gain", "HiCut": "High Cut Frequency",
        "GtMod": "Gate Mode", "GtThr": "Gate Threshold", "GtATm": "Gate Attack Time", "GtHTm": "Gate Hold Time",
        "GtRTm": "Gate Release Time", "Plate": "Plate Type", "Brill": "Plate Brilliance", "NLR<>": "Non-Linear Type",
        "Ratio": "Envelope Time Ratio",
        // RSS
        "PanSpd": "Panner Speed", "Dir": "Panner Direction", "Start": "Start Position", "Elev": "Elevation",
        "Trig": "Panner Trigger", "Azmt": "Azimuth",
        // Control-assign targets spelled differently in Table 9
        "DIRCT": "Direct Level", "D_Out": "Delay Output Level", "R_Out": "Reverb Output Level",
        "M_Out": "Modulation Output Level", "3_Out": "RSS Output Level", "DlCtl": "Delay On/Off", "RvCtl": "Reverb On/Off",
        "MdCtl": "Modulation On/Off", "RsCtl": "RSS On/Off", "Bypass": "Bypass", "Depth(Plate)": "Plate Depth",
        "FbLvl(NLR)": "Non-Linear Feedback Level", "FbDly(NLR)": "Non-Linear Feedback Time", "Speed(RSS)": "Panner Speed",
        "Mode(Rotary)": "Mic Setting Mode", "Mode(Phaser)": "Phaser Type", "Mode(PS)": "Pitch Shifter Mode",
        "Mode(Space)": "Space Mode", "HRSrc/PsSrc": "Harmonist / Pitch Shifter Source",
    ]

    /// Numbered families: "Dly-3" -> "Delay Time 3", "Lvl-2" -> "Voice 2 Level", "Azmt4" -> "Azimuth 4", ...
    private static let numbered: [(String, String)] = [
        ("Dly-", "Delay Time "), ("D_Lv", "Delay Level "), ("DPan", "Delay Pan "), ("Note", "Delay Time # as Note"),
        ("FbLv", "Feedback Level "), ("Freq", "BPF # Frequency"), ("Invl", "Voice # Interval"), ("Lvl-", "Voice # Level"),
        ("Pan-", "Voice # Pan"), ("PCrm", "Voice # Pitch"), ("Fine", "Voice # Fine"), ("EnvT", "Envelope Time "),
        ("EnvL", "Envelope Level "), ("Azmt", "Azimuth "), ("Elev", "Elevation "), ("RsLv", "RSS Level "),
    ]

    public static func param(_ lcd: String) -> String {
        if let n = params[lcd] { return n }
        for (prefix, full) in numbered where lcd.hasPrefix(prefix) {
            let rest = String(lcd.dropFirst(prefix.count))
            guard let k = Int(rest) else { continue }
            return full.contains("#") ? full.replacingOccurrences(of: "#", with: "\(k)") : full + "\(k)"
        }
        return lcd
    }

    /// Value words the LCD shortens. MIDI CC sources ("C#004") read "CC 4".
    public static func value(_ lcd: String) -> String {
        let words = ["Stero": "Stereo", "Norml": "Normal", "Toggl": "Toggle", "Gnrl1": "General 1", "Gnrl2": "General 2",
                     "OfMic": "Off Mic", "OnMic": "On Mic", "4Stag": "4 Stage", "8Stag": "8 Stage", "Tri": "Triangle",
                     "Sin": "Sine", "Lch": "L ch", "Rch": "R ch", "Signl": "Signal", "CtlSW": "Control Switch",
                     "ExPdl": "Expression Pedal", "PtBnd": "Pitch Bend", "AfTch": "Aftertouch", "Note#": "Note Number",
                     "Veloc": "Velocity", "Manu": "Manual", "MIDI": "MIDI Clock", "Duck": "Ducking", "...": "Off"]
        if let w = words[lcd] { return w }
        if lcd.hasPrefix("C#"), let n = Int(lcd.dropFirst(2)) { return "CC \(n)" }
        return lcd
    }

    public static let modulationTypes = ["Stereo Chorus", "Stereo Flanger", "Stereo Phaser", "2 Voices Harmonist",
        "2 Voices Pitch Shifter", "Stereo 2-Band Chorus", "4 Voices Harmonist", "4 Voices Pitch Shifter", "Rotary",
        "Space Chorus", "4 Voices Pitch Shifter (C1)"]
    public static let delayTypes = ["Simple Delay", "3 Tap Delay", "4 Tap Delay", "Stereo Delay", "Quad Delay",
        "Ducking Delay", "Band Pass Delay", "4 Tap Delay (C1)"]
    public static let reverbTypes = ["Room 1", "Room 2", "Room 3", "Hall 1", "Hall 2", "Garage", "Plate", "Non-Linear"]
    public static let rssTypes = ["3D Panner", "Single 3D", "Dual 3D", "Quad 3D"]

    public static func type(block: String, _ raw: Int) -> String {
        let list = ["MOD": modulationTypes, "DELAY": delayTypes, "REVERB": reverbTypes, "RSS": rssTypes][block] ?? []
        return list.indices.contains(raw) ? list[raw] : "?"
    }
}
