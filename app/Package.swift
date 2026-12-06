// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Vouch",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Vouch",
            path: "Sources/Vouch",
            linkerSettings: [.linkedFramework("Carbon")]
        ),
    ]
)
