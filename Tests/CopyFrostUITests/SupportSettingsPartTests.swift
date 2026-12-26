// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import XCTest
@testable import CopyFrostUI

@MainActor
final class SupportSettingsPartTests: XCTestCase {
    func testEachPermissionsPartPublishesOnlyItsOwnSearchAnchors() {
        let headings = ["Managed by macOS", "Save to File", "Managed by CopyFrost", "App protections"]
        for (part, expected) in [("macos", ["Managed by macOS", "Save to File"]),
                                 ("app", ["Managed by CopyFrost"]), ("protection", ["App protections"])] {
            let pane = standalonePermissions().environment(\.settingsPart, part)
            XCTAssertEqual(headings.compactMap { permissionHeading($0, in: pane) }, expected, part)
        }
    }

    #if DEBUG && COPYFROST_TELEMETRY
    func testFeatureFilterKeepsTotalsAndZeroCountsSeparate() {
        let summary = UsageBreakdown(["paste": 2, "menu": 4, "strip": 0])
        XCTAssertEqual(summary.total, 6)
        XCTAssertEqual(summary.top, "menu")
        XCTAssertEqual(summary.keys(for: .used), ["menu", "paste"])
        XCTAssertEqual(summary.keys(for: .unused), ["strip"])
        XCTAssertEqual(summary.filterTitle(.all), "All 3")
        XCTAssertEqual(summary.filterTitle(.used), "Used 2")
        XCTAssertEqual(summary.filterTitle(.unused), "Unused 1")
        XCTAssertEqual(summary.copyUnit, "copies")
        XCTAssertEqual(UsageBreakdown(["text": 1]).copyUnit, "copy")
        let empty = UsageBreakdown(["text": 0, "link": 0])
        XCTAssertNil(empty.top)
        XCTAssertEqual(empty.keys(for: .used), [])
        XCTAssertEqual(empty.keys(for: .unused), ["link", "text"])
    }
    #endif
}
#endif
