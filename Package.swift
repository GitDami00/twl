// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TWL",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "TWL", targets: ["TWL"]),
        .executable(name: "selftest", targets: ["SelfTest"])
    ],
    targets: [
        .target(
            name: "TWLCore",
            path: "Sources/TWLCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "TWL",
            dependencies: ["TWLCore"],
            path: "Sources/TWL",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "SelfTest",
            dependencies: ["TWLCore"],
            path: "Sources/SelfTest",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
