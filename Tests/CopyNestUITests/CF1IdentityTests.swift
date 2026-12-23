// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest

final class CF1IdentityTests: XCTestCase {
    private var app: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CopyNestApp")
    }

    private func appInfo() throws -> [String: Any] {
        let data = try Data(contentsOf: app.appendingPathComponent("Resources/Info.plist"))
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    func testAppKeepsExistingBundleIdentityAndEnglishDefault() throws {
        let info = try appInfo()
        XCTAssertEqual(info["CFBundleIdentifier"] as? String, "ai.copynest.CopyNest")
        XCTAssertEqual(info["CFBundlePackageType"] as? String, "APPL")
        XCTAssertEqual(info["CFBundleDevelopmentRegion"] as? String, "en")
    }

    func testAppAndDisplayNamesUseCopyFrost() throws {
        let info = try appInfo()
        XCTAssertEqual(info["CFBundleName"] as? String, "CopyFrost")
        XCTAssertEqual(info["CFBundleDisplayName"] as? String, "CopyFrost")
    }

    func testClipboardPermissionNamesCopyFrostAndExplainsHistory() throws {
        let info = try appInfo()
        XCTAssertEqual(
            info["NSPasteboardUsageDescription"] as? String,
            "CopyFrost reads the clipboard to keep an encrypted history you can search and paste with ⌥⌘V."
        )
    }

    // The package tests cannot import the app executable's private startup and menu wiring.
    func testExistingHistoryAndKeychainLocationsStayIndependentOfProductName() throws {
        let source = try String(contentsOf: app.appendingPathComponent("AppDelegate.swift"), encoding: .utf8)
        XCTAssertTrue(source.contains(#"appSupport.appendingPathComponent("CopyNest", isDirectory: true)"#))
        XCTAssertTrue(source.contains(#"Self.databaseDirectory().appendingPathComponent("clipboard.sqlite")"#))

        let data = try Data(contentsOf: app.appendingPathComponent("Resources/CopyNest.entitlements"))
        let rights = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(rights["keychain-access-groups"] as? [String], ["$(AppIdentifierPrefix)ai.copynest.CopyNest"])
    }

    func testUnlockRefreshesMenuStateBeforeItsSinglePulse() throws {
        let source = try String(contentsOf: app.appendingPathComponent("AppDelegate.swift"), encoding: .utf8)
        let start = try XCTUnwrap(source.range(of: "onUnlock: {"))
        let end = try XCTUnwrap(source[start.upperBound...].range(of: "onIdleLock:"))
        let unlock = source[start.upperBound..<end.lowerBound]
        let refresh = try XCTUnwrap(unlock.range(of: "refreshMenuBarCount(afterUnlock: true)"))
        let pulse = try XCTUnwrap(unlock.range(of: "pulse(.unlock)"))
        XCTAssertLessThan(refresh.lowerBound, pulse.lowerBound)
        XCTAssertFalse(unlock[pulse.upperBound...].contains("pulse(.unlock)"))
    }
}
