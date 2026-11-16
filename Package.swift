// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MonoPod",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "MonoPod",
            targets: ["MonoPod"]
        )
    ],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "MonoPod",
            path: "Sources/MonoPod",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "MonoPodTests",
            dependencies: ["MonoPod"],
            path: "Tests/MonoPodTests",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
