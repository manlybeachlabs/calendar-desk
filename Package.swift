// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CalendarDesk",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "CalendarDesk", path: "Sources/CalendarDesk")
    ],
    swiftLanguageVersions: [.v5]
)
