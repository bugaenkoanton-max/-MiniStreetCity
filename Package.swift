// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MiniStreetCity",
    platforms: [.iOS(.v17)],
    products: [.library(name: "GameCore", targets: ["GameCore"])],
    targets: [
        .target(name: "GameCore", path: "GameCore"),
        .testTarget(name: "GameCoreTests", dependencies: ["GameCore"], path: "GameCoreTests"),
    ]
)
