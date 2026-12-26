// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest
@testable import CopyFrostCore

final class PaperNestSettingsTests: XCTestCase {
    private func roundTrip(_ input: [String: Any]) throws -> [String: Any] {
        let stored = try JSONSerialization.data(withJSONObject: input)
        let settings = try JSONDecoder().decode(AppSettings.self, from: stored)
        let encoded = try JSONEncoder().encode(settings)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
    }

    func testUpgradesKeepExistingChoicesAndDoNotRelaunchSetup() throws {
        let record = try roundTrip(["maxItems": 47, "quickStripMode": true])
        XCTAssertEqual(record["maxItems"] as? Int, 47)
        XCTAssertEqual(record["quickStripMode"] as? Bool, true)
        XCTAssertEqual(record["appAppearance"] as? String, "system")
        XCTAssertEqual(record["setupState"] as? String, "finished")
        XCTAssertEqual(record["allowMultipleFilterMatches"] as? Bool, true)
        XCTAssertEqual(record["captureMediaEnabled"] as? Bool, true)
    }

    func testAppearanceAndCaptureMasterStayIndependentOfSourceFlags() throws {
        let newValues: [String: Any] = ["appAppearance": "dark", "captureMediaEnabled": false,
            "captureAudio": true, "captureVideo": false, "captureClipboardImages": false,
            "allowMultipleFilterMatches": false, "setupState": "skipped"]
        let record = try roundTrip(newValues)
        XCTAssertEqual(record["captureAudio"] as? Bool, true)
        XCTAssertEqual(record["captureVideo"] as? Bool, false)
        XCTAssertEqual(record["appAppearance"] as? String, "dark")
        XCTAssertEqual(record["captureMediaEnabled"] as? Bool, false)
        XCTAssertEqual(record["allowMultipleFilterMatches"] as? Bool, false)
        XCTAssertEqual(record["setupState"] as? String, "skipped")
    }

    func testUnknownAppearanceFallsBackWithoutResettingTheUserSelection() throws {
        let record = try roundTrip(["appAppearance": "other", "maxItems": 55, "wrapFilters": true])
        XCTAssertEqual(record["maxItems"] as? Int, 55)
        XCTAssertEqual(record["appAppearance"] as? String, "system")
        XCTAssertEqual(record["wrapFilters"] as? Bool, true)
    }
}
