// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Scheduler",
    platforms: [.iOS("27.0"), .macOS("26.0")],
    products: [
        .library(name: "Scheduler", targets: ["Scheduler"]),
    ],
    dependencies: [],
    targets: [
        .target(name: "Scheduler", dependencies: []),
        .testTarget(name: "SchedulerTests", dependencies: ["Scheduler"]),
    ]
)
