// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

// fix-21 H test 17 (panel rendering) + the NoticeKind-addition exhaustive-switch follow-ons (group 7):
// the `.unreadable` row-display state, and the two new kinds flowing through the UI switches
// (UserNotice.iconName, LogsViewModel.reconstruct). COMPILE-FAIL RED until green adds:
//
//   HistoryRow.unreadable: Bool           // storage-layer flag (default false)
//   RowDisplayText.unreadable             // rendered as a neutral caption ("Can't read this item")
//   maskedDisplay(...) => .unreadable when row.unreadable (before the empty-text branch)
//   UserNotice.iconName arms + LogsViewModel.reconstruct arms for .decryptFailure / .secureEnclaveFallback

#if canImport(SwiftUI)
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class UnreadableRowDisplayTests: XCTestCase {
    private func makeRow(
        preview: String = "",
        primaryType: PrimaryType = .text,
        redacted: Bool = false,
        unreadable: Bool = false
    ) -> HistoryRow {
        HistoryRow(
            id: UUID(),
            primaryType: primaryType,
            sourceBundleID: nil,
            sourceAppName: nil,
            capturedAt: Date(),
            expiresAt: nil,
            pinned: false,
            redacted: redacted,
            byteSize: preview.utf8.count,
            preview: preview,
            labels: [],
            unreadable: unreadable
        )
    }

    // MARK: - 17. an unreadable row shows the caption, not bullets and not a blank "(empty)".

    func testUnreadableRowDisplaysCaptionNotMaskAndNotBlank() {
        // An unreadable row: its own display state, never masked bullets (it is not a secret) and never
        // a blank "(empty)" (which would hide the failure).
        let unreadable = makeRow(unreadable: true)
        guard case .unreadable = maskedDisplay(for: unreadable, isMasked: false) else {
            return XCTFail("an unreadable row must render RowDisplayText.unreadable")
        }

        // A masked (credential) row still renders bullets, not the unreadable caption.
        let credential = makeRow(primaryType: .credential)
        guard case .masked = maskedDisplay(for: credential, isMasked: false) else {
            return XCTFail("a credential row still renders masked bullets")
        }

        // A normal empty-text row stays blank "(empty)" — a genuine empty copy is not "unreadable".
        XCTAssertEqual(maskedDisplay(for: makeRow(preview: ""), isMasked: false), .text("(empty)"),
                       "an empty non-broken row is not falsely labeled unreadable")
    }

    // MARK: - group 7. the two new kinds carry a UserNoticeView icon (arm coverage).

    func testNewKindsHaveIcons() {
        XCTAssertFalse(UserNotice.decryptFailure(count: 1).iconName.isEmpty,
                       "decryptFailure needs a UserNoticeView icon arm")
        XCTAssertFalse(UserNotice.secureEnclaveFallback().iconName.isEmpty,
                       "secureEnclaveFallback needs a UserNoticeView icon arm")
    }

}
#endif
