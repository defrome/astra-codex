// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AstraCodex",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AstraCore", targets: ["AstraCore"]),
        .executable(name: "astra-host", targets: ["AstraHost"]),
    ],
    targets: [
        .target(name: "AstraCore"),
        .executableTarget(name: "AstraHost", dependencies: ["AstraCore"]),
        .testTarget(name: "AstraCoreTests", dependencies: ["AstraCore"]),
    ]
)
