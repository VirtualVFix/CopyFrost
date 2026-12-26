// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

final class SetupActivitySelectionTests: XCTestCase {
    private let selection = SetupActivitySelection(catalog: GuideFixture.catalog)

    private func apply(_ activity: String, to library: SetupLibrary, in snapshot: inout SetupSnapshot) {
        snapshot = selection.applying(.use(activity, only: library), to: snapshot)
    }

    func testUnavailableActivityCannotReplaceActiveCustomFiltersWithBasic() {
        var snapshot = GuideFixture.snapshot
        snapshot.filters = SetupPins(ids: ["link", "code"], custom: ["link", "code"],
                                    usesCustom: true, suggestedBy: ["code"])
        let before = snapshot
        XCTAssertNil(GuideFixture.catalog.activity("retired-set"))

        apply("retired-set", to: .filters, in: &snapshot)

        XCTAssertEqual(snapshot.filters, before.filters, "A stale activity card must leave Custom active")
        XCTAssertEqual(snapshot.transforms, before.transforms)
    }

    func testFiltersOnlyUsesRecommendationsAndPreservesSavedCustomAndTransformOrder() {
        var snapshot = GuideFixture.snapshot
        snapshot.filters = SetupPins(ids: ["link", "code"], custom: ["link", "code"], usesCustom: true)
        snapshot.transforms = SetupPins(ids: [GuideFixture.quotes, GuideFixture.trim],
                                        custom: [GuideFixture.quotes, GuideFixture.trim], usesCustom: true)
        let before = snapshot

        apply("code", to: .filters, in: &snapshot)

        XCTAssertEqual(snapshot.filters.ids, ["code", "link"])
        XCTAssertEqual(snapshot.filters.suggestedBy, ["code"])
        XCTAssertFalse(snapshot.filters.usesCustom)
        XCTAssertEqual(snapshot.filters.custom, before.filters.custom)
        XCTAssertEqual(snapshot.transforms, before.transforms)
        XCTAssertEqual(snapshot.settings, before.settings)
    }

    func testTransformsOnlyPreservesAnIntentionallyEmptyCustomListAndActiveFilters() {
        var snapshot = GuideFixture.snapshot
        snapshot.transforms = SetupPins(ids: [], custom: [], usesCustom: true)
        let before = snapshot

        apply("writing", to: .transforms, in: &snapshot)

        XCTAssertEqual(snapshot.transforms.ids, [GuideFixture.trim, GuideFixture.quotes])
        XCTAssertEqual(snapshot.transforms.custom, [])
        XCTAssertFalse(snapshot.transforms.usesCustom)
        XCTAssertEqual(snapshot.filters, before.filters)
    }

    @MainActor
    func testActivityPreviewAndUnknownCardDoNotWriteAndBothListsCommitTogether() throws {
        var current = GuideFixture.snapshot
        let before = current
        var writes = [SetupSnapshot]()
        let view = library(.activities, snapshot: Binding(
            get: { current }, set: { value in current = value; writes.append(value) }
        ))
        let code = try XCTUnwrap(GuideFixture.catalog.activity("code"))
        XCTAssertEqual(selection.recommendedNames(.filters, for: code), ["Code", "Links"])
        XCTAssertEqual(selection.recommendedNames(.transforms, for: code), ["Pretty", "Trim"])
        XCTAssertEqual(view.card(code.id, previewID: nil).value, "Not applied")
        XCTAssertEqual(view.card(code.id, previewID: code.id).value, "Previewing, not applied")
        XCTAssertTrue(writes.isEmpty, "Looking at a set must not apply it")
        view.send(.use("retired-set", only: nil))
        XCTAssertTrue(writes.isEmpty)
        view.send(.use(code.id, only: nil))
        XCTAssertEqual(writes.count, 1)
        XCTAssertEqual(current.activities, ["code"])
        XCTAssertEqual(current.filters.ids, ["code", "link"])
        XCTAssertEqual(current.transforms.ids, [GuideFixture.pretty, GuideFixture.trim])
        XCTAssertEqual(current.filters.custom, before.filters.custom)
        XCTAssertEqual(current.transforms.custom, before.transforms.custom)
        XCTAssertEqual(current.settings, before.settings)
        view.send(.use(code.id, only: nil))
        XCTAssertEqual(writes.count, 1)
        view.send(.use(GuideFixture.catalog.basic.id, only: nil))
        XCTAssertEqual(writes.count, 2)
        XCTAssertEqual(current.activities, [])
        XCTAssertEqual(current.filters.ids, ["text"])
        XCTAssertEqual(current.transforms.ids, [GuideFixture.trim])
    }

