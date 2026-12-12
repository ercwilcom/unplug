// swift-tools-version: 6.0
import PackageDescription

let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "Unplug",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Unplug", targets: ["Unplug"]),
        .executable(name: "unplugctl", targets: ["unplugctl"])
    ],
    targets: [
        // What the product is with the menu stripped off: find, unmount, eject, remount, name the holder.
        .target(name: "UnplugKit", swiftSettings: v5, linkerSettings: [
            .linkedFramework("DiskArbitration"),
            .linkedFramework("IOKit")
        ]),
        .executableTarget(name: "Unplug", dependencies: ["UnplugKit"], swiftSettings: v5),
        .executableTarget(name: "unplugctl", dependencies: ["UnplugKit"], swiftSettings: v5),
        .testTarget(name: "UnplugKitTests", dependencies: ["UnplugKit"], swiftSettings: v5)
    ]
)
