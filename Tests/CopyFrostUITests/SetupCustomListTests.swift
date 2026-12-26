// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

final class SetupCustomListTests: XCTestCase {
    private let catalog = GuideFixture.catalog

    private func snapshot(custom: [String]? = nil) -> SetupSnapshot {
        var start = catalog.snapshot(.default)
        start.filters.custom = custom
        return start
    }

    func testFirstUseOfCustomCopiesTheCheckedPins() {
        var draft = SetupDraft(snapshot: snapshot(), catalog: catalog, firstRun: false)
        draft.toggleActivity("writing", catalog: catalog)
        draft.use(custom: true, for: .filters, catalog: catalog)
        XCTAssertTrue(draft.value.filters.usesCustom)
        XCTAssertEqual(draft.value.filters.ids, ["text", "link"])
        XCTAssertEqual(draft.value.filters.custom, ["text", "link"])
        XCTAssertFalse(draft.value.transforms.usesCustom, "The other list stays on Suggested")
        XCTAssertNil(draft.value.transforms.custom)
    }

    func testAnEmptyCustomListIsAValidChoice() {
        var draft = SetupDraft(snapshot: snapshot(custom: []), catalog: catalog, firstRun: false)
        draft.use(custom: true, for: .filters, catalog: catalog)
        XCTAssertEqual(draft.value.filters.ids, [])
        XCTAssertEqual(draft.rows(.filters, catalog: catalog), .init(base: []))
    }

    func testEveryManualChangeSwitchesOnlyThatListToCustomAndKeepsItsRows() {
        let changes: [(String, (inout SetupDraft) -> Void, [String])] = [
            ("uncheck", { $0.togglePin("text", in: .filters, catalog: GuideFixture.catalog) }, ["link"]),
            ("clear", { $0.clearPins(.filters, catalog: GuideFixture.catalog) }, []),
            ("select all", { $0.pinAll(.filters, catalog: GuideFixture.catalog) }, ["text", "link", "code"])
        ]
        for (name, change, expected) in changes {
            var draft = SetupDraft(snapshot: snapshot(custom: ["code"]), catalog: catalog, firstRun: false)
            draft.toggleActivity("writing", catalog: catalog)
            let transforms = draft.value.transforms
            change(&draft)
            XCTAssertTrue(draft.value.filters.usesCustom, name)
            XCTAssertEqual(draft.value.filters.ids, expected, name)
            XCTAssertEqual(draft.value.filters.custom, expected, name)
            XCTAssertEqual(draft.value.transforms, transforms, name)
            XCTAssertEqual(draft.rows(.filters, catalog: catalog).base, ["text", "link"], name)
        }
    }

    func testItemsFromTheLibraryStandApartUntilTheListIsReopened() {
        var draft = SetupDraft(snapshot: snapshot(), catalog: catalog, firstRun: false)
        draft.togglePin("code", in: .filters, catalog: catalog, fromLibrary: true)
        XCTAssertEqual(draft.rows(.filters, catalog: catalog), .init(base: ["text"], added: ["code"]))
        draft.togglePin("code", in: .filters, catalog: catalog, fromLibrary: true)
        XCTAssertEqual(draft.rows(.filters, catalog: catalog), .init(base: ["text"], added: ["code"]))
        XCTAssertEqual(draft.value.filters.ids, ["text"])
        draft.use(custom: false, for: .filters, catalog: catalog)
        draft.use(custom: true, for: .filters, catalog: catalog)
        XCTAssertEqual(draft.rows(.filters, catalog: catalog), .init(base: ["text", "code"]))
    }

    func testSwitchingBackAndForthResumesUnsavedEdits() {
        var draft = SetupDraft(snapshot: snapshot(custom: ["link", "code"]), catalog: catalog, firstRun: false)
        draft.use(custom: true, for: .filters, catalog: catalog)
        draft.togglePin("link", in: .filters, catalog: catalog)
        draft.use(custom: false, for: .filters, catalog: catalog)
        XCTAssertEqual(draft.value.filters.ids, ["text"])
        draft.toggleActivity("writing", catalog: catalog)
        XCTAssertEqual(draft.value.filters.ids, ["text", "link"])
        draft.use(custom: true, for: .filters, catalog: catalog)
        XCTAssertEqual(draft.value.filters.ids, ["code"])
        XCTAssertEqual(draft.rows(.filters, catalog: catalog).base, ["link", "code"], "The unchecked row stays")
        draft.use(custom: false, for: .filters, catalog: catalog)
        XCTAssertEqual(draft.value.filters.ids, ["text", "link"], "Suggested follows the chosen activity")
    }

    func testRestoreCustomGoesBackToTheListFromBeforeTheGuide() {
        let start = snapshot(custom: ["link", "code"])
        var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        draft.use(custom: true, for: .filters, catalog: catalog)
        draft.clearPins(.filters, catalog: catalog)
        draft.restorePins(.filters, catalog: catalog)
        XCTAssertEqual(draft.value.filters.ids, ["link", "code"])
        XCTAssertEqual(draft.finished(over: start, catalog: catalog).filters.custom, ["link", "code"])

        var first = SetupDraft(snapshot: snapshot(), catalog: catalog, firstRun: false)
        first.use(custom: true, for: .filters, catalog: catalog)
        first.togglePin("code", in: .filters, catalog: catalog)
        first.restorePins(.filters, catalog: catalog)
        XCTAssertEqual(first.value.filters.ids, ["text"], "A first Custom list goes back to the pins it copied")
    }

