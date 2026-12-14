// swift-tools-version: 6.2
import PackageDescription

/// UI-facing modules run on the main actor by default; pure logic modules stay nonisolated.
let mainActorByDefault: [SwiftSetting] = [.defaultIsolation(MainActor.self)]

let package = Package(
    name: "SlateKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "WorkspaceFeature", targets: ["WorkspaceFeature"]),
        .library(name: "SlateResources", targets: ["SlateResources"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-markdown", from: "0.9.0"),
    ],
    targets: [
        .target(name: "SlateResources", resources: [.process("Resources")]),
        .target(name: "SlateCore", dependencies: ["SlateResources"]),
        .target(name: "SessionStore", dependencies: ["SlateCore"]),
        .target(name: "EditorKit", dependencies: ["SlateCore", "SlateResources"], swiftSettings: mainActorByDefault),
        .target(name: "FindFeature", dependencies: ["EditorKit", "SlateResources"], swiftSettings: mainActorByDefault),
        .target(name: "PaletteFeature", dependencies: ["SlateResources"], swiftSettings: mainActorByDefault),
        .target(
            name: "PreviewFeature",
            dependencies: ["SlateCore", "SlateResources", .product(name: "Markdown", package: "swift-markdown")],
            swiftSettings: mainActorByDefault
        ),
        .target(
            name: "WorkspaceFeature",
            dependencies: ["SlateCore", "SessionStore", "EditorKit", "FindFeature", "PaletteFeature", "PreviewFeature", "SlateResources"],
            swiftSettings: mainActorByDefault
        ),
        .testTarget(name: "SlateCoreTests", dependencies: ["SlateCore"]),
        .testTarget(name: "SessionStoreTests", dependencies: ["SessionStore"]),
    ]
)
