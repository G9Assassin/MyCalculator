// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AtlasCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "AtlasCore", targets: ["AtlasCore"])],
    targets: [
        .target(name: "AtlasCore", path: "Core"),
        .testTarget(name: "AtlasCoreTests", dependencies: ["AtlasCore"], path: "Tests/AtlasCoreTests")
    ]
)
