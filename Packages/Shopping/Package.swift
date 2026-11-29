// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Shopping",
    platforms: [.iOS("27.0"), .macOS("26.0")],
    products: [
        .library(name: "Shopping", targets: ["Shopping"]),
    ],
    dependencies: [.package(path: "../CookFlowCore")],
    targets: [
        .target(name: "Shopping", dependencies: ["CookFlowCore"]),
        .testTarget(name: "ShoppingTests", dependencies: ["Shopping"]),
    ]
)