    func testBasicAndRestoreKeepCustomEditsAndTheOtherList() {
        var draft = SetupDraft(snapshot: snapshot(custom: ["link"]), catalog: catalog, firstRun: false)
        draft.toggleActivity("code", catalog: catalog)
        draft.use(custom: true, for: .filters, catalog: catalog)
        draft.useBasic(catalog)
        XCTAssertEqual(draft.value.filters.custom, ["link"])
        draft.use(custom: true, for: .filters, catalog: catalog)
        draft.togglePin("text", in: .filters, catalog: catalog)
        draft.restore()
        XCTAssertEqual(draft.value.activities, ["code"])
        XCTAssertEqual(draft.value.filters.ids, ["link", "text"])
        XCTAssertEqual(draft.value.transforms.ids, [GuideFixture.pretty, GuideFixture.trim])
    }

    func testAnEditedCustomListIsStoredEvenWhenSuggestedIsActive() {
        let start = snapshot(custom: ["link"])
        var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        draft.use(custom: true, for: .filters, catalog: catalog)
        draft.togglePin("code", in: .filters, catalog: catalog)
        draft.use(custom: false, for: .filters, catalog: catalog)
        let lists = draft.finished(over: start, catalog: catalog).appliedSettings.activitySelections
        XCTAssertEqual(lists.filters, "basic")
        XCTAssertEqual(lists.customFilters, ["link", "code"])
        XCTAssertNil(lists.customTransforms)
    }

    func testASavedDraftKeepsUncheckedRowsAndDropsThemAfterALiveChange() throws {
        var draft = SetupDraft(snapshot: snapshot(), catalog: catalog, firstRun: true)
        draft.togglePin("text", in: .filters, catalog: catalog)
        let bytes = try JSONEncoder().encode(XCTUnwrap(draft.skipped()))
        let saved = try JSONDecoder().decode(SetupDraft.self, from: bytes)
        let same = saved.resumed(over: snapshot())
        XCTAssertEqual(same.value.filters.ids, [])
        XCTAssertEqual(same.rows(.filters, catalog: catalog).base, ["text"])
        var live = snapshot()
        live.filters = SetupPins(ids: ["link"], custom: ["link"], usesCustom: true)
        let changed = saved.resumed(over: live)
        XCTAssertEqual(changed.value.filters, live.filters)
        XCTAssertEqual(changed.rows(.filters, catalog: catalog).base, ["link"])
    }

    func testTheContextLineNamesWhereTheListComesFrom() {
        var draft = SetupDraft(snapshot: snapshot(), catalog: catalog, firstRun: false)
        XCTAssertEqual(draft.context(.filters, catalog: catalog), .init(lead: "Suggested for ", name: "Basic"))
        var stored = snapshot()
        stored.filters.suggestedBy = ["code"]
        XCTAssertEqual(SetupDraft(snapshot: stored, catalog: catalog, firstRun: false).context(.filters, catalog: catalog).text,
                       "Current set · Code", "A reopened guide names the set in use, not a suggestion made here")
        draft.toggleActivity("writing", catalog: catalog)
        draft.toggleActivity("code", catalog: catalog)
        XCTAssertEqual(draft.context(.transforms, catalog: catalog).text, "Suggested for Writing + Code")
        draft.clearPins(.filters, catalog: catalog)
        XCTAssertEqual(draft.context(.filters, catalog: catalog).text, "Custom · Your filters")
        XCTAssertEqual(draft.context(.transforms, catalog: catalog).text, "Suggested for Writing + Code")
    }

    func testEveryBuiltInFilterHasAGuideTextAndACustomOneKeepsItsOwn() {
        for filter in PaperNestCatalog.filters {
            XCTAssertNotEqual(PaperNestCatalog.guide(for: filter, in: .filters), filter.description, filter.id)
        }
        // Transforms reuse some of the filter IDs.
        let transform = SetupChoice(id: "terminal", name: "Restore terminal layout", description: "Own text", symbol: "terminal", sample: "")
        XCTAssertEqual(PaperNestCatalog.guide(for: transform, in: .transforms), "Own text")
        let custom = SetupChoice(id: "text", name: "Mine", description: "", symbol: "tag", sample: "", isCustom: true)
        XCTAssertEqual(PaperNestCatalog.guide(for: custom, in: .filters), "")
    }

    @MainActor
    func testTheChooserSearchesNamesAndDescriptionsOnly() {
        let hidden = SetupChoice(id: "user-invoice", name: "Custom filter", description: "", symbol: "tag", sample: "")
        let choices = catalog.filters + [hidden]
        XCTAssertEqual(LibraryChooser.matches(choices, query: "  "), choices)
        XCTAssertEqual(LibraryChooser.matches(choices, query: "links").map(\.id), ["link"])
        XCTAssertEqual(LibraryChooser.matches(choices, query: "sample for code").map(\.id), ["code"])
        XCTAssertEqual(LibraryChooser.matches(choices, query: "invoice"), [], "A hidden name must not be found by its ID")
    }
}
#endif
