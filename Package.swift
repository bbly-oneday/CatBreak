// swift-tools-version: 5.9
import PackageDescription
import Foundation

// Resources live alongside Sources in the Xcode project. Ignore local-only
// documents and build artifacts without requiring them in a fresh checkout.
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let localFiles = ((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [])
    .filter { ["build", "docs", "AGENTS.md", "CLAUDE.md", "opencode.jsonc"].contains($0) || $0.hasSuffix(".dmg") }

let package = Package(
    name: "CatBreak",
    defaultLocalization: "zh-Hans",
    platforms: [.macOS("13.0")],
    products: [
        .executable(
            name: "CatBreak",
            targets: ["CatBreak"]
        )
    ],
    targets: [
        .executableTarget(
            name: "CatBreak",
            dependencies: [],
            path: ".",
            exclude: localFiles + ["Tests", "Configs", "CatBreak.xcodeproj", "image", "README.md",
                      "README_EN.md", "project.yml", "Resources/Info.plist",
                      "Resources/AppIcon.icns", "Resources/Assets.xcassets",
                      "Resources/CatBreak.entitlements", "Resources/PrivacyInfo.xcprivacy",
                      "Resources/安装说明.txt"],
            sources: ["Sources/CatBreak"],
            resources: [.process("Resources/en.lproj"), .process("Resources/zh-Hans.lproj"),
                        .copy("Resources/catbreak.jpg"), .copy("Resources/catbreak.txt"),
                        .copy("Resources/catbreak-en.txt")]
        ),
        .testTarget(name: "CatBreakTests", dependencies: ["CatBreak"])
    ]
)
