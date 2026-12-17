// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AILimitsHub",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "AILimitsHub", targets: ["AILimitsHub"])
    ],
    targets: [
        .executableTarget(
            name: "AILimitsHub",
            path: "Sources/AILimitsHub",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        )
    ]
)
