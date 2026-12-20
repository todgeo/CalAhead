// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CalAhead",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "CalAheadCore", targets: ["CalAheadCore"]),
        .executable(name: "CalAhead", targets: ["CalAhead"])
    ],
    dependencies: [
        .package(path: "Vendor/KeyboardShortcuts")
    ],
    targets: [
        .testTarget(name: "CalAheadTests", dependencies: ["CalAhead"]),
        .target(
            name: "CalAheadCore"
        ),
        .executableTarget(
            name: "CalAhead",
            dependencies: ["CalAheadCore",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts")]
        ),
        .testTarget(
            name: "CalAheadCoreTests",
            dependencies: ["CalAheadCore"]
        )
    ]
)
