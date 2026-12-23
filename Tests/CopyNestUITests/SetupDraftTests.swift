// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
import CopyNestCore
@testable import CopyNestUI

enum GuideFixture {
    static let trim = BuiltinTransform.trimWhitespace.id.rawValue
    static let quotes = BuiltinTransform.straightQuotes.id.rawValue
    static let pretty = BuiltinTransform.jsonPretty.id.rawValue

    static func sample(_ id: String, _ name: String, matches: [String] = []) -> SetupChoice {
        SetupChoice(id: id, name: name, description: "Sample for \(name)", symbol: "doc",
                    sample: "Example \(name)", result: "Result \(name)", matches: matches)
    }

    static let catalog = SetupCatalog(
        basic: .init(choice: sample("basic", "Basic"), filters: ["text"], transforms: [trim]),
        activities: [
            .init(choice: sample("code", "Code"), filters: ["code", "link"], transforms: [pretty, trim]),
            .init(choice: sample("writing", "Writing"), filters: ["text", "link"], transforms: [trim, quotes])
        ],
        filters: [sample("code", "Code", matches: ["code", "text"]), sample("text", "Text"), sample("link", "Links")],
        transforms: [sample(trim, "Trim"), sample(quotes, "Quotes"), sample(pretty, "Pretty")]
    )

    static var snapshot: SetupSnapshot {
        .init(settings: .default, captureEnabled: false, activities: [],
              filters: .init(ids: ["text"], custom: ["link", "code"]),
              transforms: .init(ids: [trim], custom: [quotes]))
    }
}

final class SetupDraftTests: XCTestCase {
    private let catalog = GuideFixture.catalog

    func testSevenStepsPreserveOrderedSuggestionsAndReversibleBasic() {
        var draft = SetupDraft(snapshot: GuideFixture.snapshot, catalog: catalog, firstRun: true)
        XCTAssertEqual(SetupStep.allCases.map(\.title),
                       ["Activities", "Filters", "Transforms", "Layout", "Capture", "Privacy", "Review"])
        XCTAssertEqual(draft.step.offset(-1), .activities)
        XCTAssertFalse(draft.value.captureEnabled)
        XCTAssertEqual(draft.value.filters.ids, ["text"])
        draft.toggleActivity("writing", catalog: catalog)
        draft.toggleActivity("code", catalog: catalog)
        XCTAssertEqual(draft.value.filters.ids, ["text", "link", "code"])
        XCTAssertEqual(draft.value.transforms.ids, [GuideFixture.trim, GuideFixture.quotes, GuideFixture.pretty])
        draft.visit(.review)
        XCTAssertEqual(draft.step.offset(1), .review)
        draft.visit(.filters)
        draft.move("link", in: .filters, by: -1)
        let combined = draft.value
        draft.visit(.activities)
        draft.useBasic(catalog)
        XCTAssertEqual(draft.value.filters.ids, ["text"])
        draft.restore()
        XCTAssertEqual(draft.value, combined)
        let result = draft.finished(over: GuideFixture.snapshot, catalog: catalog)
        XCTAssertEqual(result.filters.custom, ["link", "text", "code"])
        XCTAssertEqual(result.transforms.custom, combined.transforms.ids)
        draft.toggleActivity("code", catalog: catalog)
        XCTAssertEqual(draft.value.activities, ["writing"])
        draft.toggleActivity("writing", catalog: catalog)
        XCTAssertEqual(draft.value.activities, [])
        XCTAssertEqual(draft.value.filters.ids, ["text"])
    }

    func testCustomListsAreIndependentAndAnEmptySelectionSurvives() {
        let start = GuideFixture.snapshot
        var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        draft.restoreList(.filters, custom: true, catalog: catalog)
        XCTAssertEqual(draft.value.filters.ids, ["link", "code"])
        draft.togglePin("code", in: .filters)
        draft.restoreList(.filters, custom: true, catalog: catalog)
        XCTAssertEqual(draft.value.filters.ids, ["link", "code"])
        draft.restoreList(.filters, custom: false, catalog: catalog)
        draft.togglePin("text", in: .filters)
        draft.value.settings.allowMultipleFilterMatches = false
        let result = draft.finished(over: start, catalog: catalog)
        XCTAssertEqual(result.filters.custom, [])
        XCTAssertEqual(result.transforms, start.transforms)
        XCTAssertFalse(result.settings.allowMultipleFilterMatches)
        draft.restoreList(.transforms, custom: true, catalog: catalog)
        XCTAssertEqual(draft.value.transforms.ids, [GuideFixture.quotes])
        XCTAssertTrue(draft.value.filters.ids.isEmpty)
        XCTAssertNil(draft.skipped())
    }

