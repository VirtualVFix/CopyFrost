// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
import Combine
import CryptoKit
@testable import CopyFrostCore
@testable import CopyFrostUI

/// A saved edit goes through the real store, search index and reload, in the order AppDelegate.saveText uses.
@MainActor
final class SavedEditTests: XCTestCase {
    private static let secret = "ghp_" + String(repeating: "A1b2", count: 9)

    /// The real index, with a stop between the two steps of an update.
    @MainActor
    private final class SteppedIndex: SearchIndexing {
        let index: SearchIndex
        var stopsAfterRemove = false
        private(set) var added: [UUID] = []
        private var stopped: CheckedContinuation<Void, Never>?
        var isStopped: Bool { stopped != nil }

        init(_ index: SearchIndex) { self.index = index }

        func remove(ids: [UUID]) async {
            await index.remove(ids: ids)
            guard stopsAfterRemove else { return }
            await withCheckedContinuation { stopped = $0 }
        }

        func add(id: UUID, text: String) async {
            added.append(id)
            await index.add(id: id, text: text)
        }

        func matchingIDs(for needle: String) async -> Set<UUID>? { await index.matchingIDs(for: needle) }

        func resume() {
            stopped?.resume()
            stopped = nil
        }
    }

    @MainActor
    private final class Harness {
        let index: SteppedIndex
        /// Off when the view has not reported the committed row yet, so the editor is still open.
        var viewReportsCommit = true
        let vm: HistoryPanelViewModel
        let controller = PreviewController()
        let store: ClipStore
        /// Runs between the commit and the reload.
        var afterCommit: (@MainActor () async -> Void)?
        var cancelledBeforeReloadFinished: Bool?

        init(vm: HistoryPanelViewModel, store: ClipStore, query: HistoryQuery, index: SteppedIndex) {
            self.vm = vm
            self.index = index
            self.store = store
            controller.bind(to: vm)
            controller.saveText = { [unowned self] row, text in
                guard let revision = row.revision,
                      (try? await store.replaceText(id: row.id, revision: revision, text: text)) == true
                else { return false }
                vm.refreshAfterSave(row.id, replacing: revision)
                if viewReportsCommit { controller.reconcile() }
                await afterCommit?()
                await index.update(row.id, from: query, ifCurrent: { !vm.isLocked })
                await vm.reload()
                cancelledBeforeReloadFinished = Task.isCancelled
                return true
            }
        }

        var texts: [String] {
            var values = vm.rows.map(\.preview) + Array(vm.revealedContent.values)
            if case .text(let text) = vm.detail?.body { values.append(text) }
            return values
        }

        var detailText: String? {
            if case .text(let text) = vm.detail?.body { return text }
            return nil
        }
    }

