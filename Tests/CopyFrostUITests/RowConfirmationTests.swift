// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import AppKit
import Combine
import CryptoKit
import os
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class RowConfirmationTests: XCTestCase {
    private static let bundleID = "example.synthetic.notes"

    @MainActor
    private final class Effects {
        var deleted: [UUID] = []
        var moved: [UUID] = []
        var settings: [AppSettings] = []
        var isEmpty: Bool { deleted.isEmpty && moved.isEmpty && settings.isEmpty }
    }

    @MainActor
    private final class Clock {
        var now = Date()
    }

    private struct Harness {
        let vm: HistoryPanelViewModel
        let store: ClipStore
        let crypto: CryptoBox
        let effects: Effects
        let clock: Clock
    }

    private func insert(_ text: String, into store: ClipStore, crypto: CryptoBox,
                        expiresAt: Date? = nil, age: TimeInterval = 0) async throws {
        let data = Data(text.utf8)
        let part = ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(data), byteSize: data.count)
        try await store.insert(ClipItem(
            contentRefs: [part], primaryType: .text, sourceBundleID: Self.bundleID, sourceAppName: "Synthetic Notes",
            capturedAt: Date().addingTimeInterval(-600 + age), expiresAt: expiresAt, byteSize: data.count,
            contentHash: crypto.mac(data), encryption: EncryptionMetadata(keyID: crypto.keyID)))
    }

    private func harness(expiresAt: Date? = nil) async throws -> Harness {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        for (offset, text) in ["north note", "south note", "east note"].enumerated() {
            try await insert(text, into: store, crypto: crypto, expiresAt: expiresAt, age: Double(offset))
        }
        let effects = Effects()
        let clock = Clock()
        var settings = AppSettings.default
        settings.previewPaneEnabled = false
        let vm = HistoryPanelViewModel(
            query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings,
            now: { clock.now }, scheduleReload: { _, _ in AnyCancellable {} },
            onSettingsChange: { effects.settings.append($0) },
            onPaste: { _, _, _ in XCTFail("A question must not deliver") },
            onDelete: { effects.deleted.append($0) }, onMoveToSecure: { effects.moved.append($0) })
        await vm.reload()
        XCTAssertEqual(vm.rows.count, 3)
        return Harness(vm: vm, store: store, crypto: crypto, effects: effects, clock: clock)
    }

    private func menuAction(_ action: RowConfirmation.Action) -> RowMenuAction {
        switch action {
        case .delete: .delete
        case .moveToSecrets: .moveToSecure
        case .neverCapture: .neverCaptureFromApp
        }
    }

    private func checkEffect(_ action: RowConfirmation.Action, _ h: Harness, id: UUID) {
        XCTAssertEqual(h.effects.deleted, action == .delete ? [id] : [])
        XCTAssertEqual(h.effects.moved, action == .moveToSecrets ? [id] : [])
        XCTAssertEqual(h.effects.settings.count, action == .neverCapture ? 1 : 0)
        XCTAssertEqual(h.vm.settings.deniedBundleIDs.contains(Self.bundleID), action == .neverCapture)
    }

    func testEveryRouteAsksAndOnlyTheAnswerActs() async throws {
        for action in [RowConfirmation.Action.delete, .moveToSecrets, .neverCapture] {
            var routes = ["menu"]
            if action != .neverCapture { routes.append("row button") }
            for route in routes {
                for confirmed in [false, true] {
                    let h = try await harness()
                    let row = h.vm.rows[1]
                    XCTAssertNotEqual(h.vm.selectedID, row.id)
                    if route == "menu" {
                        h.vm.performMenuAction(menuAction(action), rowID: row.id)
                    } else {
                        let view = HistoryPanelView(viewModel: h.vm).historyRow(row)
                        if action == .delete { view.onDeleteRow() } else { view.onMoveToSecureRow() }
                    }
                    let question = try XCTUnwrap(h.vm.pendingConfirmation, "\(action) \(route)")
                    XCTAssertEqual(question.action, action)
                    XCTAssertEqual(question.target.id, row.id)
                    XCTAssertEqual(h.vm.selectedID, row.id)
                    XCTAssertTrue(h.effects.isEmpty, "Asking changes nothing")
                    XCTAssertFalse(h.vm.settings.deniedBundleIDs.contains(Self.bundleID))

                    if confirmed {
                        h.vm.confirm(question)
                        h.vm.confirm(question)
                        checkEffect(action, h, id: row.id)
                    } else {
                        h.vm.cancelConfirmation()
                        XCTAssertTrue(h.effects.isEmpty)
                        XCTAssertEqual(h.vm.selectedID, row.id)
                        h.vm.confirm(question)
                        XCTAssertTrue(h.effects.isEmpty, "A cancelled question cannot be answered")
                    }
                    XCTAssertNil(h.vm.pendingConfirmation)
                }
            }
        }
    }

    private func row(_ type: PrimaryType = .text, preview: String = "", redacted: Bool = false,
                     fileName: String? = nil, referenceName: String? = nil) -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: type, sourceBundleID: Self.bundleID, sourceAppName: "Vault Source",
                   capturedAt: Date(), expiresAt: nil, pinned: false, redacted: redacted, byteSize: 0,
                   preview: preview, labels: [], unreadable: false, fileName: fileName,
                   hasPlainText: true, revision: UUID(), referenceName: referenceName)
    }

    private func question(_ action: RowConfirmation.Action, _ row: HistoryRow,
                          masked: Bool = false, revealed: Bool = false) -> RowConfirmation {
        RowConfirmation(action, row: row,
                        target: RowActionTarget(row, recordingMask: masked, revealed: revealed))
    }

    func testTextIsNamedByItsFirstWordsOnOneLine() {
        XCTAssertEqual(question(.delete, row(preview: "first line\n\n\tsecond   line")).name,
                       "first line second line")
        let long = question(.delete, row(preview: Array(repeating: "synthetic", count: 30).joined(separator: " "))).name
        XCTAssertEqual(long.count, 81)
        XCTAssertTrue(long.hasSuffix("\u{2026}"))
        XCTAssertTrue(long.hasPrefix("synthetic synthetic"))
    }

    func testFilesAndImagesAreNamedByName() {
        XCTAssertEqual(question(.delete, row(.file, preview: "attached words", fileName: "Trail map.pdf")).name,
                       "Trail map.pdf")
        XCTAssertEqual(question(.delete, row(.image, preview: "recognized words", fileName: "Lake.png")).name,
                       "Lake.png")
        XCTAssertEqual(question(.delete, row(.file, fileName: "a.txt", referenceName: "Original name.txt")).name,
                       "Original name.txt")
    }

    func testProtectedAndMaskedQuestionsCarryNoContentOrSource() {
        let secret = row(preview: "cobalt synthetic words", redacted: true, fileName: "cobalt-name.txt",
                         referenceName: "cobalt-reference")
        let plain = row(preview: "cobalt synthetic words", fileName: "cobalt-name.txt",
                        referenceName: "cobalt-reference")
        for action in [RowConfirmation.Action.delete, .moveToSecrets, .neverCapture] {
            for q in [question(action, secret), question(action, secret, revealed: true),
                      question(action, plain, masked: true)] {
                XCTAssertEqual(q.name, "Protected item")
                for text in [q.title, q.message, q.confirmTitle] {
                    XCTAssertFalse(text.contains("cobalt"), "\(action)")
                    XCTAssertFalse(text.contains("Vault Source"), "\(action)")
                    XCTAssertFalse(text.contains(Self.bundleID), "\(action)")
                }
            }
        }
        XCTAssertEqual(question(.neverCapture, secret).title, "Ignore this app?")
        XCTAssertEqual(question(.neverCapture, plain).title, "Ignore Vault Source?")
        XCTAssertTrue(question(.delete, plain).message.contains("cobalt-reference"))
    }

    func testStaleQuestionsAreDroppedAndDoNothing() async throws {
        enum Change: CaseIterable { case revision, removed, expired, selection, lock, mask, hidden, mode }
        for change in Change.allCases {
            let h = try await harness(expiresAt: change == .expired ? Date().addingTimeInterval(60) : nil)
            let row = h.vm.rows[1]
            h.vm.ask(.delete, rowID: row.id)
            let asked = try XCTUnwrap(h.vm.pendingConfirmation)
            switch change {
            case .revision:
                try await h.store.setPinned(true, id: row.id)
                await h.vm.reload()
                XCTAssertNotEqual(h.vm.rows.first { $0.id == row.id }?.revision, row.revision)
            case .removed:
                _ = try await h.store.delete(id: row.id)
                await h.vm.reload()
            case .expired:
                h.clock.now = Date().addingTimeInterval(120)
                await h.vm.reload()
            case .selection: h.vm.select(h.vm.rows[2].id)
            case .lock: h.vm.setLocked(true)
            case .mask: h.vm.isMaskedForRecording = true
            case .hidden: h.vm.panelDidHide()
            case .mode: h.vm.displayMode = .strip
            }
            XCTAssertNil(h.vm.pendingConfirmation, "\(change)")
            h.vm.confirm(asked)
            XCTAssertTrue(h.effects.isEmpty, "\(change)")
        }
    }

    func testAnOldQuestionDoesNotAnswerANewerOne() async throws {
        let h = try await harness()
        let id = h.vm.rows[1].id
        h.vm.ask(.delete, rowID: id)
        let old = try XCTUnwrap(h.vm.pendingConfirmation)
        h.vm.ask(.delete, rowID: id)
        let new = try XCTUnwrap(h.vm.pendingConfirmation)
        XCTAssertNotEqual(old, new)
        h.vm.confirm(old)
        XCTAssertTrue(h.effects.isEmpty)
        XCTAssertEqual(h.vm.pendingConfirmation, new)
        h.vm.confirm(new)
        h.vm.confirm(new)
        XCTAssertEqual(h.effects.deleted, [id])
    }

    func testUnrelatedInsertKeepsTheQuestion() async throws {
        let h = try await harness()
        let id = h.vm.rows[1].id
        h.vm.ask(.delete, rowID: id)
        let asked = try XCTUnwrap(h.vm.pendingConfirmation)
        try await insert("unrelated newer note", into: h.store, crypto: h.crypto, age: 100)
        await h.vm.reload()
        XCTAssertEqual(h.vm.rows.count, 4)
        XCTAssertEqual(h.vm.pendingConfirmation, asked)
        h.vm.confirm(asked)
        XCTAssertEqual(h.effects.deleted, [id])
    }

    private enum Ending: CaseIterable { case lock, hide, mask }

    private func apply(_ ending: Ending, to vm: HistoryPanelViewModel, _ panel: PanelWindow) {
        switch ending {
        case .lock:
            // The order in AppDelegate.lockNow.
            panel.hide()
            vm.setLocked(true)
        case .hide: panel.hide()
        case .mask: vm.isMaskedForRecording = true
        }
    }

    private func shownPanel<Content: View>(_ content: Content, _ vm: HistoryPanelViewModel) async -> PanelWindow? {
        _ = NSApplication.shared
        let panel = PanelWindow(rootView: content)
        panel.isReleasedWhenClosed = false
        panel.suppressAutoHide = { true }
        panel.onHide = { vm.panelDidHide() }
        panel.show()
        guard await reachedTestGate({ panel.isVisible }) else { panel.close(); return nil }
        return panel
    }

    private func windowTexts() -> [String] {
        func texts(_ view: NSView) -> [String] {
            ((view as? NSTextField).map { [$0.stringValue] } ?? []) + view.subviews.flatMap(texts)
        }
        return NSApp.windows.filter(\.isVisible).compactMap(\.contentView).flatMap(texts)
    }

    /// No SwiftUI view reports the change here, like an ordered-out panel that is not updated.
    func testTheSheetEndsWithItsQuestionWithoutAViewUpdate() async throws {
        for ending in Ending.allCases {
            let h = try await harness()
            guard let panel = await shownPanel(Color.clear, h.vm) else { return }
            defer { panel.close() }
            h.vm.ask(.delete, rowID: h.vm.rows[1].id)
            let asked = try XCTUnwrap(h.vm.pendingConfirmation)
            var closes = 0
            let sheet = RowConfirmationSheet()
            sheet.show(asked, over: panel, in: h.vm, onClose: { closes += 1 })
            XCTAssertNotNil(panel.attachedSheet, "\(ending)")
            XCTAssertTrue(windowTexts().contains { $0.contains("south note") }, "\(ending)")

            apply(ending, to: h.vm, panel)

            guard await reachedTestGate({ panel.attachedSheet == nil }) else { return }
            XCTAssertFalse(windowTexts().contains { $0.contains("south note") }, "\(ending)")
            XCTAssertEqual(closes, 0, "\(ending): a dropped question must not move the focus")
            XCTAssertTrue(h.effects.isEmpty, "\(ending)")
        }
    }

    func testReopenedHistoryShowsNoEarlierQuestion() async throws {
        for ending in Ending.allCases {
            let h = try await harness()
            guard let panel = await shownPanel(HistoryPanelView(viewModel: h.vm), h.vm) else { return }
            defer { panel.close() }
            // The view reloads once on appearing, and a question during that reload is refused.
            guard await reachedTestGate({
                if h.vm.pendingConfirmation == nil, h.vm.rows.count == 3 { h.vm.ask(.delete, rowID: h.vm.rows[1].id) }
                return panel.attachedSheet != nil
            }) else { return }
            XCTAssertTrue(windowTexts().contains { $0.contains("south note") }, "\(ending)")

            apply(ending, to: h.vm, panel)
            guard await reachedTestGate({ panel.attachedSheet == nil }) else { return }
            panel.show()
            for _ in 0..<20 { await Task.yield() }

            XCTAssertNil(panel.attachedSheet, "\(ending)")
            XCTAssertFalse(windowTexts().contains { $0.contains("south note") }, "\(ending)")
            XCTAssertTrue(h.effects.isEmpty, "\(ending)")
        }
    }

    func testAStaleRequestOpensNoSheet() async throws {
        let h = try await harness()
        guard let panel = await shownPanel(Color.clear, h.vm) else { return }
        defer { panel.close() }
        h.vm.ask(.delete, rowID: h.vm.rows[1].id)
        let asked = try XCTUnwrap(h.vm.pendingConfirmation)
        h.vm.setLocked(true)

        RowConfirmationSheet().show(asked, over: panel, in: h.vm, onClose: {})

        XCTAssertNil(panel.attachedSheet)
    }

    /// Holds the database, so a reload that starts now stays suspended until the returned call.
    private func holdReads(_ h: Harness) async -> (@Sendable () -> Void)? {
        let release = DispatchSemaphore(value: 0)
        let held = OSAllocatedUnfairLock(initialState: false)
        let queue = h.store.dbQueue
        DispatchQueue.global().async {
            try? queue.write { _ in
                held.withLock { $0 = true }
                release.wait()
            }
        }
        guard await reachedTestGate({ held.withLock { $0 } }) else { release.signal(); return nil }
        return { release.signal() }
    }

    func testAnAnswerDuringARefreshActsOnceWhenTheRowsReturn() async throws {
        for action in [RowConfirmation.Action.delete, .moveToSecrets, .neverCapture] {
            let h = try await harness()
            let id = h.vm.rows[1].id
            h.vm.ask(action, rowID: id)
            let asked = try XCTUnwrap(h.vm.pendingConfirmation)
            guard let release = await holdReads(h) else { return }
            let refresh = Task { await h.vm.reload() }
            guard await reachedTestGate({ !h.vm.hasCurrentResults }) else { release(); return }

            h.vm.confirm(asked)
            h.vm.confirm(asked)
            XCTAssertTrue(h.effects.isEmpty, "\(action): nothing acts on rows that are being replaced")
            release()
            await refresh.value

            checkEffect(action, h, id: id)
            XCTAssertNil(h.vm.pendingConfirmation, "\(action)")
            await h.vm.reload()
            checkEffect(action, h, id: id)
        }
    }

    func testAnAnswerDuringARefreshIsDroppedWhenTheRowChanged() async throws {
        enum Change: CaseIterable { case revision, removed, cancelled, lock }
        for change in Change.allCases {
            let h = try await harness()
            let id = h.vm.rows[1].id
            h.vm.ask(.delete, rowID: id)
            let asked = try XCTUnwrap(h.vm.pendingConfirmation)
            if change == .revision { try await h.store.setPinned(true, id: id) }
            if change == .removed { _ = try await h.store.delete(id: id) }
            guard let release = await holdReads(h) else { return }
            let refresh = Task { await h.vm.reload() }
            guard await reachedTestGate({ !h.vm.hasCurrentResults }) else { release(); return }

            h.vm.confirm(asked)
            if change == .cancelled { h.vm.cancelConfirmation() }
            if change == .lock { h.vm.setLocked(true) }
            release()
            await refresh.value

            XCTAssertTrue(h.effects.isEmpty, "\(change)")
            XCTAssertNil(h.vm.pendingConfirmation, "\(change)")
        }
    }

    func testAlertDefaultsToCancel() {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
                              styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        for action in [RowConfirmation.Action.delete, .moveToSecrets, .neverCapture] {
            let q = question(action, row(preview: "synthetic words"))
            let alert = q.alert(over: window)
            XCTAssertEqual(alert.buttons.map(\.title), ["Cancel", q.confirmTitle])
            XCTAssertEqual(alert.buttons.first?.keyEquivalent, "\r", "Return keeps the item")
            XCTAssertNotEqual(alert.buttons.last?.keyEquivalent, "\r")
            XCTAssertEqual(alert.buttons.last?.hasDestructiveAction, action == .delete)
            XCTAssertEqual(alert.messageText, q.title)
            XCTAssertEqual(alert.informativeText, q.message)
        }
    }
}
#endif
