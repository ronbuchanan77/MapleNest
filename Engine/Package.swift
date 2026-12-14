// swift-tools-version: 6.2
import PackageDescription

// The MapleNest engine: plan in, Projection out. No UI dependency (spec #1, ADR 0005).
let package = Package(
    name: "MapleNestEngine",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "MapleNestEngine", targets: ["MapleNestEngine"]),
        .library(name: "MapleNestStore", targets: ["MapleNestStore"]),
        .library(name: "MapleNestTracker", targets: ["MapleNestTracker"]),
        .executable(name: "maplenest-crosscheck", targets: ["maplenest-crosscheck"]),
    ],
    dependencies: [
        // InvestmentTracker's own Core package, used to read its ledger read-only (ADR 0002).
        .package(url: "https://github.com/ronbuchanan77/InvestmentTracker.git", from: "1.1.0"),
    ],
    targets: [
        .target(name: "MapleNestEngine", resources: [.copy("Rules")]),
        .testTarget(name: "MapleNestEngineTests", dependencies: ["MapleNestEngine"]),
        // The plan file: one local SQLite file and the JSON export (ADR 0001). No network.
        .target(name: "MapleNestStore", dependencies: ["MapleNestEngine"]),
        .testTarget(name: "MapleNestStoreTests", dependencies: ["MapleNestStore"]),
        // Writes the cross-check files for a plan JSON export, for an outside tool to recompute (docs/cross-check.md).
        .executableTarget(name: "maplenest-crosscheck", dependencies: ["MapleNestEngine", "MapleNestStore"]),
        // Reads InvestmentTracker's ledger (never writes it) and maps its accounts into the plan (ADR 0002).
        .target(
            name: "MapleNestTracker",
            dependencies: [
                "MapleNestEngine",
                .product(name: "InvestmentTrackerCore", package: "InvestmentTracker"),
            ]
        ),
        .testTarget(
            name: "MapleNestTrackerTests",
            dependencies: [
                "MapleNestTracker",
                .product(name: "InvestmentTrackerCore", package: "InvestmentTracker"),
            ]
        ),
    ]
)
