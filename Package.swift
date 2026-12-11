// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "VPNConnect",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "VPNCore"),
        .executableTarget(name: "VPNConnect", dependencies: ["VPNCore"]),
        .testTarget(name: "VPNCoreTests", dependencies: ["VPNCore"], resources: [.copy("Resources")]),
    ]
)