    func testIndependentCustomOrderSurvivesSwitchingEitherList() {
        let start = GuideFixture.snapshot
        var current = selection.applying(.pin("link", in: .filters), to: start)
        XCTAssertEqual(current.filters.custom, ["text", "link"])
        XCTAssertTrue(current.filters.usesCustom)
        XCTAssertEqual(current.transforms, start.transforms)
        current = selection.applying(.move("link", by: -1, in: .filters), to: current)
        XCTAssertEqual(current.filters.custom, ["link", "text"])
        current = selection.applying(.pin(GuideFixture.pretty, in: .transforms), to: current)
        current = selection.applying(.move(GuideFixture.trim, by: 1, in: .transforms), to: current)
        XCTAssertEqual(current.transforms.custom, [GuideFixture.pretty, GuideFixture.trim])
        current = selection.applying(.use("writing", only: nil), to: current)
        let suggestedTransforms = current.transforms
        current = selection.applying(.restore(.filters), to: current)
        XCTAssertEqual(current.filters.ids, ["link", "text"])
        XCTAssertEqual(selection.activeName(.filters, in: current), "Custom")
        XCTAssertEqual(selection.activeName(.transforms, in: current), "Writing")
        XCTAssertEqual(current.transforms, suggestedTransforms)
        current = selection.applying(.restore(.transforms), to: current)
        XCTAssertEqual(current.transforms.ids, [GuideFixture.pretty, GuideFixture.trim])
        XCTAssertEqual(current.filters.ids, ["link", "text"])
        XCTAssertEqual(current.settings, start.settings)
    }

    func testEmptyCustomStaysEmptyAfterAnotherSet() {
        var current = GuideFixture.snapshot
        current = selection.applying(.unpin("text", in: .filters), to: current)
        XCTAssertEqual(current.filters.custom, [])
        current = selection.applying(.use("writing", only: .filters), to: current)
        XCTAssertEqual(current.filters.ids, ["text", "link"])
        current = selection.applying(.restore(.filters), to: current)
        XCTAssertTrue(current.filters.ids.isEmpty)
        XCTAssertEqual(current.filters.custom, [])
        XCTAssertTrue(current.filters.usesCustom)
        XCTAssertEqual(current.transforms, GuideFixture.snapshot.transforms)
    }

    func testFirstCustomChoiceCopiesTheCurrentPinsOfOneListOnly() {
        for library in SetupLibrary.allCases {
            let other: SetupLibrary = library == .filters ? .transforms : .filters
            var start = GuideFixture.snapshot
            start.filters.custom = nil
            start.transforms.custom = nil
            apply("code", to: library, in: &start)
            let ids = start[library].ids
            XCTAssertEqual(ids, library == .filters ? ["code", "link"] : [GuideFixture.pretty, GuideFixture.trim])

            let custom = selection.applying(.restore(library), to: start)

            XCTAssertEqual(custom[library].custom, ids, library.rawValue)
            XCTAssertEqual(custom[library].ids, ids, "Nothing on screen moves")
            XCTAssertTrue(custom[library].usesCustom)
            XCTAssertEqual(custom[library].suggestedBy, ["code"])
            XCTAssertEqual(custom[library].customOrigin, "code")
            XCTAssertEqual(custom[other], start[other])
            XCTAssertEqual(custom.settings, start.settings)
        }
    }

    func testFirstCustomChoiceFromBasicOrNoPinsSavesExactlyThoseIDs() {
        for ids in [["text"], []] {
            var start = GuideFixture.snapshot
            start.filters = SetupPins(ids: ids)
            var current = selection.applying(.restore(.filters), to: start)
            XCTAssertEqual(current.filters.custom, ids)
            XCTAssertEqual(current.filters.ids, ids)
            XCTAssertTrue(current.filters.usesCustom)
            XCTAssertNil(current.filters.suggestedBy)
            XCTAssertEqual(current.transforms, start.transforms)
            current = selection.applying(.use("writing", only: .filters), to: current)
            current = selection.applying(.restore(.filters), to: current)
            XCTAssertEqual(current.filters.ids, ids, "A saved list, even an empty one, is not filled again")
        }
    }

