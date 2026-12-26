// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DeckTermKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "DeckUI", targets: ["DeckUI"])],
    dependencies: [
        .package(url: "https://github.com/apple/swift-nio-ssh.git", exact: "0.15.5"),
        .package(url: "https://github.com/apple/swift-nio.git", exact: "2.106.1")
    ],
    targets: [
        .target(name: "SwiftTerm", path: "Vendor/SwiftTerm/Sources",
                exclude: ["Mac/README.md", "Apple/Metal/Shaders.metal", "Documentation.docc"],
                swiftSettings: [.swiftLanguageMode(.v6)]),
        .target(name: "DeckKit", dependencies: [
            .product(name: "NIOSSH", package: "swift-nio-ssh"),
            .product(name: "NIOCore", package: "swift-nio"),
            .product(name: "NIOPosix", package: "swift-nio")
        ]),
        .target(name: "DeckUI", dependencies: ["DeckKit", "SwiftTerm"]),
        .executableTarget(name: "Desktop", dependencies: ["DeckUI"]),
        .testTarget(name: "TerminalTests", dependencies: ["DeckKit", "SwiftTerm"], path: "Tests")
    ],
    swiftLanguageModes: [.v5]
)
