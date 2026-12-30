// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FnSwitch",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "FnSwitch", targets: ["FnSwitch"])],
    targets: [
        .target(name: "DesktopBridge"),
        .executableTarget(name: "FnSwitch", dependencies: ["DesktopBridge"], resources: [.process("Resources")]),
        .testTarget(name: "FnSwitchTests", dependencies: ["FnSwitch"]),
    ]
)
