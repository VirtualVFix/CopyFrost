// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest

final class CF1IdentityTests: XCTestCase {
    private var app: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CopyFrostApp")
    }

    private func appInfo() throws -> [String: Any] {
        let data = try Data(contentsOf: app.appendingPathComponent("Resources/Info.plist"))
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    func testAppKeepsExistingBundleIdentityAndEnglishDefault() throws {
        let info = try appInfo()
        XCTAssertEqual(info["CFBundleIdentifier"] as? String, "ai.copyfrost.CopyFrost")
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
        XCTAssertTrue(source.contains(#"appSupport.appendingPathComponent("CopyFrost", isDirectory: true)"#))
        XCTAssertTrue(source.contains(#"Self.databaseDirectory().appendingPathComponent("clipboard.sqlite")"#))

        let data = try Data(contentsOf: app.appendingPathComponent("Resources/CopyFrost.entitlements"))
        let rights = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(rights["keychain-access-groups"] as? [String], ["$(AppIdentifierPrefix)ai.copyfrost.CopyFrost"])
    }

    // An added network, cloud or other entitlement must fail here. Debug and Release sign with the same files.
    func testAppAndTransformServiceRequestExactlyTheseEntitlements() throws {
        let root = app.deletingLastPathComponent().deletingLastPathComponent()
        let appFile = "Sources/CopyFrostApp/Resources/CopyFrost.entitlements"
        let serviceFile = "Sources/CopyFrostTransformService/CopyFrostTransformService.entitlements"
        let expected = [
            appFile: ["com.apple.security.app-sandbox",
                      "com.apple.security.files.bookmarks.app-scope",
                      "com.apple.security.files.user-selected.read-write",
                      "keychain-access-groups"],
            serviceFile: ["com.apple.security.app-sandbox"]
        ]
        for (file, keys) in expected {
            let data = try Data(contentsOf: root.appendingPathComponent(file))
            let rights = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
            XCTAssertEqual(rights.keys.sorted(), keys, file)
            XCTAssertEqual(rights["com.apple.security.app-sandbox"] as? Bool, true, file)
        }
        // A second file for one configuration, or keys written in the project spec, would bypass the lists above.
        let project = try String(contentsOf: root.appendingPathComponent("project.yml"), encoding: .utf8)
        let lines = project.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        XCTAssertEqual(lines.filter { $0.hasPrefix("CODE_SIGN_ENTITLEMENTS") },
                       ["CODE_SIGN_ENTITLEMENTS: \(appFile)", "CODE_SIGN_ENTITLEMENTS: \(serviceFile)"])
        XCTAssertFalse(lines.contains { $0.hasPrefix("entitlements:") })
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
