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
    dependencies: [
        .package(url: "https://github.com/Redbreva/BBCGameKit.git", from: "1.0.1"),
    ],
    targets: [
        .target(
            name: "CentipedeCore",
            path: "Sources/CentipedeCore"
        ),
        .executableTarget(
            name: "CentipedeApp",
            dependencies: [
                "CentipedeCore",
                .product(name: "BBCController", package: "BBCGameKit"),
                .product(name: "BBCFrame", package: "BBCGameKit"),
            ],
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
