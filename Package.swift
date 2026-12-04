// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WebPConverterMac",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Orlo", targets: ["WebPConverterMac"])
    ],
    dependencies: [
        // Official libwebp sources (Google, BSD-3) packaged for SwiftPM/Xcode.
        // macOS ImageIO can read WebP but cannot write it, so the encoder is embedded.
        .package(url: "https://github.com/SDWebImage/libwebp-Xcode", from: "1.6.0")
    ],
    targets: [
        .executableTarget(
            name: "WebPConverterMac",
            dependencies: [
                .product(name: "libwebp", package: "libwebp-Xcode")
            ],
            path: "Sources/WebPConverterMac",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "WebPConverterMacTests",
            dependencies: ["WebPConverterMac"],
            path: "Tests/WebPConverterMacTests"
        )
    ]
)
