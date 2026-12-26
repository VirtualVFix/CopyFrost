// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class CN81RowPreferencesTests: XCTestCase {
    func testMissingMoreUsesEachSurfacePresetAndKeepsOtherChoices() throws {
        let legacy = try JSONDecoder().decode(AppSettings.self, from: Data("""
        {"historyRowButtons":{"edit":true},"menuRowButtons":{"pin":false}}
        """.utf8))
        XCTAssertTrue(legacy.historyRowButtons[.edit])
        XCTAssertFalse(legacy.menuRowButtons[.pin])
        for settings in [AppSettings.default, legacy] {
            XCTAssertTrue(settings.menuRowButtons[.more])
            XCTAssertFalse(settings.historyRowButtons[.more])
        }
    }

    func testExplicitMoreChoicesSurviveRelaunchUntilRestore() throws {
        for enabled in [true, false] {
            let saved = Data("""
            {"historyRowButtons":{"more":\(enabled)},"menuRowButtons":{"more":\(!enabled)},"inlineActions":false}
            """.utf8)
            let decoded = try JSONDecoder().decode(AppSettings.self, from: saved)
            var restored = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(decoded))
            XCTAssertEqual(restored.historyRowButtons[.more], enabled)
            XCTAssertEqual(restored.menuRowButtons[.more], !enabled)

            restored.restoreRowButtons()
            XCTAssertFalse(restored.inlineActions)
            XCTAssertTrue(restored.menuRowButtons[.more])
            XCTAssertFalse(restored.historyRowButtons[.more])
        }
    }

    func testWrapFiltersIsOptInAndSurvivesLayoutAndDensityChanges() throws {
        func savedWrap(_ settings: AppSettings) throws -> Bool? {
            let data = try JSONEncoder().encode(settings)
            let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            return fields["wrapFilters"] as? Bool
        }

        let legacy = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(try savedWrap(legacy), false)
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"wrapFilters":true}"#.utf8))
        settings.quickStripMode = true
        settings.rowDensity = .compact
        let reopened = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertTrue(reopened.quickStripMode)
        XCTAssertEqual(reopened.rowDensity, .compact)
        XCTAssertEqual(try savedWrap(reopened), true)
    }
}
