// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Taste",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Taste", targets: ["TasteApp"])],
    targets: [
        .target(name: "TasteCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "TasteApp", dependencies: ["TasteCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "TasteCoreTests", dependencies: ["TasteCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
