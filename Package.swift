// swift-tools-version: 6.0
import PackageDescription

// macOS is declared only so `swift test` runs on the host; it is not a supported consumer platform.
let package = Package(
    name: "VersionFloor",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [
        .library(name: "VersionFloor", targets: ["VersionFloor"])
    ],
    targets: [
        .target(
            name: "VersionFloor",
            path: "ios/Sources/VersionFloor",
            resources: [.copy("PrivacyInfo.xcprivacy")]
        ),
        .testTarget(
            name: "VersionFloorTests",
            dependencies: ["VersionFloor"],
            path: "ios/Tests/VersionFloorTests"
        ),
    ],
    swiftLanguageModes: [.v6]
)
