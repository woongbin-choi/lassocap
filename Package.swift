// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "LassoCap",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "LassoCap",
            path: "Sources/LassoCap",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("ScreenCaptureKit"),
            ]
        )
    ]
)
