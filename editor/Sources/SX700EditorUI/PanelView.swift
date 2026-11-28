import AppKit
import SwiftUI
#if canImport(SX700Kit)
import SX700Kit
#endif

/// Colours and pieces of the SX-700's front panel, from the owner's photos (docs/display-reference). No logo.
enum Panel {
    /// The one size for every printed label on the panel (button names, NUMBER / VALUE, PARAMETER, SEND / READ ...):
    /// the size at which "◀ PARAMETER ▶" spans the two PARAMETER buttons (measured on screen, 2026-11-27).
    static let labelSize: CGFloat = 13.2
    static let labelFont = Font.system(size: labelSize, weight: .semibold)
    /// The height of one label line at that size.
    static let labelLine: CGFloat = 16
    /// The black plastic of the knob and the rocker: lighter at the top left, darker at the bottom right.
    /// The rocker's bezel: dark grey, not pure black; the rocker's pushed-in end blends into it.
    static let bezel = Color(white: 0.13)
    static let knobFinish = LinearGradient(colors: [Color(white: 0.27), Color(white: 0.07)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
    static let blueTop = Color(red: 0.20, green: 0.33, blue: 0.74)
    static let blueBottom = Color(red: 0.12, green: 0.22, blue: 0.56)
    static let blueMid = Color(red: 0.16, green: 0.28, blue: 0.65)
    /// The silver plate's slant: 18 pt across for its 70 pt height. The blue inset uses the same angle.
    static let slant: CGFloat = 18.0 / 70.0
    static let silverTop = Color(white: 0.86)
    static let silverBottom = Color(white: 0.70)
    static let label = Color(white: 0.93)
    static let labelOnSilver = Color(white: 0.32)
    static let ledRed = Color(red: 1.0, green: 0.16, blue: 0.14)

    /// Brushed blue aluminium.
    struct Brushed: View {
        var body: some View {
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .linearGradient(Gradient(colors: [Panel.blueTop, Panel.blueBottom]),
                                               startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                var rng = SystemRandomNumberGenerator.Seeded(seed: 7)
                var y: CGFloat = 0
                while y < size.height {
                    let a = Double(rng.next() % 100) / 100
                    ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 0.6)),
                             with: .color(.white.opacity(0.025 + 0.05 * a)))
                    y += 1.6
                }
                // a little light from the upper left, as in the photos
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                    Gradient(colors: [.white.opacity(0.10), .clear]), center: CGPoint(x: size.width * 0.25, y: 0),
                    startRadius: 0, endRadius: size.width * 0.6))
            }
        }
    }
}

extension SystemRandomNumberGenerator {
    /// Small deterministic generator so the brushed texture doesn't change between redraws.
    struct Seeded: RandomNumberGenerator {
        var state: UInt64
        init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 }
        mutating func next() -> UInt64 {
            state ^= state << 13; state ^= state >> 7; state ^= state << 17
            return state
        }
    }
}

/// A small dark rubber button with its label printed above it, like the unit's. `lit` = red LED (effect on).
struct PanelButton: View {
    let title: String
    var onSilver = false
    /// Backlit red, like the unit's LEDs (effect on, or the page shown for COMMON / LEVEL).
    var lit = false
    /// The label turns green (the page headers' colour): this button's page is shown.
    var glow = false
    var enabled = true
    var help: String? = nil
    /// Every button sits in a column of this width, so the EFFECT PARAMETER row lines up with the row below.
    static let columnWidth: CGFloat = 58
    /// The button body's width, and where it starts inside its column.
    static let buttonWidth: CGFloat = 40
    static let buttonInset: CGFloat = (columnWidth - buttonWidth) / 2
    let action: () -> Void

    private var labelColor: Color {
        if glow { return onSilver ? Color(red: 0.80, green: 0.08, blue: 0.06) : LCDView.lit }   // red reads on silver
        return onSilver ? Panel.labelOnSilver : Panel.label
    }

