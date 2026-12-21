// swift-tools-version: 6.0
// WispKit holds all of Wisp's code. The app target is just a thin launcher.
// Module rules are in AGENTS.md (BrowserCore must stay free of AppKit/SwiftUI/WebKit).
import PackageDescription

let package = Package(
    name: "WispKit",
    platforms: [.macOS("15.4")],
    products: [
        .library(name: "StockWisp", targets: ["StockShell"]),
        .executable(name: "ModExporter", targets: ["ModExporter"]),
        .library(name: "WispKit", targets: ["Shell", "BrowserCore", "DesignSystem", "WebEngine", "Shields", "Extensions", "Import",
                                           "Reader", "DarkMode", "PageTranslation", "Screenshots", "MediaControls", "Passwords",
                                           "Boosts", "Notes", "WebApps", "Assistant", "MiniPlayer", "Study",
                                           "PageMemory", "Coursework", "LiveText", "Mods"]),
        // The code inside each web app Wisp makes (the WebAppRunner app target), kept apart from Wisp itself.
        .library(name: "WebAppRuntime", targets: ["WebAppRuntime"]),
    ],
    targets: [
        .target(name: "BrowserCore"),
        .executableTarget(name: "ModExporter", dependencies: ["BrowserCore"]),
        .target(name: "StockShell", dependencies: ["BrowserCore", "WebEngine", "DesignSystem", "Extensions"]),
        .testTarget(name: "StockShellTests", dependencies: ["StockShell", "BrowserCore"]),
        .target(name: "DesignSystem", dependencies: ["BrowserCore"]),
        .target(name: "WebEngine", dependencies: ["BrowserCore"]),
        .target(name: "Shields", dependencies: ["BrowserCore"]),
        .target(name: "Extensions", dependencies: ["BrowserCore"]),
        .target(name: "Import", dependencies: ["BrowserCore"]),
        // Phase 7 features: each is its own module and creates nothing until it's first used (AGENTS.md).
        .target(name: "Reader", dependencies: ["BrowserCore", "DesignSystem", "WebEngine"], path: "Sources/Features/Reader",
                resources: [.process("Resources")]),
        .target(name: "DarkMode", dependencies: ["BrowserCore", "WebEngine"], path: "Sources/Features/DarkMode",
                resources: [.process("Resources")]),
        .target(name: "PageTranslation", dependencies: ["BrowserCore", "WebEngine"], path: "Sources/Features/PageTranslation"),
        .target(name: "Screenshots", dependencies: ["BrowserCore", "DesignSystem", "WebEngine"], path: "Sources/Features/Screenshots"),
        .target(name: "MediaControls", dependencies: ["BrowserCore", "WebEngine"], path: "Sources/Features/MediaControls"),
        .target(name: "Passwords", dependencies: ["BrowserCore", "DesignSystem", "WebEngine"], path: "Sources/Features/Passwords"),
        .target(name: "Boosts", dependencies: ["BrowserCore", "WebEngine"], path: "Sources/Features/Boosts"),
        .target(name: "Notes", dependencies: ["BrowserCore"], path: "Sources/Features/Notes"),
        .target(name: "WebApps", dependencies: ["BrowserCore"], path: "Sources/Features/WebApps"),
        .target(name: "MiniPlayer", dependencies: ["BrowserCore", "DesignSystem"], path: "Sources/Features/MiniPlayer"),
        // Study tools' page scripts (selection, video, speeds, transcripts) and the flashcard decks.
        .target(name: "Study", dependencies: ["BrowserCore", "WebEngine"], path: "Sources/Features/Study"),
        // Everyday helpers' page scripts: typed text (encrypted drafts), reading positions, highlights, page text.
        .target(name: "PageMemory", dependencies: ["BrowserCore", "WebEngine"], path: "Sources/Features/PageMemory"),
        // For students: page metadata for citations, due dates and adding them to Reminders or Calendar (EventKit).
        .target(name: "Coursework", dependencies: ["BrowserCore", "WebEngine"], path: "Sources/Features/Coursework"),
        // Text in images and paused videos (VisionKit's Live Text), made only when asked for.
        .target(name: "LiveText", dependencies: ["BrowserCore", "WebEngine"], path: "Sources/Features/LiveText"),
        // Built-in mods: the page-style script and the synthesized sounds' players, made only while a mod is on.
        .target(name: "Mods", dependencies: ["BrowserCore"], path: "Sources/Features/Mods"),
        // FoundationModels is macOS 26+; Swift weak-links it (newer than the deployment target), so Wisp still opens on macOS 15.
        .target(name: "Assistant", dependencies: ["BrowserCore"], path: "Sources/Features/Assistant"),
        .target(name: "WebAppRuntime", dependencies: ["BrowserCore"]),
        .target(name: "Shell", dependencies: ["BrowserCore", "DesignSystem", "WebEngine", "Shields", "Extensions", "Import",
                                              "Reader", "DarkMode", "PageTranslation", "Screenshots", "MediaControls", "Passwords",
                                              "Boosts", "Notes", "WebApps", "Assistant", "MiniPlayer", "Study",
                                              "PageMemory", "Coursework", "LiveText", "Mods"],
                resources: [.copy("Onboarding/Flight")]),
        .testTarget(name: "FirstRunTests", dependencies: ["Shell", "DesignSystem"]),
        .testTarget(name: "BrowserCoreTests", dependencies: ["BrowserCore"]),
        .testTarget(name: "WebEngineTests", dependencies: ["WebEngine"]),
        .testTarget(name: "ShieldsTests", dependencies: ["Shields"]),
        .testTarget(name: "ExtensionsTests", dependencies: ["Extensions"]),
        .testTarget(name: "ImportTests", dependencies: ["Import"]),
        .testTarget(name: "FeaturesTests", dependencies: ["Reader", "DarkMode", "PageTranslation", "Screenshots", "MediaControls", "Passwords",
                                                    "Boosts", "Notes", "WebApps", "Assistant", "MiniPlayer", "Study",
                                                    "PageMemory", "Coursework", "LiveText", "Mods"]),
        .testTarget(name: "ScratchSnapshots", dependencies: ["Shell", "Mods"]),
    ]
)
