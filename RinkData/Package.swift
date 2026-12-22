// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RinkData",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "RinkData", targets: ["RinkData"])],
    targets: [
        .target(name: "RinkData", resources: [.process("Resources")]),
        .testTarget(name: "RinkDataTests", dependencies: ["RinkData"], resources: [.copy("Fixtures")])
    ]
)
