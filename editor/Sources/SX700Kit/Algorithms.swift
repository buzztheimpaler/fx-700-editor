/// How each algorithm wires the five units (owner's manual pp. 24-26), and which effect types each family allows
/// (manual p. 26; booklet pp. 6-11 say the same per type).
public enum Algorithms {
    public indirect enum Node: Equatable {
        case unit(Int)                  // 1...5
        case parallel([[Node]])         // branches side by side, from one point to the next
    }

    public struct Layout: Equatable {
        /// nil: one stereo input into `chain`. Otherwise INPUT L and INPUT R each go through their own units first.
        public let split: (left: [Int], right: [Int])?
        public let chain: [Node]
        public static func == (a: Layout, b: Layout) -> Bool {
            a.chain == b.chain && a.split?.left == b.split?.left && a.split?.right == b.split?.right
        }
    }

    private static func u(_ n: Int...) -> [Node] { n.map(Node.unit) }

    /// Layout for algorithm 0...17 (A1...B9; A and B are wired alike). C1 (18) is drawn separately.
    public static func layout(_ algorithm: Int) -> Layout? {
        guard (0...17).contains(algorithm) else { return nil }
        switch algorithm % 9 {
        case 0: return Layout(split: nil, chain: u(1, 2, 3, 4, 5))
        case 1: return Layout(split: nil, chain: u(1, 2) + [.parallel([u(3), u(5)])] + u(4))
        case 2: return Layout(split: nil, chain: u(1, 2) + [.parallel([u(3, 4), u(5)])])
        case 3: return Layout(split: nil, chain: u(1) + [.parallel([u(2, 3, 4), u(5)])])
        case 4: return Layout(split: nil, chain: [.parallel([u(1, 2, 3, 4), u(5)])])
        case 5: return Layout(split: nil, chain: [.parallel([u(1, 2, 3), u(4, 5)])])
        case 6: return Layout(split: nil, chain: u(1) + [.parallel([u(2), u(3)]), .parallel([u(4), u(5)])])
        case 7: return Layout(split: ([1, 2, 3], [4, 5]), chain: [])
        default: return Layout(split: ([1, 2], [3, 4]), chain: u(5))
        }
    }

    public static func description(_ algorithm: Int) -> String {
        switch algorithm {
        case 18: return "EQ, then Delay + Modulation combined, then Reverb and RSS side by side"
        case 0...17:
            return ["All five units in a row", "Units 3 and 5 side by side", "Units 3-4 and 5 side by side",
                    "Units 2-3-4 and 5 side by side", "Units 1-2-3-4 and 5 side by side", "Units 1-2-3 and 4-5 side by side",
                    "Units 2 and 3, then 4 and 5, side by side", "Input L through 1-2-3, input R through 4-5",
                    "Input L through 1-2, input R through 3-4, then both through 5"][algorithm % 9]
        default: return ""
        }
    }

    public enum Family { case a, b, c }
    public static func family(_ algorithm: Int) -> Family { algorithm <= 8 ? .a : algorithm <= 17 ? .b : .c }

    /// Effect types each family allows (manual p. 26).
    public static func allowedTypes(block: String, family: Family) -> [Int] {
        switch (block, family) {
        case ("MOD", .a): return Array(0...4)        // chorus, flanger, phaser, 2-voice harmonist and pitch shifter
        case ("MOD", .b): return Array(0...9)
        case ("MOD", .c): return [10]
        case ("DELAY", .a): return Array(0...6)
        case ("DELAY", .b): return Array(0...3)      // no Quad, Ducking or Band Pass
        case ("DELAY", .c): return [7]
        case ("REVERB", _): return Array(0...7)
        case ("RSS", .a): return Array(0...3)
        case ("RSS", _): return Array(0...2)         // no Quad 3D
        default: return []
        }
    }

    /// What an A or B algorithm can't use, from `allowedTypes` (C1-only types left out), e.g.
    /// "B: no Quad Delay, Ducking Delay, Band Pass Delay or Quad 3D".
    public static func notAllowedNote(_ family: Family) -> String {
        let all: [(String, [String])] = [("MOD", Array(Names.modulationTypes.prefix(10))),
                                         ("DELAY", Array(Names.delayTypes.prefix(7))), ("RSS", Names.rssTypes)]
        var names: [String] = []
        for (block, list) in all {
            let ok = allowedTypes(block: block, family: family)
            names += list.indices.filter { !ok.contains($0) }.map { list[$0] }
        }
        let label = family == .a ? "A" : family == .b ? "B" : "C1"
        guard let last = names.popLast() else { return label + ": every type" }
        return label + ": no " + (names.isEmpty ? last : names.joined(separator: ", ") + " or " + last)
    }

    /// Why the patch's current effect types don't fit an algorithm, or nil if they do.
    public static func conflict(_ p: Patch, algorithm: Int) -> String? {
        let fam = family(algorithm)
        var bad: [String] = []
        for (block, offset) in [("MOD", Modulation.typeOffset), ("DELAY", Delay.typeOffset), ("RSS", RSS.typeOffset)] {
            let t = p.word(offset)
            if !allowedTypes(block: block, family: fam).contains(t) { bad.append(Names.type(block: block, t)) }
        }
        return bad.isEmpty ? nil : bad.joined(separator: ", ") + " can't be used with " + Tables.algorithms[algorithm]
    }
}
