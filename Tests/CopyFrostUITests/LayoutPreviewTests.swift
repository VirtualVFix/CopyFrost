// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class LayoutPreviewTests: XCTestCase {
    private func size(_ view: some View) -> CGSize {
        NSHostingView(rootView: view.fixedSize()).fittingSize
    }

    private func row(protected: Bool = false, availability: FileAvailability? = nil) -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: availability == nil ? .text : .file,
                   sourceBundleID: nil, sourceAppName: "Synthetic source", capturedAt: .distantPast,
                   expiresAt: .distantFuture, pinned: false, redacted: protected,
                   byteSize: 12345, preview: "Synthetic sample", labels: [], charCount: 1234,
                   hasPlainText: true, revision: UUID(), fileAvailability: availability,
                   secretOrigin: protected ? .manual : nil)
    }

    func testModePickerHasTheDesignSizeInReaderAndEditor() {
        let info = Button(action: {}) { Image(systemName: "info.circle") }.buttonStyle(ReviewIconStyle())
        XCTAssertEqual(size(info), CGSize(width: 26, height: 26))
        for selected in [true, false] {
            XCTAssertEqual(size(PreviewModePicker(title: "Markdown", preview: .constant(selected))),
                           CGSize(width: 120, height: 27))
            XCTAssertEqual(size(PreviewModePicker(title: "Editor mode", preview: .constant(selected), segmentWidth: 55)),
                           CGSize(width: 114, height: 27))
        }
    }

    func testProxyActionSetsMetadataRowHeight() {
        for status in [FileAvailability.available, .inBin, .deleted, .unavailable] {
            let metadata = PreviewMetadata(row: row(availability: status), summary: nil, media: true, openProxy: {})
            XCTAssertEqual(size(metadata).height, 26)
        }
    }

    func testProtectedDetailStaysPrivateEvenAfterReveal() {
        func pane(_ row: HistoryRow, masked: Bool = false, revealed: String? = nil) -> DetailPaneView {
            let detail = ItemDetail(id: row.id, body: .text("Synthetic sample"), formats: [],
                                    sourceAppName: row.sourceAppName, sourceBundleID: nil,
                                    capturedAt: row.capturedAt, expiresAt: nil, byteSize: row.byteSize)
            return DetailPaneView(detail: detail, row: row, isMaskedForRecording: masked, revealedText: revealed)
        }
        XCTAssertFalse(pane(row()).hidesMetadata)
        XCTAssertTrue(pane(row(), masked: true).hidesMetadata)
        let secret = row(protected: true)
        XCTAssertTrue(pane(secret).hidesMetadata)
        XCTAssertTrue(pane(secret, revealed: "Synthetic sample").hidesMetadata)
        XCTAssertFalse(pane(secret, revealed: "Synthetic sample").allowsTextSelection)
    }
}

extension LayoutPreviewTests {
    func testMoreFocusTransferAndDismissalCannotLeaveStaleOwnership() {
        let controller = PreviewController()
        let header = UUID(), footer = UUID()
        XCTAssertFalse(controller.moreButtonFocused)
        controller.setMoreButtonFocus(true, owner: header)
        controller.setMoreButtonFocus(true, owner: footer)
        controller.setMoreButtonFocus(false, owner: header)
        XCTAssertTrue(controller.moreButtonFocused)
        controller.setMoreButtonFocus(false, owner: footer)
        XCTAssertFalse(controller.moreButtonFocused)
        controller.setMoreButtonFocus(true, owner: header)
        controller.dismiss()
        XCTAssertFalse(controller.moreButtonFocused)
    }

    func testMoreHandlesOnlyUnmodifiedActivationKeys() {
        for key in [KeyEquivalent.return, .space, .rightArrow] {
            XCTAssertTrue(PreviewMoreButton.accepts(key, modifiers: []))
            XCTAssertFalse(PreviewMoreButton.accepts(key, modifiers: .command))
            XCTAssertFalse(PreviewMoreButton.accepts(key, modifiers: .option))
        }
        XCTAssertFalse(PreviewMoreButton.accepts(.leftArrow, modifiers: []))
        XCTAssertFalse(PreviewMoreButton.accepts(.escape, modifiers: []))
    }

