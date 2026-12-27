// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LinjalCore",
    platforms: [.macOS(.v13)],
    products: [.library(name: "LinjalCore", targets: ["LinjalCore"])],
    targets: [
        .target(name: "LinjalCore"),
        .testTarget(name: "LinjalCoreTests", dependencies: ["LinjalCore"])
    ]
)
