// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TornLetter",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "TornLetterCore", targets: ["TornLetterCore"]),
        .library(name: "TornLetterBots", targets: ["TornLetterBots"]),
        .library(name: "TornLetterPlay", targets: ["TornLetterPlay"]),
        .executable(name: "torn-letter-sim", targets: ["torn-letter-sim"]),
    ],
    dependencies: [
        .package(path: "Packages/ColorBook")
    ],
    targets: [
        // The rules: boards, scraps, dealing, and the game itself. No UI, and it builds on Linux.
        .target(
            name: "TornLetterCore",
            dependencies: [.product(name: "ColorBook", package: "ColorBook")]
        ),
        // The computer players. They see only what a person in the same seat would see.
        .target(name: "TornLetterBots", dependencies: ["TornLetterCore"]),
        // A table of people and bots, the first lesson, and the words the screen shows.
        .target(name: "TornLetterPlay", dependencies: ["TornLetterCore", "TornLetterBots"]),
        // Plays many games without a screen, to check balance and length.
        .executableTarget(name: "torn-letter-sim", dependencies: ["TornLetterCore", "TornLetterBots"]),
        .testTarget(name: "TornLetterCoreTests", dependencies: ["TornLetterCore"]),
        .testTarget(name: "TornLetterBotsTests", dependencies: ["TornLetterBots", "TornLetterCore"]),
        .testTarget(name: "TornLetterPlayTests", dependencies: ["TornLetterPlay", "TornLetterBots", "TornLetterCore"]),
    ]
)
