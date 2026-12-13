// swift-tools-version: 6.2
import PackageDescription

// Modules indépendants (voir .claude/01-architecture.md). Seule dépendance : ExportKit → LibraryKit.
let modules: [(name: String, dependencies: [Target.Dependency])] = [
    ("CaptureKit", []),
    ("DetectionKit", []),
    ("ProcessingKit", []),
    ("LibraryKit", []),
    ("TaggingKit", []),
    ("ExportKit", ["LibraryKit"]),
]

// Zéro warning (voir .claude/10-conventions.md).
let settings: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "ScreenbankKit",
    platforms: [.macOS(.v26)],
    products: modules.map { .library(name: $0.name, targets: [$0.name]) },
    targets: modules.flatMap { module in [
        .target(name: module.name, dependencies: module.dependencies, swiftSettings: settings),
        .testTarget(
            name: "\(module.name)Tests", dependencies: [.target(name: module.name)] + module.dependencies,
            swiftSettings: settings),
    ] }
)
