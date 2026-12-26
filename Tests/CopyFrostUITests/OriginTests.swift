// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import Foundation
import SwiftUI
import XCTest
@testable import CopyFrostUI

final class OriginTests: XCTestCase {
    private let catalog = GuideFixture.catalog
    private let selection = SetupActivitySelection(catalog: GuideFixture.catalog)

    private func reload(_ snapshot: SetupSnapshot) throws -> SetupSnapshot {
        let bytes = try JSONEncoder().encode(snapshot.appliedSettings)
        let settings = try JSONDecoder().decode(AppSettings.self, from: bytes)
        return catalog.snapshot(settings)
    }

    func testIndependentPresetsSurviveReorderAndRelaunch() throws {
        var settings = AppSettings.default
        settings.menuIconPreset = .paws
        settings.appAppearance = .dark
        var current = catalog.snapshot(settings)
        current = selection.applying(.use("code", only: .filters), to: current)
        current = selection.applying(.use("writing", only: .transforms), to: current)
        current = try reload(current)
        XCTAssertEqual(current.filters.ids, ["code", "link"])
        XCTAssertEqual(current.transforms.ids, [GuideFixture.trim, GuideFixture.quotes])

        current = selection.applying(.move("link", by: -1, in: .filters), to: current)
        current = try reload(current)
        current = selection.applying(.move(GuideFixture.trim, by: 1, in: .transforms), to: current)
        current = try reload(current)
        XCTAssertEqual(current.filters.ids, ["link", "code"])
        XCTAssertEqual(current.transforms.ids, [GuideFixture.quotes, GuideFixture.trim])
        XCTAssertEqual(current.filters.suggestedBy, ["code"])
        XCTAssertEqual(current.transforms.suggestedBy, ["writing"])
        XCTAssertTrue(current.activities.isEmpty)

        let filters = current.filters
        let target = try XCTUnwrap(current.transforms.suggestedBy?.first)
        current = try reload(selection.applying(.use(target, only: .transforms), to: current))
        XCTAssertEqual(current.transforms.ids, [GuideFixture.trim, GuideFixture.quotes])
        XCTAssertEqual(current.transforms.custom, [GuideFixture.quotes, GuideFixture.trim])
        XCTAssertEqual(current.filters, filters)
        XCTAssertEqual(current.settings.menuIconPreset, .paws)
        XCTAssertEqual(current.settings.appAppearance, .dark)
    }

    func testSwitchingBothPresetsKeepsSavedOriginsAndOnlyEditingReplacesCustom() throws {
        var current = catalog.snapshot(.default)
        current = selection.applying(.use("code", only: nil), to: current)
        current = selection.applying(.pinAll(.filters), to: current)
        current = selection.applying(.unpin(GuideFixture.pretty, in: .transforms), to: current)
        current = selection.applying(.unpin(GuideFixture.trim, in: .transforms), to: current)
        current = try reload(selection.applying(.use("writing", only: nil), to: current))
        XCTAssertEqual(current.filters.custom, ["code", "text", "link"])
        XCTAssertEqual(current.transforms.custom, [])
        current = selection.applying(.restore(.transforms), to: current)
        current = selection.applying(.restore(.filters), to: current)
        XCTAssertEqual(current.filters.suggestedBy, ["code"])
        XCTAssertEqual(current.transforms.suggestedBy, ["code"])
        current = try reload(selection.applying(.use("code", only: .filters), to: current))
        XCTAssertEqual(current.filters.ids, ["code", "link"])
        XCTAssertEqual(current.filters.custom, ["code", "text", "link"])
        XCTAssertTrue(current.transforms.usesCustom)
        XCTAssertEqual(current.transforms.ids, [])

        current = selection.applying(.use("writing", only: .filters), to: current)
        current = try reload(selection.applying(.unpin("link", in: .filters), to: current))
        XCTAssertEqual(current.filters.custom, ["text"])
        XCTAssertEqual(current.filters.suggestedBy, ["writing"])
        XCTAssertEqual(current.transforms.suggestedBy, ["code"])
    }

