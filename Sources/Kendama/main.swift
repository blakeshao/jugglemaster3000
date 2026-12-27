import AppKit

let arguments = CommandLine.arguments
if let i = arguments.firstIndex(of: "--skins"), i + 1 < arguments.count {
    Snapshot.views(to: arguments[i + 1], skins: true)
    exit(0)
}
if let i = arguments.firstIndex(of: "--views"), i + 1 < arguments.count {
    Snapshot.views(to: arguments[i + 1])
    exit(0)
}
if let i = arguments.firstIndex(of: "--snapshot"), i + 1 < arguments.count {
    Snapshot.contactSheet(to: arguments[i + 1])
    exit(0)
}
if let i = arguments.firstIndex(of: "--filmstrip"), i + 1 < arguments.count {
    Snapshot.filmstrip(to: arguments[i + 1])
    exit(0)
}
if let i = arguments.firstIndex(of: "--render-icon"), i + 1 < arguments.count {
    Snapshot.icon(to: arguments[i + 1])
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
