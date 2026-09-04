// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ReadAssist",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ReadAssist", targets: ["ReadAssist"]),
        .library(name: "ReadAssistCore", targets: ["ReadAssistCore"])
    ],
    targets: [
        .target(name: "ReadAssistCore"),
        .executableTarget(name: "ReadAssist", dependencies: ["ReadAssistCore"]),
        .testTarget(name: "ReadAssistCoreTests", dependencies: ["ReadAssistCore"]),
        .testTarget(name: "ReadAssistTests", dependencies: ["ReadAssist", "ReadAssistCore"])
    ]
)
