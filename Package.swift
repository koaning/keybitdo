// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "keybitdo",
    platforms: [.macOS(.v13)],
    targets: [
        .target(
            name: "KeybitdoCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("GameController"),
                .linkedFramework("IOKit"),
                .linkedFramework("IOUSBHost"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
            ]
        ),
        .executableTarget(name: "keybitdo", dependencies: ["KeybitdoCore"]),
        .testTarget(name: "keybitdoTests", dependencies: ["KeybitdoCore"]),
    ]
)
