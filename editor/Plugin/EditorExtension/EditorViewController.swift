import AppKit
import CoreAudioKit
import SwiftUI

/// The plugin window: the same SwiftUI editor as the standalone app, bound to the Audio Unit's own EditorModel.
@objc(EditorViewController)
public final class EditorViewController: AUViewController, AUAudioUnitFactory {
    private var audioUnit: EditorAU?

    public func createAudioUnit(with componentDescription: AudioComponentDescription) throws -> AUAudioUnit {
        let au = try EditorAU(componentDescription: componentDescription, options: [])
        audioUnit = au
        DispatchQueue.main.async { [weak self] in self?.attachEditor() }
        return au
    }

    public override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 1180, height: 820))
        preferredContentSize = NSSize(width: 1150, height: 820)   // the panel is about 1146 wide
        attachEditor()
    }

    public override func viewWillDisappear() {
        super.viewWillDisappear()
        if let au = audioUnit, let m = au.model { au.cacheState(from: m) }
    }

    /// Runs once both the view and the Audio Unit exist. Send to SX-700 starts off for every new plugin instance
    /// (and every project load), because a new EditorModel always starts with sending off.
    private func attachEditor() {
        guard isViewLoaded, let au = audioUnit, view.subviews.isEmpty else { return }
        let model: EditorModel
        if let m = au.model {
            model = m
        } else {
            model = EditorModel(host: .plugin)
            model.onStateChange = { [weak au, weak model] in if let model { au?.cacheState(from: model) } }
            au.model = model
            au.attach(model)                      // Logic automation
            if let d = au.restoredState { model.restoreProjectState(d, offerPatch: au.restoredOffersPatch); au.restoredState = nil }
            au.cacheState(from: model)
        }
        let hosting = ScaledEditorView(rootView: ContentView().environmentObject(model))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: view.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }
}
