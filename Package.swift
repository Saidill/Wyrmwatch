// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Wyrmwatch",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Wyrmwatch",
            dependencies: ["Guilloche"],
            path: "Sources/Wyrmwatch"
        ),
        // The dragon hide, worked out pixel by pixel. Optimised in debug builds too: otherwise it takes seconds there
        // instead of a tenth of one, in every copy of the app the self-test starts.
        .target(
            name: "Guilloche",
            path: "Sources/Guilloche",
            swiftSettings: [.unsafeFlags(["-O"], .when(configuration: .debug))]
        )
    ]
)
