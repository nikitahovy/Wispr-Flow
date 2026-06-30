// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "WisprFlow",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        // All app logic lives here so it can be unit-tested via @testable import.
        .target(
            name: "WisprFlowCore"
        ),
        // Thin executable: just boots the NSApplication agent.
        .executableTarget(
            name: "WisprFlow",
            dependencies: ["WisprFlowCore"]
        ),
        // Command Line Tools ship neither XCTest nor swift-testing, so the suite is
        // a small dependency-free runner: `swift run WisprFlowTests`.
        .executableTarget(
            name: "WisprFlowTests",
            dependencies: ["WisprFlowCore"]
        ),
    ],
    // Keep Swift 5 language mode: the AppKit/AVFoundation callback-heavy code is
    // not worth fighting Swift 6 strict-concurrency for in this MVP.
    swiftLanguageModes: [.v5]
)
