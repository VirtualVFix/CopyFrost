// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class UpdateTourTests: XCTestCase {
    func testHostedNavigationDropsPreviewsAndOnlyExplicitApplyEmitsAChange() async throws {
        var current = GuideFixture.snapshot
        var changes: [TourChange] = []
        var openedSetup = 0
        let config = WhatsNewTour(catalog: GuideFixture.catalog, snapshot: { current }, onApply: { change in
            changes.append(change)
            change.apply(to: &current)
            return true
        }, onSetup: { openedSetup += 1 })
        let window = WhatsNewView.makeWindow(currentVersion: nil, notes: .init(versions: [:]),
                                             suppressAutoPopup: .constant(true), tour: config)
        defer { window.close() }
        let root = try XCTUnwrap(window.contentView as? NSHostingView<WhatsNewView>).rootView
        let session = try XCTUnwrap(root.tourSession)
        XCTAssertNil(root.versionIdentifier)
        XCTAssertTrue(root.suppressAutoPopup)
        XCTAssertEqual(session.draft.slide, .filters)
        session.draft.choose("code")
        XCTAssertEqual(session.draft.preview.filters.ids, ["code", "link"])
        session.perform(.next)
        XCTAssertEqual(session.draft.slide, .transforms)
        session.perform(.back)
        XCTAssertEqual(session.draft.current, current)
        XCTAssertEqual(session.draft.preview.filters.ids, current.filters.ids)
        XCTAssertEqual(session.draft.selected, [GuideFixture.catalog.basic.id])
        session.perform(.go(.save))
        session.draft.choose(SetupTextFormat.markdown.rawValue)
        XCTAssertEqual(session.draft.preview.textFormat, .markdown)
        session.perform(.setup)
        XCTAssertEqual(openedSetup, 1)
        XCTAssertTrue(changes.isEmpty)
        session.perform(.apply)
        session.perform(.apply)
        await session.commit.task?.value
        XCTAssertEqual(changes, [.textFormat(.markdown)])
        session.perform(.go(.layout))
        session.draft.choose(SetupLayout.strip.rawValue)
        session.perform(.next)
        XCTAssertEqual(session.forward, .done)
        session.perform(.done)
        XCTAssertEqual(changes, [.textFormat(.markdown)])
        XCTAssertEqual(current.layout, GuideFixture.snapshot.layout)
        session.reset()
        XCTAssertEqual(session.draft.slide, .filters)
        XCTAssertEqual(session.draft.current.textFormat, .markdown)
    }

    func testChevronsStopAtTheFirstAndLastSlide() {
        let tour = WhatsNewTour(catalog: GuideFixture.catalog, snapshot: { GuideFixture.snapshot },
                                onApply: { _ in XCTFail("Paging must not apply"); return false }, onSetup: {})
        let session = TourSession(tour: tour, dismiss: {})
        XCTAssertEqual(session.pager, [.back] + TourSlide.allCases.map(TourAction.go) + [.next])
        XCTAssertFalse(session.isEnabled(.back))
        XCTAssertTrue(session.isEnabled(.next))
        XCTAssertEqual(session.footer, [.setup, .next], "The footer has no Back button")
        session.perform(.back)
        XCTAssertEqual(session.draft.slide, .filters)
        session.perform(.go(.appearance))
        XCTAssertTrue(session.isEnabled(.back))
        XCTAssertFalse(session.isEnabled(.next))
        XCTAssertEqual(session.footer, [.setup, .done])
        session.perform(.next)
        XCTAssertEqual(session.draft.slide, .appearance)
    }

    func testSlideLinksOpenTheirPlaceAndChangeNothing() {
        var opened: [String] = []
        let tour = WhatsNewTour(catalog: GuideFixture.catalog, snapshot: { GuideFixture.snapshot },
                                onApply: { _ in XCTFail("A link must not apply"); return false }, onSetup: {},
                                onEditFilter: { opened.append("filters") }, onEditPins: { opened.append("pins") },
                                onOpenHistory: { opened.append("history") })
        let session = TourSession(tour: tour, dismiss: { XCTFail("A link must not dismiss the tour") })
        var links: [TourAction?] = []
        for slide in TourSlide.allCases {
            session.perform(.go(slide))
            links.append(session.link)
            if let link = session.link { session.perform(link) }
        }
        XCTAssertEqual(links, [.editFilter, .editPins, nil, .openHistory, nil])
        XCTAssertEqual(opened, ["filters", "pins", "history"])

        let bare = TourSession(tour: WhatsNewTour(catalog: GuideFixture.catalog, snapshot: { GuideFixture.snapshot },
                                                  onApply: { _ in false }, onSetup: {}), dismiss: {})
        bare.perform(.go(.transforms))
        XCTAssertNil(bare.link, "A link without a target is not shown")
    }

    func testSlideTextsNameTheKeysFromSettings() {
        var settings = AppSettings.default
        XCTAssertEqual(TourSlide.save.title, "Save any record to a file")
        XCTAssertEqual(TourSlide.save.detail(settings), "Choose Save to File from an item’s More menu or press ⇧⌘S. "
                       + "Verified proxies save a complete copy of the original.")
        XCTAssertEqual(TourSlide.layout.detail(settings),
                       "Keep a preview beside the list, expand one item with Space, or use compact cards in Quick strip.")
        settings.shortcuts.bindings[.peek] = LocalShortcut(key: "y", modifiers: .option)
        XCTAssertTrue(TourSlide.layout.detail(settings).contains("expand one item with ⌥Y,"))
        XCTAssertEqual(TourSlide.appearance.detail(settings), "Match CopyFrost to macOS or keep it in Light or Dark. "
                       + "The Ice Fold icon follows the app unless you choose a separate look in View.")
    }

    func testTheTourHasFiveSlidesAndPinsOneSetAtATime() {
        XCTAssertEqual(TourSlide.allCases.map(\.title),
                       ["Favorite filters", "Favorite transforms", "Save any record to a file", "Choose your view",
                        "CopyFrost in Light and Dark"])
        XCTAssertFalse(TourSlide.allCases.map(\.title).contains("Activity sets"))
        XCTAssertEqual(TourSlide.allCases.map(\.identifier), (1...5).map { "updates.slide.\($0)" })
        XCTAssertEqual(TourSlide.filters.identifier, "updates.slide.1")

        let tour = WhatsNewTour(catalog: GuideFixture.catalog, snapshot: { GuideFixture.snapshot },
                                onApply: { _ in XCTFail("Choosing must not apply"); return false }, onSetup: {})
        let session = TourSession(tour: tour, dismiss: {})
        XCTAssertEqual(session.draft.slide, .filters)
        session.perform(.go(.filters))
        session.draft.choose("code")
        session.draft.choose("writing")
        XCTAssertEqual(session.draft.selected, ["writing"])
        XCTAssertEqual(session.draft.preview.filters.ids, ["text", "link"])
    }

    func testFiltersAndTransformsOfferTheSameSetsAndNeverSingleItems() {
        let start = GuideFixture.snapshot
        let filters = TourDraft(snapshot: start, catalog: GuideFixture.catalog, slide: .filters)
        XCTAssertEqual(filters.choices.map(\.id), ["basic", "code", "writing"])
        XCTAssertEqual(filters.choices, TourDraft(snapshot: start, catalog: GuideFixture.catalog, slide: .transforms).choices)
        XCTAssertEqual(filters.selected, ["basic"])
        XCTAssertEqual(TourSlide.filters.title, "Favorite filters")
        XCTAssertEqual(TourSlide.filters.detail(.default),
                       "Choose filters based on your activity. The ones that suit it appear above History.")
        XCTAssertEqual(TourSlide.filters.label, "Pinned filters")
        XCTAssertEqual(TourSlide.filters.action, "Use these pins")
        XCTAssertEqual(TourSlide.transforms.title, "Favorite transforms")
        XCTAssertEqual(TourSlide.transforms.detail(.default), "Choose transforms based on your activity. "
                       + "The ones that suit it appear at the top of the Transform menu.")
        XCTAssertEqual(TourSlide.transforms.label, "Pinned transforms")
        XCTAssertEqual(TourSlide.transforms.action, "Use these pins")

        var custom = start
        custom.filters.usesCustom = true
        XCTAssertEqual(TourDraft(snapshot: custom, catalog: GuideFixture.catalog, slide: .filters).selected, [],
                       "The saved Custom list is the current choice")
    }

    func testAFilterSetChangesTheFiltersOnlyWhenApplied() async {
        var saved = GuideFixture.snapshot
        var changes: [TourChange] = []
        let session = TourSession(tour: WhatsNewTour(catalog: GuideFixture.catalog, snapshot: { saved }, onApply: { change in
            changes.append(change)
            change.apply(to: &saved)
            return true
        }, onSetup: {}), dismiss: {})
        session.perform(.go(.filters))
        session.draft.choose("code")
        XCTAssertEqual(session.draft.preview.filters.ids, ["code", "link"])
        session.perform(.next)
        session.perform(.back)
        XCTAssertEqual(session.draft.selected, ["basic"], "A set that was only looked at is dropped")
        XCTAssertTrue(changes.isEmpty)

        session.draft.choose("code")
        let start = saved
        session.perform(.apply)
        await session.commit.task?.value
        XCTAssertTrue(session.draft.applied)
        var expected = start
        expected.filters.ids = ["code", "link"]
        expected.filters.suggestedBy = ["code"]
        expected.filters.usesCustom = false
        XCTAssertEqual(saved, expected)
        XCTAssertEqual(saved.filters.custom, ["link", "code"], "The saved Custom list stays")
        XCTAssertEqual(changes, [.filters(expected.filters)])
    }

    func testCustomRestoresTheLiveListAndStartsFromThePinsOnScreen() {
        for (slide, library) in [(TourSlide.filters, SetupLibrary.filters), (.transforms, .transforms)] {
            let start = GuideFixture.snapshot
            var draft = TourDraft(snapshot: start, catalog: GuideFixture.catalog, slide: slide)
            draft.chooseCustom()
            XCTAssertEqual(draft.selected, [])
            XCTAssertEqual(draft.preview[library].ids, start[library].custom)
            var live = start
            live[library].custom = library == .filters ? ["code"] : [GuideFixture.pretty]
            draft.change?.apply(to: &live)
            XCTAssertEqual(live[library].ids, live[library].custom, "A list edited meanwhile wins")
            XCTAssertTrue(live[library].usesCustom)

            var first = start
            first[library].custom = nil
            draft = TourDraft(snapshot: first, catalog: GuideFixture.catalog, slide: slide)
            draft.chooseCustom()
            XCTAssertEqual(draft.preview[library].ids, first[library].ids)
            XCTAssertEqual(draft.preview[library].custom, first[library].ids)
            XCTAssertEqual(first[library].custom, nil)
        }
        var layout = TourDraft(snapshot: GuideFixture.snapshot, catalog: GuideFixture.catalog, slide: .layout)
        layout.chooseCustom()
        XCTAssertEqual(layout.selected, [SetupLayout.side.rawValue])
    }

    func testTransformSetsDoNotReplaceFilters() {
        let start = GuideFixture.snapshot
        var draft = TourDraft(snapshot: start, catalog: GuideFixture.catalog, slide: .transforms)
        draft.choose("writing")
        XCTAssertEqual(draft.preview.transforms.ids, [GuideFixture.trim, GuideFixture.quotes])
        XCTAssertEqual(draft.preview.filters, start.filters)
        var intervening = start
        intervening.transforms.custom = [GuideFixture.pretty]
        draft.change?.apply(to: &intervening)
        XCTAssertEqual(intervening.transforms.custom, [GuideFixture.pretty])
        XCTAssertEqual(intervening.filters, start.filters)
    }

    func testAppearanceAndLayoutDoNotChangeConsentOrOtherPreferences() {
        var start = GuideFixture.snapshot
        start.settings.showUpdateNotesOnLaunch = false
        start.settings.lockOnScreenLock = true
        var draft = TourDraft(snapshot: start, catalog: GuideFixture.catalog, slide: .appearance)
        draft.choose("dark")
        var expected = start
        expected.settings.appAppearance = .dark
        XCTAssertEqual(draft.preview, expected)
        draft.visit(.layout, snapshot: start)
        draft.choose(SetupLayout.strip.rawValue)
        expected = start
        expected.settings.quickStripMode = true
        XCTAssertEqual(draft.preview, expected)
        draft.choose("unavailable")
        XCTAssertEqual(draft.preview, expected)
        XCTAssertEqual(draft.current, start)
    }
}
#endif
