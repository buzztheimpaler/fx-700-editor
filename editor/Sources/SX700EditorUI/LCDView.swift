import SwiftUI
#if canImport(SX700Kit)
import SX700Kit
#endif

/// What the SX-700's 16x2 display shows: 32 cells of 5x8 dots.
struct LCDScreen: Equatable {
    var cells: [LCDFont.Glyph]          // 32 glyphs, line 1 then line 2

    static let blankCell = Array(repeating: ".....", count: 8)

    /// The unit's main screen: bank letter and big patch number, "Type A 1", and the patch name.
    /// `bank` is nil when the patch number isn't known (e.g. the current patch was read without selecting it here).
    static func patchScreen(bank: Character?, number: Int?, algorithm: String?, nameBytes: [UInt8]) -> LCDScreen {
        var line1 = Array(repeating: blankCell, count: 16)
        if let bank, let g = LCDFont.bankLetters[bank] { line1[0] = g }
        if let number, (1...128).contains(number) {
            for (i, ch) in String(format: "%03d", number).enumerated() {
                let rows = LCDFont.bigDigits[ch]!
                line1[1 + 2 * i] = rows.map { String($0.prefix(5)) }
                line1[2 + 2 * i] = rows.map { String($0.suffix(5)) }
            }
        }
        if let algorithm, algorithm.count == 2 {
            let text = Array("Type \(algorithm.first!) \(algorithm.last!)")     // "Type A 1"
            for (i, c) in text.enumerated() { line1[8 + i] = LCDFont.glyph(c) }
        }
        var line2 = Array(repeating: blankCell, count: 16)
        for (i, b) in nameBytes.prefix(16).enumerated() { line2[i] = LCDFont.glyph(LCDFont.character(forByte: b)) }
        return LCDScreen(cells: line1 + line2)
    }

    /// Two lines of plain text, 16 characters each.
    static func text(_ l1: String, _ l2: String) -> LCDScreen {
        func line(_ s: String) -> [LCDFont.Glyph] {
            let chars = Array(s.padding(toLength: 16, withPad: " ", startingAt: 0).prefix(16))
            return chars.map(LCDFont.glyph)
        }
        return LCDScreen(cells: line(l1) + line(l2))
    }
}

/// The yellow-green backlit dot-matrix display: every dot is drawn, unlit dots faintly, with a soft backlight glow.
struct LCDView: View {
    let screen: LCDScreen
    /// Size of one dot in points; everything else scales from it.
    var dot: CGFloat = 3.6

    private var gap: CGFloat { dot * 0.18 }            // dark line between dots
    private var pitch: CGFloat { dot + gap }
    private var cellGap: CGFloat { dot * 0.75 }        // wider gap between characters
    private var lineGap: CGFloat { dot * 0.9 }
    private var pad: CGFloat { dot * 2.6 }
    private var cellW: CGFloat { 5 * pitch - gap }
    private var cellH: CGFloat { 8 * pitch - gap }
    var size: CGSize {
        CGSize(width: 2 * pad + 16 * cellW + 15 * cellGap, height: 2 * pad + 2 * cellH + lineGap)
    }

    // Colours sampled from the owner's photos: background ~ (146,150,11), lit dots ~ (218,254,32).
    static let lit = Color(red: 0.86, green: 1.0, blue: 0.16)
    static let unlit = Color(red: 0.52, green: 0.55, blue: 0.05)   // background turned down 2026-11-27 for contrast
    static let backCenter = Color(red: 0.49, green: 0.52, blue: 0.03)
    static let backEdge = Color(red: 0.34, green: 0.37, blue: 0.02)

    var body: some View {
        Canvas { ctx, sz in
            let rect = CGRect(origin: .zero, size: sz)
            // Backlight: brighter in the middle, falling off to the edges.
            ctx.fill(Path(rect), with: .radialGradient(
                Gradient(colors: [Self.backCenter, Self.backEdge]),
                center: CGPoint(x: sz.width / 2, y: sz.height / 2), startRadius: 0, endRadius: sz.width * 0.62))
            var unlitPath = Path(), litPath = Path()
            for (i, glyph) in screen.cells.enumerated() {
                let col = i % 16, row = i / 16
                let x0 = pad + CGFloat(col) * (cellW + cellGap)
                let y0 = pad + CGFloat(row) * (cellH + lineGap)
                for (r, line) in glyph.enumerated() {
                    for (k, ch) in line.enumerated() {
                        let d = CGRect(x: x0 + CGFloat(k) * pitch, y: y0 + CGFloat(r) * pitch, width: dot, height: dot)
                        if ch == "#" { litPath.addRect(d) } else { unlitPath.addRect(d) }
                    }
                }
            }
            ctx.fill(unlitPath, with: .color(Self.unlit.opacity(0.5)))
            // Glow around lit dots, then the dots themselves.
            var glow = ctx
            glow.addFilter(.blur(radius: dot * 0.7))
            glow.fill(litPath, with: .color(Self.lit.opacity(0.4)))
            ctx.fill(litPath, with: .color(Self.lit))
        }
        .frame(width: size.width, height: size.height)
    }
}

/// The black bezel the display sits in.
struct LCDBezel: View {
    let screen: LCDScreen
    var dot: CGFloat = 3.6

    var body: some View {
        LCDView(screen: screen, dot: dot)
            .padding(dot * 2.2)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(white: 0.04), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
            )
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.black, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
    }
}
