// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NextCal",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "NextCal", path: "Sources/NextCal")
    ],
    swiftLanguageVersions: [.v5]
)
