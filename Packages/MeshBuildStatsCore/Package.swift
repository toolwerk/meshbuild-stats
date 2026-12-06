// swift-tools-version: 6.0
import PackageDescription

// Gemeinsamer Kern von App und Widget-Erweiterung: Modell, Parser, Ableitungen,
// Verlauf, Formate und Widget-Views. Keine Prozesse, kein Netz, keine eigene Uhr.
let package = Package(
    name: "MeshBuildStatsCore",
    defaultLocalization: "de",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MeshBuildStatsCore", targets: ["MeshBuildStatsCore"]),
    ],
    targets: [
        .target(
            name: "MeshBuildStatsCore",
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .testTarget(
            name: "MeshBuildStatsCoreTests",
            dependencies: ["MeshBuildStatsCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
