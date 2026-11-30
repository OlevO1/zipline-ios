// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ZiplineCore",
    // iOS 18 / macOS 15: FixtureTransport uses Synchronization.Mutex,
    // which isn't available on older systems. The app targets iOS 27 anyway.
    platforms: [.iOS("18.0"), .macOS("15.0")],
    products: [
        .library(name: "ZiplineKit", targets: ["ZiplineKit"]),
    ],
    targets: [
        .target(name: "ZiplineKit"),
        .testTarget(
            name: "ZiplineKitTests",
            dependencies: ["ZiplineKit"],
            resources: [.copy("Fixtures")]
        ),
        // Only when ZIPLINE_IT_URL is set (~/.config/zipline-it.env), otherwise skipped.
        .testTarget(
            name: "ZiplineIntegrationTests",
            dependencies: ["ZiplineKit"]
        ),
    ]
)
