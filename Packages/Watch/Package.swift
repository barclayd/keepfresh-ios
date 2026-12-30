// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Watch",
    platforms: [.iOS("26.0"), .watchOS("26.0")],
    products: [
        .library(name: "WatchSync", targets: ["WatchSync"]),
        .library(name: "WatchKitchen", targets: ["WatchKitchen"]),
        .library(name: "WatchUI", targets: ["WatchUI"]),
    ],
    dependencies: [
        .package(path: "../DesignSystem"),
        .package(path: "../Extensions"),
        .package(path: "../Models"),
        .package(path: "../Network"),
    ],
    targets: [
        // Talks between the iPhone and the watch. The only target the iPhone app links.
        .target(name: "WatchSync", dependencies: ["Models"]),
        // The watch's copy of the kitchen, shared by the app and its widgets.
        .target(
            name: "WatchKitchen",
            dependencies: ["Extensions", "Models", "Network", "WatchSync"]),
        .target(
            name: "WatchUI",
            dependencies: ["DesignSystem", "Extensions", "Models", "WatchKitchen"],
            resources: [.process("Resources")],
            swiftSettings: [.defaultIsolation(MainActor.self)]),
        .testTarget(name: "WatchSyncTests", dependencies: ["Models", "WatchSync"]),
        .testTarget(
            name: "WatchKitchenTests",
            dependencies: ["Extensions", "Models", "Network", "WatchKitchen", "WatchSync"]),
    ])
