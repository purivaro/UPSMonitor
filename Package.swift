// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "UPSMonitor",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "UPSCore"),
        .executableTarget(name: "UPSMonitor", dependencies: ["UPSCore"]),
        .testTarget(
            name: "UPSMonitorTests",
            dependencies: ["UPSCore", "UPSMonitor"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
