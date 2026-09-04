// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ReadAssistCoreDemo",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ReadAssistCoreDemo", targets: ["ReadAssistCoreDemo"])
    ],
    dependencies: [
        // Keep the example pinned to the public API demonstrated in the docs.
        .package(url: "https://github.com/ai-nuke/read-assist.git", exact: "0.5.0")
    ],
    targets: [
        .executableTarget(
            name: "ReadAssistCoreDemo",
            dependencies: [
                .product(name: "ReadAssistCore", package: "read-assist")
            ]
        )
    ]
)
