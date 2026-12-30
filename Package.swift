// swift-tools-version: 6.0
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import PackageDescription

let package = Package(
    name: "CopyFrost",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "CopyFrostCore", targets: ["CopyFrostCore"]),
        .library(name: "CopyFrostUI", targets: ["CopyFrostUI"]),
        .executable(name: "CopyFrostApp", targets: ["CopyFrostApp"])
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts.git", from: "2.0.0")
    ],
    targets: [
        .target(
            name: "CopyFrostCore",
            dependencies: [
                .product(name: "GRDB", package: "GRDB.swift")
            ],
            path: "Sources/CopyFrostCore",
            resources: [
                // The bundled update notes (ui-10), read via Bundle.module in ReleaseNotesLoader.
                // `.process` copies it flat into the target's resource bundle, which is exactly
                // what bundle.url(forResource:withExtension:) expects. The signable .app gets it
                // for free because project.yml pulls CopyFrostCore as a package product, so this
                // resource bundle travels in -- do NOT also list it in project.yml's app sources.
                .process("Resources/release-notes.json"),
                .process("Resources/copyfrost-gpl.txt"),
                .process("Resources/grdb-license.txt"),
                .process("Resources/keyboardshortcuts-license.txt")
            ]
        ),
        .target(
            name: "CopyFrostUI",
            dependencies: [
                "CopyFrostCore",
                .product(name: "KeyboardShortcuts", package: "KeyboardShortcuts")
            ],
            path: "Sources/CopyFrostUI"
        ),
        .executableTarget(
            name: "CopyFrostApp",
            dependencies: ["CopyFrostCore", "CopyFrostUI"],
            path: "Sources/CopyFrostApp",
            exclude: ["Resources/Info.plist", "Resources/CopyFrost.entitlements", "Resources/PrivacyInfo.xcprivacy",
                      "Resources/InfoPlist.xcstrings"],
            resources: [
                .process("Resources/Assets.xcassets"),
                // All translations. Only Xcode compiles it, so `swift run` and the package tests show English.
                .process("Resources/Localizable.xcstrings")
            ]
        ),
        // The interpreter belongs to the standalone XPC service. Only its unit tests link it here.
        .target(
            name: "CopyFrostTransformRuntime",
            dependencies: ["CopyFrostCore"],
            path: "Sources/CopyFrostTransformService/Runtime"
        ),
        .testTarget(
            name: "CopyFrostCoreTests",
            dependencies: ["CopyFrostCore", "CopyFrostTransformRuntime"],
            path: "Tests/CopyFrostCoreTests"
        ),
        .testTarget(
            name: "CopyFrostUITests",
            dependencies: ["CopyFrostUI", "CopyFrostTransformRuntime"],
            path: "Tests/CopyFrostUITests"
        )
    ]
)
