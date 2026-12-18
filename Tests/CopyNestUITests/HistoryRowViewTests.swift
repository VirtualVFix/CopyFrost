// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import XCTest
@testable import CopyNestCore
@testable import CopyNestUI

/// fix-09 #2: the reveal eye and the Move-to-Secure button must occupy the SAME leading
/// slot (mutually exclusive), so the cluster never grows or shifts as a row's secret shape
/// changes. `inlineActionOrder` is the pure ordering `inlineActionCluster` renders from,
/// pulled out so the "no position jump" contract is unit-tested without a view inspector.
@MainActor
final class HistoryRowViewTests: XCTestCase {
    func testProtectedAndRecordingMaskedRowsOmitSizeAndNamesAcrossSurfaces() {
        for protected in [false, true] {
            let row = HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil,
                                 sourceAppName: "Synthetic source", capturedAt: Date(), expiresAt: nil,
                                 pinned: true, redacted: protected, byteSize: 4237, preview: "Synthetic preview",
                                 labels: [], fileName: "Synthetic filename")
            let detail = ItemDetail(id: row.id, body: .text(row.preview), formats: [],
                                    sourceAppName: row.sourceAppName, sourceBundleID: nil,
                                    capturedAt: row.capturedAt, expiresAt: nil, byteSize: row.byteSize)
            for masked in [false, true] {
                let view = HistoryRowView(row: row, isSelected: true, isMasked: masked)
                let pane = DetailPaneView(detail: detail, row: row, isMaskedForRecording: masked)
                let label = clipAccessibilityLabel(row, masked: masked, number: 2)
                XCTAssertEqual(view.byteSizePretty == nil, masked || protected)
                XCTAssertEqual(view.visibleSource == nil, masked || protected)
                XCTAssertEqual(pane.hidesMetadata, masked || protected)
                XCTAssertEqual(pane.allowsTextSelection, !masked && !protected)
                XCTAssertEqual(label.contains("Synthetic"), !masked && !protected)
                XCTAssertFalse(label.contains("4237"))
                XCTAssertTrue(label.contains("Pinned"))
            }
        }
    }

    func testRevealedTextCannotBeCopiedThroughNativeSelectionInPaneOrPeek() {
        let row = HistoryRow(id: UUID(), primaryType: .credential, sourceBundleID: nil,
                             sourceAppName: nil, capturedAt: Date(), expiresAt: nil,
                             pinned: false, redacted: true, byteSize: 10, preview: "", labels: [])
        let detail = ItemDetail(id: row.id, body: .masked, formats: [], sourceAppName: nil,
                                sourceBundleID: nil, capturedAt: row.capturedAt, expiresAt: nil, byteSize: 10)
        for fixedWidth in [true, false] {
            let pane = DetailPaneView(detail: detail, row: row, isMaskedForRecording: false,
                                      fixedPaneWidth: fixedWidth, revealedText: "test value")
            XCTAssertFalse(pane.allowsTextSelection)
        }
    }

    func testSecretShapedRowLeadsWithReveal() {
        let order = HistoryRowView.inlineActionOrder(isSecretShaped: true, revealed: false, pinned: false)
        XCTAssertEqual(order, [.reveal(revealed: false), .paste, .pin(pinned: false), .delete])
    }

    func testPlainRowLeadsWithMoveToSecureInTheSameSlot() {
        let order = HistoryRowView.inlineActionOrder(isSecretShaped: false, revealed: false, pinned: false)
        XCTAssertEqual(order, [.moveToSecure, .paste, .pin(pinned: false), .delete])
    }

    func testLeadingSlotIsMutuallyExclusive() {
        let secretOrder = HistoryRowView.inlineActionOrder(isSecretShaped: true, revealed: false, pinned: false)
        let plainOrder = HistoryRowView.inlineActionOrder(isSecretShaped: false, revealed: false, pinned: false)
        XCTAssertEqual(secretOrder.count, plainOrder.count, "both shapes render the same number of actions")
        XCTAssertEqual(secretOrder.first, .reveal(revealed: false))
        XCTAssertEqual(plainOrder.first, .moveToSecure)
        XCTAssertNotEqual(secretOrder.first, plainOrder.first, "the leading slot never shows both at once")
    }

    func testRevealedRowShowsHideInTheSameSlot() {
        let order = HistoryRowView.inlineActionOrder(isSecretShaped: true, revealed: true, pinned: false)
        XCTAssertEqual(order.first, .reveal(revealed: true))
    }

    func testPastePinDeleteOrderIsFixedRegardlessOfSecretShape() {
        for isSecretShaped in [true, false] {
            let order = HistoryRowView.inlineActionOrder(isSecretShaped: isSecretShaped, revealed: false, pinned: true)
            XCTAssertEqual(Array(order.dropFirst()), [.paste, .pin(pinned: true), .delete],
                           "Paste, Pin, Delete always follow the leading slot, in that order")
        }
    }
}
#endif
