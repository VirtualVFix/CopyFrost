// swift-tools-version: 6.0
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import PackageDescription

/// Optional features. Debug has them and Release leaves them out. The environment decides
/// otherwise for one build: `COPYFROST_FEEDBACK=1` adds a feature, `COPYFROST_FEEDBACK=0`
/// removes it. project.yml repeats these names because the app target is built by Xcode.
let features: [SwiftSetting] = [
    "COPYFROST_NEW_FILTER", "COPYFROST_NEW_TRANSFORM", "COPYFROST_FEEDBACK", "COPYFROST_BUG_REPORT"
].compactMap { name -> SwiftSetting? in
    switch Context.environment[name] ?? "" {
    case "": .define(name, .when(configuration: .debug))
    case "0": nil
    case "1": .define(name)
    default: fatalError("Set \(name) to 1 or 0.")
    }
} + ["COPYFROST_TELEMETRY", "COPYFROST_CODE_TOOLS"].compactMap { name -> SwiftSetting? in
    // Debug only. Release never gets these, whatever the environment asks for.
    Context.environment[name] == "0" ? nil : .define(name, .when(configuration: .debug))
}

let package = Package(
    name: "CopyNest",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "CopyNestCore", targets: ["CopyNestCore"]),
        .library(name: "CopyNestUI", targets: ["CopyNestUI"]),
        .executable(name: "CopyNestApp", targets: ["CopyNestApp"])
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts.git", from: "2.0.0")
    ],
    targets: [
        .target(
            name: "CopyNestCore",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift")
            ],
            path: "Sources/CopyNestCore",
            resources: [
                // The bundled update notes (ui-10), read via Bundle.module in ReleaseNotesLoader.
                // `.process` copies it flat into the target's resource bundle, which is exactly
                // what bundle.url(forResource:withExtension:) expects. The signable .app gets it
                // for free because project.yml pulls CopyNestCore as a package product, so this
                // resource bundle travels in -- do NOT also list it in project.yml's app sources.
                .process("Resources/release-notes.json"),
                .process("Resources/copynest-gpl.txt"),
                .process("Resources/grdb-license.txt"),
                .process("Resources/keyboardshortcuts-license.txt")
            ],
            swiftSettings: features
        ),
        .target(
            name: "CopyNestUI",
            dependencies: [
                "CopyNestCore",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts")
            ],
            path: "Sources/CopyNestUI",
            swiftSettings: features
        ),
        .executableTarget(
            name: "CopyNestApp",
            dependencies: ["CopyNestCore", "CopyNestUI"],
            path: "Sources/CopyNestApp",
            exclude: ["Resources/Info.plist", "Resources/CopyNest.entitlements", "Resources/PrivacyInfo.xcprivacy"],
            resources: [
                .process("Resources/Assets.xcassets")
            ],
            swiftSettings: features
        ),
        // The interpreter belongs to the standalone XPC service. Only its unit tests link it here.
        .target(
            name: "CopyNestTransformRuntime",
            dependencies: ["CopyNestCore"],
            path: "Sources/CopyNestTransformService/Runtime"
        ),
        .testTarget(
            name: "CopyNestCoreTests",
            dependencies: ["CopyNestCore", "CopyNestTransformRuntime"],
            path: "Tests/CopyNestCoreTests",
            swiftSettings: features
        ),
        .testTarget(
            name: "CopyNestUITests",
            dependencies: ["CopyNestUI"],
            path: "Tests/CopyNestUITests",
            swiftSettings: features
        )
    ]
)
