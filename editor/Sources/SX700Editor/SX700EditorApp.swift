import AppKit
import SwiftUI
import SX700EditorUI

@main
struct SX700EditorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = EditorModel(host: .standalone)

    var body: some Scene {
        WindowGroup("SX-700 Editor") {
            ContentView().environmentObject(model)
        }
        .defaultSize(width: 1180, height: 860)
    }
}

/// Started from `swift run`, the process isn't an app bundle, so make it a regular foreground app.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        // Open on the main display, centred.
        DispatchQueue.main.async {
            guard let w = NSApp.windows.first(where: { $0.isVisible && $0.frame.height > 200 }),
                  let screen = NSScreen.main else { return }
            // `--window-width N` (testing): open at a given width, e.g. narrower than the panel's natural ~1146.
            let args = CommandLine.arguments
            let asked = args.firstIndex(of: "--window-width").flatMap { i in i + 1 < args.count ? Double(args[i + 1]) : nil }
            let size = NSSize(width: min(asked ?? 1150, screen.visibleFrame.width - 40),
                              height: min(900, screen.visibleFrame.height - 40))
            w.setFrame(NSRect(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.midY - size.height / 2,
                              width: size.width, height: size.height), display: true)
            w.makeKeyAndOrderFront(nil)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
