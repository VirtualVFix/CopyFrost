// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class LayoutHistorySettingsTests: XCTestCase {
    func testInvalidButtonValuesReportOnlyTheirSurfaceAndPreserveValidChoices() throws {
        let decoder = JSONDecoder()
        let report = SettingsFallbackBox()
        decoder.userInfo[SettingsCodingUserInfo.fallbackReportKey] = report
        let clean = Data(#"{"historyRowButtons":{"delete":false,"future":"unknown"}}"#.utf8)
        let legacy = try decoder.decode(AppSettings.self, from: clean)
        XCTAssertFalse(legacy.historyRowButtons[.delete])
        XCTAssertTrue(report.fields.isEmpty)

        let corrupt = Data("""
        {"historyRowButtons":{"pin":false,"edit":null,"delete":"invalid"},
         "menuRowButtons":{"transform":0,"location":false}}
        """.utf8)
        let settings = try decoder.decode(AppSettings.self, from: corrupt)
        XCTAssertEqual(report.fields, ["historyRowButtons", "menuRowButtons"])
        XCTAssertFalse(settings.historyRowButtons[.pin])
        XCTAssertFalse(settings.historyRowButtons[.edit])
        XCTAssertTrue(settings.historyRowButtons[.delete])
        XCTAssertTrue(settings.menuRowButtons[.transform])
        XCTAssertFalse(settings.menuRowButtons[.location])
    }

    func testMissingAndInvalidChoicesUseTheirSurfaceDefaults() throws {
        let legacy = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        let data = Data("""
        {"historyRowButtons":12,"menuRowButtons":{"pin":false,"edit":"invalid","future":false},"maskRecords":true}
        """.utf8)
        let recovered = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertTrue(recovered.maskRecords)
        XCTAssertEqual(RowButton.allCases.count, 9)
        for button in RowButton.allCases {
            XCTAssertEqual(legacy.historyRowButtons[button], button != .edit && button != .transform && button != .more)
            XCTAssertEqual(legacy.menuRowButtons[button], button != .edit)
            XCTAssertEqual(recovered.historyRowButtons[button], legacy.historyRowButtons[button])
            XCTAssertEqual(recovered.menuRowButtons[button], button != .pin && button != .edit)
        }
        XCTAssertEqual(legacy.historyRowButtons, AppSettings.default.historyRowButtons)
        XCTAssertEqual(legacy.menuRowButtons, AppSettings.default.menuRowButtons)
    }

    func testExplicitOptInsAndLegacyInlineMasterSurviveRoundTrip() throws {
        let data = Data("""
        {"inlineActions":false,"historyRowButtons":{"edit":true,"transform":true},
         "menuRowButtons":{"edit":true,"transform":false}}
        """.utf8)
        var settings = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertFalse(settings.inlineActions)
        XCTAssertTrue(settings.historyRowButtons[.edit])
        XCTAssertTrue(settings.historyRowButtons[.transform])
        XCTAssertTrue(settings.menuRowButtons[.edit])
        XCTAssertFalse(settings.menuRowButtons[.transform])
        XCTAssertTrue(settings.menuRowButtons[.location])
        let saved = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: saved), settings)
        settings.restoreRowButtons()
        XCTAssertFalse(settings.inlineActions)
        XCTAssertEqual(settings.historyRowButtons, .history)
        XCTAssertEqual(settings.menuRowButtons, .menu)
    }

    func testAllHiddenRoundTripsAndRestoreUsesDistinctDefaults() throws {
        var settings = AppSettings.default
        for button in RowButton.allCases {
            settings.historyRowButtons[button] = false
            XCTAssertEqual(settings.menuRowButtons[button], button != .edit)
            settings.menuRowButtons[button] = false
        }
        let saved = try JSONEncoder().encode(settings)
        var restored = try JSONDecoder().decode(AppSettings.self, from: saved)
        for button in RowButton.allCases {
            XCTAssertFalse(restored.historyRowButtons[button])
            XCTAssertFalse(restored.menuRowButtons[button])
        }
        restored.restoreRowButtons()
        XCTAssertEqual(restored, .default)
    }

    func testIndependentRowChoicesSurviveSettingsRoundTrip() throws {
        let data = Data("""
        {"inlineActions":false,"historyRowButtons":{"delete":false},"menuRowButtons":{"pin":false}}
        """.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: data)
        let saved = try JSONEncoder().encode(settings)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        XCTAssertEqual(object["inlineActions"] as? Bool, false)
        XCTAssertEqual((object["historyRowButtons"] as? [String: Bool])?["delete"], false)
        XCTAssertEqual((object["menuRowButtons"] as? [String: Bool])?["pin"], false)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: saved), settings)
    }
}
