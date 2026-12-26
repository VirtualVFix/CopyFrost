// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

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
        .init(settings: .default, activities: [],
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
        XCTAssertEqual(draft.value.filters.ids, ["text"])
        draft.toggleActivity("writing", catalog: catalog)
        draft.toggleActivity("code", catalog: catalog)
        XCTAssertEqual(draft.value.filters.ids, ["text", "link", "code"])
        XCTAssertEqual(draft.value.transforms.ids, [GuideFixture.trim, GuideFixture.quotes, GuideFixture.pretty])
        draft.visit(.review)
        XCTAssertEqual(draft.step.offset(1), .review)
        draft.visit(.filters)
        draft.togglePin("text", in: .filters, catalog: catalog)
        draft.togglePin("text", in: .filters, catalog: catalog)
        let combined = draft.value
        draft.visit(.activities)
        draft.useBasic(catalog)
        XCTAssertEqual(draft.value.filters.ids, ["text"])
        draft.restore()
        XCTAssertEqual(draft.value, combined)
        let result = draft.finished(over: GuideFixture.snapshot, catalog: catalog)
        XCTAssertEqual(result.filters.custom, ["link", "code", "text"])
        XCTAssertEqual(result.transforms.custom, combined.transforms.ids)
        draft.toggleActivity("code", catalog: catalog)
        XCTAssertEqual(draft.value.activities, ["writing"])
        draft.toggleActivity("writing", catalog: catalog)
        XCTAssertEqual(draft.value.activities, [])
        XCTAssertEqual(draft.value.filters.ids, ["text"])
    }

    func testRestoreStaysAvailableAfterUseBasicAndOnePinChange() {
        var start = GuideFixture.snapshot
        start.activities = ["code"]
        start.filters = .init(ids: ["code", "link"], suggestedBy: ["code"])
        start.transforms = .init(ids: [GuideFixture.pretty], suggestedBy: ["code"])
        var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        XCTAssertEqual(draft.activityAction, .useBasic)
        draft.useBasic(catalog)
        XCTAssertEqual(draft.activityAction, .restore)
        draft.togglePin("link", in: .filters, catalog: catalog)
        XCTAssertEqual(draft.activityAction, .restore)
        draft.restore()
        XCTAssertEqual(draft.value.activities, ["code"])
        XCTAssertEqual(draft.activityAction, .useBasic)
        XCTAssertEqual(SetupDraft(snapshot: GuideFixture.snapshot, catalog: catalog, firstRun: true).activityAction, .isDefault)
    }

    func testCustomListsAreIndependentAndAnEmptySelectionSurvives() {
        let start = GuideFixture.snapshot
        var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        draft.use(custom: true, for: .filters, catalog: catalog)
        XCTAssertEqual(draft.value.filters.ids, ["link", "code"])
        draft.togglePin("code", in: .filters, catalog: catalog)
        draft.restorePins(.filters, catalog: catalog)
        XCTAssertEqual(draft.value.filters.ids, ["link", "code"])
        draft.use(custom: false, for: .filters, catalog: catalog)
        draft.togglePin("text", in: .filters, catalog: catalog)
        draft.value.settings.allowMultipleFilterMatches = false
        let result = draft.finished(over: start, catalog: catalog)
        XCTAssertEqual(result.filters.custom, [])
        XCTAssertEqual(result.transforms, start.transforms)
        XCTAssertFalse(result.settings.allowMultipleFilterMatches)
        draft.use(custom: true, for: .transforms, catalog: catalog)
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
        draft.toggleActivity("code", catalog: catalog)
        let bytes = try JSONEncoder().encode(XCTUnwrap(draft.skipped()))
        XCTAssertFalse(String(decoding: bytes, as: UTF8.self).contains("example.private.synthetic"))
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
        XCTAssertNil(resumed.skipped())
        var expected = current.settings
        expected.lockOnScreenLock = true
        expected.categoryTTLs[.credential] = .minutes(5)
        XCTAssertEqual(resumed.finished(over: current, catalog: catalog).settings, expected)
    }

    func testApplyingOnlyLayoutPreservesUnrelatedSettings() {
        var start = GuideFixture.snapshot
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
            XCTAssertFalse(result.settings.captureClipboardImages)
            XCTAssertTrue(result.settings.captureVideo)
        }
    }

    func testDraftSavedWithTheRemovedCaptureKeyStillDecodes() throws {
        var draft = SetupDraft(snapshot: GuideFixture.snapshot, catalog: catalog, firstRun: true)
        draft.visit(.privacy)
        draft.value.settings.maxItems = 50
        draft.toggleActivity("code", catalog: catalog)
        var added = 0
        func withOldKey(_ node: Any) -> Any {
            if let list = node as? [Any] { return list.map(withOldKey) }
            guard var fields = node as? [String: Any] else { return node }
            fields = fields.mapValues(withOldKey)
            if fields["settings"] != nil, fields["activities"] != nil {
                fields["captureEnabled"] = false
                added += 1
            }
            return fields
        }
        let current = try JSONSerialization.jsonObject(with: JSONEncoder().encode(draft))
        let old = try JSONSerialization.data(withJSONObject: withOldKey(current))
        XCTAssertGreaterThanOrEqual(added, 2, "The baseline and the value must both carry the old key")
        let decoded = try JSONDecoder().decode(SetupDraft.self, from: old)
        XCTAssertEqual(decoded.value, draft.value)
        XCTAssertEqual(decoded.step, .privacy)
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
        draft.togglePin("code", in: .filters, catalog: catalog)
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
        var expected = current
        expected.settings.proxyPolicy.largeFilesEnabled = false
        XCTAssertEqual(draft.finished(over: current, catalog: catalog), expected)
    }

    @MainActor
    func testClosingTheWindowDecidesNothingOnAFirstRunAndDropsAReopenedGuide() throws {
        for first in [true, false] {
            var closed: [SetupDraft?] = []
            let window = SetupView.makeWindow(catalog: catalog, snapshot: { GuideFixture.snapshot },
                                              firstRun: first, resume: nil,
                                              onFinish: { _ in XCTFail("Closing must not apply"); return false },
                                              onSkip: { _ in XCTFail("Closing must not skip: Skip starts saving copies") },
                                              onCancel: { closed.append($0) })
            XCTAssertFalse(window.isVisible)
            XCTAssertEqual(window.title, "Set Up CopyFrost")
            XCTAssertEqual(window.contentView?.bounds.size, GuideWindow.fitted(GuideWindow.setup))
            XCTAssertEqual(window.sharingType, ScreenCaptureExclusion.sharingType)
            let session = try XCTUnwrap(window.contentView as? NSHostingView<SetupView>).rootView.session
            session.draft.visit(.capture)
            window.close()
            XCTAssertEqual(closed.count, 1)
            let draft = try XCTUnwrap(closed.first)
            XCTAssertEqual(draft != nil, first)
            XCTAssertEqual(draft?.step, first ? .capture : nil)
            if first { XCTAssertEqual(draft?.firstRun, true, "Setup is still pending when it reopens") }
        }
        let start = SetupDraft(snapshot: GuideFixture.snapshot, catalog: catalog, firstRun: true)
        XCTAssertEqual(start.skipped()?.firstRun, false, "Skip ends the first run")
    }
}
#endif
