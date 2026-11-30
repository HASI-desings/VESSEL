// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "VesselCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "VesselCore", targets: ["VesselCore"]),
        .executable(name: "vesselctl", targets: ["vesselctl"])
    ],
    targets: [
        .target(name: "VesselCore", path: "Sources/VesselCore"),
        .executableTarget(name: "vesselctl", dependencies: ["VesselCore"], path: "Sources/vesselctl"),
        .testTarget(
            name: "VesselCoreTests",
            dependencies: ["VesselCore"],
            path: "Tests/VesselCoreTests",
            resources: [.copy("Fixtures")]
        )
    ]
)
