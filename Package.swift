// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "EcommpaySDK",
    defaultLocalization: "en",
    platforms: [
        .iOS("16.6")
    ],
    products: [
        .library(
            name: "EcommpaySDK",
            targets: ["EcommpaySDK"]
        )
    ],
    targets: [
        .target(
            name: "EcommpaySDK",
            dependencies: ["mobileSDK_UI", "MsdkCore"],
            path: "mobileSDK.Facade/mobileSDK.Facade",
            exclude: [
                "Resources/Overrides.strings",
                "Resources/de.lproj",
                "Resources/en.lproj",
                "Resources/es.lproj",
                "Resources/fr.lproj",
                "Resources/hu.lproj",
                "Resources/it.lproj"
            ],
            resources: [
                .process("Resources")
            ]
        ),
        .target(
            name: "mobileSDK_UI",
            dependencies: ["MsdkCore"],
            path: "mobileSDK.UI/mobileSDK.UI"
        ),
        .binaryTarget(
            name: "MsdkCore",
            path: "MSDKCore/MsdkCore.xcframework"
        ),
        .testTarget(
            name: "mobileSDK_UITests",
            dependencies: ["mobileSDK_UI"],
            path: "mobileSDK.UI/mobileSDK.UITests"
        )
    ]
)
