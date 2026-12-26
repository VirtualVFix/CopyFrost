// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import XCTest
@testable import CopyFrostUI

final class ApprovedSettingsSectionTests: XCTestCase {
    func testTransformsAvailableAndReleaseContainsNoTelemetry() {
        let names = SettingsSection.allCases.map(\.title)
        XCTAssertFalse(names.contains("Sync"))
        XCTAssertTrue(names.contains("Transforms"))
        var expected = ["General", "View", "Activity sets", "Filters", "Transforms", "Capture",
                        "Clean Up History", "Security", "Keyboard", "Permissions"]
        XCTAssertNil(SettingsSection(rawValue: "telemetry"))
        XCTAssertNil(SettingsSection(rawValue: "logs"))
        XCTAssertEqual(names, expected)
    }
}
#endif
