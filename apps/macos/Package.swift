// swift-tools-version: 6.0
import PackageDescription
import Foundation

let packageDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
let rustLibDir = "\(packageDir)/../../core/target/release"

let package = Package(
    name: "GalEverythingMac",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "GalEverythingMac", targets: ["GalEverythingMac"]),
    ],
    targets: [
        .systemLibrary(
            name: "CGalCore",
            path: "Sources/CGalCore"
        ),
        .executableTarget(
            name: "GalEverythingMac",
            dependencies: ["CGalCore"],
            path: "Sources/GalEverythingMac",
            swiftSettings: [
                .swiftLanguageMode(.v5),
            ],
            linkerSettings: [
                .unsafeFlags(["\(rustLibDir)/libgal_ffi.a"]),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("PDFKit"),
                .linkedFramework("Vision"),
                .linkedFramework("AVFoundation"),
            ]
        ),
        .testTarget(
            name: "PlayerMaterialTests",
            dependencies: ["GalEverythingMac"],
            path: "Tests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
