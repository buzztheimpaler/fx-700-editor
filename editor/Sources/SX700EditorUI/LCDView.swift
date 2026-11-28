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

    /// Typing on the display: the bank letter, and the big 3-digit number (missing digits blank).
    mutating func setBank(_ bank: Character) {
        if let g = LCDFont.bankLetters[bank] { cells[0] = g }
    }
    mutating func setBigDigits(_ digits: [Character]) {
        for i in 0..<3 {
            if i < digits.count, let rows = LCDFont.bigDigits[digits[i]] {
                cells[1 + 2 * i] = rows.map { String($0.prefix(5)) }
                cells[2 + 2 * i] = rows.map { String($0.suffix(5)) }
            } else {
                cells[1 + 2 * i] = Self.blankCell; cells[2 + 2 * i] = Self.blankCell
            }
        }
    }
    /// The name row from characters, with an underline cursor drawn in place of one cell.
    mutating func setLine2(_ chars: [Character], cursorShownAt: Int?) {
        for i in 0..<16 {
            let c: Character = i == cursorShownAt ? "_" : (i < chars.count ? chars[i] : " ")
            cells[16 + i] = LCDFont.glyph(c)
        }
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
    /// A click on the display: line (0 or 1) and character cell (0-15), or nil between/outside the cells.
    var onTap: ((Int, Int)?) -> Void = { _ in }
    /// A drag that started on a cell: how far up (points) it has gone so far, then the end.
    var onDrag: ((Int, Int)?, CGFloat) -> Void = { _, _ in }
    var onDragEnd: ((Int, Int)?) -> Void = { _ in }
    @State private var dragging = false

    private func cell(at p: CGPoint) -> (Int, Int)? {
        guard p.x >= pad, p.y >= pad else { return nil }
        let col = Int((p.x - pad) / (cellW + cellGap)), row = Int((p.y - pad) / (cellH + lineGap))
        return (0..<16).contains(col) && (0..<2).contains(row) ? (row, col) : nil
    }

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
    static let unlit = Color(red: 0.40, green: 0.43, blue: 0.03)   // background darkened again 2026-11-27 (owner)
    static let backCenter = Color(red: 0.36, green: 0.39, blue: 0.02)
    static let backEdge = Color(red: 0.24, green: 0.27, blue: 0.01)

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
        .contentShape(Rectangle())
        // one gesture for both: a press that hardly moves is a click, anything more is a drag
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { v in
                if !dragging && hypot(v.translation.width, v.translation.height) > 3 { dragging = true }
                if dragging { onDrag(cell(at: v.startLocation), -v.translation.height) }
            }
            .onEnded { v in
                if dragging { onDragEnd(cell(at: v.startLocation)) } else { onTap(cell(at: v.startLocation)) }
                dragging = false
            })
    }
}

/// Takes the keyboard while the display is being typed on (patch number or name), and hands each key to `onKey`.
/// Clicks pass through it. Losing the keyboard (a click in a text field elsewhere) calls `onResign`.
struct LCDKeyCatcher: NSViewRepresentable {
    let active: Bool
    let onKey: (EditorModel.LCDKey) -> Bool
    let onResign: () -> Void

    func makeNSView(context: Context) -> CatcherView { CatcherView() }
    func updateNSView(_ v: CatcherView, context: Context) {
        v.onKey = onKey; v.onResign = onResign; v.active = active
        DispatchQueue.main.async {
            guard let w = v.window else { return }
            if active, w.firstResponder !== v { w.makeFirstResponder(v) }
            if !active, w.firstResponder === v { w.makeFirstResponder(nil) }
        }
    }

    final class CatcherView: NSView {
        var onKey: ((EditorModel.LCDKey) -> Bool)?
        var onResign: (() -> Void)?
        var active = false
        override var acceptsFirstResponder: Bool { active }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func keyDown(with e: NSEvent) {
            let key: EditorModel.LCDKey?
            switch e.keyCode {
            case 36, 76: key = .enter
            case 53: key = .escape
            case 51: key = .backspace
            case 117: key = .forwardDelete
            case 123: key = .left
            case 124: key = .right
            default: key = e.characters.map { .text($0) }
            }
            if let key, onKey?(key) == true { return }
            super.keyDown(with: e)
        }
        override func resignFirstResponder() -> Bool {
            let ok = super.resignFirstResponder()
            if ok && active { DispatchQueue.main.async { [weak self] in self?.onResign?() } }
            return ok
        }
    }
}

/// The black bezel the display sits in.
struct LCDBezel: View {
    let screen: LCDScreen
    var dot: CGFloat = 3.6
    var onTap: ((Int, Int)?) -> Void = { _ in }
    var onDrag: ((Int, Int)?, CGFloat) -> Void = { _, _ in }
    var onDragEnd: ((Int, Int)?) -> Void = { _ in }

    /// The bezel's outside width for a dot size (the display plus its padding).
    static func width(dot: CGFloat) -> CGFloat {
        LCDView(screen: .text("", ""), dot: dot).size.width + 2 * dot * 2.2
    }

    var body: some View {
        LCDView(screen: screen, dot: dot, onTap: onTap, onDrag: onDrag, onDragEnd: onDragEnd)
            .padding(dot * 2.2)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(white: 0.04), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
            )
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.black, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
    }
}
