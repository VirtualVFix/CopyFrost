// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import Foundation
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

final class CFDraftTests: XCTestCase {
    func testSkipThenSettingsEditAndRelaunchUseOnlyThePersistedChoiceUntilSetupFinishes() throws {
        let suite = "test.copyfrost.setup.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let catalog = GuideFixture.catalog
        var settings = AppSettings.default
        settings.setupState = .pending
        let initial = catalog.snapshot(settings)
        var first = SetupDraft(snapshot: initial, catalog: catalog, firstRun: true)
        first.visit(.layout)
        first.value.settings.menuIconPreset = .paws
        let skipped = try XCTUnwrap(first.skipped())
        settings.setupState = .skipped
        store.save(settings)
        XCTAssertEqual(store.load().menuIconPreset, .fox)

        settings.menuIconPreset = .clipboard
        store.save(settings)
        let current = catalog.snapshot(SettingsStore(defaults: defaults).load())
        XCTAssertEqual(skipped.resumed(over: current).value.settings.menuIconPreset, .clipboard)
        var reopened = SetupDraft(snapshot: current, catalog: catalog, firstRun: false)
        XCTAssertEqual(reopened.value.settings.menuIconPreset, .clipboard)
        XCTAssertNil(reopened.skipped())
        reopened.visit(.review)
        var applied = reopened.finished(over: current, catalog: catalog).appliedSettings
        XCTAssertEqual(applied.menuIconPreset, .clipboard)
        XCTAssertEqual(applied.setupState, .skipped)

        reopened.visit(.layout)
        reopened.value.settings.menuIconPreset = .paws
        reopened.visit(.review)
        XCTAssertEqual(store.load().menuIconPreset, .clipboard)
        applied = reopened.finished(over: current, catalog: catalog).appliedSettings
        // AppDelegate.applySetup sets this only when accepting the proposal.
        applied.setupState = .finished
        store.save(applied)
        let persisted = SettingsStore(defaults: defaults).load()
        XCTAssertEqual(persisted.menuIconPreset, .paws)
        XCTAssertEqual(persisted.setupState, .finished)
    }

    func testLiveSymbolWinsOverSkippedDraftEvenWhenLiveChoiceReturnsToFox() throws {
        let catalog = GuideFixture.catalog
        var current = catalog.snapshot(.default)
        current.settings.setupState = .pending
        current.settings.menuIconPreset = .paws
        var draft = SetupDraft(snapshot: current, catalog: catalog, firstRun: true)
        draft.visit(.layout)
        draft.value.settings.menuIconPreset = .clipboard
        draft.value.settings.appAppearance = .dark
        draft.visit(.capture)
        draft.visit(draft.step.offset(-1))
        XCTAssertEqual(draft.value.settings.menuIconPreset, .clipboard)
        let saved = try XCTUnwrap(draft.skipped())
        XCTAssertEqual(saved.baseline.settings.menuIconPreset, .paws)
        XCTAssertEqual(saved.value.settings.menuIconPreset, .clipboard)
        XCTAssertEqual(current.settings.menuIconPreset, .paws)

        current.settings.setupState = .skipped
        current.settings.captureAnimationCategories = [.image]
        XCTAssertEqual(saved.resumed(over: current).value.settings.menuIconPreset, .clipboard)
        current.settings.menuIconPreset = .fox
        let resumed = saved.resumed(over: current)
        XCTAssertEqual(resumed.value.settings.menuIconPreset, .fox)
        XCTAssertEqual(resumed.value.settings.appAppearance, .dark)
        let result = resumed.finished(over: current, catalog: catalog)
        XCTAssertEqual(result.appliedSettings.menuIconPreset, .fox)
        XCTAssertEqual(result.appliedSettings.captureAnimationCategories, [.image])
        XCTAssertEqual(result.appliedSettings.setupState, .skipped)
    }

    func testReopenedSetupMergesSymbolIndependentlyOfLayoutAndRechecksItAtFinish() {
        let catalog = GuideFixture.catalog
        var current = catalog.snapshot(.default)
        current.settings.setupState = .finished
        current.settings.menuIconPreset = .clipboard
        var draft = SetupDraft(snapshot: current, catalog: catalog, firstRun: false)
        draft.visit(.layout)
        XCTAssertEqual(draft.value.settings.menuIconPreset, .clipboard)
        draft.value.settings.menuIconPreset = .fox
        draft.value.settings.allowMultipleFilterMatches = false
        draft.visit(.review)
        XCTAssertNil(draft.skipped())
        current.layout = .strip
        current.settings.captureAnimationEnabled = false
        let proposal = draft.finished(over: current, catalog: catalog)
        XCTAssertEqual(proposal.appliedSettings.menuIconPreset, .fox)
        XCTAssertEqual(proposal.layout, .strip)
        XCTAssertFalse(proposal.appliedSettings.captureAnimationEnabled)

        current.settings.menuIconPreset = .paws
        let latest = draft.finished(over: current, catalog: catalog)
        XCTAssertEqual(latest.appliedSettings.menuIconPreset, .paws)
        XCTAssertFalse(latest.appliedSettings.allowMultipleFilterMatches)
        XCTAssertEqual(latest.appliedSettings.setupState, .finished)
    }

    func testSetupUsesCopyFrostInActivitiesAndPrivacyHelp() {
        XCTAssertEqual(SetupStep.review.heading, "Review your setup")
        XCTAssertEqual(SetupStep.activities.heading, "What do you use CopyFrost for?")
        for locks in [true, false] {
            var start = GuideFixture.snapshot
            start.settings.lockOnScreenLock = locks
            let help = SetupHelp(.privacy, draft: SetupDraft(snapshot: start, catalog: GuideFixture.catalog, firstRun: true),
                                 catalog: GuideFixture.catalog, status: SetupStatus())
            XCTAssertTrue(help.sections.contains {
                $0.text.contains("Locking CopyFrost stops capture until you unlock it.")
            })
        }
    }

    func testSkippedLayoutChoiceSurvivesResumeAndFinishOverUnrelatedSettingsChange() throws {
        let catalog = GuideFixture.catalog
        let input = #"{"setupState":"pending","appAppearance":"dark","menuIconPreset":"clipboard"}"#
        let edited = try JSONDecoder().decode(AppSettings.self, from: Data(input.utf8))
        var current = catalog.snapshot(.default)
        current.settings.setupState = .pending
        var draft = SetupDraft(snapshot: current, catalog: catalog, firstRun: true)
        draft.visit(.layout)
        draft.value.settings = edited
        draft.visit(.capture)
        draft.visit(draft.step.offset(-1))
        let saved = try JSONEncoder().encode(XCTUnwrap(draft.skipped()))

        current.settings.setupState = .skipped
        current.settings.captureAnimationEnabled = false
        let resumed = try JSONDecoder().decode(SetupDraft.self, from: saved).resumed(over: current)
        XCTAssertEqual(resumed.step, .layout)
        XCTAssertNil(resumed.skipped())
        let result = resumed.finished(over: current, catalog: catalog)
        let settings = result.appliedSettings
        XCTAssertEqual(settings.setupState, .skipped)
        XCTAssertFalse(settings.captureAnimationEnabled)
        XCTAssertEqual(settings.appAppearance, .dark)
        let data = try JSONEncoder().encode(settings)
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(fields["menuIconPreset"] as? String, "clipboard")
    }
}
#endif
