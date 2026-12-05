// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BibleKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "BibleKit", targets: ["BibleKit"]),
        .library(name: "BibleKitCatalog", targets: ["BibleKitCatalog"]),
    ],
    targets: [
        .target(name: "BibleKit"),
        .target(
            name: "BibleKitCatalog",
            dependencies: ["BibleKit"],
            resources: [.copy("Resources/version_config.json")]
        ),
        .testTarget(
            name: "BibleKitTests",
            dependencies: ["BibleKit"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "BibleKitCatalogTests",
            dependencies: ["BibleKitCatalog"]
        ),
    ]
)
