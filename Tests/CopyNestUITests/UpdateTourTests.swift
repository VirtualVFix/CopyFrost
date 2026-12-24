// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
import CopyNestCore
@testable import CopyNestUI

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
        session.draft.choose("code")
        XCTAssertEqual(session.draft.preview.filters.ids, ["code", "link"])
        session.perform(.next)
        XCTAssertEqual(session.draft.slide, .filters)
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
        XCTAssertEqual(session.draft.slide, .activities)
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
        XCTAssertEqual(session.draft.slide, .activities)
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
        XCTAssertEqual(links, [nil, .editFilter, .editPins, nil, .openHistory, nil])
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
        XCTAssertEqual(TourSlide.activities.detail(settings),
                       "Choose an activity. Combining several updates your two Custom lists when you apply.")
        XCTAssertEqual(TourSlide.appearance.detail(settings), "Match CopyFrost to macOS or keep it in Light or Dark. "
                       + "The Ice Fold icon follows the app unless you choose a separate look in View.")
    }

    func testCombinedActivitiesPreserveOrderAndDeduplicateBothCustomLists() async {
        var saved = GuideFixture.snapshot
        var received: TourChange?
        let config = WhatsNewTour(catalog: GuideFixture.catalog, snapshot: { saved }, onApply: { change in
            received = change
            change.apply(to: &saved)
            return true
        }, onSetup: {})
        let session = TourSession(tour: config, dismiss: {})
        session.draft.choose("code")
        session.draft.choose("writing")
        let proposed = session.draft.preview
        XCTAssertEqual(proposed.filters.ids, ["code", "link", "text"])
        XCTAssertEqual(proposed.filters.custom, proposed.filters.ids)
        XCTAssertEqual(proposed.transforms.ids, [GuideFixture.pretty, GuideFixture.trim, GuideFixture.quotes])
        XCTAssertEqual(proposed.transforms.custom, proposed.transforms.ids)
        XCTAssertEqual(session.draft.current, GuideFixture.snapshot)
        session.perform(.apply)
        await session.commit.task?.value
        XCTAssertEqual(received, .activities(ids: ["code", "writing"], filters: proposed.filters.ids,
                                             transforms: proposed.transforms.ids))
        XCTAssertEqual(session.draft.current, proposed)
    }

    func testFilterPinsOnlyOnceAndTransformChangesDoNotReplaceFilters() async {
        let config = WhatsNewTour(catalog: GuideFixture.catalog, snapshot: { GuideFixture.snapshot },
                                  onApply: { _ in XCTFail("Already pinned"); return false }, onSetup: {})
        let session = TourSession(tour: config, dismiss: {})
        session.perform(.go(.filters))
        session.draft.choose("text")
        session.perform(.apply)
        await session.commit.task?.value
        XCTAssertFalse(session.draft.applied)
        var draft = session.draft
        draft.choose("link")
        XCTAssertEqual(draft.change, .pinFilter("link"))
        var pinned = draft.preview
        XCTAssertEqual(pinned.filters.ids, ["text", "link"])
        XCTAssertEqual(pinned.filters.custom, pinned.filters.ids)
        XCTAssertEqual(pinned.transforms, GuideFixture.snapshot.transforms)
        TourChange.pinFilter("link").apply(to: &pinned)
        XCTAssertEqual(pinned.filters.ids, ["text", "link"])
        draft.visit(.transforms, snapshot: pinned)
        draft.choose("writing")
        XCTAssertEqual(draft.preview.transforms.ids, [GuideFixture.trim, GuideFixture.quotes])
        XCTAssertEqual(draft.preview.filters, pinned.filters)
        var intervening = pinned
        intervening.transforms.custom = [GuideFixture.pretty]
        draft.change?.apply(to: &intervening)
        XCTAssertEqual(intervening.transforms.custom, [GuideFixture.pretty])
        draft.chooseCustomTransforms()
        XCTAssertEqual(draft.preview.transforms.ids, [GuideFixture.quotes])
        XCTAssertEqual(draft.preview.filters, pinned.filters)
        draft.change?.apply(to: &intervening)
        XCTAssertEqual(intervening.transforms.ids, [GuideFixture.pretty])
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
