// swift-tools-version: 6.0
import PackageDescription

// xtool links the appex with Foundation's _NSExtensionMain entry point and nothing references the
// ZiplineShare code, so without the flag the linker drops all of it (empty appex, xtool #313).
// Tested on a phone (2026-11-29): only the "-u _OBJC_CLASS_$_ShareViewController" variant showed up in
// the share sheet, the "-ObjC" one did not.
let shareExtensionLinkerFlags = ["-Xlinker", "-u", "-Xlinker", "_OBJC_CLASS_$_ShareViewController"]

let package = Package(
    name: "Zipline",
    // 27.0, not lower: xtool 1.x writes the deployment target into LC_BUILD_VERSION as
    // the SDK version, and below 26 iOS runs the app without Liquid Glass.
    platforms: [.iOS("27.0")],
    products: [
        // xtool.yml names which library is the app (`product`) and which is the share
        // extension (`extensions`); xtool builds each into its own bundle.
        .library(name: "Zipline", targets: ["Zipline"]),
        .library(name: "ZiplineShare", targets: ["ZiplineShare"]),
    ],
    dependencies: [.package(path: "Core")],
    targets: [
        .target(name: "ZiplinePlatform", dependencies: [.product(name: "ZiplineKit", package: "Core")]),
        // Vendored SwiftPieces components (swiftpieces.com, MIT + Commons Clause; see Sources/SwiftPieces/LICENSE).
        // Swift 5 mode: the pieces are written for it, not for Swift 6 strict concurrency.
        .target(name: "SwiftPieces", exclude: ["LICENSE"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .target(name: "ZiplineUI", dependencies: ["SwiftPieces", "ZiplinePlatform", .product(name: "ZiplineKit", package: "Core")],
                resources: [.copy("Resources/LoginMark.png")]),
        .target(name: "Zipline", dependencies: ["ZiplineUI", "ZiplinePlatform", .product(name: "ZiplineKit", package: "Core")]),
        .target(
            name: "ZiplineShare",
            dependencies: ["ZiplineUI", "ZiplinePlatform", .product(name: "ZiplineKit", package: "Core")],
            linkerSettings: [.unsafeFlags(shareExtensionLinkerFlags)]
        ),
    ]
)
