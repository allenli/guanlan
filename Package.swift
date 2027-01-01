// swift-tools-version: 5.9
// Author: Allen (https://github.com/allenli)
import PackageDescription

let package = Package(
    name: "Guanlan",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Guanlan", targets: ["Guanlan"])
    ],
    targets: [
        .executableTarget(
            name: "Guanlan",
            path: "Sources/Guanlan"
        ),
        .testTarget(
            name: "GuanlanTests",
            dependencies: ["Guanlan"],
            path: "Tests/GuanlanTests",
            exclude: ["Fixtures"]
        )
    ]
)