    var body: some View {
        VStack(spacing: 3) {
            Text(title)
                .font(Panel.labelFont)
                .foregroundStyle(glow && !onSilver ? Color.black : labelColor)
                .lineLimit(1).fixedSize()
                .frame(height: Panel.labelLine)          // same label line as the rocker's SEND / READ
                // the page shown: dark text on a lit pill, like the USER / PRESET switch, so it can't be missed
                .padding(.horizontal, glow && !onSilver ? 3 : 0)
                .background {
                    if glow && !onSilver {
                        RoundedRectangle(cornerRadius: 3).fill(LCDView.lit)
                            .padding(.vertical, -1.5)
                            .shadow(color: LCDView.lit.opacity(0.6), radius: 3)
                    }
                }
            Button(action: action) {
                ZStack {
                    // the button body: dark rubber, always
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(LinearGradient(colors: [Color(white: 0.26), Color(white: 0.09)],
                                             startPoint: .top, endPoint: .bottom))
                    // the backlight shows through the middle only, leaving an unlit rim, as in the photos
                    if lit {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(LinearGradient(colors: [Color(red: 1, green: 0.40, blue: 0.34), Panel.ledRed,
                                                          Color(red: 0.78, green: 0.06, blue: 0.05)],
                                                 startPoint: .top, endPoint: .bottom))
                            .padding(.horizontal, 4).padding(.vertical, 3.5)
                            .shadow(color: Panel.ledRed.opacity(0.9), radius: 4)
                    }
                }
                .frame(width: Self.buttonWidth, height: 15)
                .overlay(RoundedRectangle(cornerRadius: 2.5).stroke(Color.black.opacity(0.85), lineWidth: 1))
                .shadow(color: .black.opacity(0.5), radius: 1, y: 1)
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.45)
        }
        .frame(width: Self.columnWidth)
        .help(help ?? title)
    }
}

/// The power-switch spot on the unit becomes the SEND / READ switch: a plain black rocker in a square housing, like
/// the unit's power switch. Up (top pressed in) = SEND: live edits, select and store go to the unit. Down = READ: only
/// read requests go out and the controls for the unit's patch are locked. READ at launch.
struct SendRocker: View {
    @Binding var on: Bool
    var enabled = true
    /// Pressing the side that's already down reads the patch now playing again.
    var onReadAgain: () -> Void = {}

    /// A press on one side, like the unit's rocker: the other side switches over; the same side reads again.
    private func press(sendSide: Bool) {
        guard enabled else { return }
        if sendSide == on { onReadAgain() } else { on = sendSide }
    }

    /// From the top of the light to the bottom of READ's letters (measured on screen, 2026-11-27).
    static let inkHeight: CGFloat = 112.5
    /// Label line height at Panel.labelFont plus the 3 pt gap PanelButton uses between label and button.
    private static let labelBlock: CGFloat = Panel.labelLine + 3
    /// From the top of READ's button to the bottom of UTILITY's button.
    private static let housingHeight: CGFloat = FrontPanel.secondRowY + labelBlock + 15 - (FrontPanel.topRowInset + labelBlock)

    var body: some View {
        VStack(spacing: 3) {
            Circle().fill(on ? Panel.ledRed : Color(white: 0.22)).frame(width: 5, height: 5)
                .shadow(color: on ? Panel.ledRed : .clear, radius: 4)
            Text("SEND").font(Panel.labelFont).frame(height: Panel.labelLine)
                .foregroundStyle(on ? Panel.label : Panel.label.opacity(0.55))
                .contentShape(Rectangle())
                .onTapGesture { press(sendSide: true) }
            ZStack {
                // housing
                RoundedRectangle(cornerRadius: 3)
                    .fill(Panel.bezel)
                    // same edge and shadow as the panel's buttons (READ, UTILITY ...)
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.black.opacity(0.85), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 1, y: 1)
                // one concave piece: the pushed-in end sinks to the bezel's colour, the other end rises into the
                // light, with the knob's left-to-right shading across it
                RoundedRectangle(cornerRadius: 2)
                    .fill(LinearGradient(colors: [Panel.bezel, Color(white: 0.20), Color(white: 0.34)],
                                         startPoint: on ? .top : .bottom, endPoint: on ? .bottom : .top))
                    .overlay(RoundedRectangle(cornerRadius: 2).fill(LinearGradient(
                        colors: [Color.white.opacity(0.10), Color.clear, Color.black.opacity(0.35)],
                        startPoint: .leading, endPoint: .trailing)))
                    // its own part, separate from the bezel: the same edge and shadow as READ and UTILITY
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(Color.black.opacity(0.85), lineWidth: 1))
                    .shadow(color: .black.opacity(0.5), radius: 1, y: 1)
                .frame(width: 30, height: Self.housingHeight - 12)
                .clipShape(RoundedRectangle(cornerRadius: 2))
            }
            .frame(width: 40, height: Self.housingHeight)
            .contentShape(Rectangle())
            // the top half is SEND, the bottom half READ
            .gesture(SpatialTapGesture().onEnded { v in press(sendSide: v.location.y < Self.housingHeight / 2) })
            .opacity(enabled ? 1 : 0.7)
            Text("READ").font(Panel.labelFont).frame(height: Panel.labelLine)
                .lineLimit(1).fixedSize()
                .foregroundStyle(on ? Panel.label.opacity(0.55) : Panel.label)
                .contentShape(Rectangle())
                .onTapGesture { press(sendSide: false) }
        }
        .frame(width: 40)      // as wide as the housing, so the panel's right margin is measured from the switch itself
        .help(on ? "SEND: changes go to the SX-700 as you make them. Press READ to switch (reads the patch now playing); "
                   + "press SEND again to read it again."
                 : "READ: the editor only reads from the SX-700. Press SEND to switch (reads the patch, then edits go "
                   + "live); press READ again to read the patch now playing again. Reading changes nothing on the unit.")
    }
}

