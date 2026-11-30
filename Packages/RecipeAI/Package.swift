// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RecipeAI",
    platforms: [.iOS("27.0"), .macOS("26.0")],
    products: [
        .library(name: "RecipeAI", targets: ["RecipeAI"]),
    ],
    dependencies: [.package(path: "../CookFlowCore")],
    targets: [
        .target(name: "RecipeAI", dependencies: ["CookFlowCore"]),
        .testTarget(name: "RecipeAITests", dependencies: ["RecipeAI", "CookFlowCore"]),
    ]
)