    func testPlacingAPinMovesItToTheFinalIndexAndSavesCustom() {
        var start = GuideFixture.snapshot
        start = selection.applying(.pinAll(.filters), to: start)
        apply("code", to: .filters, in: &start)
        start.filters.ids = ["code", "text", "link"]
        for (id, index, expected) in [
            ("code", 1, ["text", "code", "link"]),
            ("code", 2, ["text", "link", "code"]),
            ("link", 0, ["link", "code", "text"])
        ] {
            let placed = selection.applying(.place(id, at: index, in: .filters), to: start)
            XCTAssertEqual(placed.filters.ids, expected)
            XCTAssertEqual(placed.filters.custom, expected)
            XCTAssertTrue(placed.filters.usesCustom)
            XCTAssertEqual(placed.filters.customOrigin, "code")
            XCTAssertEqual(placed.transforms, start.transforms)
        }
        var transforms = GuideFixture.snapshot
        transforms.transforms.ids = [GuideFixture.trim, GuideFixture.pretty]
        let placed = selection.applying(.place(GuideFixture.pretty, at: 0, in: .transforms), to: transforms)
        XCTAssertEqual(placed.transforms.custom, [GuideFixture.pretty, GuideFixture.trim])
        XCTAssertEqual(placed.filters, transforms.filters)
    }

    func testPlacingWithoutAChangeDoesNotReplaceCustom() {
        var start = GuideFixture.snapshot
        apply("code", to: .filters, in: &start)
        XCTAssertEqual(start.filters.ids, ["code", "link"])
        for (id, index) in [("missing", 0), ("text", 0), ("code", 0), ("link", 1), ("code", -1), ("code", 2)] {
            XCTAssertEqual(selection.applying(.place(id, at: index, in: .filters), to: start), start,
                           "\(id) at \(index)")
        }
    }

    func testInvalidOrRedundantPinEditsDoNotReplaceCustom() {
        let start = GuideFixture.snapshot
        let actions: [SetupActivitySelection.Action] = [
            .pin("text", in: .filters), .pin("retired-filter", in: .filters),
            .unpin("link", in: .filters), .move("text", by: -1, in: .filters),
            .move("missing", by: 1, in: .filters), .move(GuideFixture.trim, by: 1, in: .transforms)
        ]
        for action in actions { XCTAssertEqual(selection.applying(action, to: start), start) }
    }

    func testSearchUsesWildcardAndSubstringMatchingOnMetadataOnly() {
        XCTAssertEqual(selection.available(.filters, query: "  ").map(\.id), ["code", "text", "link"])
        XCTAssertEqual(selection.available(.filters, query: "  INk  ").map(\.id), ["link"])
        XCTAssertEqual(selection.available(.filters, query: "C?DE").map(\.id), ["code"])
        XCTAssertEqual(selection.available(.transforms, query: "*for Quo*").map(\.id), [GuideFixture.quotes])
        XCTAssertTrue(selection.available(.filters, query: "Example Code").isEmpty)
        XCTAssertTrue(selection.available(.transforms, query: "Result Trim").isEmpty)
    }

    func testPinAllUsesWholeCatalogOrderEvenWhenSearchNarrowsAvailableItems() {
        let start = GuideFixture.snapshot
        XCTAssertEqual(selection.available(.filters, query: "Text").count, 1)
        let filters = selection.applying(.pinAll(.filters), to: start)
        XCTAssertEqual(filters.filters.ids, ["code", "text", "link"])
        XCTAssertEqual(filters.filters.custom, filters.filters.ids)
        XCTAssertEqual(filters.transforms, start.transforms)
        let both = selection.applying(.pinAll(.transforms), to: filters)
        XCTAssertEqual(both.transforms.ids, [GuideFixture.trim, GuideFixture.quotes, GuideFixture.pretty])
        XCTAssertEqual(both.transforms.custom, both.transforms.ids)
        XCTAssertEqual(both.filters, filters.filters)
        XCTAssertEqual(selection.applying(.pinAll(.transforms), to: both), both)
    }

    @MainActor
    private func library(_ mode: ActivitySelectionPane.Mode, snapshot: Binding<SetupSnapshot>,
                         catalog: SetupCatalog = GuideFixture.catalog, editable: Set<String> = [],
                         preview: (@MainActor (String) -> Void)? = nil,
                         add: @escaping () -> Void = { XCTFail("Unexpected new entry") },
                         edit: @escaping (String) -> Void = { XCTFail("Unexpected edit of \($0)") }
    ) -> LibrarySelectionView {
        LibrarySelectionView(
            mode: mode, snapshot: snapshot, selection: SetupActivitySelection(catalog: catalog),
            multipleMatches: Binding(get: { true }, set: { _ in XCTFail("Unexpected setting change") }),
            editableIDs: editable, onPreview: nil, onPreviewFilter: preview, add: add, edit: edit)
    }

