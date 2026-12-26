// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import Combine
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// Each window that shows clipboard content, built the way the app builds it, is left out of recordings.
/// History, Setup and What's New are covered beside their own tests.
@MainActor
final class ContentWindowExclusionTests: XCTestCase {
    override func setUp() async throws {
        _ = NSApplication.shared
        ScreenCaptureExclusion.configure(for: AppSettings.default.recordingMode)
        XCTAssertFalse(ScreenCapturePolicy.allowsCaptureOfProtectedWindows, "the debug opt-in would hide a failure")
    }

    private func assertExcluded(_ window: NSWindow?, file: StaticString = #filePath, line: UInt = #line) async throws {
        let window = try XCTUnwrap(window, file: file, line: line)
        // SwiftUI attaches its views a few turns after the window gets its content.
        for _ in 0..<100 where window.sharingType != .none {
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(window.sharingType, .none, file: file, line: line)
    }

    private func window() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 300, y: 300, width: 600, height: 400),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    private func row() -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil, capturedAt: Date(),
                   expiresAt: nil, pinned: false, redacted: false, byteSize: 10, preview: "north note", labels: [],
                   hasPlainText: true, revision: UUID())
    }

    func testStatusMenuPopover() async throws {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        defer { NSStatusBar.system.removeStatusItem(item) }
        let anchor = window()
        anchor.orderFrontRegardless()
        defer { anchor.close() }
        let popover = AnchoredPopover()
        popover.anchor = anchor.contentView
        let menu = MenuBarController(
            statusItem: item, pulse: { _, _ in AnyCancellable {} }, uptime: { 0 }, reduceMotion: { true },
            frames: Empty<Void, Never>().eraseToAnyPublisher(), popover: popover, onAction: { _ in }
        )
        menu.updateState(itemCount: 1, paused: false, isLocked: false, recentClips: [row()],
                         isMaskedForRecording: false, updateAvailable: false)
        menu.openPopover(focusing: nil)
        let shown = await reachedTestGate { menu.isPopoverShown && popover.contentViewController?.view.window != nil }
        XCTAssertTrue(shown)
        try await assertExcluded(popover.contentViewController?.view.window)
        popover.close()
    }

    func testRowConfirmationSheet() async throws {
        let row = row()
        let target = RowActionTarget(row, recordingMask: false, revealed: false)
        let parent = window()
        defer { parent.close() }
        let alert = RowConfirmation(.delete, row: row, target: target).alert(over: parent)
        try await assertExcluded(alert.window)
    }

    func testHistoryLimitReviewSheet() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        for index in 0..<6 {
            let bytes = Data("synthetic \(index)".utf8)
            try await store.insert(ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: .text, byteSize: bytes.count, contentHash: crypto.mac(bytes),
                encryption: .init(keyID: crypto.keyID)
            ))
        }
        let plan = try await store.planCapacity(maxItems: 5)
        let review = HistoryLimitReview()
        let asking = Task { await review.ask(plan, saved: 25, needsAuthentication: false, on: nil) }
        func sheet() -> NSWindow? {
            NSApp.windows.first { $0.accessibilityIdentifier() == "limit.review" && $0.contentViewController != nil }
        }
        _ = await reachedTestGate { sheet() != nil }
        try await assertExcluded(sheet())
        review.dismiss()
        _ = await asking.value
    }

    func testCleanupReviewSheet() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let bytes = Data("synthetic record".utf8)
        try await store.insert(ClipItem(
            contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: .text, byteSize: bytes.count, contentHash: crypto.mac(bytes),
            encryption: .init(keyID: crypto.keyID)
        ))
        let model = HistoryCleanupModel(store: store, ifCurrent: { true }, authorize: { _ in false },
                                        onCommitted: { _ in XCTFail("Nothing was confirmed") }, onRevoked: { _ in })
        await model.load()
        model.beginReview()
        XCTAssertEqual(model.dialog, .review)
        let sheet = window()
        defer { sheet.close() }
        sheet.contentView = NSHostingView(rootView: CleanupDialogView(model: model, historyFull: false, savesCopies: true))
        try await assertExcluded(sheet)
    }

    func testTransformReviewWindow() async throws {
        // AppDelegate's TransformReviewWindow hands its panel to the same install call.
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 580, height: 455),
                            styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        defer { panel.close() }
        let review = TransformReviewContainer(
            original: "  synthetic  ", initial: .builtin(.trimWhitespace), options: TransformOptions(),
            transforms: [.builtin(.trimWhitespace)], canPaste: false,
            onUse: { _, _, _ in }, onReplace: { _, _ in }, onCancel: {}, onResize: { _ in }
        )
        TransformReviewContainer.install(review, in: panel, initial: .builtin(.trimWhitespace))
        try await assertExcluded(panel)
    }

    func testActivityMediaReviewSheet() async throws {
        let sample = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("UITestHost/Samples/EveningSail.jpg")
        let row = HistoryRow(id: UUID(), primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                             capturedAt: Date(), expiresAt: nil, pinned: true, redacted: false, byteSize: 1,
                             preview: "", labels: [], revision: UUID())
        let review = try await ActivityMediaReview.open(
            .inline(uti: "public.jpeg", data: try Data(contentsOf: sample)), row: row, action: .dimensions)
        defer { review.close() }
        let parent = window()
        parent.orderFrontRegardless()
        defer { parent.close() }
        let sheet = NSPanel(contentRect: .zero, styleMask: .titled, backing: .buffered, defer: false)
        let presenting = Task { await review.present(in: sheet, parent: parent, isCurrent: { true }) }
        _ = await reachedTestGate { parent.attachedSheet === sheet }
        try await assertExcluded(sheet)
        presenting.cancel()
        _ = await presenting.value
    }

    func testExportSavePanel() async throws {
        let panel = HistoryExportOptions.makePanel()
        defer { panel.close() }
        try await assertExcluded(panel)
    }

    /// SwiftUI sheets and popovers have no window to prepare in advance, so their content carries this.
    func testSwiftUISheetAttachment() async throws {
        let sheet = window()
        defer { sheet.close() }
        sheet.contentView = NSHostingView(rootView: Color.clear.background(ProtectedWindowAttachment()))
        try await assertExcluded(sheet)
    }
}

/// A test status item has no place on screen, so the real popover opens over a window of the test.
private final class AnchoredPopover: NSPopover {
    var anchor: NSView?

    override func show(relativeTo positioningRect: NSRect, of positioningView: NSView, preferredEdge: NSRectEdge) {
        guard let anchor else { return XCTFail("The popover needs an anchor") }
        super.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: preferredEdge)
    }
}
#endif
