// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TomatoFocus",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "TomatoFocus", targets: ["TomatoFocus"]), .executable(name: "ParityProbe", targets: ["ParityProbe"])],
    targets: [
        .target(name: "TomatoCore"),
        .executableTarget(name: "TomatoFocus", dependencies: ["TomatoCore"]),
        .executableTarget(name: "ParityProbe", dependencies: ["TomatoCore"], path: "ParityProbe"),
        .testTarget(name: "TomatoCoreTests", dependencies: ["TomatoCore"])
    ]
)
