// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import CryptoKit
import XCTest
@testable import CopyNestCore
@testable import CopyNestUI

@MainActor
final class HistoryActivityWiringTests: XCTestCase {
    private func makeModel(_ settings: AppSettings = .default) async throws -> HistoryPanelViewModel {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        for (index, text) in ["text1", "text2", "2 text", "2text", "text but hidden"].enumerated() {
            let bytes = Data(text.utf8)
            let item = ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: index == 4 ? .credential : .text, capturedAt: Date().addingTimeInterval(-Double(index)),
                byteSize: bytes.count, contentHash: crypto.mac(bytes), encryption: EncryptionMetadata(keyID: crypto.keyID))
            try await store.insert(item)
        }
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
        let model = HistoryPanelViewModel(query: query, settings: settings)
        await model.reload()
        return model
    }

    func testBasicWildcardAndSubstringSearchUseDifferentBoundaries() async throws {
        let model = try await makeModel()
        XCTAssertEqual(model.rows.count, 5)
        model.searchText = "text*"
        model.refilter(searchText: "text*", filter: .all)
        await model.searchTask?.value
        XCTAssertEqual(model.rows.map(\.preview), ["text1", "text2"])
        model.searchText = "text"
        model.refilter(searchText: "text", filter: .all)
        await model.searchTask?.value
        XCTAssertEqual(model.rows.map(\.preview), ["text1", "text2", "2 text", "2text"])
        XCTAssertTrue(model.rows.allSatisfy { !$0.isProtected })
    }

    func testCustomSearchAndOverlappingCountsAreIndependentOfSelection() async throws {
        let rule = ActivityFilterRule(id: "user-prefix", name: "Beginnings",
                                      conditions: [.init(.text, "text*")])
        var settings = AppSettings.default
        settings.customHistoryFilters = [rule]
        settings.activitySelections.filters = "custom"
        settings.activitySelections.customFilters = [rule.id, "text"]
        for multi in [true, false] {
            settings.allowMultipleFilterMatches = multi
            let model = try await makeModel(settings)
            let chosen = try XCTUnwrap(model.filter(for: rule.id))
            XCTAssertEqual(model.chosenFilters.map(\.activityID), ["all", rule.id, "text"])
            XCTAssertEqual(model.count(for: chosen), 2)
            XCTAssertEqual(model.count(for: .text), multi ? 4 : 2)
            model.activeFilter = chosen
            model.refilter(searchText: "", filter: chosen)
            await model.searchTask?.value
            XCTAssertEqual(model.rows.map(\.preview), ["text1", "text2"])
            XCTAssertEqual(model.count(for: .all), 5)
            model.isMaskedForRecording = true
            XCTAssertEqual(model.count(for: chosen), 0)
            XCTAssertEqual(model.activeFilter, .all)
            model.setLocked(true)
            XCTAssertTrue(model.rows.isEmpty)
        }
    }

    func testNoSavedCustomChoiceKeepsBothListsAndExplicitEmptyChoiceSurvives() async throws {
        let model = try await makeModel()
        model.chooseFilterSet("video")
        model.chooseTransformSet("code")
        model.chooseFilterSet("custom")
        model.chooseTransformSet("custom")
        XCTAssertEqual(model.settings.activitySelections.filters, "video")
        XCTAssertEqual(model.settings.activitySelections.transforms, "code")
        model.settings.activitySelections.customFilters = []
        model.settings.activitySelections.customTransforms = []
        model.chooseFilterSet("custom")
        model.chooseTransformSet("custom")
        XCTAssertEqual(model.chosenFilters, [.all])
        XCTAssertTrue(model.settings.orderedTransforms(model.availableTransforms, pinsOnly: true).isEmpty)
    }

    func testSetupAndTransformMenuShareAllEnabledStableChoices() {
        let actions = TransformConfig.empty.availableTransforms()
        let catalog = PaperNestCatalog.make(available: actions)
        XCTAssertEqual(catalog.filters.count, 43)
        XCTAssertEqual(catalog.transforms.count, 37)
        XCTAssertEqual(catalog.activities.count, 9)
        let allowed = Set(catalog.transforms.map(\.id))
        for activity in catalog.activities {
            XCTAssertTrue(Set(activity.transforms).isSubset(of: allowed))
            XCTAssertFalse(activity.filters.isEmpty)
            XCTAssertFalse(activity.transforms.isEmpty)
        }
        var settings = AppSettings.default
        let basic = settings.orderedTransforms(actions, pinsOnly: true)
        XCTAssertEqual(basic.map(\.id), BuiltinTransform.basic.map(\.id))
        settings.activitySelections.transforms = "custom"
        settings.activitySelections.customTransforms = ["quotes", "trim", "missing"]
        XCTAssertEqual(settings.orderedTransforms(actions, pinsOnly: true).map(\.id),
                       [BuiltinTransform.straightQuotes.id, BuiltinTransform.trimWhitespace.id])
    }
}
#endif
