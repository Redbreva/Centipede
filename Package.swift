// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Blightwyrm",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "BlightwyrmCore",
            targets: ["BlightwyrmCore"]
        ),
        .executable(
            name: "BlightwyrmApp",
            targets: ["BlightwyrmApp"]
        )
    ],
    targets: [
        .target(
            name: "BlightwyrmCore",
            path: "Sources/BlightwyrmCore"
        ),
        .executableTarget(
            name: "BlightwyrmApp",
            dependencies: ["BlightwyrmCore"],
            path: "Sources/BlightwyrmApp",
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
            name: "BlightwyrmCoreTests",
            dependencies: ["BlightwyrmCore"],
            path: "Tests/BlightwyrmCoreTests"
        )
    ]
)
