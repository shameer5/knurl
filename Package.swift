// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Knurl",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure gesture logic: no AppKit, fully testable with synthetic touches.
        .target(name: "KnurlCore", exclude: ["CONTEXT.md"]),
        .executableTarget(name: "Knurl", dependencies: ["KnurlCore"], exclude: ["CONTEXT.md"]),
        .testTarget(name: "KnurlCoreTests", dependencies: ["KnurlCore"]),
    ],
    swiftLanguageVersions: [.v5]
)
