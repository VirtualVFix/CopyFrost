// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest
import CopyFrostCore

final class CFPreferenceTests: XCTestCase {
    func testMenuSymbolOrderTitlesAndSettingsReset() throws {
        XCTAssertEqual(MenuIconPreset.allCases.map(\.rawValue), ["fox", "paws", "clipboard"])
        XCTAssertEqual(MenuIconPreset.allCases.map(\.title), ["Fox", "Paws", "Clipboard"])
        XCTAssertEqual(AppSettings.default.menuIconPreset, .fox)

        let suite = "test.copyfrost.reset.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        var settings = AppSettings.default
        for choice in [MenuIconPreset.paws, .clipboard] {
            let previous = settings
            settings.menuIconPreset = choice
            XCTAssertEqual(settings.changeMessages(since: previous), ["Setting changed: Menu bar icon set changed"])
            store.save(settings)
            XCTAssertEqual(store.load().menuIconPreset, choice)
        }
        store.save(.default)
        let restored = store.load()
        XCTAssertEqual(restored.menuIconPreset, .fox)
        XCTAssertEqual(restored.changeMessages(since: settings), ["Setting changed: Menu bar icon set changed"])
        XCTAssertTrue(restored.changeMessages(since: .default).isEmpty)
    }

    func testInvalidSymbolReportsOnlyItsFieldAndPreservesAnimationAndProtection() throws {
        let suite = "test.copyfrost.fallback.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        var expected = AppSettings.default
        expected.captureAnimationCategories = [.text, .link]
        expected.requireTouchIDOnOpen = true
        expected.setupState = .pending
        let data = try JSONEncoder().encode(expected)
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for invalid in ["future", 7, NSNull()] as [Any] {
            fields["menuIconPreset"] = invalid
            defaults.set(try JSONSerialization.data(withJSONObject: fields), forKey: "ai.copyfrost.settings.v1")
            let result = store.loadReporting()
            XCTAssertEqual(result.report.fields, ["menuIconPreset"])
            XCTAssertFalse(result.report.hasSecurityRelevantFallback)
            XCTAssertTrue(result.settings == expected)
        }
    }

    func testMenuSymbolSurvivesSettingsStoreReloadAlongsideDisabledAnimation() throws {
        let suite = "test.copyfrost.preferences.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let key = "ai.copyfrost.settings.v1"
        let input = #"{"menuIconPreset":"paws","captureAnimationEnabled":true,"setupState":"skipped"}"#
        defaults.set(Data(input.utf8), forKey: key)

        let store = SettingsStore(defaults: defaults)
        let loaded = store.loadReporting()
        XCTAssertTrue(loaded.report.isEmpty)
        var settings = loaded.settings
        settings.captureAnimationEnabled = false
        store.save(settings)
        let reopened = SettingsStore(defaults: defaults).load()
        XCTAssertFalse(reopened.captureAnimationEnabled)
        XCTAssertEqual(reopened.setupState, .skipped)
        let data = try JSONEncoder().encode(reopened)
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(fields["menuIconPreset"] as? String, "paws")
    }

    func testMissingAndUnknownMenuSymbolsDefaultToFoxWithoutResettingAppearance() throws {
        for input in [#"{"iconAppearance":"dark"}"#, #"{"iconAppearance":"dark","menuIconPreset":"future"}"#] {
            let settings = try JSONDecoder().decode(AppSettings.self, from: Data(input.utf8))
            XCTAssertEqual(settings.iconAppearance, .dark)
            let data = try JSONEncoder().encode(settings)
            let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(fields["menuIconPreset"] as? String, "fox", input)
        }
    }
}
