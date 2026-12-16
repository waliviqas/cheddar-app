// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CVPipeline",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CVPipeline", targets: ["CVPipeline"]),
        .library(name: "Logging", targets: ["Logging"]),
    ],
    targets: [
        .target(name: "CVPipeline"),
        .target(name: "Logging", path: "Logging"),
        .testTarget(name: "LoggingTests", dependencies: ["Logging"]),
        .testTarget(
            name: "CVPipelineTests",
            dependencies: ["CVPipeline"],
            resources: [.copy("Resources")]
        ),
    ]
)
