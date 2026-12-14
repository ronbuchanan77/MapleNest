// swift-tools-version: 6.2
import PackageDescription

// The MapleNest macOS app (SwiftUI). All planning logic lives in ../Engine.
let package = Package(
    name: "MapleNest",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(path: "../Engine")
    ],
    targets: [
        .executableTarget(
            name: "MapleNest",
            dependencies: [
                .product(name: "MapleNestEngine", package: "Engine"),
                .product(name: "MapleNestStore", package: "Engine"),
                .product(name: "MapleNestTracker", package: "Engine"),
            ]
        )
    ]
)
