// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CookFlowCore",
    platforms: [.iOS("27.0"), .macOS("26.0")],
    products: [
        .library(name: "CookFlowCore", targets: ["CookFlowCore"]),
    ],
    dependencies: [],
    targets: [
        .target(name: "CookFlowCore", dependencies: []),
        .testTarget(name: "CookFlowCoreTests", dependencies: ["CookFlowCore"]),
    ]
)