    func testSavedDraftRestoresStepAndOnlyUncontestedChoicesAfterInterveningEdits() throws {
        var start = GuideFixture.snapshot
        start.settings.deniedBundleIDs = ["example.private.synthetic"]
        var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: true)
        draft.visit(.privacy)
        draft.value.settings.maxItems = 50
        draft.value.settings.lockOnScreenLock = true
        draft.value.settings.categoryTTLs[.credential] = .minutes(5)
        draft.value.captureEnabled = true
        draft.toggleActivity("code", catalog: catalog)
        let bytes = try JSONEncoder().encode(XCTUnwrap(draft.skipped()))
        XCTAssertFalse(String(decoding: bytes, as: UTF8.self).contains("example.private.synthetic"))
        XCTAssertFalse(start.captureEnabled)
        var current = start
        current.settings.maxItems = 100
        current.settings.categoryTTLs[.text] = .days(3)
        current.settings.showUpdateNotesOnLaunch = false
        current.filters = .init(ids: ["link"])
        let saved = try JSONDecoder().decode(SetupDraft.self, from: bytes)
        let resumed = saved.resumed(over: current)
        XCTAssertEqual(resumed.step, .privacy)
        XCTAssertEqual(resumed.value.filters, current.filters)
        XCTAssertEqual(resumed.value.transforms.ids, [GuideFixture.pretty, GuideFixture.trim])
        XCTAssertTrue(resumed.value.captureEnabled)
        XCTAssertNil(resumed.skipped())
        var expected = current.settings
        expected.lockOnScreenLock = true
        expected.categoryTTLs[.credential] = .minutes(5)
        XCTAssertEqual(resumed.finished(over: current, catalog: catalog).settings, expected)
    }

    func testApplyingOnlyLayoutPreservesConsentAndUnrelatedSettings() {
        var start = GuideFixture.snapshot
        start.captureEnabled = true
        start.settings.pasteOnSelect = true
        start.settings.menuPasteOnSelect = true
        start.settings.captureClipboardImages = false
        start.settings.captureVideo = true
        for layout in SetupLayout.allCases {
            var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
            draft.value.layout = layout
            let result = draft.finished(over: start, catalog: catalog)
            XCTAssertEqual(result.layout, layout)
            XCTAssertEqual(result.settings.pasteOnSelect, layout != .peek, layout.rawValue)
            XCTAssertTrue(result.settings.menuPasteOnSelect)
            XCTAssertTrue(result.captureEnabled)
            XCTAssertFalse(result.settings.captureClipboardImages)
            XCTAssertTrue(result.settings.captureVideo)
        }
    }

    func testPreviewUsesRankedMatchesWithoutEditingPinsOrRunningTransforms() throws {
        var draft = SetupDraft(snapshot: GuideFixture.snapshot, catalog: catalog, firstRun: true)
        draft.toggleActivity("writing", catalog: catalog)
        draft.toggleActivity("code", catalog: catalog)
        let pins = draft.value.filters
        let sample = try XCTUnwrap(catalog.filters.first { $0.id == "code" })
        draft.value.settings.allowMultipleFilterMatches = true
        XCTAssertEqual(catalog.matchingFilters(for: sample, in: draft.value).map(\.id), ["code", "text"])
        draft.value.settings.allowMultipleFilterMatches = false
        XCTAssertEqual(catalog.matchingFilters(for: sample, in: draft.value).map(\.id), ["code"])
        XCTAssertEqual(draft.value.filters, pins)
        XCTAssertEqual(catalog.transforms.first?.result, "Result Trim")
        draft.togglePin("code", in: .filters)
        XCTAssertEqual(catalog.matchingFilters(for: sample, in: draft.value).map(\.id), ["text"])
    }

    func testCurrentSettingsWinWhenChangedWhileGuideIsOpen() {
        let start = GuideFixture.snapshot
        var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        draft.value.settings.maxItems = 50
        draft.value.settings.proxyPolicy.largeFilesEnabled = false
        draft.value.settings.recordingMode = .manualMask
        var current = start
        current.settings.maxItems = 256
        current.settings.proxyPolicy.thresholdBytes = 25_000_000
        current.settings.recordingMode = .excludeAndMask
        current.captureEnabled = true
        var expected = current
        expected.settings.proxyPolicy.largeFilesEnabled = false
        XCTAssertEqual(draft.finished(over: current, catalog: catalog), expected)
    }

    @MainActor
    func testWindowCloseDefersFirstRunAndCancelsReopenedGuideWithoutApplying() throws {
        var saved: SetupDraft?
        var cancellations = 0
        for first in [true, false] {
            let window = SetupView.makeWindow(catalog: catalog, snapshot: { GuideFixture.snapshot },
                                              firstRun: first, resume: saved,
                                              onFinish: { _ in XCTFail("Closing must not apply"); return false },
                                              onSkip: { saved = $0 }, onCancel: { cancellations += 1 })
            XCTAssertFalse(window.isVisible)
            XCTAssertEqual(window.title, "Set Up CopyFrost")
            XCTAssertEqual(window.contentView?.bounds.size, SetupView.guideSize)
            XCTAssertEqual(window.sharingType, ScreenCaptureExclusion.sharingType)
            window.close()
            XCTAssertNotNil(saved)
            XCTAssertEqual(cancellations, first ? 0 : 1)
        }
    }
}
#endif
