// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import XCTest
@testable import CopyNestUI

final class ApprovedSettingsSectionTests: XCTestCase {
    func testTransformsAvailableAndReleaseContainsNoTelemetry() {
        let names = SettingsSection.allCases.map(\.title)
        XCTAssertFalse(names.contains("Sync"))
        XCTAssertTrue(names.contains("Transforms"))
        #if !DEBUG
        XCTAssertEqual(names, ["General", "View", "Capture", "Security", "Activity sets", "Filters",
                               "Transforms", "Keyboard", "Permissions", "Logs"])
        XCTAssertNil(SettingsSection(rawValue: "telemetry"))
        #endif
    }
}
#endif