/// The NUMBER / VALUE knob (smooth, like the unit's): drag (up or right) or scroll to step the patch number; push (click without turning) to
/// select it on the unit, as on the SX-700. Turning never sends anything.
struct PanelKnob: View {
    /// Where the knob is among all 256 patches (U001-U128 = 0-127, P001-P128 = 128-255). The knob turns endlessly,
    /// like the unit's: the dot moves one notch (11.25 degrees, 32 per turn) per patch, so 256 patches are 8 full turns
    /// and it never jumps when U128 runs on into P001 or P128 back into U001.
    let position: Int
    let onStep: (Int) -> Void
    let onPush: () -> Void

    var body: some View {
        let angle = Angle.degrees(Double(position) * 360 / 32)
        ZStack {
            Circle().fill(Color.black.opacity(0.55)).frame(width: 48, height: 48).offset(y: 2).blur(radius: 2)
            // the knob itself, filling the whole space: one smooth cap with a soft top-left highlight, no ring
            Circle().fill(Panel.knobFinish)
                .frame(width: 44, height: 44)
                .overlay(Circle().stroke(Color(white: 0.36).opacity(0.45), lineWidth: 0.8))
            // red dot, as on the unit's knobs
            Circle().fill(Panel.ledRed).frame(width: 5, height: 5).offset(y: -15).rotationEffect(angle)
                .shadow(color: Panel.ledRed.opacity(0.6), radius: 2)
        }
        .frame(width: 50, height: 50)
        .overlay(KnobInput(onStep: onStep, onPush: onPush))
        .help("Turn (drag up/right or scroll) to choose the patch number. Push (click) to select it on the unit.")
    }
}

/// Mouse and scroll handling for the knob (SwiftUI on macOS 13 has no scroll-wheel gesture).
private struct KnobInput: NSViewRepresentable {
    let onStep: (Int) -> Void
    let onPush: () -> Void

    func makeNSView(context: Context) -> KnobInputView { KnobInputView() }
    func updateNSView(_ v: KnobInputView, context: Context) { v.onStep = onStep; v.onPush = onPush }

    final class KnobInputView: NSView {
        var onStep: ((Int) -> Void)?
        var onPush: (() -> Void)?
        private var dragAccum: CGFloat = 0
        private var dragTotal: CGFloat = 0
        private var scrollAccum: CGFloat = 0

        override func mouseDown(with e: NSEvent) { dragAccum = 0; dragTotal = 0 }
        override func mouseDragged(with e: NSEvent) {
            let d = e.deltaX - e.deltaY              // up or right turns clockwise
            dragTotal += abs(e.deltaX) + abs(e.deltaY)
            dragAccum += d
            while abs(dragAccum) >= 6 {              // one patch per 6 points of travel
                let s = dragAccum > 0 ? 1 : -1
                onStep?(s); dragAccum -= CGFloat(s) * 6
            }
        }
        override func mouseUp(with e: NSEvent) {
            if dragTotal < 3 { onPush?() }           // a push, not a turn
        }
        override func scrollWheel(with e: NSEvent) {
            if e.hasPreciseScrollingDeltas {         // trackpad: one patch per 12 points
                scrollAccum += e.scrollingDeltaY
                while abs(scrollAccum) >= 12 {
                    let s = scrollAccum > 0 ? 1 : -1
                    onStep?(s); scrollAccum -= CGFloat(s) * 12
                }
            } else if e.scrollingDeltaY != 0 {       // mouse wheel: one patch per notch
                onStep?(e.scrollingDeltaY > 0 ? 1 : -1)
            }
        }
    }
}

