// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import XCTest
import AppKit
import SwiftUI
@testable import CopyFrostCore
@testable import CopyFrostUI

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

    func testFileRowsShowTheAppAndSizeOnlyWhileOpen() {
        func view(_ availability: FileAvailability?, bytes: Int = 126_000_000, masked: Bool = false,
                  protected: Bool = false) -> HistoryRowView {
            let row = HistoryRow(id: UUID(), primaryType: .video, sourceBundleID: nil, sourceAppName: "Finder",
                                 capturedAt: Date(), expiresAt: nil, pinned: false, redacted: protected,
                                 byteSize: bytes, preview: "", labels: [], revision: UUID(),
                                 fileAvailability: availability, hasFileURL: availability == nil)
            return HistoryRowView(row: row, isSelected: false, isMasked: masked)
        }
        for availability in [FileAvailability.available, nil] {
            XCTAssertEqual(view(availability).visibleSource, "Finder")
            XCTAssertNotNil(view(availability).byteSizePretty)
            // A reference that could not be opened has no size to show.
            XCTAssertNil(view(availability, bytes: 0).byteSizePretty)
            for covered in [view(availability, masked: true), view(availability, protected: true)] {
                XCTAssertNil(covered.visibleSource)
                XCTAssertNil(covered.byteSizePretty)
            }
        }
        // A missing original still says where it came from. Its size is gone.
        for availability in [FileAvailability.inBin, .deleted, .unavailable] {
            let missing = view(availability)
            XCTAssertEqual(missing.visibleSource, "Finder")
            XCTAssertNil(missing.byteSizePretty)
            XCTAssertTrue(clipAccessibilityLabel(missing.row, masked: false).contains("Finder"))
            for covered in [view(availability, masked: true), view(availability, protected: true)] {
                XCTAssertNil(covered.visibleSource)
                XCTAssertFalse(clipAccessibilityLabel(covered.row, masked: covered.isMasked).contains("Finder"))
            }
        }
    }

    func testANarrowSelectedRowKeepsTheAppName() throws {
        func rendered(_ app: String) throws -> Data {
            let row = HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: app,
                                 capturedAt: Date(timeIntervalSinceNow: -3_700), expiresAt: nil, pinned: false,
                                 redacted: false, byteSize: 10, preview: "Synthetic", labels: [], revision: UUID())
            let view = HistoryRowView(row: row, isSelected: true, isMasked: false)
            return try XCTUnwrap(bitmap(view.frame(width: 240)).tiffRepresentation)
        }
        XCTAssertNotEqual(try rendered("Alpha Synthetic Studio Application"),
                          try rendered("Omega Synthetic Studio Application"))
    }

    func testASelectedProxyRowDropsTheAgeBeforeItCutsTheApp() throws {
        func rendered(_ app: String) throws -> Data {
            let row = HistoryRow(id: UUID(), primaryType: .video, sourceBundleID: nil, sourceAppName: app,
                                 capturedAt: Date(timeIntervalSinceNow: -30 * 86_400), expiresAt: nil,
                                 pinned: false, redacted: false, byteSize: 10, preview: "Synthetic", labels: [],
                                 revision: UUID(), isProxy: true, fileAvailability: .available, hasFileURL: true,
                                 referenceName: "Sample.mp4")
            let view = HistoryRowView(row: row, isSelected: true, isMasked: false)
            return try XCTUnwrap(bitmap(view.frame(width: 324)).tiffRepresentation)
        }
        XCTAssertNotEqual(try rendered("Finder"), try rendered("Findex"))
    }

    func testAPictureNamesTheTextFormatItAlsoHolds() {
        let formats = [ItemDetail.Format(uti: PasteboardUTI.png, byteSize: 1),
                       ItemDetail.Format(uti: PasteboardUTI.utf8PlainText, byteSize: 1)]
        XCTAssertEqual(PreviewInfoFormats.textNames(formats), ["Text"])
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

    private func typed(_ type: PrimaryType, protected: Bool = false, unreadable: Bool = false,
                       fileName: String? = nil) -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: nil, capturedAt: Date(),
                   expiresAt: nil, pinned: false, redacted: protected, byteSize: 4, preview: "Synthetic",
                   labels: [], unreadable: unreadable, fileName: fileName, quickNumber: 1)
    }

    private func leading(_ row: HistoryRow, _ indicator: TypeIndicator, masked: Bool = false,
                         thumbnails: Bool = true, menu: Bool = false) -> HistoryRowView {
        HistoryRowView(row: row, isSelected: false, isMasked: masked, typeIndicator: indicator,
                       thumbnails: thumbnails, isMenu: menu)
    }

    func testImageAndPDFRowsKeepTheirThumbnailBesideTheColorBar() {
        for row in [typed(.image), typed(.file, fileName: "Guide.pdf")] {
            let view = leading(row, .bar)
            XCTAssertEqual(view.typeBar, row.primaryType)
            XCTAssertEqual(view.typeTile, .thumbnail)
            XCTAssertNil(leading(row, .chip).typeBar)
            XCTAssertEqual(leading(row, .bar, thumbnails: false).typeTile, .none)
        }
        let data = typed(.data)
        XCTAssertEqual(leading(data, .bar).typeBar, .data)
        XCTAssertEqual(leading(data, .bar).typeTile, .none)
        XCTAssertEqual(leading(data, .chip).typeTile, .chip(.data))
        XCTAssertNil(leading(data, .none).typeBar)
        XCTAssertEqual(leading(data, .none).typeTile, .none)
    }

    func testProtectedAndHiddenRowsShowTheLockTileAndNoTypeColor() {
        for indicator in TypeIndicator.allCases {
            for view in [leading(typed(.link, protected: true), indicator),
                         leading(typed(.link), indicator, masked: true),
                         leading(typed(.image), indicator, masked: true)] {
                XCTAssertNil(view.typeBar)
                XCTAssertEqual(view.typeTile, .chip(.credential))
            }
            XCTAssertNil(leading(typed(.link, unreadable: true), indicator).typeBar)
            XCTAssertEqual(leading(typed(.link, unreadable: true), indicator).typeTile, .none)
            // The status menu keeps its chips and shows nothing for a covered record.
            let menu = leading(typed(.link), .chip, menu: true)
            XCTAssertNil(menu.typeBar)
            XCTAssertEqual(menu.typeTile, .chip(.link))
            XCTAssertEqual(leading(typed(.link), .chip, masked: true, menu: true).typeTile, .none)
        }
    }

    private func bitmap(_ view: some View) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view.background(Color.white).environment(\.colorScheme, .light))
        renderer.scale = 1
        return NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
    }

    private func isColored(_ image: NSBitmapImageRep, _ x: Int, _ y: Int) -> Bool {
        guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
        let parts = [color.redComponent, color.greenComponent, color.blueComponent]
        return parts.max()! - parts.min()! > 0.3
    }

    func testColorBarLeadsTheRowBeforeTheNumber() throws {
        let image = try bitmap(leading(typed(.data), .bar).frame(width: 360))
        let column = (0..<image.pixelsWide).first { x in (0..<image.pixelsHigh).contains { isColored(image, x, $0) } }
        XCTAssertLessThan(try XCTUnwrap(column), 13)
    }

    func testPeekSeparatorContinuesTheBlueLine() throws {
        let open = try bitmap(RowSeparator(continuesLine: true).frame(width: 40))
        XCTAssertEqual(open.pixelsHigh, 1)
        XCTAssertTrue(isColored(open, 1, 0))
        XCTAssertFalse(isColored(open, 10, 0))
        let closed = try bitmap(RowSeparator().frame(width: 40))
        XCTAssertFalse(isColored(closed, 1, 0))
    }
}
#endif
