// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RulerCore",
    platforms: [.macOS(.v13)],
    products: [.library(name: "RulerCore", targets: ["RulerCore"])],
    targets: [
        .target(name: "RulerCore"),
        .testTarget(name: "RulerCoreTests", dependencies: ["RulerCore"])
    ]
)
