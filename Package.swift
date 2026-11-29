// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ColorKeeper",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ColorKeeperCore"),
        .executableTarget(name: "ColorKeeper", dependencies: ["ColorKeeperCore"]),
        .executableTarget(name: "ColorKeeperChecks", dependencies: ["ColorKeeperCore"]),
    ]
)
