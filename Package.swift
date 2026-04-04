// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OmniVoiceMac",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "OmniVoiceMac",
            path: "OmniVoiceMac"
        ),
        .testTarget(
            name: "OmniVoiceMacTests",
            dependencies: ["OmniVoiceMac"],
            path: "Tests"
        ),
    ]
)
