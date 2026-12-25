// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "NotchBuddy",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "NotchBuddy", targets: ["NotchBuddy"])
    ],
    targets: [
        .executableTarget(
            name: "NotchBuddy",
            path: "Sources/NotchBuddy",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreImage"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("Vision"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)
