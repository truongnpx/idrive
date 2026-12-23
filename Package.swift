// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "iDrive",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "iDrive", targets: ["iDrive"]),
        .library(name: "iDriveKit", targets: ["iDriveKit"]),
    ],
    dependencies: [
        // Used only by the test target. Lets `swift test` run with the
        // Command Line Tools alone (XCTest ships with full Xcode only).
        .package(url: "https://github.com/swiftlang/swift-testing.git", from: "0.10.0"),
    ],
    targets: [
        .executableTarget(
            name: "iDrive",
            dependencies: ["iDriveKit"],
            path: "Sources/iDrive",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .target(
            name: "iDriveKit",
            path: "Sources/iDriveKit",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "iDriveKitTests",
            dependencies: [
                "iDriveKit",
                .product(name: "Testing", package: "swift-testing"),
            ],
            path: "Tests/iDriveKitTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
