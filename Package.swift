// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PrivacyToggles",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/hummingbird-project/hummingbird.git", from: "2.0.0"),
    ],
    targets: [
        .target(
            name: "Shared",
            dependencies: [],
            path: "Sources/Shared"
        ),
        .executableTarget(
            name: "Daemon",
            dependencies: ["Shared"],
            path: "Sources/Daemon"
        ),
        .executableTarget(
            name: "Server",
            dependencies: [
                "Shared",
                .product(name: "Hummingbird", package: "hummingbird"),
            ],
            path: "Sources/Server"
        ),
        .executableTarget(
            name: "MenuBar",
            dependencies: ["Shared"],
            path: "Sources/MenuBar"
        ),
    ]
)
