// swift-tools-version:5.9
import PackageDescription

// Sparkle 2 (MIT): the one dependency. It checks the update feed once a day, verifies the EdDSA signatures and installs only
// after the person pressed Install Update. Pinned to an exact release; scripts/build-release.sh embeds and signs the framework.
let package = Package(
    name: "CalendarDesk",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1")
    ],
    targets: [
        .executableTarget(
            name: "CalendarDesk",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/CalendarDesk",
            // the app finds the framework in Contents/Frameworks; a bare build (the tests) next to the program
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks", "-Xlinker", "-rpath", "-Xlinker", "@executable_path"])]
        )
    ],
    swiftLanguageVersions: [.v5]
)
