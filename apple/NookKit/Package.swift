// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "NookKit",
    platforms: [.macOS("27.0"), .iOS("27.0")],
    products: [.library(name: "NookKit", targets: ["NookKit"])],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
    ],
    targets: [
        .target(name: "NookKit", dependencies: [.product(name: "GRDB", package: "GRDB.swift")]),
        .testTarget(name: "NookKitTests", dependencies: ["NookKit"]),
    ],
    swiftLanguageModes: [.v6]
)
