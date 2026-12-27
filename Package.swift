// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Kendama",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure-Swift physics: rigid bodies, contact solver, string. No AppKit.
        .target(name: "KendamaCore"),
        // The desktop charm itself.
        .executableTarget(name: "Kendama", dependencies: ["KendamaCore"], resources: [.copy("Artwork")]),
        // Headless physics validation (pendulum period, cup/spike catches, fuzzing).
        .executableTarget(name: "kendama-check", dependencies: ["KendamaCore"]),
    ]
)