    @MainActor
    func testEditorCallbacksStayWithinTheirLibraryAndOnlyKnownCustomIDsCanBeEdited() throws {
        var events: [String] = []
        let snapshot = Binding<SetupSnapshot>.constant(GuideFixture.snapshot)
        let filters = library(.filters, snapshot: snapshot, editable: ["link", "removed"],
                              add: { events.append("add filter") },
                              edit: { events.append("filter " + $0) })
        let transforms = library(.transforms, snapshot: snapshot, editable: [GuideFixture.quotes],
                                 add: { events.append("add transform") },
                                 edit: { events.append("transform " + $0) })
        // A row carries an edit control only when the catalog lists it and its ID is editable.
        func editable(_ view: LibrarySelectionView, _ id: String) -> Bool {
            view.editableIDs.contains(id) && view.matches("", category: "All").contains { $0.id == id }
        }
        XCTAssertTrue(editable(filters, "link"))
        XCTAssertFalse(editable(filters, "text"))
        XCTAssertFalse(editable(filters, "removed"))
        XCTAssertFalse(editable(transforms, "link"))
        XCTAssertFalse(editable(transforms, GuideFixture.trim))
        XCTAssertTrue(editable(transforms, GuideFixture.quotes))
        func item(_ id: String) throws -> SetupChoice {
            try XCTUnwrap(transforms.matches("", category: "All").first { $0.id == id })
        }
        XCTAssertNil(transforms.rowAction(for: try item(GuideFixture.trim)).perform)
        filters.add()
        filters.edit("link")
        transforms.add()
        try XCTUnwrap(transforms.rowAction(for: try item(GuideFixture.quotes)).perform)()
        XCTAssertEqual(events, ["add filter", "filter link", "add transform", "transform " + GuideFixture.quotes])
    }

    @MainActor
    func testExamplesUseCatalogSamplesWithoutPinningOrOpeningEditors() throws {
        // The example route belongs to built-ins, which the pane knows by their catalog keys.
        let catalog = SetupCatalog(
            basic: GuideFixture.catalog.basic, activities: GuideFixture.catalog.activities,
            filters: GuideFixture.catalog.filters,
            transforms: [GuideFixture.sample("trim", "Trim"), GuideFixture.sample("quotes", "Quotes")])
        var pins = GuideFixture.snapshot
        pins.transforms = SetupPins(ids: ["trim"], custom: ["quotes"])
        let binding = Binding<SetupSnapshot>(
            get: { pins }, set: { _ in XCTFail("An example must not save changes") }
        )
        var previewed: [String] = []
        let filters = library(.filters, snapshot: binding, catalog: catalog, preview: { previewed.append($0) })
        let transforms = library(.transforms, snapshot: binding, catalog: catalog, editable: ["quotes"])

        let filter = try XCTUnwrap(filters.matches("", category: "All").first { $0.id == "code" })
        try XCTUnwrap(filters.rowAction(for: filter).perform)()
        XCTAssertEqual(previewed, ["code"])
        XCTAssertEqual(filter.sample, "Example Code")
        XCTAssertEqual(filters.snapshot.filters.ids, ["text"])
        let transform = try XCTUnwrap(transforms.matches("", category: "All").first { $0.id == "quotes" })
        let action = transforms.rowAction(for: transform)
        XCTAssertEqual(action.label, "Test example for Quotes")
        try XCTUnwrap(action.perform)()
        XCTAssertEqual(transform.sample, "Example Quotes")
        XCTAssertEqual(transform.result, "Result Quotes")
        XCTAssertEqual(transforms.snapshot.transforms.ids, ["trim"])
        XCTAssertFalse(transforms.matches("", category: "All").contains { $0.id == "code" })
        XCTAssertFalse(filters.matches("", category: "All").contains { $0.id == "removed" })
    }

    @MainActor
    func testAllModesFitCompactSettingsDetailWithoutWriting() {
        let size = CGSize(width: 470, height: 360)
        for mode in [ActivitySelectionPane.Mode.activities, .filters, .transforms] {
            let view = library(mode, snapshot: Binding(
                get: { GuideFixture.snapshot }, set: { _ in XCTFail("Layout must not change pins") }
            ))
            let host = NSHostingController(rootView: view)
            let measured = host.sizeThatFits(in: size)
            XCTAssertGreaterThan(measured.height, 0)
            XCTAssertLessThanOrEqual(measured.width, size.width)
            XCTAssertLessThanOrEqual(measured.height, size.height)
            host.view.frame = NSRect(origin: .zero, size: size)
            host.view.layoutSubtreeIfNeeded()
        }
    }
}
#endif
