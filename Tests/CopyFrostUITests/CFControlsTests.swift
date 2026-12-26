// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CopyFrostCore
import SwiftUI
import XCTest
@testable import CopyFrostUI

final class CFControlsTests: XCTestCase {
    func testMenuBarSymbolSearchSelectsThePickerBesideAnimationPreferences() throws {
        var search = SettingsSearch()
        search.update("animations")
        let animations = try XCTUnwrap(search.selected)
        XCTAssertEqual(animations.id, "general.animations")
        XCTAssertTrue(animations.targets("General"))

        search.update("Menu bar icon set")
        let picker = try XCTUnwrap(search.selected, "The picker needs its own search destination")
        XCTAssertEqual(picker.section, .general)
        XCTAssertEqual(picker.title, "Menu bar icon set")
        XCTAssertTrue(picker.targets("Menu bar icon set"))
        XCTAssertNotEqual(picker.id, animations.id)

        // The earlier group name still finds it.
        for query in ["Menu bar symbol", "Fox", "Paws", "Clipboard symbol"] {
            search.update(query)
            XCTAssertEqual(search.selected?.id, picker.id, query)
        }
    }

    func testEnglishChoicesAndButtonIdentifiersAreStableOnBothSurfaces() {
        let presets = MenuIconPreset.allCases
        XCTAssertEqual(presets, [.fox, .paws, .clipboard])
        XCTAssertEqual(presets.map(\.title), ["Fox", "Paws", "Clipboard"])
        XCTAssertEqual(presets.map { MenuSymbolScope.general.identifier(for: $0) },
                       ["general.symbol.fox", "general.symbol.paws", "general.symbol.clipboard"])
        XCTAssertEqual(presets.map { MenuSymbolScope.setup.identifier(for: $0) },
                       ["setup.symbol.fox", "setup.symbol.paws", "setup.symbol.clipboard"])
        XCTAssertEqual(MenuSymbolScope.general.previewIdentifier, "general.animation.preview")
        XCTAssertEqual(MenuSymbolScope.setup.previewIdentifier, "setup.animation.preview")
    }

    @MainActor
    func testGeneralSelectionPreservesDisabledAnimationAndCategoryChoices() {
        var settings = AppSettings.default
        settings.captureAnimationEnabled = false
        settings.captureAnimationCategories = [.text]
        var expected = settings
        var writes = 0
        let binding = Binding(get: { settings }, set: { settings = $0; writes += 1 })
        let picker = MenuSymbolPicker(selection: binding.menuIconPreset, scope: .general,
                                      animationsEnabled: settings.captureAnimationEnabled)
        XCTAssertEqual(picker.selection, .fox)
        picker.select(.fox)
        XCTAssertEqual(writes, 0)
        for choice in [MenuIconPreset.paws, .clipboard, .fox] {
            picker.select(choice)
            expected.menuIconPreset = choice
            XCTAssertEqual(settings, expected)
        }
        XCTAssertEqual(writes, 3)
    }

    @MainActor
    func testLayoutPickerSurvivesBackSkipAndFinishWhileNewerSettingsWin() throws {
        let start = GuideFixture.snapshot
        let catalog = GuideFixture.catalog
        var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: true)
        draft.visit(.layout)
        let value = Binding(get: { draft.value }, set: { draft.value = $0 })
        let controls = SetupPreferences(value: value, step: draft.step)
        let original = draft.value
        controls.symbolPicker.select(.paws)
        var expected = original
        expected.settings.menuIconPreset = .paws
        XCTAssertEqual(draft.value, expected)
        draft.visit(.capture)
        draft.visit(draft.step.offset(-1))
        XCTAssertEqual(draft.step, .layout)
        XCTAssertEqual(controls.symbolPicker.selection, .paws)
        XCTAssertEqual(start.settings.menuIconPreset, .fox)

        let data = try JSONEncoder().encode(XCTUnwrap(draft.skipped()))
        let saved = try JSONDecoder().decode(SetupDraft.self, from: data)
        var current = start
        current.settings.showUpdateNotesOnLaunch.toggle()
        var resumed = saved.resumed(over: current)
        XCTAssertEqual(resumed.step, .layout)
        XCTAssertEqual(resumed.value.settings.menuIconPreset, .paws)
        XCTAssertNil(resumed.skipped())
        resumed.visit(.review)
        let finished = resumed.finished(over: current, catalog: catalog)
        XCTAssertEqual(finished.settings.menuIconPreset, .paws)
        XCTAssertEqual(finished.settings.showUpdateNotesOnLaunch, current.settings.showUpdateNotesOnLaunch)

        current.settings.menuIconPreset = .clipboard
        XCTAssertEqual(saved.resumed(over: current).value.settings.menuIconPreset, .clipboard)
        XCTAssertEqual(resumed.finished(over: current, catalog: catalog).settings.menuIconPreset, .clipboard)
    }

    @MainActor
    func testPickerFitsCompactSetupAndSettings() {
        for scope in [MenuSymbolScope.general, .setup] {
            for preset in MenuIconPreset.allCases {
                let picker = MenuSymbolPicker(selection: .constant(preset), scope: scope, animationsEnabled: true)
                let host = NSHostingController(rootView: picker)
                let size = host.sizeThatFits(in: CGSize(width: 350, height: 500))
                XCTAssertLessThanOrEqual(size.width, 350)
                XCTAssertGreaterThanOrEqual(size.height, 90)
                XCTAssertLessThanOrEqual(size.height, 160)
            }
        }
    }
}
#endif
