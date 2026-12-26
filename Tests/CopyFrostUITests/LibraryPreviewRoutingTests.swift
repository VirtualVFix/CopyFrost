// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import Combine
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

extension LibrarySelectionViewTests {
    func testFilterWithoutItemRouteCannotOpenAnUnrelatedHistory() throws {
        var opens = 0
        let view = LibrarySettingsPane(settings: .constant(.default), transforms: .constant(.empty),
                                       mode: .filters, onOpenHistory: { opens += 1 }).selection
        try XCTUnwrap(view.onPreview)()
        let recent = try XCTUnwrap(view.matches("Last hour", category: "All").first)
        let action = view.rowAction(for: recent)
        XCTAssertEqual(action.label, "Preview Last hour in History")
        XCTAssertNil(action.perform)
        XCTAssertEqual(opens, 1)
    }

    private func recipes() throws -> TransformConfig {
        let json = """
        {"userScripts":[],"rulesByBundleID":{},"recipes":[
          {"id":"551152D8-F7AD-435D-BCA0-65136D38EE79","name":"Review title",
           "source":"lowercase()","mode":"Steps","enabled":true},
          {"id":"3259AA63-E4A9-45FC-AA0A-5E147CE9336F","name":"Review code",
           "source":"def transform(text): return text","mode":"Code","enabled":true}
        ]}
        """
        return try JSONDecoder().decode(TransformConfig.self, from: Data(json.utf8))
    }

    func testStepsRowOpensTheSameRecipeAsItsEditControl() throws {
        let steps = try XCTUnwrap(try recipes().recipes.first)
        let id = steps.transformID.rawValue
        let catalog = PaperNestCatalog.make(available: [.recipe(steps)])
        let snapshot = catalog.snapshot(.default)
        var edits: [String] = []
        let view = LibrarySelectionView(
            mode: .transforms, snapshot: Binding(get: { snapshot }, set: { _ in XCTFail("Unexpected pin") }),
            selection: SetupActivitySelection(catalog: catalog), multipleMatches: .constant(true),
            editableIDs: [id], onPreview: { XCTFail("Unexpected global preview") },
            add: { XCTFail("Unexpected new recipe") }, edit: { edits.append($0) })
        let item = try XCTUnwrap(view.matches("Review title", category: "All").first)
        XCTAssertTrue(view.editableIDs.contains(item.id))
        view.edit(item.id)
        XCTAssertEqual(edits, [id])
        try XCTUnwrap(view.rowAction(for: item).perform)()
        XCTAssertEqual(edits, [id, id])
    }

    func testRecipeOffersTheEditorWhileBuiltInsKeepTheirExample() throws {
        let config = try recipes()
        let view = LibrarySettingsPane(settings: .constant(.default), transforms: .constant(config),
                                       mode: .transforms).selection
        func row(_ name: String, id: String) throws -> LibrarySelectionView.RowAction {
            let item = try XCTUnwrap(view.matches(name, category: "All").first { $0.id == id })
            return view.rowAction(for: item)
        }
        let trim = try row("Trim & collapse whitespace", id: "trim")
        XCTAssertEqual(trim.label, "Test example for Trim & collapse whitespace")
        XCTAssertNotNil(trim.perform)
        XCTAssertFalse(view.editableIDs.contains("trim"))
        let steps = try row("Review title", id: config.recipes[0].transformID.rawValue)
        XCTAssertNotNil(steps.perform)
        XCTAssertEqual(steps.label, "Open Review title in the test editor")
        let code = try row("Review code", id: config.recipes[1].transformID.rawValue)
        #if DEBUG && COPYFROST_CODE_TOOLS
        XCTAssertNotNil(code.perform)
        XCTAssertEqual(code.label, "Open Review code in the test editor")
        #else
        XCTAssertNil(code.perform)
        XCTAssertEqual(code.label, "No sample test available for Review code")
        #endif
    }

    func testFilterRowsSendOnlyTheirOwnIDsIncludingUnpinnedCustomRules() throws {
        var settings = AppSettings.default
        settings.customHistoryFilters = [
            ActivityFilterRule(id: "user-1", name: "Review", conditions: [.init(.text, "title")])
        ]
        var events: [String] = []
        let view = LibrarySettingsPane(
            settings: .constant(settings), transforms: .constant(.empty), mode: .filters,
            onOpenHistory: { events.append("global") }, onPreviewFilter: { events.append($0) }).selection
        XCTAssertFalse(view.snapshot.filters.ids.contains("user-1"))
        for (id, name) in [("recent", "Last hour"), ("user-1", "Review")] {
            let item = try XCTUnwrap(view.matches(name, category: "All").first { $0.id == id })
            let action = view.rowAction(for: item)
            XCTAssertEqual(action.label, "Preview " + name + " in History")
            try XCTUnwrap(action.perform)()
        }
        try XCTUnwrap(view.onPreview)()
        XCTAssertEqual(events, ["recent", "user-1", "global"])
    }

