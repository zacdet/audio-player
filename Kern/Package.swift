// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Kern",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "Kern", targets: ["Kern"]),
    ],
    targets: [
        .target(name: "Kern"),
        .testTarget(
            name: "KernTests",
            dependencies: ["Kern"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
