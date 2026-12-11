// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "ScanCore", platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "ScanCore", targets: ["ScanCore"])], targets: [
        .target(name: "ScanCore", path: "Core"),
        .testTarget(name: "ScanCoreTests", dependencies: ["ScanCore"], path: "Tests/ScanCoreTests")])
