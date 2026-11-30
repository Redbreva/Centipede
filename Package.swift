// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Centipede",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "CentipedeCore",
            targets: ["CentipedeCore"]
        ),
        .executable(
            name: "CentipedeApp",
            targets: ["CentipedeApp"]
        )
    ],
    targets: [
        .target(
            name: "CentipedeCore",
            path: "Sources/CentipedeCore"
        ),
        .executableTarget(
            name: "CentipedeApp",
            dependencies: ["CentipedeCore"],
            path: "Sources/CentipedeApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("GameController"),
                .linkedFramework("CoreHaptics")
            ]
        ),
        .testTarget(
            name: "CentipedeCoreTests",
            dependencies: ["CentipedeCore"],
            path: "Tests/CentipedeCoreTests"
        )
    ]
)