    /// Items are returned in display order, which `rows[index]` follows.
    private func harness(_ texts: [String], pane: Bool = false, secretAt: Int? = nil) async throws -> Harness {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let start = Date().addingTimeInterval(-3_600)
        for (offset, text) in texts.enumerated() {
            let data = Data(text.utf8)
            let part = ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(data), byteSize: data.count)
            try await store.insert(ClipItem(
                contentRefs: [part], primaryType: offset == secretAt ? .credential : .text,
                capturedAt: start.addingTimeInterval(Double(offset)), byteSize: data.count,
                contentHash: crypto.mac(data), encryption: EncryptionMetadata(keyID: crypto.keyID)))
        }
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
        let search = SearchIndex(query: query)
        await search.rebuildIfNeeded { try await query.indexableEntries() }
        let index = SteppedIndex(search)
        var settings = AppSettings.default
        settings.previewPaneEnabled = pane
        settings.requireTouchIDForCredentials = false
        let vm = HistoryPanelViewModel(query: query, settings: settings, searchIndex: index,
                                       onPaste: { _, _, _ in XCTFail("Editing must not deliver") })
        await vm.reload()
        XCTAssertEqual(vm.rows.count, min(texts.count, 500))
        return Harness(vm: vm, store: store, query: query, index: index)
    }

    private func open(_ h: Harness, at index: Int) async throws -> HistoryRow {
        let row = h.vm.rows[index]
        h.vm.select(row.id)
        if !h.vm.settings.previewPaneEnabled { h.vm.togglePeek() }
        await h.vm.detailTask?.value
        return row
    }

    private func edit(_ h: Harness, _ row: HistoryRow, to text: String) async throws {
        h.controller.startEdit(id: row.id, revision: try XCTUnwrap(row.revision))
        await h.controller.operation?.value
        XCTAssertNotNil(h.controller.draft)
        h.controller.replaceDraft(text)
        XCTAssertTrue(h.controller.canSave)
        h.controller.save()
        await h.controller.operation?.value
        h.controller.reconcile()
        await h.vm.searchTask?.value
        await h.vm.detailTask?.value
    }

    /// Lets the debounced query pipeline settle so it cannot refilter during the save.
    private func settleQuery(_ h: Harness) async throws {
        h.vm.refilter(searchText: h.vm.searchText, filter: h.vm.activeFilter)
        try await Task.sleep(nanoseconds: 400_000_000)
        await h.vm.searchTask?.value
    }

    private func checkKeptInPlace(pane: Bool) async throws {
        let h = try await harness(["north note", "south note", "east note", "west note"], pane: pane)
        let row = try await open(h, at: 1)
        let old = try XCTUnwrap(h.detailText)
        var emptied = false
        let watch = h.vm.$rows.sink { if $0.isEmpty { emptied = true } }
        defer { watch.cancel() }

        try await edit(h, row, to: "revised synthetic note")

        XCTAssertFalse(h.controller.isEditing)
        XCTAssertFalse(emptied, "The list stays mounted during the refresh")
        XCTAssertEqual(h.vm.selectedID, row.id)
        XCTAssertEqual(h.vm.peekedID, pane ? nil : row.id)
        XCTAssertEqual(h.vm.detail?.id, row.id)
        XCTAssertEqual(h.detailText, "revised synthetic note")
        let saved = try XCTUnwrap(h.vm.rows.first { $0.id == row.id })
        XCTAssertTrue(saved.preview.contains("revised synthetic note"))
        XCTAssertNotEqual(saved.revision, row.revision)
        XCTAssertFalse(h.texts.contains { $0.contains(old) })
    }

    func testPeekSaveKeepsSelectionPeekAndList() async throws {
        try await checkKeptInPlace(pane: false)
    }

    func testSidePaneSaveKeepsSelectionAndList() async throws {
        try await checkKeptInPlace(pane: true)
    }

    func testSaveKeepsSearchCategoryAndPeek() async throws {
        let h = try await harness(["trail one", "trail two", "trail three", "other note"])
        h.vm.activeFilter = .text
        h.vm.searchText = "trail"
        try await settleQuery(h)
        XCTAssertEqual(h.vm.rows.count, 3)
        let row = try await open(h, at: 1)

        try await edit(h, row, to: "trail revised")

        XCTAssertEqual(h.vm.searchText, "trail")
        XCTAssertEqual(h.vm.activeFilter, .text)
        XCTAssertEqual(h.vm.rows.count, 3)
        XCTAssertEqual(h.vm.selectedID, row.id)
        XCTAssertEqual(h.vm.peekedID, row.id)
        XCTAssertEqual(h.detailText, "trail revised")
    }

    func testEditThatLeavesTheSearchSelectsTheNearestRow() async throws {
        for index in [2, 3] {
            let h = try await harness(["trail one", "trail two", "trail three", "trail four"])
            h.vm.searchText = "trail"
            try await settleQuery(h)
            let row = try await open(h, at: index)
            let others = h.vm.rows.map(\.id).filter { $0 != row.id }

            try await edit(h, row, to: "harbor note")

            XCTAssertEqual(h.vm.rows.map(\.id), others)
            XCTAssertNil(h.vm.peekedID)
            XCTAssertNil(h.vm.detail)
            XCTAssertEqual(h.vm.selectedID, others[min(index, others.count - 1)], "edited row \(index)")
        }
    }

    func testOldTextIsNeverPublishedAfterTheCommit() async throws {
        for pane in [false, true] {
            let h = try await harness(["north note", "old synthetic words", "east note"], pane: pane)
            let index = try XCTUnwrap(h.vm.rows.firstIndex { $0.preview.contains("old synthetic words") })
            let row = try await open(h, at: index)
            var published: [String] = []
            var watches: Set<AnyCancellable> = []
            h.afterCommit = {
                h.vm.$rows.sink { published += $0.map(\.preview) }.store(in: &watches)
                h.vm.$detail.sink { detail in
                    if case .text(let text) = detail?.body { published.append(text) }
                }.store(in: &watches)
            }

            try await edit(h, row, to: "new synthetic words")

            XCTAssertTrue(published.contains { $0.contains("new synthetic words") })
            XCTAssertFalse(published.contains { $0.contains("old synthetic words") })
        }
    }

    func testTextThatBecomesASecretIsProtectedAndPeekCloses() async throws {
        let h = try await harness(["north note", "south note", "east note"])
        let row = try await open(h, at: 1)

        try await edit(h, row, to: Self.secret)

        let saved = try XCTUnwrap(h.vm.rows.first { $0.id == row.id })
        XCTAssertTrue(saved.isProtected)
        XCTAssertEqual(h.vm.selectedID, row.id)
        XCTAssertNil(h.vm.peekedID)
        XCTAssertNil(h.vm.detail)
        XCTAssertTrue(h.vm.revealedContent.isEmpty)
        XCTAssertFalse(h.texts.contains { $0.contains(Self.secret) })
        XCTAssertFalse(h.controller.isEditing)
    }

    func testRevealedSecretIsHiddenAfterSave() async throws {
        let h = try await harness(["north note", Self.secret, "east note"], secretAt: 1)
        let index = try XCTUnwrap(h.vm.rows.firstIndex { $0.isProtected })
        let row = try await open(h, at: index)
        h.vm.toggleReveal(rowID: row.id)
        await h.vm.revealTask?.value
        XCTAssertTrue(h.vm.isRevealed(row.id))
        let replacement = "ghp_" + String(repeating: "C3d4", count: 9)

        try await edit(h, row, to: replacement)

        XCTAssertEqual(h.cancelledBeforeReloadFinished, false)
        XCTAssertFalse(h.controller.isEditing)
        XCTAssertNil(h.controller.draft)
        XCTAssertEqual(h.vm.selectedID, row.id)
        XCTAssertNil(h.vm.peekedID)
        XCTAssertFalse(h.vm.isRevealed(row.id))
        XCTAssertTrue(h.vm.revealedContent.isEmpty)
        XCTAssertNotEqual(h.vm.rows.first { $0.id == row.id }?.revision, row.revision)
        XCTAssertFalse(h.texts.contains { $0.contains(Self.secret) || $0.contains(replacement) })
    }

    func testInterruptionsBetweenCommitAndReloadStayClosed() async throws {
        enum Change: CaseIterable { case lock, mask, hide, delete }
        for change in Change.allCases {
            let h = try await harness(["north note", "old synthetic words", "east note", "west note"])
            let index = try XCTUnwrap(h.vm.rows.firstIndex { $0.preview.contains("old synthetic words") })
            let row = try await open(h, at: index)
            h.afterCommit = {
                switch change {
                case .lock: h.vm.setLocked(true)
                case .mask: h.vm.isMaskedForRecording = true
                case .hide: h.vm.panelDidHide()
                case .delete: _ = try? await h.store.delete(id: row.id)
                }
                h.controller.reconcile()
            }

            try await edit(h, row, to: "new synthetic words")
            if change == .mask {
                guard await reachedTestGate({ h.vm.loadState == .loaded && h.vm.rows.count == 4 }) else { return }
            }

            XCTAssertNil(h.vm.peekedID, "\(change)")
            XCTAssertNil(h.vm.detail, "\(change)")
            XCTAssertNil(h.controller.draft, "\(change)")
            XCTAssertFalse(h.texts.contains { $0.contains("synthetic words") }, "\(change)")
            switch change {
            case .lock, .hide:
                XCTAssertTrue(h.vm.rows.isEmpty, "\(change)")
                XCTAssertNil(h.vm.selectedID, "\(change)")
            case .mask:
                XCTAssertNotEqual(h.vm.selectedID, row.id, "The saved edit restores no selection")
            case .delete:
                XCTAssertEqual(h.vm.rows.count, 3)
                XCTAssertEqual(h.vm.selectedID, h.vm.rows[min(index, 2)].id)
            }
        }
    }

    /// Saves an edit and returns while its index update stands between remove and add.
    private func saveStoppedInIndex(_ text: String) async throws -> (h: Harness, id: UUID, save: Task<Void, Never>)? {
        let h = try await harness(["north note", "old synthetic words", "east note"])
        let place = try XCTUnwrap(h.vm.rows.firstIndex { $0.preview.contains("old synthetic words") })
        let row = try await open(h, at: place)
        let before = await h.index.matchingIDs(for: "old synthetic")
        XCTAssertEqual(before, [row.id])
        h.viewReportsCommit = false
        h.index.stopsAfterRemove = true
        h.controller.startEdit(id: row.id, revision: try XCTUnwrap(row.revision))
        await h.controller.operation?.value
        h.controller.replaceDraft(text)
        h.controller.save()
        let save = try XCTUnwrap(h.controller.operation)
        guard await reachedTestGate({ h.index.isStopped }) else { return nil }
        let between = await h.index.matchingIDs(for: "synthetic")
        XCTAssertEqual(between, [], "The update stands after its first step")
        return (h, row.id, save)
    }

    func testASaveCancelledDuringItsIndexUpdateStaysInSearch() async throws {
        for reloads in [true, false] {
            guard let (h, id, save) = try await saveStoppedInIndex("new synthetic words") else { return }

            if reloads {
                await h.vm.reload()
                h.controller.reconcile()
            } else {
                h.controller.dismiss()
            }
            XCTAssertTrue(save.isCancelled, "reload \(reloads): this case needs a cancelled save")
            h.index.resume()
            await save.value

            let found = await h.index.matchingIDs(for: "new synthetic")
            XCTAssertEqual(found, [id], "reload \(reloads)")
            let old = await h.index.matchingIDs(for: "old synthetic")
            XCTAssertEqual(old, [], "reload \(reloads)")
            let other = await h.index.matchingIDs(for: "north note")
            XCTAssertEqual(other?.count, 1, "reload \(reloads): the rest of the index survives")
        }
    }

    func testNothingIsIndexedAfterALockDuringTheUpdate() async throws {
        guard let (h, _, save) = try await saveStoppedInIndex("new synthetic words") else { return }

        h.vm.setLocked(true)
        h.controller.dismiss()
        h.index.resume()
        await save.value

        XCTAssertEqual(h.index.added, [])
        let found = await h.index.matchingIDs(for: "new synthetic")
        XCTAssertEqual(found, [])
    }

    func testACancelledSaveNeverIndexesAProtectedItem() async throws {
        guard let (h, id, save) = try await saveStoppedInIndex(Self.secret) else { return }

        h.controller.dismiss()
        h.index.resume()
        await save.value
        await h.vm.reload()

        XCTAssertEqual(h.vm.rows.first { $0.id == id }?.isProtected, true)
        XCTAssertEqual(h.index.added, [])
    }

    func testItemBeyondTheFirstPageStaysSelected() async throws {
        let h = try await harness((0..<520).map { "synthetic item \($0)" })
        XCTAssertTrue(h.vm.hasMoreRows)
        h.vm.loadMore()
        await h.vm.searchTask?.value
        XCTAssertEqual(h.vm.rows.count, 520)
        let row = try await open(h, at: 510)

        try await edit(h, row, to: "revised far item")

        XCTAssertEqual(h.vm.rows.count, 520)
        XCTAssertEqual(h.vm.selectedID, row.id)
        XCTAssertEqual(h.vm.peekedID, row.id)
        XCTAssertEqual(h.detailText, "revised far item")
    }

    func testEditorHeightFillsTallLists() {
        XCTAssertEqual(HistoryPanelView.editorHeight(list: 0, row: 0), 320)
        XCTAssertEqual(HistoryPanelView.editorHeight(list: 300, row: 60), 320)
        XCTAssertEqual(HistoryPanelView.editorHeight(list: 382, row: 60), 320)
        XCTAssertEqual(HistoryPanelView.editorHeight(list: 700, row: 60), 638)
        XCTAssertEqual(HistoryPanelView.editorHeight(list: 900, row: 48), 850)
    }
}
#endif
