import AppKit
import SwiftUI
import SX700EditorUI

@main
struct SX700EditorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = EditorModel(host: .standalone)

    var body: some Scene {
        WindowGroup("FX-700 Editor") {
            ScaledEditor { ContentView().environmentObject(model) }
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
            // `--window-width N` / `--window-height N` (testing): open at a given size, e.g. smaller than the plugin's 1150 x 820.
            let args = CommandLine.arguments
            let asked = args.firstIndex(of: "--window-width").flatMap { i in i + 1 < args.count ? Double(args[i + 1]) : nil }
            let askedH = args.firstIndex(of: "--window-height").flatMap { i in i + 1 < args.count ? Double(args[i + 1]) : nil }
            let size = NSSize(width: min(asked ?? 1150, screen.visibleFrame.width - 40),
                              height: min(askedH ?? 900, screen.visibleFrame.height - 40))
            w.setFrame(NSRect(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.midY - size.height / 2,
                              width: size.width, height: size.height), display: true)
            w.makeKeyAndOrderFront(nil)
            // `--resize-to WxH` (testing): shrink the window's content while it's open, like Logic's View menu.
            // (One argument: AppKit takes loose numbers for files to open and then opens no window.)
            if let i = args.firstIndex(of: "--resize-to"), i + 1 < args.count,
               case let wh = args[i + 1].split(separator: "x"), wh.count == 2,
               let rw = Double(wh[0]), let rh = Double(wh[1]) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { w.setContentSize(NSSize(width: rw, height: rh)) }
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
