import AppKit

// Container app for the SX-700 Test Audio Unit. Launching it once registers the plugin with macOS.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 120),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "SX-700 Editor plugin"
        let label = NSTextField(wrappingLabelWithString:
            "The SX-700 Editor Audio Unit is installed. In Logic, find it under Audio Units > SX-700 Editor > "
            + "SX-700 Editor. You can quit this app.")
        label.frame = NSRect(x: 20, y: 20, width: 420, height: 80)
        window.contentView?.addSubview(label)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
