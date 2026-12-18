// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "apple-media-mcp",
    platforms: [.macOS("27.0")],
    targets: [
        .target(name: "MediaMCPCore"),
        .executableTarget(
            name: "apple-media-mcp",
            dependencies: ["MediaMCPCore"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Resources/Info.plist",
                ])
            ]
        ),
        .testTarget(name: "MediaMCPCoreTests", dependencies: ["MediaMCPCore"]),
    ]
)
