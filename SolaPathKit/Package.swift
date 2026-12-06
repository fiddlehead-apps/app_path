// swift-tools-version: 6.4
// Sola Path modules. Each module is its own target, so the compiler enforces the
// dependency rules in docs/designs/sola_path.md ("Code layout"). Check with
//   swift build --package-path SolaPathKit --explicit-target-dependency-import-check error
import PackageDescription

let package = Package(
    name: "SolaPathKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v27), .macOS(.v27)],
    products: [
        .library(
            name: "SolaPathKit",
            targets: [
                "Domain", "Store", "Capture", "Timeline", "Enrichment", "Import",
                "Stats", "Notifications", "Pipeline", "SolaKit", "SolaPathUI",
            ]
        ),
        .executable(name: "path-replay", targets: ["PathReplay"]),
    ],
    targets: [
        .target(name: "Domain"),
        .target(name: "Store", dependencies: ["Domain"]),
        .target(name: "Capture", dependencies: ["Domain", "Store"]),
        .target(name: "Timeline", dependencies: ["Domain"]),
        .target(name: "Enrichment", dependencies: ["Domain", "Store"]),
        .target(name: "Import", dependencies: ["Domain", "Store"]),
        .target(name: "Stats", dependencies: ["Domain", "Store"]),
        .target(
            name: "Notifications",
            dependencies: ["Domain", "Store", "Stats"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "Pipeline",
            dependencies: ["Domain", "Store", "Timeline", "Enrichment", "Stats", "Notifications"]
        ),
        .target(name: "SolaKit", dependencies: ["Domain"]),
        .target(
            name: "SolaPathUI",
            dependencies: ["Domain", "Store", "Stats", "SolaKit"],
            resources: [.process("Resources")]
        ),
        .target(name: "TestSupport", dependencies: ["Domain"]),
        .executableTarget(name: "PathReplay", dependencies: ["Domain", "Timeline", "Enrichment", "TestSupport"]),

        .testTarget(name: "DomainTests", dependencies: ["Domain"]),
        .testTarget(name: "StoreTests", dependencies: ["Domain", "Store"]),
        .testTarget(name: "CaptureTests", dependencies: ["Domain", "Store", "Capture"]),
        .testTarget(name: "TimelineTests", dependencies: ["Domain", "Timeline"]),
        .testTarget(name: "EnrichmentTests", dependencies: ["Domain", "Store", "Enrichment", "TestSupport"]),
        .testTarget(
            name: "ImportTests",
            dependencies: ["Domain", "Store", "Import"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(name: "StatsTests", dependencies: ["Domain", "Store", "Stats"]),
        .testTarget(name: "NotificationsTests", dependencies: ["Domain", "Store", "Stats", "Notifications"]),
        .testTarget(
            name: "PipelineTests",
            dependencies: ["Domain", "Store", "Timeline", "Enrichment", "Stats", "Notifications", "Pipeline", "TestSupport"]
        ),
    ]
)