    func testRecipeDraftIsCurrentUntestedAndBuildGated() throws {
        var config = try recipes()
        let steps = config.recipes[0], code = config.recipes[1]
        let pane = LibrarySettingsPane(settings: .constant(.default), transforms: Binding(
            get: { config }, set: { _ in XCTFail("Unexpected save") }), mode: .transforms)
        let draft = try XCTUnwrap(pane.recipeDraft(for: steps.transformID.rawValue))
        XCTAssertEqual(draft.id, steps.id)
        XCTAssertEqual(draft.source, "lowercase()")
        XCTAssertNil(draft.output)
        XCTAssertEqual(TransformEditorSession(draft, in: config).status, "Not tested")
        #if DEBUG && COPYFROST_CODE_TOOLS
        XCTAssertEqual(pane.recipeDraft(for: code.transformID.rawValue)?.id, code.id)
        #else
        XCTAssertNil(pane.recipeDraft(for: code.transformID.rawValue))
        #endif
        config.setEnabled(false, for: steps.transformID)
        XCTAssertNil(pane.recipeDraft(for: steps.transformID.rawValue))
        config.removeRecipe(id: steps.transformID)
        XCTAssertNil(pane.recipeDraft(for: steps.transformID.rawValue))
    }

    func testLibraryPreviewPressRoutesOnlyToTheRequestedDestination() throws {
        var events: [String] = []
        for mode in [ActivitySelectionPane.Mode.filters, .transforms] {
            let view = LibrarySettingsPane(
                settings: .constant(.default), transforms: .constant(.empty), mode: mode,
                onOpenHistory: { events.append("history") },
                onPreviewTransforms: { events.append("transform menu") }).selection
            try XCTUnwrap(view.onPreview)()
        }
        XCTAssertEqual(events, ["history", "transform menu"])
    }

    func testTransformPreviewCanBeProvidedIndependentlyOfOpenHistory() throws {
        var calls = 0
        let view = LibrarySettingsPane(settings: .constant(.default), transforms: .constant(.empty),
                                       mode: .transforms, onPreviewTransforms: { calls += 1 }).selection
        try XCTUnwrap(view.onPreview)()
        XCTAssertEqual(calls, 1)
    }

    func testHistoryOnlyCallerKeepsItsPreviewButton() throws {
        var calls = 0
        let view = LibrarySettingsPane(settings: .constant(.default), transforms: .constant(.empty),
                                       mode: .transforms, onOpenHistory: { calls += 1 }).selection
        try XCTUnwrap(view.onPreview)()
        XCTAssertEqual(calls, 1)
    }
}

extension SettingsHeadingTests {
    func testSettingsForwardsFilterRequestsOnlyFromAnUnblockedLibrary() throws {
        _ = NSApplication.shared
        var requests: [String] = []
        let preview: @MainActor (String) -> Void = { requests.append($0) }
        for blocked in [true, false] {
            let suite = UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            defaults.set(SettingsSection.filters.rawValue, forKey: SettingsSection.selectionDefaultsKey)
            let match = expectation(description: "The visible library publishes the filter search destination")
            match.isInverted = blocked
            match.assertForOverFulfill = false
            let view = SettingsView(settings: .constant(.default),
                                    onOpenHistory: { XCTFail("Unexpected global preview") },
                                    onPreviewFilter: preview, recordingAccessGranted: { false },
                                    contentBlocked: blocked)
                .defaultAppStorage(defaults)
                .onPreferenceChange(SettingsSearchAnchor.self) { heading in
                    if heading == "History filters" { match.fulfill() }
                }
            let host = NSHostingView(rootView: view)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 908, height: 616),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            SettingsView.reveal("filters.multiple")
            host.layoutSubtreeIfNeeded()
            wait(for: [match], timeout: 1)
            XCTAssertTrue(requests.isEmpty)
        }

        // CopyFrostSettingsTests exercises the full Settings-to-History connection.
        let settings = SettingsView(settings: .constant(.default),
                                    onOpenHistory: { XCTFail("Unexpected global preview") },
                                    onPreviewFilter: preview)
        let pane = try XCTUnwrap(settings.libraryPane(for: .filters)).selection
        let proxies = try XCTUnwrap(pane.matches("Proxies", category: "All").first { $0.id == "proxies" })
        try XCTUnwrap(pane.rowAction(for: proxies).perform)()
        XCTAssertEqual(requests, ["proxies"])
    }
}

