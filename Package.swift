// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ClearLens",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "ClearLensCore",
            targets: ["ClearLensCore"]
        ),
        .executable(
            name: "ClearLens",
            targets: ["ClearLensApp"]
        )
    ],
    targets: [
        .target(
            name: "ClearLensCore",
            path: "Sources/ClearLensCore",
            resources: [
                .process("Resources")
            ]
        ),
        .executableTarget(
            name: "ClearLensApp",
            dependencies: ["ClearLensCore"],
            path: "Sources/ClearLensApp"
        ),
        .testTarget(
            name: "ClearLensCoreTests",
            dependencies: ["ClearLensCore"],
            path: "Tests/ClearLensCoreTests"
        )
    ]
)
