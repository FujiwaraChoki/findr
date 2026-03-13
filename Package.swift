// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Findr",
    platforms: [.macOS(.v13)],
    targets: [
        .target(
            name: "CGhosttyKit",
            path: "Sources/CGhosttyKit",
            publicHeadersPath: "include",
            linkerSettings: [
                .unsafeFlags([
                    "-L", "GhosttyKit.xcframework/macos-arm64",
                    "-lghostty-fat",
                ]),
                .linkedLibrary("c++"),
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreFoundation"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreText"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("IOSurface"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ColorSync"),
                .linkedFramework("CoreServices"),
                .linkedFramework("Foundation"),
                .linkedFramework("UserNotifications"),
            ]
        ),
        .executableTarget(
            name: "Findr",
            dependencies: ["CGhosttyKit"],
            path: "Sources/Findr",
            exclude: ["Info.plist"],
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-sectcreate",
                              "-Xlinker", "__TEXT",
                              "-Xlinker", "__info_plist",
                              "-Xlinker", "Sources/Findr/Info.plist"])
            ]
        )
    ]
)
