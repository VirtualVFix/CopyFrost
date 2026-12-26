// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// Edits that stay inside an open Peek, through the real store and reload.
@MainActor
final class StripEditTests: XCTestCase {
    private static let secret = "ghp_" + String(repeating: "A1b2", count: 9)

    private struct Setup {
        let vm: HistoryPanelViewModel
        let controller: PreviewController
        let store: ClipStore
        let query: HistoryQuery
        let crypto: CryptoBox
    }

    private func setup(_ texts: [String], strip: Bool = true) async throws -> Setup {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        for (offset, text) in texts.enumerated() {
            let data = Data(text.utf8)
            try await store.insert(ClipItem(
                contentRefs: [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(data), byteSize: data.count)],
                primaryType: .text, capturedAt: Date().addingTimeInterval(Double(offset) - 3_600), byteSize: data.count,
                contentHash: crypto.mac(data), encryption: EncryptionMetadata(keyID: crypto.keyID)))
        }
        var settings = AppSettings.default
        settings.previewPaneEnabled = false
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
        let vm = HistoryPanelViewModel(query: query, settings: settings,
                                       onPaste: { _, _, _ in XCTFail("Editing must not deliver") })
        vm.displayMode = strip ? .strip : .full
        await vm.reload()
        let controller = PreviewController()
        controller.bind(to: vm)
        return Setup(vm: vm, controller: controller, store: store, query: query, crypto: crypto)
    }

    private func edit(_ s: Setup, _ row: HistoryRow, to text: String) async throws {
        s.vm.select(row.id)
        s.vm.togglePeek()
        await s.vm.detailTask?.value
        s.controller.startEdit(id: row.id, revision: try XCTUnwrap(row.revision))
        await s.controller.operation?.value
        XCTAssertNotNil(s.controller.draft)
        s.controller.replaceDraft(text)
        XCTAssertTrue(s.controller.canSave)
        s.controller.save()
        await s.controller.operation?.value
        s.controller.reconcile()
        await s.vm.searchTask?.value
        await s.vm.detailTask?.value
    }

    /// The order AppDelegate.saveText uses.
    private func saveText(in s: Setup, afterCommit: @escaping @MainActor () -> Void) {
        s.controller.saveText = { row, text in
            guard let revision = row.revision,
                  (try? await s.store.replaceText(id: row.id, revision: revision, text: text)) == true else { return false }
            s.vm.refreshAfterSave(row.id, replacing: revision)
            s.controller.reconcile()
            afterCommit()
            await s.vm.reload()
            return true
        }
    }

    func testSaveReturnsToTheSameCardWithTheNewText() async throws {
        let s = try await setup(["north note", "old synthetic words", "east note"])
        let row = try XCTUnwrap(s.vm.rows.first { $0.preview.contains("old synthetic words") })
        var checked = false
        saveText(in: s) {
            checked = true
            // The editor holds the saved text, read only, until the reload replaces it.
            XCTAssertEqual(s.controller.draft?.text, "new synthetic words")
            XCTAssertTrue(s.controller.isSaving)
            XCTAssertFalse(s.controller.canUndo, "Undo cannot bring the old text back")
            XCTAssertNil(s.vm.detail)
            XCTAssertFalse(s.vm.rows.contains { $0.preview.contains("synthetic words") })
            XCTAssertEqual(StripLayout.peekedCard(in: s.vm)?.id, row.id, "The Peek does not collapse during the refresh")
        }

        try await edit(s, row, to: "new synthetic words")

        XCTAssertTrue(checked)
        XCTAssertFalse(s.controller.isEditing)
        XCTAssertNil(s.controller.draft)
        XCTAssertEqual(s.vm.displayMode, .strip)
        XCTAssertEqual(s.vm.rows.count, 3)
        XCTAssertEqual(s.vm.selectedID, row.id)
        XCTAssertEqual(s.vm.peekedID, row.id)
        XCTAssertEqual(s.vm.detail?.body, .text("new synthetic words"))
        XCTAssertNotEqual(StripLayout.peekedCard(in: s.vm)?.revision, row.revision)
    }

    func testTextThatBecomesASecretClosesTheStripPeek() async throws {
        let s = try await setup(["north note", "south note"])
        let row = s.vm.rows[0]
        saveText(in: s) {}

        try await edit(s, row, to: Self.secret)

        XCTAssertEqual(s.vm.rows.first { $0.id == row.id }?.isProtected, true)
        XCTAssertEqual(s.vm.selectedID, row.id)
        XCTAssertNil(s.vm.peekedID)
        XCTAssertNil(s.vm.detail)
        XCTAssertFalse(s.vm.rows.contains { $0.preview.contains(Self.secret) })
    }

    /// The order AppDelegate.saveFile uses after the original was written.
    func testSavingAFileKeepsItsSelectionAndPeek() async throws {
        for strip in [false, true] {
            let s = try await setup(["north note"], strip: strip)
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
            defer { try? FileManager.default.removeItem(at: file) }
            try Data("old synthetic file".utf8).write(to: file)
            let reference = try FileResolver().capture(file)
            let bytes = try reference.encoded()
            let item = ClipItem(
                contentRefs: [ContentRef(uti: PasteboardUTI.fileReference, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: reference.primaryType, capturedAt: Date().addingTimeInterval(-7_200), byteSize: bytes.count,
                contentHash: reference.fingerprint(using: s.crypto),
                encryption: EncryptionMetadata(keyID: s.crypto.keyID), fileName: file.lastPathComponent)
            try await s.store.insert(item)
            await s.vm.reload()
            let row = try XCTUnwrap(s.vm.rows.first { $0.id == item.id })
            var emptied = false
            let watch = s.vm.$rows.sink { if $0.isEmpty { emptied = true } }
            defer { watch.cancel() }

            s.controller.loadMedia = { row in
                guard let revision = row.revision else { return nil }
                return try? await s.query.mediaPreview(for: row.id, revision: revision)
            }
            s.controller.saveFile = { row, document, text in
                guard let revision = row.revision,
                      let plan = try? await s.store.planProxySave(id: row.id, revision: revision, selectedURL: file,
                                                                  ifCurrent: { true }),
                      let replacement = try? await document.save(text, selectedURL: file, ifCurrent: { true }),
                      (try? await s.store.commitProxySave(confirming: plan, replacement: replacement,
                                                          ifCurrent: { true })) == true else { return false }
                s.vm.refreshAfterSave(row.id, replacing: revision)
                s.controller.reconcile()
                await s.vm.reload()
                return true
            }

            try await edit(s, row, to: "new synthetic file")

            XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "new synthetic file")
            XCTAssertFalse(s.controller.isEditing)
            XCTAssertFalse(emptied, "The list stays mounted during the refresh")
            XCTAssertEqual(s.vm.selectedID, row.id)
            XCTAssertEqual(s.vm.peekedID, row.id)
            let saved = try XCTUnwrap(s.vm.rows.first { $0.id == row.id })
            XCTAssertTrue(saved.isAvailable)
            XCTAssertNotEqual(saved.revision, row.revision)
        }
    }

    func testEditorSizesTheStripPeek() async throws {
        XCTAssertEqual(PreviewEditor.stripTextHeight(screen: 500), 116)
        XCTAssertEqual(PreviewEditor.stripTextHeight(screen: 900), 171)
        XCTAssertEqual(PreviewEditor.stripTextHeight(screen: 1_440), 190)

        let s = try await setup(["north note"])
        s.controller.saveText = { _, _ in true }
        let row = s.vm.rows[0]
        s.vm.togglePeek()
        await s.vm.detailTask?.value
        func height() -> CGFloat {
            let strip = QuickStripView(viewModel: s.vm, drag: ClipReorder(), previewController: s.controller,
                                       editing: s.controller.isEditing)
            return NSHostingController(rootView: strip).sizeThatFits(in: CGSize(width: 984, height: 1_200)).height
        }
        let reading = height()
        s.controller.startEdit(id: row.id, revision: try XCTUnwrap(row.revision))
        await s.controller.operation?.value
        XCTAssertNotNil(s.controller.draft)
        let text = PreviewEditor.stripTextHeight(screen: NSScreen.main?.frame.height ?? 0)
        // The cards, the gap, the header, toolbar, text and buttons.
        let least: CGFloat = 174 + 9 + 36 + 23 + 26 + text
        let open = height()
        XCTAssertGreaterThan(open, least)
        XCTAssertLessThan(open, least + 110)
        XCTAssertGreaterThan(open, reading)
        XCTAssertTrue(s.controller.requestClose())
        XCTAssertEqual(height(), reading, accuracy: 1)
    }
}
#endif
