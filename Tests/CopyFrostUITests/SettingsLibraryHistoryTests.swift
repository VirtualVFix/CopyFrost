// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI
import XCTest
@testable import CopyFrostUI

extension SettingsHeadingTests {
    func testLibraryHistoryFallbackAndBlockedSettings() throws {
        var opens = 0
        for section in [SettingsSection.filters, .transforms] {
            for blocked in [false, true] {
                let view = SettingsView(settings: .constant(.default), onOpenHistory: { opens += 1 },
                                        contentBlocked: blocked)
                let pane = view.libraryPane(for: section)
                if blocked {
                    XCTAssertNil(pane)
                } else {
                    let library = try XCTUnwrap(pane)
                    XCTAssertEqual(library.mode, section == .filters ? .filters : .transforms)
                    XCTAssertNil(library.onPreviewTransforms)
                    let before = opens
                    try XCTUnwrap(library.onOpenHistory)()
                    XCTAssertEqual(opens, before + 1)
                }
            }
        }
        XCTAssertEqual(opens, 2)
    }
}
#endif
