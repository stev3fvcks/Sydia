// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SydiaCore",
    platforms: [
        .iOS(.v12),
        .macOS(.v15),
    ],
    products: [
        .library(name: "SydiaCore", targets: ["SydiaCore"]),
        .executable(name: "sydia-probe", targets: ["SydiaProbe"]),
    ],
    targets: [
        .target(
            name: "SydiaCore",
            linkerSettings: [
                .linkedLibrary("z"),
            ]
        ),
        .executableTarget(
            name: "SydiaProbe",
            dependencies: ["SydiaCore"]
        ),
        .testTarget(
            name: "SydiaCoreTests",
            dependencies: ["SydiaCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