@MainActor
final class LibraryFilterPreviewTests: XCTestCase {
    private func model(gate: AuthGating? = nil, onClose: @escaping () -> Void = {}) async throws -> HistoryPanelViewModel {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        for (index, text) in ["First", "Review title", "Review protected"].enumerated() {
            let bytes = Data(text.utf8)
            let item = ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: index == 2 ? .credential : .text, capturedAt: Date().addingTimeInterval(-Double(index)),
                byteSize: bytes.count, contentHash: crypto.mac(bytes), encryption: EncryptionMetadata(keyID: crypto.keyID))
            try await store.insert(item)
        }
        var settings = AppSettings.default
        settings.requireTouchIDOnOpen = gate != nil
        settings.previewPaneEnabled = false
        settings.customHistoryFilters = [
            ActivityFilterRule(id: "user-1", name: "Review", conditions: [.init(.text, "Review")])
        ]
        return HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto),
                                     settings: settings, authGate: gate, onClose: onClose,
                                     onSettingsChange: { _ in XCTFail("Unexpected settings change") },
                                     onPaste: { _, _, _ in XCTFail("Unexpected paste") },
                                     onCopy: { _ in XCTFail("Unexpected copy") })
    }

    func testTemporaryFilterClearsSearchAndPeekAndReconcilesSelectionWithoutPinning() async throws {
        let vm = try await model()
        await vm.reload()
        let settings = vm.settings
        XCTAssertEqual(vm.rows.count, 3)
        vm.searchText = "First"
        vm.refilter(searchText: "First", filter: .all)
        await vm.searchTask?.value
        let first = try XCTUnwrap(vm.rows.first)
        vm.showDetails(rowID: first.id)
        XCTAssertEqual(vm.peekedID, first.id)
        let prior = vm.deliveryContextTicket()
        XCTAssertTrue(vm.requestLibraryFilter("user-1"))
        XCTAssertFalse(prior())
        XCTAssertTrue(vm.searchText.isEmpty)
        XCTAssertNil(vm.peekedID)
        await vm.searchTask?.value
        XCTAssertEqual(vm.activeFilter, .activity("user-1", "Review"))
        XCTAssertEqual(vm.rows.map(\.preview), ["Review title"])
        let match = try XCTUnwrap(vm.rows.first)
        XCTAssertEqual(vm.selectedID, match.id)
        XCTAssertTrue(vm.requestLibraryFilter("text"))
        await vm.searchTask?.value
        XCTAssertEqual(vm.rows.count, 2)
        XCTAssertEqual(vm.selectedID, match.id)
        XCTAssertTrue(vm.requestLibraryFilter("audio"))
        await vm.searchTask?.value
        XCTAssertEqual(vm.activeFilter, .music)
        XCTAssertTrue(vm.rows.isEmpty)
        XCTAssertNil(vm.selectedID)
        XCTAssertEqual(vm.settings, settings)
    }

    func testUnavailableFilterAndBlockedRequestsDoNotChangeTheQuery() async throws {
        let vm = try await model()
        for definition in ActivityFilterCatalog.builtIns {
            XCTAssertEqual(vm.libraryFilter(for: definition.id)?.activityID, definition.id)
        }
        await vm.reload()
        vm.activeFilter = .text
        vm.searchText = "First"
        XCTAssertFalse(vm.requestLibraryFilter("removed"))
        XCTAssertFalse(vm.requestLibraryFilter("all"))
        XCTAssertFalse(vm.requestLibraryFilter("recent", ifCurrent: { false }))
        XCTAssertEqual(vm.activeFilter, .text)
        XCTAssertEqual(vm.searchText, "First")
        vm.isMaskedForRecording = true
        XCTAssertFalse(vm.requestLibraryFilter("user-1"))
        vm.panelDidHide()
        vm.isMaskedForRecording = false
        XCTAssertFalse(vm.requestLibraryFilter("user-1"))
        vm.setLocked(true, sessionLocked: true)
        vm.requestOpen()
        XCTAssertFalse(vm.requestLibraryFilter("text"))
        XCTAssertTrue(vm.rows.isEmpty)
    }

    func testPreviouslyActiveFilterRemovedDuringAuthenticationCannotOpenAll() async throws {
        for remove in [false, true] {
            let gate = HistoryPanelLockTests.BlockingAuthGate(result: true)
            var closed = false
            let vm = try await model(gate: gate, onClose: { closed = true })
            await vm.reload()
            XCTAssertTrue(vm.requestLibraryFilter("user-1"))
            await vm.searchTask?.value
            XCTAssertEqual(vm.rows.map(\.preview), ["Review title"])
            vm.panelDidHide()
            vm.setLocked(true)
            vm.requestOpen()
            vm.requestUnlock(mode: .full)
            XCTAssertTrue(vm.requestLibraryFilter("user-1"))
            let attempt = try XCTUnwrap(vm.unlockTask)
            guard await reachedTestGate({ gate.isWaiting }) else { return }
            XCTAssertEqual(vm.activeFilter, .activity("user-1", "Review"))
            XCTAssertTrue(vm.rows.isEmpty)
            let observation = vm.$rows.sink { rows in
                if remove { XCTAssertTrue(rows.isEmpty) }
            }
            if remove { vm.settings.customHistoryFilters = [] }
            gate.release()
            await attempt.value
            await vm.searchTask?.value
            observation.cancel()
            XCTAssertEqual(closed, remove)
            XCTAssertEqual(gate.callCount, 1)
            if remove {
                XCTAssertTrue(vm.rows.isEmpty)
                XCTAssertNil(vm.selectedID)
            } else {
                XCTAssertFalse(vm.isLocked)
                XCTAssertEqual(vm.activeFilter, .activity("user-1", "Review"))
                XCTAssertEqual(vm.rows.map(\.preview), ["Review title"])
            }
        }
    }

    func testRestoringFilterOrOpeningContextCannotRevivePendingPreview() async throws {
        enum Change: CaseIterable { case deletion, edit, selection, mask, openingPolicy }
        for change in Change.allCases {
            let gate = HistoryPanelLockTests.BlockingAuthGate(result: true)
            var closed = false
            let vm = try await model(gate: gate, onClose: { closed = true })
            vm.setLocked(true)
            vm.requestOpen()
            vm.requestUnlock(mode: .full)
            XCTAssertTrue(vm.requestLibraryFilter("user-1"))
            let attempt = try XCTUnwrap(vm.unlockTask)
            guard await reachedTestGate({ gate.isWaiting }) else { return }
            let settings = vm.settings
            switch change {
            case .deletion:
                vm.settings.customHistoryFilters = []
            case .edit:
                vm.settings.customHistoryFilters[0].conditions = [.init(.text, "First")]
            case .selection:
                vm.activeFilter = .text
                vm.activeFilter = .all
            case .mask:
                vm.isMaskedForRecording = true
                vm.isMaskedForRecording = false
            case .openingPolicy:
                vm.settings.requireTouchIDOnOpen = false
            }
            vm.settings = settings
            gate.release()
            await attempt.value
            await vm.searchTask?.value
            XCTAssertTrue(closed, "\(change)")
            XCTAssertTrue(vm.rows.isEmpty, "\(change)")
            XCTAssertNil(vm.selectedID, "\(change)")
        }
    }

    func testRemovedFilterDuringUnlockCannotLoadAnotherList() async throws {
        let gate = HistoryPanelLockTests.FakeAuthGate(result: true)
        var closed = false
        let vm = try await model(gate: gate, onClose: { closed = true })
        vm.setLocked(true)
        vm.requestOpen()
        vm.requestUnlock(mode: .full)
        XCTAssertTrue(vm.requestLibraryFilter("user-1"))
        vm.settings.customHistoryFilters = []
        await vm.unlockTask?.value
        XCTAssertTrue(closed)
        XCTAssertTrue(vm.rows.isEmpty)
        XCTAssertNil(vm.selectedID)
    }

    func testFilterIsBoundToOneOpeningAuthentication() async throws {
        for allowed in [true, false] {
            let gate = HistoryPanelLockTests.FakeAuthGate(result: allowed)
            let vm = try await model(gate: gate)
            vm.setLocked(true)
            vm.requestOpen()
            vm.requestUnlock(mode: .full)
            XCTAssertTrue(vm.requestLibraryFilter("user-1"))
            XCTAssertEqual(vm.activeFilter, .all)
            XCTAssertTrue(vm.rows.isEmpty)
            await vm.unlockTask?.value
            XCTAssertEqual(vm.isLocked, !allowed)
            if !allowed {
                gate.result = true
                vm.requestUnlock(mode: .full)
                await vm.unlockTask?.value
            }
            await vm.searchTask?.value
            XCTAssertEqual(vm.activeFilter, allowed ? .activity("user-1", "Review") : .all)
            XCTAssertEqual(vm.rows.count, allowed ? 1 : 3)
        }
    }
}
#endif
