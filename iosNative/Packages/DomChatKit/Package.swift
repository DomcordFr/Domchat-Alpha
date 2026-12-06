// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DomChatKit",
    platforms: [
        .iOS(.v18)
    ],
    products: [
        .library(name: "DomChatContracts", targets: ["DomChatContracts"]),
        .library(name: "DomChatCore", targets: ["DomChatCore"]),
        .library(name: "DomChatDesignSystem", targets: ["DomChatDesignSystem"]),
        .library(name: "DomChatFeatures", targets: ["DomChatFeatures"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", from: "0.9.19"),
        .package(url: "https://github.com/kean/Nuke.git", from: "12.8.0"),
    ],
    targets: [
        // Immutable DTOs, domain models, and dependency protocols shared between Engine & UI
        .target(
            name: "DomChatContracts",
            resources: [
                .copy("Resources")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),

        // Core Engine: SQLite (GRDB), Keychain, SettingsStore, AI SSE clients, Codecs, Memory, Tools
        .target(
            name: "DomChatCore",
            dependencies: [
                "DomChatContracts",
                .product(name: "GRDB", package: "GRDB.swift"),
                .product(name: "ZIPFoundation", package: "ZIPFoundation"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),

        // Design System: Liquid Glass / Frosted / OLED surfaces, themes, sliders, motion & haptics
        .target(
            name: "DomChatDesignSystem",
            dependencies: [
                "DomChatContracts",
                .product(name: "NukeUI", package: "Nuke"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),

        // SwiftUI Feature Modules (Chat, Drawer, Presets, Lorebooks, Hub, Settings, etc.)
        .target(
            name: "DomChatFeatures",
            dependencies: [
                "DomChatContracts",
                "DomChatDesignSystem",
                .product(name: "NukeUI", package: "Nuke"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
    ]
)
