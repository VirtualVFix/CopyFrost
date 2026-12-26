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

}
#endif