/// "FX-700  STUDIO EFFECTS EDITOR" (the panel's own name, not the unit's trademark) sized so the line is exactly `width` wide (the LCD bezel): it's drawn once,
/// hidden, at a size near the final one, measured, and then drawn at the size that fills the width.
struct PanelTitle: View {
    let width: CGFloat
    @State private var measured: CGFloat = 0
    private static let probe: CGFloat = 28
    /// "STUDIO EFFECTS EDITOR" relative to "SX-700", as on the original panel artwork (10.5 to 17).
    private static let smallRatio: CGFloat = 10.5 / 17

    private static func font(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        NSFont.systemFont(ofSize: size, weight: weight, width: .expanded)
    }

    /// Both parts with the tops of their capitals level (the title has no lowercase letters or descenders).
    private func line(_ size: CGFloat) -> some View {
        let small = size * Self.smallRatio
        return HStack(alignment: .capTop, spacing: size * 0.5) {
            Text("FX-700").font(.system(size: size, weight: .black).width(.expanded))
                .alignmentGuide(.capTop) { $0[.firstTextBaseline] - Self.font(size, .black).capHeight }
            Text("STUDIO EFFECTS EDITOR").font(.system(size: small, weight: .heavy).width(.expanded))
                .alignmentGuide(.capTop) { $0[.firstTextBaseline] - Self.font(small, .heavy).capHeight }
        }
        .lineLimit(1).fixedSize()
    }

    var body: some View {
        // + 4 and 2 pt to the left: the F starts about 2 pt inside its box and the final R ends about 2 pt inside
        // its, so this puts the ink itself on the bezel's edges (measured on screen, 2026-11-27)
        let size = measured > 0 ? Self.probe * (width + 4) / measured : Self.probe
        let f = Self.font(size, .black)
        // laid out exactly as tall as the capitals, so the gaps above and below are what the panel sets
        line(size)
            .offset(x: -2, y: -(f.ascender - f.capHeight))
            .frame(height: f.capHeight, alignment: .top)
            .foregroundStyle(Panel.label)
            .opacity(measured > 0 ? 1 : 0)
            .frame(width: width, alignment: .leading)
            .background(alignment: .leading) {
                line(Self.probe).hidden()
                    .background(GeometryReader { g in
                        Color.clear.onAppear { measured = g.size.width }
                    })
            }
    }
}

extension VerticalAlignment {
    /// The top of the capital letters.
    private enum CapTop: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { d[.top] } }
    static let capTop = VerticalAlignment(CapTop.self)
}

/// "◀ PARAMETER ▶" under the two PARAMETER buttons, sized so the arrows reach the buttons' outer edges. The arrows
/// keep their size relative to the word (7 to 9.5, as before); the gap beside the word is half what it was.
struct ParameterLabel: View {
    let width: CGFloat
    @State private var measured: CGFloat = 0
    private static let probe: CGFloat = 12

    private func line(_ size: CGFloat) -> some View {
        HStack(spacing: size * 2.5 / 9.5) {
            Text("◀").font(.system(size: size * 7 / 9.5))
            Text("PARAMETER").font(.system(size: size, weight: .semibold))
            Text("▶").font(.system(size: size * 7 / 9.5))
        }
        .fixedSize()
    }

    var body: some View {
        let size = measured > 0 ? Self.probe * width / measured : Self.probe
        let f = NSFont.systemFont(ofSize: size, weight: .semibold)
        // laid out exactly as tall as the capitals, so centring it centres the letters themselves
        line(size)
            .offset(y: -(f.ascender - f.capHeight))
            .frame(height: f.capHeight, alignment: .top)
            .foregroundStyle(Panel.label)
            .opacity(measured > 0 ? 1 : 0)
            .background {
                line(Self.probe).hidden()
                    .background(GeometryReader { g in Color.clear.onAppear { measured = g.size.width } })
            }
    }
}

