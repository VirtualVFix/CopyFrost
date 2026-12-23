// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest
@testable import CopyNestCore
@testable import CopyNestUI

final class CopyFrostAcceptanceTests: XCTestCase {
    private var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }

    private func info() throws -> [String: Any] {
        let path = root.appendingPathComponent("Sources/CopyNestApp/Resources/Info.plist")
        let data = try Data(contentsOf: path)
        return try XCTUnwrap(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    func testBundleIdentityAndSevenStepsStayStable() throws {
        XCTAssertEqual(try info()["CFBundleIdentifier"] as? String, "ai.copynest.CopyNest")
        XCTAssertEqual(SetupStep.allCases.count, 7)
        XCTAssertEqual(MenuBarController.Activity.allCases.count, 11)
    }

    func testVisibleNameAndClipboardPurposeAgree() throws {
        let values = try info()
        XCTAssertEqual(values["CFBundleDisplayName"] as? String, "CopyFrost")
        XCTAssertEqual(values["CFBundleName"] as? String, "CopyFrost")
        let purpose = try XCTUnwrap(values["NSPasteboardUsageDescription"] as? String)
        XCTAssertTrue(purpose.contains("CopyFrost"))
        XCTAssertFalse(purpose.contains("CopyNest"))
        XCTAssertEqual(SetupStep.activities.heading, "What do you use CopyFrost for?")
    }

    func testSelectedArtworkHasBothAppearances() throws {
        let catalog = root.appendingPathComponent("Sources/CopyNestApp/Resources/Assets.xcassets")
        for name in ["IceFoldLight", "IceFoldDark", "PaperFoxLight", "PaperFoxDark"] {
            let path = catalog.appendingPathComponent(name + ".imageset/Contents.json")
            XCTAssertTrue(FileManager.default.fileExists(atPath: path.path), name)
        }
    }

    func testDefaultAndFutureMenuChoicesRetainUnrelatedSettings() throws {
        let encoded = try JSONEncoder().encode(AppSettings.default)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertEqual(object["menuIconPreset"] as? String, "fox")
        for (incoming, expected) in [(nil as String?, "fox"), ("future", "fox"), ("paws", "paws"), ("clipboard", "clipboard")] {
            object["menuIconPreset"] = incoming
            object["captureAnimationEnabled"] = false
            let data = try JSONSerialization.data(withJSONObject: object)
            let restored = try JSONDecoder().decode(AppSettings.self, from: data)
            XCTAssertFalse(restored.captureAnimationEnabled)
            let roundTrip = try JSONEncoder().encode(restored)
            let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: roundTrip) as? [String: Any])
            XCTAssertEqual(saved["menuIconPreset"] as? String, expected)
        }
    }
}
