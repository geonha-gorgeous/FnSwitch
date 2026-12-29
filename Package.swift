// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FnSwitch",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "FnSwitch", targets: ["FnSwitch"])],
    targets: [
        .executableTarget(name: "FnSwitch", resources: [.process("Resources")]),
        .testTarget(name: "FnSwitchTests", dependencies: ["FnSwitch"]),
    ]
)
