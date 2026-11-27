// swift-tools-version: 5.9
// SX-700 editor: SX700Kit (SysEx, patch model, parameter tables; shared with the future Audio Unit)
// and SX700Editor (SwiftUI app). Builds with the Command Line Tools: `swift build`, `swift test`, `swift run`.
import PackageDescription

let package = Package(
    name: "SX700Editor",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "SX700Kit", targets: ["SX700Kit"]),
        .library(name: "SX700EditorUI", targets: ["SX700EditorUI"]),
        .executable(name: "SX700Editor", targets: ["SX700Editor"]),
    ],
    targets: [
        .target(name: "SX700Kit"),
        // The editor window and its model, shared by the standalone app and the Audio Unit (editor/Plugin).
        .target(name: "SX700EditorUI", dependencies: ["SX700Kit"]),
        .executableTarget(name: "SX700Editor", dependencies: ["SX700Kit", "SX700EditorUI"]),
        .testTarget(name: "SX700KitTests", dependencies: ["SX700Kit"], exclude: ["Fixtures"]),
    ]
)
