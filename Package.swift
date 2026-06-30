// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "KuberaWidgets",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "KuberaCore", targets: ["KuberaCore"])
    ],
    dependencies: [],
    targets: [
        .target(name: "KuberaCore", path: "Sources/KuberaCore"),
        .testTarget(name: "KuberaCoreTests", dependencies: ["KuberaCore"], path: "Tests/KuberaCoreTests")
    ]
)
