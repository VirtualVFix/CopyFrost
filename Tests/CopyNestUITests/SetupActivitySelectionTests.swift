// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
import CopyNestCore
@testable import CopyNestUI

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
        XCTAssertEqual(snapshot.captureEnabled, before.captureEnabled)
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
        let pane = ActivitySelectionPane(mode: .activities, snapshot: Binding(
            get: { current }, set: { value in current = value; writes.append(value) }
        ), catalog: GuideFixture.catalog)
        let code = try XCTUnwrap(GuideFixture.catalog.activity("code"))
        XCTAssertEqual(selection.recommendedNames(.filters, for: code), ["Code", "Links"])
        XCTAssertEqual(selection.recommendedNames(.transforms, for: code), ["Pretty", "Trim"])
        pane.send(.use("retired-set", only: nil))
        XCTAssertTrue(writes.isEmpty)
        pane.send(.use(code.id, only: nil))
        XCTAssertEqual(writes.count, 1)
        XCTAssertEqual(current.activities, ["code"])
        XCTAssertEqual(current.filters.ids, ["code", "link"])
        XCTAssertEqual(current.transforms.ids, [GuideFixture.pretty, GuideFixture.trim])
        XCTAssertEqual(current.filters.custom, before.filters.custom)
        XCTAssertEqual(current.transforms.custom, before.transforms.custom)
        XCTAssertEqual(current.settings, before.settings)
        XCTAssertEqual(current.captureEnabled, before.captureEnabled)
        pane.send(.use(code.id, only: nil))
        XCTAssertEqual(writes.count, 1)
        pane.send(.use(GuideFixture.catalog.basic.id, only: nil))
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

    func testEmptyCustomIsRestorableWhileMissingCustomDoesNothing() {
        var current = GuideFixture.snapshot
        current.filters.custom = nil
        XCTAssertEqual(selection.applying(.restore(.filters), to: current), current)
        current = selection.applying(.unpin("text", in: .filters), to: current)
        XCTAssertEqual(current.filters.custom, [])
        current = selection.applying(.use("writing", only: .filters), to: current)
        XCTAssertEqual(current.filters.ids, ["text", "link"])
        current = selection.applying(.restore(.filters), to: current)
        XCTAssertTrue(current.filters.ids.isEmpty)
        XCTAssertTrue(current.filters.usesCustom)
        XCTAssertEqual(current.transforms, GuideFixture.snapshot.transforms)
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
    func testEditorCallbacksStayWithinTheirLibraryAndOnlyKnownCustomIDsCanBeEdited() {
        var events: [String] = []
        func pane(_ mode: ActivitySelectionPane.Mode) -> ActivitySelectionPane {
            ActivitySelectionPane(
                mode: mode, snapshot: .constant(GuideFixture.snapshot), catalog: GuideFixture.catalog,
                customFilterIDs: ["link", "removed"], customTransformIDs: [GuideFixture.quotes],
                onAddFilter: { events.append("add filter") },
                onEditFilter: { events.append("filter " + $0) },
                onAddTransform: { events.append("add transform") },
                onEditTransform: { events.append("transform " + $0) }
            )
        }
        let filters = pane(.filters)
        let transforms = pane(.transforms)
        XCTAssertNil(pane(.activities).onAdd)
        XCTAssertNil(filters.editAction(for: "text"))
        XCTAssertNil(filters.editAction(for: "removed"))
        XCTAssertNil(transforms.editAction(for: "link"))
        XCTAssertNil(transforms.editAction(for: GuideFixture.trim))
        filters.onAdd?()
        filters.editAction(for: "link")?()
        transforms.onAdd?()
        transforms.editAction(for: GuideFixture.quotes)?()
        XCTAssertEqual(events, ["add filter", "filter link", "add transform", "transform " + GuideFixture.quotes])
    }

    @MainActor
    func testExamplesUseCatalogSamplesWithoutPinningOrOpeningEditors() throws {
        let binding = Binding<SetupSnapshot>(
            get: { GuideFixture.snapshot }, set: { _ in XCTFail("An example must not save changes") }
        )
        let filters = ActivitySelectionPane(mode: .filters, snapshot: binding, catalog: GuideFixture.catalog)
        let transforms = ActivitySelectionPane(mode: .transforms, snapshot: binding, catalog: GuideFixture.catalog,
                                              customTransformIDs: [GuideFixture.quotes],
                                              onEditTransform: { _ in XCTFail("Preview must not edit a recipe") })
        let filter = try XCTUnwrap(filters.sample(for: "code"))
        XCTAssertEqual(filter.scene, .filters)
        XCTAssertEqual(filter.example?.sample, "Example Code")
        XCTAssertEqual(filter.snapshot.filters.ids, ["text"])
        let transform = try XCTUnwrap(transforms.sample(for: GuideFixture.quotes))
        XCTAssertEqual(transform.scene, .transforms)
        XCTAssertEqual(transform.example?.sample, "Example Quotes")
        XCTAssertEqual(transform.example?.result, "Result Quotes")
        XCTAssertEqual(transform.snapshot.transforms.ids, [GuideFixture.trim])
        XCTAssertNil(transforms.sample(for: "code"))
        XCTAssertNil(filters.sample(for: "removed"))
    }

    @MainActor
    func testAllModesFitCompactSettingsDetailWithoutWriting() {
        let size = CGSize(width: 470, height: 360)
        for mode in [ActivitySelectionPane.Mode.activities, .filters, .transforms] {
            let pane = ActivitySelectionPane(mode: mode, snapshot: Binding(
                get: { GuideFixture.snapshot }, set: { _ in XCTFail("Layout must not change pins") }
            ), catalog: GuideFixture.catalog)
            let host = NSHostingController(rootView: pane)
            let measured = host.sizeThatFits(in: size)
            XCTAssertGreaterThan(measured.height, 0)
            XCTAssertLessThanOrEqual(measured.width, size.width)
            XCTAssertLessThanOrEqual(measured.height, size.height)
        }
    }
}
#endif
