// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WholditKit",
    platforms: [.macOS(.v12)],
    products: [
        .library(name: "WholditKit", targets: ["WholditKit"]),
        .executable(name: "wholdit-cli", targets: ["wholdit-cli"]),
    ],
    targets: [
        .target(name: "WholditKit"),
        .executableTarget(name: "wholdit-cli", dependencies: ["WholditKit"]),
        .testTarget(name: "WholditKitTests", dependencies: ["WholditKit"], resources: [.copy("Fixtures")]),
    ]
)
