// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "KeyCast",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "KeyCast", targets: ["KeyCast"])
    ],
    targets: [
        .executableTarget(
            name: "KeyCast",
            path: "Sources/KeyCast",
            resources: [
                .process("Resources")
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("EventKit"),
                .linkedFramework("Contacts"),
                .linkedFramework("IOKit"),
                .linkedFramework("DiskArbitration"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("CoreServices"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Speech")
            ]
        ),
        .testTarget(
            name: "KeyCastTests",
            dependencies: ["KeyCast"],
            path: "Tests/KeyCastTests"
        )
    ]
)