    func testFirstCustomChoiceSurvivesAnotherSetAndRelaunch() throws {
        var current = catalog.snapshot(.default)
        current = try reload(selection.applying(.use("code", only: nil), to: current))
        XCTAssertNil(current.filters.custom)
        XCTAssertNil(current.transforms.custom)
        let code: [SetupLibrary: [String]] = [.filters: ["code", "link"],
                                              .transforms: [GuideFixture.pretty, GuideFixture.trim]]
        for library in SetupLibrary.allCases {
            let other: SetupLibrary = library == .filters ? .transforms : .filters
            let otherPins = current[other]
            current = try reload(selection.applying(.restore(library), to: current))
            XCTAssertTrue(current[library].usesCustom, library.rawValue)
            XCTAssertEqual(current[library].custom, code[library])
            XCTAssertEqual(current[library].suggestedBy, ["code"])
            XCTAssertEqual(current[other], otherPins)

            current = try reload(selection.applying(.use("writing", only: library), to: current))
            XCTAssertEqual(current[library].ids,
                           library == .filters ? ["text", "link"] : [GuideFixture.trim, GuideFixture.quotes])
            current = try reload(selection.applying(.restore(library), to: current))
            XCTAssertTrue(current[library].usesCustom)
            XCTAssertEqual(current[library].ids, code[library])
            XCTAssertEqual(current[library].suggestedBy, ["code"])
        }
    }

    func testOldPreferencesKeepOneKnownSuggestionOrFallBackToBasic() throws {
        for activities in [[], ["writing"], ["code", "writing"], ["retired"]] {
            var settings = AppSettings.default
            settings.activitySelections = try JSONDecoder().decode(ActivitySelections.self, from: Data("""
                {"filters":"custom","transforms":"code","customFilters":[],"selectedActivities":[]}
                """.utf8))
            settings.activitySelections.selectedActivities = activities
            var current = catalog.snapshot(settings)
            XCTAssertEqual(current.appliedSettings.activitySelections, settings.activitySelections)
            XCTAssertTrue(current.filters.usesCustom)
            XCTAssertEqual(current.filters.ids, [])
            let expected = activities == ["writing"] ? ["writing"] : []
            XCTAssertEqual(current.filters.suggestedBy, expected)
            current = try reload(selection.applying(.use("code", only: nil), to: current))
            current = selection.applying(.restore(.filters), to: current)
            XCTAssertEqual(current.filters.suggestedBy, expected)
            XCTAssertEqual(current.transforms.suggestedBy, ["code"])
        }
    }

    func testCombinedSetupUsesBasicAsOrigin() throws {
        var current = catalog.snapshot(.default)
        var draft = SetupDraft(snapshot: current, catalog: catalog, firstRun: true)
        draft.toggleActivity("code", catalog: catalog)
        draft.toggleActivity("writing", catalog: catalog)
        current = try reload(draft.finished(over: current, catalog: catalog))
        XCTAssertEqual(current.filters.suggestedBy, [])
        XCTAssertEqual(current.transforms.suggestedBy, [])
        XCTAssertEqual(current.filters.custom, ["code", "link", "text"])
    }

    func testHistoryAndTourChoicesKeepTransformOriginAndAliases() {
        let actions = TransformConfig.empty.availableTransforms()
        let app = PaperNestCatalog.make(available: actions)
        let picker = SetupActivitySelection(catalog: app)
        var settings = AppSettings.default
        settings.activitySelections.transforms = "code"
        let code = app.snapshot(settings)
        let edited = picker.applying(.move("pretty", by: 1, in: .transforms), to: code)
        settings = edited.appliedSettings
        settings.activitySelections.transforms = "writing"
        settings.activitySelections.transforms = "custom"
        let custom = app.snapshot(settings)
        XCTAssertEqual(Array(custom.transforms.ids.prefix(2)), ["minify", "pretty"])
        XCTAssertEqual(custom.transforms.suggestedBy, ["code"])
        XCTAssertEqual(settings.orderedTransforms(actions, pinsOnly: true).first?.id, BuiltinTransform.jsonMinify.id)

        var writing = picker.applying(.use("writing", only: .transforms), to: custom)
        TourChange.transforms(custom.transforms).apply(to: &writing)
        XCTAssertEqual(writing.transforms, custom.transforms)
    }

    func testCreatingAnotherFilterUsesTheCurrentPresetEvenWithSavedCustomFilters() throws {
        var settings = AppSettings.default
        settings.activitySelections.filters = "code"
        settings.activitySelections.saveCustomFilters(["code", "user-1"])
        settings.activitySelections.transforms = "code"
        settings.activitySelections.filters = "writing"
        settings.activitySelections.saveCustomFilters(["text", "user-2"])
        settings.activitySelections.saveCustomFilters(["text", "user-2", "user-3"])

        let current = try reload(catalog.snapshot(settings))
        XCTAssertEqual(current.filters.suggestedBy, ["writing"])
        XCTAssertEqual(current.filters.ids, ["text", "user-2", "user-3"])
        XCTAssertEqual(current.transforms.suggestedBy, ["code"])
        XCTAssertNil(current.transforms.custom)
    }

