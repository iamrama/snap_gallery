// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "snap_gallery",
    platforms: [
        .iOS("14.0")
    ],
    products: [
        .library(name: "snap-gallery", targets: ["snap_gallery"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "snap_gallery",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