/// The front panel: display, EFFECT PARAMETER buttons, patch number, READ / UTILITY, and SEND.
struct FrontPanel: View {
    /// The size the panel is laid out at; ScaledPanel shrinks it to fit narrower windows.
    /// Vertical positions shared by every cluster, so buttons line up in two rows across the whole panel:
    /// the plate is 70 high with 8 below it, so the second row starts 78 down; the EFFECT PARAMETER row starts
    /// 24 down inside the plate.
    static let secondRowY: CGFloat = 78
    static let topRowInset: CGFloat = 24
    /// Space above and below the title under the LCD (the title is laid out as tall as its capitals).
    static let titleGap: CGFloat = 12
    /// The plate and its two button rows: from the plate's top to the bottom of the second row's buttons.
    static let rowsHeight: CGFloat = secondRowY + Panel.labelLine + 3 + 15
    @EnvironmentObject var model: EditorModel
    /// Watching this redraws the panel when the knob turns or the LCD blinks (the pages below don't watch it).
    @EnvironmentObject var panelState: PanelState
    @State private var showWrite = false
    /// Height of the LCD + title column, which sets the panel's height.
    @State private var leftHeight: CGFloat = 0

    var body: some View {
        // the plate and both button rows (and BYPASS / UTILITY, SEND / READ with them) sit centred top to bottom;
        // the knob's column starts at the top, so USER / PRESET and the knob fit above the PARAMETER buttons
        let drop = max(0, (leftHeight - Self.rowsHeight) / 2)
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: FrontPanel.titleGap) {
                // while the knob points at another patch the name row blinks until the knob is pushed, as on the unit.
                // Click the number to type a patch number, or the name row to rename.
                LCDBezel(screen: model.lcd(blinkOn: model.blinkOn), dot: 3.8,
                         onTap: { cell in
                             switch cell {
                             case (0, 0...6)?: model.beginNumberEntry()
                             case (1, let col)?: model.beginNameEntry(cursor: col)
                             default: model.cancelLCDEntry()
                             }
                         },
                         // drag the number up or down like the knob; letting go selects it, like pushing the knob
                         onDrag: { start, up in
                             if case (0, 0...6)? = start { model.dragNumber(by: up) }
                         },
                         onDragEnd: { start in
                             if case (0, 0...6)? = start { model.endNumberDrag() }
                         })
                .background(LCDKeyCatcher(active: model.lcdEntry != nil,
                                          onKey: { model.lcdKey($0) },
                                          onResign: { model.cancelLCDEntry() }))
                .help("Click the patch number to type one (Return selects it), or drag it up or down (letting go selects it). Click the name to rename the patch.")
                // the title spans the bezel exactly, left edge to right edge
                PanelTitle(width: LCDBezel.width(dot: 3.8))
            }
            .fixedSize()
            .background(GeometryReader { g in
                Color.clear.onAppear { leftHeight = g.size.height }.onChange(of: g.size.height) { leftHeight = $0 }
            })
            effectParameter.padding(.top, drop)
            knobCluster(drop: drop, bottomSpace: leftHeight + Self.titleGap - drop - Self.rowsHeight)
            VStack(spacing: 0) {
                // BYPASS where it is on the unit (level with the EFFECT PARAMETER buttons). Reloading moved to the
                // knob's push. UTILITY is level with COMMON ... WRITE.
                PanelButton(title: "BYPASS", lit: model.bypassOn,
                            help: "Bypass the unit on or off (needs SEND). Lit = bypassed, as the unit last reported.") {
                    model.toggleBypass()
                }
                .padding(.top, FrontPanel.topRowInset)
                .frame(height: FrontPanel.secondRowY, alignment: .top)
                PanelButton(title: "UTILITY", help: "MIDI ports, device ID, reading a stored patch, dump files, backups") {
                    model.showUtility = true
                }
            }
            .padding(.top, drop)
            // `--preview-send` (standalone app, screenshots only): draws the rocker in SEND without switching SEND on
            Group {
                if !model.host.isPlugin && CommandLine.arguments.contains("--preview-send") {
                    SendRocker(on: .constant(true)).allowsHitTesting(false)   // drawn normally, can't be clicked
                } else {
                    SendRocker(on: $model.sendEnabled, enabled: !model.storeBusy, onReadAgain: { model.readAgain() })
                }
            }
            // the light, SEND, the switch and READ, centred top to bottom on the blue panel (which runs 16 above
            // this row and titleGap below it)
            .padding(.top, max(0, (leftHeight + 16 + Self.titleGap - SendRocker.inkHeight) / 2 - 16))
        }
        .padding(.horizontal, 22)
        .padding(.top, 16)
        .padding(.bottom, FrontPanel.titleGap)      // the title sits centred between the bezel and the panel's edge
    }

    private var effectParameter: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                SilverStrip()
                    .frame(width: 384, height: 70)
                VStack(alignment: .leading, spacing: 2) {
                    Text("EFFECT PARAMETER")
                        .font(.system(size: Panel.labelSize, weight: .medium).italic())
                        .foregroundStyle(Panel.blueMid)       // the faceplate's blue
                        .padding(.leading, 34).padding(.top, 3)
                        .frame(height: FrontPanel.topRowInset - 2, alignment: .top)
                    HStack(spacing: 4) {
                        ForEach(["EQ", "MOD", "DELAY", "REVERB", "RSS"], id: \.self) { p in
                            PanelButton(title: p, lit: model.effectOn(p), glow: model.page == p,
                                        help: "\(p): show its parameters (lit = effect on; green name = page shown)") {
                                model.page = p
                            }
                        }
                    }
                    // an inset of the faceplate's blue inside the silver plate, so the names read like the row
                    // below (white, green when their page is shown)
                    .padding(.vertical, 3)
                    .padding(.horizontal, 8)                    // room for the slanted ends
                    .background(Panel.Brushed().clipShape(Slanted()))
                    .overlay(Slanted().stroke(Color.black.opacity(0.35), lineWidth: 1))
                    .padding(.leading, 26)
                    .offset(y: -3)
                }
            }
            HStack(spacing: 4) {
                // these don't light on the unit: their name turns green when their page is shown
                PanelButton(title: "COMMON", glow: model.page == "COMMON", help: "Algorithm and effect order (green = shown)") {
                    model.page = "COMMON"
                }
                PanelButton(title: "LEVEL", glow: model.page == "LEVEL", help: "Output levels (green = shown)") { model.page = "LEVEL" }
                // lit while naming; pressed again it leaves naming without renaming
                PanelButton(title: "NAME", glow: model.isNaming, enabled: model.patch != nil && !model.editsLocked,
                            help: "Rename the patch on the display (16 characters, Return renames; NAME again leaves "
                                  + "without renaming). In SEND it goes to the unit's playing patch; WRITE stores it.") {
                    model.toggleNameEntry()
                }
                PanelButton(title: "EXIT", help: "Close the parameter page") { model.page = "" }
                PanelButton(title: "WRITE", enabled: model.patch != nil && !model.storeBusy,
                            help: "Store the patch in the editor into a User slot (backed up first, you confirm)") {
                    showWrite = true
                }
                .popover(isPresented: $showWrite, arrowEdge: .bottom) { writePopover }
            }
            .padding(.leading, 34)
        }
    }

    private var writePopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Store into a User slot").font(.headline)
            HStack {
                PatchNumberField(number: $model.storeSlot)
                Button("Store...") { showWrite = false; model.beginStore() }
                    .keyboardShortcut(.defaultAction)
            }
            Text("The slot is read and backed up first, you confirm, then it's written and read back to check.")
                .font(.caption).foregroundStyle(.secondary).frame(width: 240, alignment: .leading)
        }
        .padding(14)
    }

    /// As on the unit: the knob in the middle, its label under it, and the two PARAMETER buttons directly below,
    /// level with COMMON ... WRITE, with "◀ PARAMETER ▶" under them.
    private func knobCluster(drop: CGFloat, bottomSpace: CGFloat) -> some View {
        VStack(spacing: 0) {
            // USER | PRESET at the top (which bank the knob browses); the knob and its labels centred between it and
            // the PARAMETER buttons. The buttons' blank label line (+ 3) is counted as gap, so the extra below.
            VStack(spacing: 0) {
                BankSwitch(isPreset: $model.selectIsPreset)
                    .padding(.top, -3.5)
                Spacer(minLength: 0)
                VStack(spacing: 2) {
                    PanelKnob(position: model.knobIndex, onStep: { model.stepKnob(by: $0) }) { model.knobPush() }
                    Text("NUMBER / VALUE").font(Panel.labelFont).foregroundStyle(Panel.label)
                    // raised so it sits as far above the PARAMETER buttons as "◀ PARAMETER ▶" sits below them
                    // (measured on screen, 2026-11-27); NUMBER / VALUE stays where it is
                    Text("ENTER (PUSH)").font(Panel.labelFont).foregroundStyle(Panel.label)
                        .offset(y: -3.75)
                }
                Spacer(minLength: 0)
            }
            .frame(height: FrontPanel.secondRowY + drop + Panel.labelLine + 3, alignment: .top)
            .padding(.bottom, -(Panel.labelLine + 3))
            // from the panel's top down to the PARAMETER buttons, which stay level with COMMON ... WRITE
            HStack(spacing: 4) {
                PanelButton(title: " ", help: "Previous page") { model.stepPage(-1) }
                PanelButton(title: " ", help: "Next page") { model.stepPage(1) }
            }
            // from the left button's outer edge to the right one's (+ 3: the arrows' ink sits 1.5 pt inside their
            // bounds), centred top to bottom between the buttons and the panel's bottom edge
            ParameterLabel(width: 2 * PanelButton.columnWidth + 4 - 2 * PanelButton.buttonInset + 3)
                .frame(height: max(bottomSpace, 1))
                .offset(y: -0.75)          // measured: evens the gaps above and below to the pixel
                .padding(.bottom, -FrontPanel.titleGap)
        }
        .frame(width: 2 * PanelButton.columnWidth + 4)
    }

}

