// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI
import XCTest
@testable import CopyFrostUI

@MainActor
final class SettingsHeadingTests: XCTestCase {
    func testGeneralShowsIndependentSelectionsOnlyWhenVisible() throws {
        var settings = AppSettings.default
        func values(blocked: Bool) -> [String] {
            let tab = GeneralTab(settings: .constant(settings), contentBlocked: blocked, onReset: nil)
            let labels = tab.activityLabels
            if blocked {
                XCTAssertEqual(labels.filters, "Filters")
                XCTAssertEqual(labels.transforms, "Transforms")
            }
            return [labels.filters, labels.transforms, tab.activitiesLink].map { tab.activityValue($0) }
        }
        XCTAssertEqual(values(blocked: false), ["Basic", "Basic", "Activity sets…"])
        settings.activitySelections.selectedActivities = ["code"]
        settings.activitySelections.filters = "writing"
        settings.activitySelections.transforms = "writing"
        XCTAssertEqual(values(blocked: false), ["Writing", "Writing", "Activity sets…"])
        settings.activitySelections.selectedActivities = ["code", "ai"]
        settings.activitySelections.transforms = "docs"
        XCTAssertEqual(values(blocked: false), ["Writing", "Documents", "Activity sets…"])
        XCTAssertEqual(values(blocked: true), ["", "", ""])
        settings.activitySelections.selectedActivities = []
        settings.activitySelections.filters = "custom"
        settings.activitySelections.customFilters = ["text"]
        settings.activitySelections.transforms = "basic"
        XCTAssertEqual(values(blocked: false), ["Custom", "Basic", "Activity sets…"])
        settings.activitySelections.selectedActivities = ["unknown-activity"]
        settings.activitySelections.filters = "unknown-filter"
        settings.activitySelections.transforms = "custom"
        settings.activitySelections.customTransforms = []
        XCTAssertEqual(values(blocked: false), ["Unavailable set", "Custom", "Activity sets…"])
    }

    func testTheHeadingTakesOverEachLibraryNoteAndButton() throws {
        let view = SettingsView(settings: .constant(.default))
        let notes: [(SettingsSection, String?, String?)] = [
            (.activities, nil, LibrarySelectionView.activitiesHint), (.filters, nil, LibrarySelectionView.filtersHint),
            (.transforms, "pinned", LibrarySelectionView.pinnedHint), (.transforms, "recipes", nil),
            (.general, "setup", nil)
        ]
        for (section, part, note) in notes {
            XCTAssertEqual(view.headingNote(section, part: part), note, section.id)
        }
        for section in [SettingsSection.activities, .filters] {
            let pane = try XCTUnwrap(view.libraryPane(for: section))
            XCTAssertFalse(pane.selection.showsIntro, "The page must not repeat the heading")
        }
        let blocked = SettingsView(settings: .constant(.default), contentBlocked: true)
        for section in [SettingsSection.activities, .filters, .transforms] {
            XCTAssertNil(blocked.headingNote(section, part: "pinned"))
        }
    }

    #if COPYFROST_LOGS
    private struct EmptyLog: LogReading {
        func recent(limit: Int, source: LogSource?, minLevel: LogLevel?) async -> [LogEntry] { [] }
        func clear() async {}
        func export() async -> Data { Data("[]".utf8) }
    }

    func testLogsHasOneHeadingAndOnlyLoadsTheToolbarWhenAllowed() throws {
        for (blocked, available) in [(false, true), (true, true), (false, false)] {
            var loads = 0
            let view = SettingsView(settings: .constant(.default), contentBlocked: blocked).logs {
                loads += 1
                return available ? LogsViewModel(store: EmptyLog()) : nil
            }
            XCTAssertNil(view.logsModel(in: .general))
            XCTAssertEqual(loads, 0)
            let model = view.logsModel(in: .logs)
            XCTAssertEqual(model != nil, available && !blocked)
            XCTAssertEqual(loads, blocked ? 0 : 1)
        }
    }
    #endif

    func testSettingsCardPressCommitsOneLayoutChange() throws {
        var settings = HistoryLayoutChoice.peek.applying(to: .default)
        settings.quickStripRows = 3
        let expected = HistoryLayoutChoice.strip.applying(to: settings)
        var writes = 0
        let picker = HistoryLayoutChoices(settings: Binding(get: { settings }, set: {
            writes += 1
            settings = $0
        }))
        picker.choose(.strip)
        XCTAssertEqual(writes, 1)
        XCTAssertEqual(settings, expected)
        XCTAssertEqual(settings.quickStripRows, 3)
    }

    func testLayoutReflowsAndRetainsThePasteOnClickRestriction() throws {
        var settings = HistoryLayoutChoice.list.applying(to: .default)
        settings.pasteOnSelect = true
        var writes = 0
        let picker = HistoryLayoutChoices(settings: Binding(get: { settings }, set: {
            writes += 1
            settings = $0
        }))
        picker.choose(.peek)
        XCTAssertEqual(writes, 0)
        XCTAssertEqual(HistoryLayoutChoice(settings), .list)
        picker.choose(.side)
        XCTAssertEqual(writes, 1)
        XCTAssertEqual(HistoryLayoutChoice(settings), .side)
        let host = NSHostingController(rootView: picker.settingsCards.fixedSize(horizontal: false, vertical: true))
        func height(_ width: CGFloat, sidebar: CGFloat) -> CGFloat {
            let available = width - sidebar - 2 * (20 + 12)
            let size = host.sizeThatFits(in: CGSize(width: available, height: 900))
            XCTAssertEqual(size.width, available, accuracy: 1)
            XCTAssertGreaterThan(size.height, 0)
            return size.height
        }
        let compact = height(SettingsLayout.windowMinWidth, sidebar: SettingsLayout.sidebarWidth)
        let regular = height(SettingsLayout.windowIdealWidth, sidebar: SettingsLayout.regularSidebarWidth)
        XCTAssertGreaterThan(compact, regular * 1.5)
    }

    func testHistoryPopoverKeepsItsCenteredTileHeight() {
        let picker = HistoryLayoutChoices(settings: .constant(.default), showingFullHistory: true)
        for choice in HistoryLayoutChoice.allCases {
            let tile = picker.card(choice).frame(width: 162).fixedSize(horizontal: false, vertical: true)
            XCTAssertEqual(NSHostingView(rootView: tile).fittingSize.height, 68, accuracy: 1)
        }
    }
}
#endif
