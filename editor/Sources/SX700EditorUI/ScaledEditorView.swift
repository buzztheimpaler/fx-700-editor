import AppKit
import SwiftUI

/// Hosts the editor and, in a view smaller than its minimum layout size (Logic's plugin window below about 66%),
/// lays it out at that minimum and scales it down to fit. The scaling is AppKit's own (the bounds are larger than
/// the frame), so it applies to everything inside, scroll views, sliders and menus included; SwiftUI's scaleEffect
/// left the page's scroll view full size and pushed off to the left after a live resize.
public final class ScaledEditorView: NSView {
    private let hosting: NSHostingView<AnyView>

    public init<V: View>(rootView: V) {
        hosting = NSHostingView(rootView: AnyView(rootView))
        hosting.sizingOptions = []          // the host's size comes from this view, not from the SwiftUI content
        super.init(frame: NSRect(x: 0, y: 0, width: 1150, height: 820))
        addSubview(hosting)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    public override var isFlipped: Bool { true }

    public override func layout() {
        super.layout()
        let w = frame.width, h = frame.height
        guard w > 0, h > 0 else { return }
        let min = ContentView.minSize
        let s = Swift.min(1, w / min.width, h / min.height)
        let size = NSSize(width: w / s, height: h / s)
        if abs(bounds.width - size.width) > 0.5 || abs(bounds.height - size.height) > 0.5 { setBoundsSize(size) }
        hosting.frame = NSRect(origin: .zero, size: size)
    }

    public override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }
}

/// The scaled editor inside SwiftUI (the standalone app's window).
public struct ScaledEditor<Content: View>: NSViewRepresentable {
    let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public func makeNSView(context: Context) -> ScaledEditorView { ScaledEditorView(rootView: content) }
    public func updateNSView(_ nsView: ScaledEditorView, context: Context) {}
}