    func testProtectedRevealRequiresPlainTextButRecordingCanRevealOrdinaryMedia() {
        func image(protected: Bool) -> HistoryRow {
            HistoryRow(id: UUID(), primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                       capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: protected,
                       byteSize: 0, preview: "", labels: [], hasPlainText: false, revision: UUID())
        }
        XCTAssertFalse(image(protected: true).canRevealInPreview)
        XCTAssertTrue(image(protected: false).canRevealInPreview)
        XCTAssertTrue(row(protected: true).canRevealInPreview)
        XCTAssertFalse(row(protected: true, availability: .deleted).canRevealInPreview)
    }

    func testActionSurfacesHoldTheirSizeAndWrapWholeButtons() {
        let controller = PreviewController()
        let more = PreviewMoreButton(header: false, controller: controller) { _, _ in }
        XCTAssertEqual(size(more), CGSize(width: 76, height: 28))
        let header = PreviewMoreButton(header: true, controller: controller) { _, _ in }
        XCTAssertEqual(size(header), CGSize(width: 26, height: 26))
        let page = Button(action: {}) { Image(systemName: "chevron.right") }
            .buttonStyle(ReviewIconStyle(size: 23, height: 22))
        XCTAssertEqual(size(page), CGSize(width: 23, height: 22))
        for verb in ["Copy", "Paste"] {
            let primary = Button(verb, action: {}).buttonStyle(ReviewButtonStyle.previewDelivery)
            let plain = Button(verb + " as text", action: {}).buttonStyle(ReviewButtonStyle.previewPlain)
            let transform = Menu("Transform") { Button("Trim", action: {}) }
                .menuStyle(.button).menuIndicator(.hidden).buttonStyle(ReviewButtonStyle.previewTransform).fixedSize()
            XCTAssertEqual(size(primary), CGSize(width: 80, height: 28))
            XCTAssertEqual(size(plain), CGSize(width: 104, height: 28))
            XCTAssertEqual(size(transform), CGSize(width: 120, height: 28))
            let bar = PreviewActionLayout {
                primary
                plain
                transform
                more
            }
            XCTAssertEqual(size(bar.frame(width: 401)).height, 28)
            XCTAssertEqual(size(bar.frame(width: 400)).height, 63)
            XCTAssertEqual(size(bar.frame(width: 273)).height, 63)
        }
    }

    func testProxyButtonSize() {
        XCTAssertEqual(size(PreviewProxyButton(action: {})), CGSize(width: 77, height: 26))
    }

    func testProtectedInfoIsLimitedToOriginAndRetentionAndNeverShownDuringMasking() {
        let secret = row(protected: true)
        XCTAssertEqual(PreviewInfoAccess(row: row(), recording: false, revealed: false), .ordinary)
        for revealed in [false, true] {
            XCTAssertEqual(PreviewInfoAccess(row: secret, recording: false, revealed: revealed),
                           .protectedItem(origin: "Marked by you", pinned: false, expiresAt: .distantFuture))
            XCTAssertEqual(PreviewInfoAccess(row: secret, recording: true, revealed: revealed), .hidden)
        }
    }