/// USER / PRESET: which bank the knob and number field choose from. Both words are always shown; the chosen one
/// is lit, so it's clear the switch flips between the User and Preset patches.
struct BankSwitch: View {
    @Binding var isPreset: Bool

    var body: some View {
        HStack(spacing: 0) {
            side("USER", active: !isPreset) { isPreset = false }
            side("PRESET", active: isPreset) { isPreset = true }
        }
        .background(Color(white: 0.06), in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.black, lineWidth: 1))
        .help("Choose User (U001-U128) or Preset (P001-P128) patches")
    }

    private func side(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Panel.labelFont)
                .lineLimit(1).fixedSize()
                .foregroundStyle(active ? Color.black : Panel.label.opacity(0.75))
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(active ? AnyShapeStyle(LCDView.lit) : AnyShapeStyle(Color.clear),
                            in: RoundedRectangle(cornerRadius: 2))
                .shadow(color: active ? LCDView.lit.opacity(0.6) : .clear, radius: 3)
        }
        .buttonStyle(.plain)
    }
}

/// A parallelogram at the silver plate's angle (both ends slant the same way).
struct Slanted: Shape {
    func path(in r: CGRect) -> Path {
        let dx = r.height * Panel.slant
        var p = Path()
        p.move(to: CGPoint(x: r.minX + dx, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - dx, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// The silver EFFECT PARAMETER plate, a parallelogram.
struct SilverStrip: View {
    var body: some View {
        GeometryReader { g in
            Path { p in
                let w = g.size.width, h = g.size.height
                p.move(to: CGPoint(x: 18, y: 0))          // both ends slant the same way, like the unit's plate
                p.addLine(to: CGPoint(x: w, y: 0))
                p.addLine(to: CGPoint(x: w - 18, y: h))
                p.addLine(to: CGPoint(x: 0, y: h))
                p.closeSubpath()
            }
            .fill(LinearGradient(colors: [Panel.silverTop, Panel.silverBottom], startPoint: .top, endPoint: .bottom))
        }
    }
}

/// The front panel at its own size, centred on the brushed metal (so the margin left of the display always equals
/// the margin right of the rocker), and scaled down to fit a narrower window, the way Logic opens plugin windows at
/// less than 100%. Never scaled up.
struct ScaledPanel: View {
    @State private var content = CGSize(width: 1200, height: 182)
    @State private var available: CGFloat = 1200

    var body: some View {
        let scale = min(1, available / max(content.width, 1))
        GeometryReader { g in
            FrontPanel()
                .fixedSize()
                .background(GeometryReader { c in
                    Color.clear
                        .onAppear { if c.size.width > 0 { content = c.size } }
                        .onChange(of: c.size) { if $0.width > 0 { content = $0 } }
                })
                .scaleEffect(min(1, g.size.width / max(content.width, 1)))
                .frame(width: g.size.width, height: g.size.height)
                .onAppear { available = g.size.width }
                .onChange(of: g.size.width) { available = $0 }
        }
        .frame(height: content.height * scale)
        .background(Panel.Brushed())
        .overlay(Rectangle().frame(height: 1).foregroundStyle(.black.opacity(0.6)), alignment: .bottom)
        .clipped()
    }
}
