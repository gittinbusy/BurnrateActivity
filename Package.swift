// swift-tools-version: 6.0
import PackageDescription

// The transcript-reading engine that powers Burnrate
// (https://jacobbower.lemonsqueezy.com). MIT licensed on its own, because a
// scanner for Claude Code's local transcripts is genuinely reusable by anyone
// building tooling in this space — the product is the app around it, not this.
let package = Package(
    name: "BurnrateActivity",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "BurnrateActivity", targets: ["BurnrateActivity"])
    ],
    targets: [
        // Deliberately dependency-free: Foundation and CryptoKit only.
        // See Sources/BurnrateActivity/README.md for what this library
        // refuses to do, and why.
        .target(name: "BurnrateActivity", exclude: ["README.md"]),
        .testTarget(name: "BurnrateActivityTests", dependencies: ["BurnrateActivity"]),
    ]
)