    func testMoreKeepsEligibleEditAndInfoWithoutExpandingCoveredActions() {
        func items(_ row: HistoryRow, locked: Bool = false, masked: Bool = false, revealed: Bool = false,
                   canEdit: Bool = true, file: Bool = false) -> [RowMenuEntry] {
            PreviewMoreMenu.sections(row: row, locked: locked, recording: masked, revealed: revealed,
                                     transforms: [.builtin(.trimWhitespace)], canEdit: canEdit,
                                     file: file, customExpiration: true).flatMap { $0 }
        }
        let ordinary = items(row())
        XCTAssertTrue(items(row(), locked: true).isEmpty)
        XCTAssertEqual(ordinary.filter { $0.action == .editItem }.count, 1)
        XCTAssertEqual(ordinary.filter { $0.action == .showDetails }.count, 1)
        XCTAssertTrue(ordinary.contains { $0.id == "transform" })
        XCTAssertFalse(items(row(), canEdit: false).contains { $0.action == .editItem })
        XCTAssertTrue(items(row(availability: .available), file: true).contains { $0.title == "Edit file" })

        let secret = row(protected: true)
        let hidden = items(secret)
        XCTAssertTrue(hidden.contains { $0.action == .showDetails })
        XCTAssertTrue(hidden.contains { $0.action == .copyWithoutPasting })
        XCTAssertFalse(hidden.contains { $0.action == .editItem || $0.id == "transform" })
        for revealed in [false, true] {
            let masked = items(secret, masked: true, revealed: revealed)
            XCTAssertEqual(masked.map(\.id), ["pin", "ttl", "delete"])
            XCTAssertFalse(masked.contains { $0.action == .copyWithoutPasting })
            XCTAssertFalse(masked.flatMap(\.submenu).contains(where: \.isCustomExpiration))
        }
    }
}

extension LayoutPreviewTests {
    func testStripStatusUsesTheUsualEnglishWordsAndStaysHiddenWhileMasked() {
        for (status, word): (FileAvailability, String) in [(.inBin, "In Bin"), (.unavailable, "Unavailable")] {
            let proxy = row(availability: status)
            XCTAssertEqual(proxy.proxyLabel(masked: false), word)
            XCTAssertEqual(proxy.proxyLabel(masked: false, strip: true), word)
            XCTAssertNil(proxy.proxyLabel(masked: true, strip: true))
        }
        XCTAssertEqual(row(availability: .deleted).proxyLabel(masked: false, strip: true), "Deleted")
        XCTAssertNil(row(protected: true, availability: .inBin).proxyLabel(masked: false, strip: true))
    }

    func testProtectedRowDoesNotGrowWhenItIsNarrow() {
        for origin in [SecretOrigin.manual, .automatic] {
            let secret = HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil,
                                    sourceAppName: "Synthetic source", capturedAt: Date(),
                                    expiresAt: Date().addingTimeInterval(3600), pinned: false, redacted: true,
                                    byteSize: 20, preview: "Synthetic sample", labels: [], revision: UUID(),
                                    secretOrigin: origin)
            for menu in [false, true] {
                func height(_ width: CGFloat) -> CGFloat {
                    var view = HistoryRowView(row: secret, isSelected: false, isMasked: false)
                    view.isMenu = menu
                    return NSHostingView(rootView: view.frame(width: width).fixedSize(horizontal: false, vertical: true))
                        .fittingSize.height
                }
                let wide = height(600)
                XCTAssertGreaterThan(wide, 0)
                // The list is at least 266 points wide beside the preview pane, the menu 380.
                for narrow: CGFloat in [380, 266, 260, 200] {
                    XCTAssertEqual(height(narrow), wide, accuracy: 0.5, "\(origin) menu \(menu) at \(narrow)")
                }
            }
        }
    }
}

/// At exactly its own width the line offered the state and the time equal shares, and the time was cut.
extension LayoutPreviewTests {
    func testACountdownAtItsOwnWidthShowsTheWholeTime() throws {
        for (state, left): (String, TimeInterval) in [("Protected", 581), ("Marked by you", 2_516_400)] {
            let line = DeadlineText(expiresAt: Date().addingTimeInterval(left), state: state).font(.system(size: 11))
            let exact = NSHostingView(rootView: line).fittingSize.width
            let canvas = CGSize(width: exact + 60, height: 20)
            func picture(_ width: CGFloat) throws -> Data? {
                let view = LaidOutView(line.frame(width: width, alignment: .leading)
                    .frame(width: canvas.width, alignment: .leading), size: canvas)
                defer { view.close() }
                return try view.bitmap().tiffRepresentation
            }
            XCTAssertEqual(try picture(exact), try picture(exact + 40), "\(state) at \(exact)")
        }
    }
}
#endif