    func testFirstFilterEditorPinThenHistorySwitchKeepsSourcePreset() throws {
        var settings = AppSettings.default
        settings.activitySelections.filters = "code"
        settings.activitySelections.saveCustomFilters(["code", "link", "user-1"])
        var current = try reload(catalog.snapshot(settings))
        XCTAssertEqual(current.filters.suggestedBy, ["code"])
        settings = current.appliedSettings
        settings.activitySelections.filters = "writing"
        settings.activitySelections.filters = "custom"
        current = try reload(catalog.snapshot(settings))
        XCTAssertEqual(current.filters.suggestedBy, ["code"])
        XCTAssertEqual(current.filters.ids, ["code", "link", "user-1"])
        XCTAssertEqual(current.transforms.ids, [GuideFixture.trim])
    }
}

extension LibrarySelectionViewTests {
    func testOriginResetPressRequiresConfirmationBeforeWriting() throws {
        let catalog = PaperNestCatalog.make(available: [])
        let selection = SetupActivitySelection(catalog: catalog)
        let code = selection.applying(.use("code", only: .filters), to: catalog.snapshot(.default))
        let original = selection.applying(.move("code", by: 1, in: .filters), to: code).appliedSettings
        var settings = original
        var writes = [AppSettings]()
        var opened = 0
        let view = LibrarySettingsPane(
            settings: Binding(get: { settings }, set: { settings = $0; writes.append($0) }),
            transforms: .constant(.empty), mode: .filters, onOpenHistory: { opened += 1 }).selection
        try XCTUnwrap(view.onPreview)()
        XCTAssertEqual(opened, 1)
        let request = view.reset
        XCTAssertEqual(request.title, "Use Code?")
        XCTAssertTrue(request.isEnabled)
        XCTAssertEqual(request.pins.ids, original.activitySelections.customFilters)
        XCTAssertNotEqual(request.pins.ids, code.filters.ids)
        XCTAssertTrue(writes.isEmpty)

        settings.activitySelections.filters = "writing"
        view.confirmReset(request)
        XCTAssertTrue(writes.isEmpty, "A stale confirmation must not overwrite the current preset")
        settings = original
        view.confirmReset(request)
        XCTAssertEqual(writes.count, 1)
        XCTAssertEqual(settings.activitySelections.filters, "code")
        XCTAssertEqual(settings.activitySelections.customFilters, original.activitySelections.customFilters)
        XCTAssertEqual(view.snapshot.filters.ids, code.filters.ids)
        XCTAssertEqual(settings.activitySelections.transforms, original.activitySelections.transforms)
    }

    func testOriginResetLabelAndBasicControlInEnglishAndUnsupportedLocale() throws {
        let catalog = PaperNestCatalog.make(available: TransformConfig.empty.availableTransforms())
        let selection = SetupActivitySelection(catalog: catalog)
        var current = catalog.snapshot(.default)
        current = selection.applying(.use("code", only: .filters), to: current)
        current = selection.applying(.use("writing", only: .transforms), to: current)
        current = selection.applying(.move("code", by: 1, in: .filters), to: current)
        current = selection.applying(.move("trim", by: 1, in: .transforms), to: current)
        _ = NSApplication.shared
        var englishSizes = [String: CGSize]()
        for locale in [Locale(identifier: "en"), Locale(identifier: "zz")] {
            func check(_ mode: ActivitySelectionPane.Mode, _ settings: AppSettings, _ label: String, enabled: Bool) {
                let view = LibrarySettingsPane(settings: .constant(settings), transforms: .constant(.empty),
                                               mode: mode).selection
                XCTAssertEqual(view.reset.label, label)
                XCTAssertEqual(view.reset.isEnabled, enabled)
                let button = view.resetButton.buttonStyle(.link).environment(\.locale, locale)
                let size = NSHostingView(rootView: button).fittingSize
                XCTAssertGreaterThan(size.width, 0)
                if locale.identifier == "en" {
                    englishSizes[label] = size
                } else {
                    XCTAssertEqual(englishSizes[label], size)
                }
            }
            check(.filters, .default, "Use Basic", enabled: false)
            check(.filters, current.appliedSettings, "Restore Code", enabled: true)
            check(.transforms, current.appliedSettings, "Restore Writing", enabled: true)
        }
    }
}
#endif
