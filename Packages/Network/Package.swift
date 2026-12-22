// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Network",
    platforms: [.iOS("26.0"), .watchOS("26.0")],
    products: [
        .library(name: "Network", type: .static, targets: ["Networking"]),
    ],
    dependencies: [
        .package(path: "../Models"),
        .package(path: "../Authentication"),
    ],
    targets: [
        .target(
            name: "Networking",
            dependencies: [
                "Models",
                // The watch never signs in itself: its access token comes from the iPhone.
                .product(name: "Authentication", package: "Authentication", condition: .when(platforms: [.iOS])),
            ],
            path: "Sources/Network"),
    ])
