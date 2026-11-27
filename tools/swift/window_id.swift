// Prints "<windowID> <x> <y> <w> <h>" for the first on-screen window owned by a process name (argv[1]).
import CoreGraphics
import Foundation
let name = CommandLine.arguments[1]
let info = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as! [[String: Any]]
for w in info where (w[kCGWindowOwnerName as String] as? String) == name {
    let b = w[kCGWindowBounds as String] as! [String: Any]
    if let h = b["Height"] as? Double, h > 100 {
        print(w[kCGWindowNumber as String]!, b["X"]!, b["Y"]!, b["Width"]!, h); break
    }
}
