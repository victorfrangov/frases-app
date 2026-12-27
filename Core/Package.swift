// swift-tools-version: 6.0
import PackageDescription

// The study logic lives here, away from the UI, so `swift test` can check it on the Mac.
let package = Package(
    name: "FrasesCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "FrasesCore", targets: ["FrasesCore"])],
    targets: [
        .target(name: "FrasesCore"),
        .testTarget(name: "FrasesCoreTests", dependencies: ["FrasesCore"], resources: [.copy("Fixtures")]),
    ]
)
