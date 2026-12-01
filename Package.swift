// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ManlyCalendar",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "ManlyCalendar", path: "Sources/ManlyCalendar")
    ],
    swiftLanguageVersions: [.v5]
)
