/// Harmonist scale-table logic, from tests on the unit (2026-11-26): an interval, key or scale change makes the unit
/// write that voice's rows itself, moving each note of the key's scale by the interval in scale steps (U91, C minor,
/// +4th: A♭ → D = +6, the rest +5). The unit shows an interval as USER when the table differs from that.
public enum Harmonist {
    /// Major and natural minor, in semitones from the key note (booklet: Scale Major(0), Minor(1)).
    static let scales = [[0, 2, 4, 5, 7, 9, 11], [0, 2, 3, 5, 7, 8, 10]]

    /// Semitones the unit puts in the table for a note of the scale (degree 0...6) at interval raw (14 = unison,
    /// diatonic steps around it, booklet Table 14).
    public static func offset(degree: Int, interval: Int, scale: Int) -> Int {
        let s = scales[scale == 1 ? 1 : 0]
        let target = degree + (interval - 14)
        let octave = Int((Double(target) / 7).rounded(.down))
        return s[((target % 7) + 7) % 7] + 12 * octave - s[degree]
    }

    /// Table rows for voice v (0-based): 2V-HR has a rising and a falling row per voice, 4V-HR one row.
    public static func rows(voice v: Int, fourVoice: Bool) -> [Int] { fourVoice ? [v] : [2 * v, 2 * v + 1] }

    /// Whether voice v's rows differ, on the notes of the key's scale, from what its interval gives: then the unit's
    /// display shows that interval as USER. Notes outside the scale aren't checked (how the unit fills them isn't
    /// fully worked out).
    public static func showsUser(_ p: Patch, voice v: Int) -> Bool {
        let type = p.word(Modulation.typeOffset)
        guard type == 3 || type == 6 else { return false }
        let first = Modulation.typeOffset + 4                  // Scale, Key, Invl1...
        let scale = p.word(first), key = p.word(first + 4), interval = p.word(first + 8 + 4 * v)
        guard (0...11).contains(key), (0...28).contains(interval) else { return true }
        let s = scales[scale == 1 ? 1 : 0]
        for row in rows(voice: v, fourVoice: type == 6) {
            for d in 0..<7 {
                let note = (key + s[d]) % 12
                if p.scaleEntry(row * 12 + note) - 24 != offset(degree: d, interval: interval, scale: scale) { return true }
            }
        }
        return false
    }
}
