// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CopyFrostCore
import SwiftUI
import XCTest
import os
@testable import CopyFrostUI

final class SettingsSearchTests: XCTestCase {
    @MainActor
    func testSectionOnlyQueriesSuppressNoSettingsFound() {
        func resultsHeight(_ query: String) -> CGFloat {
            var search = SettingsSearch()
            search.update(query)
            XCTAssertTrue(search.results.isEmpty, query)
            let results = SettingsSearchResults(search: search, choose: { _ in })
            return NSHostingView(rootView: results).fittingSize.height
        }

        XCTAssertGreaterThan(resultsHeight("no such setting zzz"), 0)
        XCTAssertEqual(resultsHeight("assistant"), 0)
        XCTAssertEqual(resultsHeight("library"), 0)
    }

    func testPaneNamesNarrowSearchWithoutLosingExistingDestinations() {
        XCTAssertEqual(SettingsSearch.matches("terminal width").first?.id, "transforms.terminal")
        XCTAssertEqual(SettingsSearch.matches("Layout").first?.id, "view.appearance")
        XCTAssertEqual(SettingsSearch.matches("Terminal & color").map(\.id), ["transforms.terminal", "transforms.color"])
        XCTAssertEqual(SettingsSearch.matches("Protected items").map(\.id),
                       ["security.mask", "security.protect", "security.authentication", "permissions.managed"])
        XCTAssertEqual(SettingsSearch.matches("proxies cleanup").first?.id, "capture.cleanup")
    }

    @MainActor
    func testSearchBarFitsSidebarWithAndWithoutClearButton() {
        let available = CGSize(width: SettingsLayout.sidebarWidth - 20, height: 28)
        for query in ["", String(repeating: "expiration ", count: 40)] {
            let bar = SettingsSearchBar(query: query, update: { _ in }, move: { _ in }, submit: {}, cancel: {})
            let host = NSHostingController(rootView: bar)
            XCTAssertEqual(host.sizeThatFits(in: available), available)
        }
    }

    func testSynonymsOpenSpecificGroups() {
        var cases: [(String, String, String)] = [
            (" TTL ", "security.expiration", "Expiration by type"),
            ("expiry", "security.expiration", "Expiration by type"),
            ("secret expiration", "security.expiration", "Expiration by type"),
            ("video", "capture.videos", "Videos"),
            ("auto-capture", "capture.folders", "Images"),
            ("font size", "view.font", "Font and size"),
            ("folder", "capture.folders", "Images"),
            ("audio", "capture.audio", "Audio"),
            ("animations", "general.animations", "General"),
            ("paste on click", "view.stripPaste", "Quick strip"),
            ("terminal width", "transforms.terminal", "Terminal copies"),
            ("keyboard numbered", "keyboard.numbered", "Numbered paste"),
            ("ocr", "capture.ocr", "Images"),
            ("encryption", "permissions.protections", "App protections")
        ]
        #if COPYFROST_LOGS
        cases.append(("export logs", "logs.export", "Logs"))
        #endif
        if AppSettings.offersAutoPaste { cases.append(("auto-paste", "permissions.paste", "Managed by CopyFrost")) }
        for (query, key, group) in cases {
            let first = SettingsSearch.matches(query).first
            XCTAssertEqual(first?.id, key, query)
            XCTAssertEqual(first?.group, group, query)
        }
    }

    #if !COPYFROST_LOGS
    func testBuildWithoutLogsFindsNoLogsSetting() {
        var search = SettingsSearch()
        for query in ["export logs", "clear the activity log", "events"] {
            search.update(query)
            XCTAssertTrue(search.results.isEmpty, query)
            XCTAssertTrue(search.sections.isEmpty, query)
        }
        XCTAssertFalse(SettingsSearch.catalog.contains { $0.group == "Logs" })
    }
    #endif

    func testCopyAndPasteShortcutNamesShareExistingSearchDestinations() {
        for (query, id) in [
            ("Numbered paste", "keyboard.numbered"), ("Numbered copy", "keyboard.numbered"),
            ("Numbered c?py", "keyboard.numbered"), ("Numbered p*te", "keyboard.numbered"),
            ("Copy items 1–9", "keyboard.numbered"), ("Paste items 1–9 as text", "keyboard.numbered"),
            ("Copy items*text", "keyboard.numbered"), ("Paste items*text", "keyboard.numbered"),
            ("Copy selected item", "keyboard.panel"), ("Paste selected item", "keyboard.panel"),
            ("Copy as text", "keyboard.panel"), ("Paste as text", "keyboard.panel"),
            ("Cop? selected*", "keyboard.panel"), ("Paste*selected item", "keyboard.panel")
        ] {
            let results = SettingsSearch.matches(query)
            XCTAssertEqual(results.first?.id, id, query)
            XCTAssertEqual(results.filter { $0.id == id }.count, 1, query)
            XCTAssertFalse(SettingsSearch.matches(query, excluding: [id]).contains { $0.id == id }, query)
        }
        XCTAssertFalse(SettingsSearch.matches("Numbered*selected item").contains { $0.section == .keyboard })
    }

    func testShortcutResultsUseCurrentDeliveryForTitleSpeechAndHeading() throws {
        var search = SettingsSearch()
        for automatic in [false, true] {
            let verb = automatic ? "Paste" : "Copy"
            let heading = automatic ? "Numbered paste" : "Numbered copy"
            for (query, expected, numbered) in [
                ("numbered", heading, true), ("Numbered paste", heading, true),
                ("Numbered copy", heading, true), ("numbered*p?ste", heading, true),
                ("Paste items 1–9", verb + " items 1–9", true),
                ("Copy items*text", verb + " items 1–9 as text", true),
                ("Paste items*text", verb + " items 1–9 as text", true),
                ("Copy selected item", verb + " selected item", false),
                ("Paste*selected item", verb + " selected item", false),
                ("Copy as text", verb + " as text", false), ("Paste as text", verb + " as text", false)
            ] {
                search.update(query, autoPasteEnabled: automatic)
                let hit = try XCTUnwrap(search.selected, query)
                XCTAssertEqual(hit.id, numbered ? "keyboard.numbered" : "keyboard.panel", query)
                XCTAssertEqual(hit.part?.id, numbered ? "part.keyboard.keys" : "part.keyboard.panel", query)
                XCTAssertEqual(hit.title, expected, query)
                let group = numbered ? heading : "In the panel"
                XCTAssertEqual(hit.accessibilityLabel, expected + ", Keyboard · " + group, query)
                XCTAssertTrue(hit.targets(numbered ? heading : "In the panel"), query)
                XCTAssertFalse(hit.targets(automatic ? "Numbered copy" : "Numbered paste"), query)
            }
        }
        search.update("Global & numbered")
        search.move(1)
        let ids = search.results.map(\.id)
        XCTAssertEqual(search.selected?.id, "keyboard.numbered")
        search.update("Global & numbered", autoPasteEnabled: false)
        XCTAssertEqual(search.results.map(\.id), ids)
        XCTAssertEqual(search.selected?.title, "Numbered copy")
        search.update("paste*", autoPasteEnabled: false)
        let paste = AppSettings.offersAutoPaste ? ["general.delivery", "permissions.paste"] : []
        XCTAssertEqual(Array(search.results.prefix(2 + paste.count).map(\.id)), ["view.actions", "view.stripPaste"] + paste)
    }

    func testBuiltInLibraryNamesKeepTheirSectionsDiscoverable() {
        for (query, section, heading) in [
            ("Activity sets", SettingsSection.activities, "Activity sets"),
            ("Writing", .activities, "Activity sets"), ("Writ?ng", .activities, "Activity sets"),
            ("Last hour", .filters, "History filters"), ("Last*h?ur", .filters, "History filters"),
            ("Remove terminal colors", .transforms, "Transforms"), ("Remove*colors", .transforms, "Transforms")
        ] {
            let results = SettingsSearch.matches(query)
            XCTAssertEqual(results.first?.section, section, query)
            XCTAssertEqual(results.first?.group, heading, query)
            if section == .transforms {
                XCTAssertEqual(results.first?.part?.id, "part.transforms.pinned", query)
            }
        }
        for query in ["Synthetic Private Activity", "Synthetic*Recipe", "Captured in the last 60 minutes",
                      "Remove ANSI styling from console text.", "Write*Last hour"] {
            XCTAssertTrue(SettingsSearch.matches(query).isEmpty, query)
        }
    }

    func testTourExportsAndFileShortcutSelectTheirExistingHeadings() {
        var search = SettingsSearch()
        for (query, id, title, pane, heading) in [
            ("What's New", "general.whatsNew", "What’s New", "general.setup", "Get started"),
            ("What’s New", "general.whatsNew", "What’s New", "general.setup", "Get started"),
            ("Protected exports", "security.protect", "Protected exports", "security.history", "File export"),
            ("Save to File shortcut", "keyboard.save", "Save to File…", "keyboard.keys", "File"),
            ("⇧⌘S", "keyboard.save", "Save to File…", "keyboard.keys", "File"),
            ("Save to File", "general.save", "Save to File", "general.setup", "Save to File")
        ] {
            search.update(query)
            XCTAssertEqual(search.selected?.id, id, query)
            XCTAssertEqual(search.selected?.title, title, query)
            XCTAssertEqual(search.selected?.part?.id, "part." + pane, query)
            XCTAssertEqual(search.selected?.targets(heading), true, query)
        }
        search.update("Save to File")
        search.move(1)
        XCTAssertEqual(search.selected?.id, "keyboard.save")
        XCTAssertEqual(SettingsSearch.matches("update notes").first?.id, "general.updates")
    }

    func testLayoutAndUpdateTitlesSelectTheirControls() {
        var search = SettingsSearch()
        for (query, id, title, pane, heading) in [
            ("Open History", "view.open", "Open history", "view.font", "Preview"),
            ("Open History in", "view.layout", "Open History in", "view.layout", "Open History in"),
            ("What’s New", "general.whatsNew", "What’s New", "general.setup", "Get started"),
            ("Show What’s New after updates", "general.updates", "Show What’s New after updates", "general.setup", "Get started"),
            ("Show What's New after updates", "general.updates", "Show What’s New after updates", "general.setup", "Get started"),
            ("Show update notes after an upgrade", "general.updates", "Show What’s New after updates", "general.setup", "Get started")
        ] {
            search.update(query)
            XCTAssertEqual(search.selected?.id, id, query)
            XCTAssertEqual(search.selected?.title, title, query)
            XCTAssertEqual(search.selected?.part?.id, "part." + pane, query)
            XCTAssertEqual(search.selected?.targets(heading), true, query)
        }
    }

    func testMediaAndTransformAliasesSelectExistingControls() {
        var search = SettingsSearch()
        for (query, id, pane, heading) in [
            ("Proxy copy", "capture.proxy", "capture.proxies", "Proxy copy"),
            ("Pinned transforms", "transforms.pinned", "transforms.pinned", "Transforms"),
            ("Use proxies for all media", "capture.proxy", "capture.proxies", "Proxy copy"),
            ("Use proxi?s*media", "capture.proxy", "capture.proxies", "Proxy copy"),
            ("Media of any size", "capture.proxy", "capture.proxies", "Proxy copy"),
            ("Custom transforms", "transforms.selection", "transforms.pinned", "Transforms"),
            ("custom*transforms", "transforms.selection", "transforms.pinned", "Transforms"),
            ("My transforms", "transforms.custom", "transforms.recipes", "My transforms")
        ] {
            search.update(query)
            XCTAssertEqual(search.selected?.id, id, query)
            XCTAssertEqual(search.selected?.part?.id, "part." + pane, query)
            XCTAssertEqual(search.selected?.targets(heading), true, query)
            XCTAssertEqual(search.selected?.showsTransformOptions, pane == "transforms.recipes", query)
            XCTAssertEqual(search.results.filter { $0.id == id }.count, 1, query)
            search.update(query, excluding: [id])
            XCTAssertFalse(search.results.contains { $0.id == id }, query)
        }
    }

    #if COPYFROST_NEW_FILTER
    private static let filterEntry = "filters.new"
    #else
    private static let filterEntry = "filters.custom"
    #endif

    func testCustomListsAreFoundWithOrWithoutCreation() {
        XCTAssertEqual(SettingsSearch.matches("custom filters").first?.id, "filters.custom")
        XCTAssertEqual(SettingsSearch.matches("custom filters").first?.group, "History filters")
        XCTAssertEqual(SettingsSearch.matches("custom transforms").first?.id, "transforms.selection")
    }

    func testCreationIsFoundOnlyInABuildThatHasIt() {
        let titles = SettingsSearch.matches("new").map(\.title)
        #if COPYFROST_NEW_FILTER
        XCTAssertTrue(titles.contains { $0.hasPrefix("New filter") })
        #else
        XCTAssertFalse(titles.contains { $0.hasPrefix("New filter") })
        #endif
        #if COPYFROST_NEW_TRANSFORM
        XCTAssertTrue(titles.contains { $0.hasPrefix("New transform") })
        #else
        XCTAssertFalse(titles.contains { $0.hasPrefix("New transform") })
        #endif
        #if DEBUG
        XCTAssertTrue(titles.filter { $0.hasPrefix("New ") }.allSatisfy { $0.hasSuffix(" · Debug") })
        #else
        XCTAssertFalse(SettingsSearch.catalog.contains { $0.title.contains("Debug") })
        #endif
    }

    func testDesignTermsReachTheirGroupsWithoutDisplacingExistingResults() {
        for (query, id) in [
            ("multiple lines", "view.wrap"), ("symbol animations", "general.symbol"),
            ("choose activity", "general.setup"), ("text file format", "general.save"),
            ("proxy export", "general.save"), ("updates and notifications upgrade", "general.updates"),
            ("default*folder", "general.save"), ("clean up*history", "cleanup.clean"),
            ("cleanup by app", "cleanup.clean"), ("text size*limit", "capture.limits"),
            ("maximum text file size", "capture.limits"), ("history cleanup time", "cleanup.clean"),
            ("media screen recording", "capture.mediaGate"), ("icon theme", "view.icon"),
            ("usage profiles", "activities.sets"), ("single best match", "filters.multiple"),
            ("custom*filters", "filters.custom"), ("restore my filter choices", Self.filterEntry),
            ("transform pin order", "transforms.pinned"), ("filter test", Self.filterEntry),
            ("history appearance peek", "view.peek"), ("history appearance preview pane", "view.preview"),
            ("history appearance quick strip", "view.strip")
        ] {
            XCTAssertTrue(SettingsSearch.matches(query).contains { $0.id == id }, query)
        }
        XCTAssertEqual(SettingsSearch.matches("animations").first?.id, "general.animations")
        XCTAssertEqual(SettingsSearch.matches("storage").first?.id, "capture.history")
        XCTAssertEqual(SettingsSearch.matches("save*file").first?.id, "general.save")
        XCTAssertTrue(SettingsSearch.matches("custom*favorites").isEmpty)
        #if DEBUG && COPYFROST_CODE_TOOLS
        XCTAssertEqual(SettingsSearch.matches("code test").first?.id, "transforms.custom")
        XCTAssertTrue(SettingsSearch.matches("filter code test").contains { $0.id == Self.filterEntry })
        #else
        XCTAssertFalse(SettingsSearch.matches("filter code test").contains { $0.id == Self.filterEntry })
        #endif
    }

    func testClickQueriesFindTheClickSettingsAndNotDelivery() {
        for (query, autoPaste) in [("Paste on click", true), ("Copy on click", false)] {
            let results = SettingsSearch.matches(query, autoPasteEnabled: autoPaste)
            XCTAssertEqual(results.prefix(2).map(\.id), ["view.stripPaste", "view.actions"], query)
            XCTAssertEqual(results.first?.title, query)
            for (id, pane, heading) in [
                ("view.stripPaste", "view.strip", "Quick strip"), ("view.actions", "view.rows", "On row click")
            ] {
                let result = results.first { $0.id == id }
                XCTAssertEqual(result?.part?.id, "part." + pane, query)
                XCTAssertEqual(result?.targets(heading), true, query)
            }
            XCTAssertFalse(results.contains { $0.id == "general.delivery" || $0.id == "permissions.paste" }, query)
        }
        XCTAssertEqual(SettingsSearch.matches("automatic peek").first?.id, "view.stripPeek")
    }

    func testExactAndLeadingTitlesComeFirst() {
        for (query, expected) in [
            ("paste into active app", AppSettings.offersAutoPaste ? ["permissions.paste", "general.delivery"] : []),
            ("save to file", ["general.save", "keyboard.save"]),
            ("open history", ["view.open", "view.layout"]),
            ("paste on click", ["view.stripPaste", "view.actions"])
        ] {
            XCTAssertEqual(SettingsSearch.matches(query).prefix(expected.count).map(\.id), expected, query)
        }
    }

    @MainActor
    func testResultsNameTheSectionAndGroup() throws {
        for (query, path) in [("ttl", "Security · Expiration by type"), ("custom transforms", "Transforms · Transforms"),
                              ("numbered paste", "Keyboard · Numbered paste"), ("app appearance", "View · App appearance")] {
            XCTAssertEqual(try XCTUnwrap(SettingsSearch.matches(query).first).path, path, query)
        }
        XCTAssertEqual(SettingsSearchResults.emptyText, "No sections match.")
    }

    func testCustomNamesLeadToTheirListWithoutShowingThem() {
        let names: [SettingsSection: [String]] = [.filters: ["Synthetic receipts"], .transforms: ["Synthetic shout"]]
        for (query, id) in [("synthetic receipts", "filters.custom"), ("synthetic*shout", "transforms.custom")] {
            let results = SettingsSearch.matches(query, names: names)
            XCTAssertEqual(results.map(\.id), [id], query)
            XCTAssertFalse(results.contains { $0.title.contains("Synthetic") || $0.path.contains("Synthetic") }, query)
            XCTAssertTrue(SettingsSearch.matches(query).isEmpty, query)
        }
        var search = SettingsSearch()
        search.update("receipts", names: names)
        XCTAssertEqual(search.sections, [.filters])
    }

    @MainActor
    func testCustomNamesStayOutOfSearchWhileHidden() throws {
        var settings = AppSettings.default
        settings.customHistoryFilters = [ActivityFilterRule(name: "Synthetic receipts", conditions: [])]
        let recipe = #"{"id":"00000000-0000-0000-0000-000000000001","name":"Synthetic shout","source":"uppercase()","mode":"Steps","enabled":true}"#
        let config = try JSONDecoder().decode(
            TransformConfig.self,
            from: Data((#"{"userScripts":[],"rulesByBundleID":{},"recipes":["# + recipe + "]}").utf8))
        func names(hidden: Bool, blocked: Bool = false) -> [SettingsSection: [String]] {
            SettingsView(settings: .constant(settings), transforms: .constant(config), contentBlocked: blocked,
                         hidesCustomNames: hidden).searchNames
        }
        XCTAssertEqual(names(hidden: false), [.filters: ["Synthetic receipts"], .transforms: ["Synthetic shout"]])
        XCTAssertEqual(names(hidden: true), [:])
        XCTAssertEqual(names(hidden: false, blocked: true), [:])
    }

    @MainActor
    func testHistoryLimitShowsWhatIsStoredAndWhatALowerLimitRemoves() {
        let counts = ClipStore.CapacityCounts(unpinned: 40, pinned: 3)
        XCTAssertEqual(HistoryLimitSection.savedLine(50, counts: counts), "Saved limit · 50 · 40 unpinned · 3 pinned")
        XCTAssertEqual(HistoryLimitSection.savedLine(1000, counts: nil), "Saved limit · 1,000")
        XCTAssertEqual(HistoryLimitSection.limitNote(draft: 50, saved: 50, counts: counts), "Current limit · 50")
        XCTAssertEqual(HistoryLimitSection.limitNote(draft: 25, saved: 50, counts: counts),
                       "15 oldest unpinned records would be removed.")
        XCTAssertEqual(HistoryLimitSection.limitNote(draft: 39, saved: 50, counts: counts),
                       "1 oldest unpinned record would be removed.")
        XCTAssertEqual(HistoryLimitSection.limitNote(draft: 40, saved: 50, counts: counts), "Current limit · 50")
        XCTAssertEqual(HistoryLimitSection.limitNote(draft: 25, saved: 50, counts: nil), "Current limit · 50")
    }

    @MainActor
    func testHistoryLimitSaysNothingAboutRecordsWhileHistoryNeedsUnlocking() {
        let counts = ClipStore.CapacityCounts(unpinned: 40, pinned: 3)
        func section(opensLocked: Bool, blocked: Bool = false) -> HistoryLimitSection {
            var settings = AppSettings.default
            settings.requireTouchIDOnOpen = opensLocked
            return CaptureTab(settings: .constant(settings), limitReceipt: "2 items removed", historyCounts: counts,
                              blocked: blocked).limitSection
        }
        XCTAssertEqual(section(opensLocked: false).shownCounts, counts)
        XCTAssertEqual(section(opensLocked: false).shownReceipt, "2 items removed")
        for hidden in [section(opensLocked: true), section(opensLocked: false, blocked: true)] {
            XCTAssertNil(hidden.shownCounts)
            XCTAssertNil(hidden.shownReceipt)
        }
    }

    func testCleanupDestinationsLiveInTheirOwnSection() {
        for (query, id, title, heading) in [
            ("Clean Up History", "cleanup.clean", "Clean Up History", "Filter records"),
            ("Remove unpinned records", "cleanup.clear", "Remove unpinned records", "Unpinned records")
        ] {
            let first = SettingsSearch.matches(query).first
            XCTAssertEqual(first?.id, id, query)
            XCTAssertEqual(first?.title, title, query)
            XCTAssertEqual(first?.section, .cleanup, query)
            XCTAssertNil(first?.part, query)
            XCTAssertEqual(first?.targets(heading), true, query)
            XCTAssertFalse(SettingsSearch.matches(query, excluding: [id]).contains { $0.id == id }, query)
        }
        let ids = Set(SettingsSearch.catalog.map(\.id))
        XCTAssertFalse(ids.contains("capture.storage"))
        XCTAssertFalse(ids.contains("security.clear"))
    }

    #if COPYFROST_AUTO_PASTE
    func testDeliveryAndRowClickAreDistinctResults() {
        XCTAssertEqual(SettingsSearch.catalog.first { $0.id == "permissions.paste" }?.title, "Paste into active app")
        XCTAssertEqual(SettingsSearch.matches("active app").first?.id, "general.delivery")
        XCTAssertEqual(SettingsSearch.matches("click menu").first?.id, "view.actions")
    }
    #endif

    func testActiveAppAndProtectedItemsWording() throws {
        #if COPYFROST_AUTO_PASTE
        XCTAssertEqual(SettingsChoices.delivery.map(\.title), ["Paste into active app", "Copy to the clipboard"])
        XCTAssertEqual(SettingsChoices.delivery.map(\.identifier), ["general.delivery.paste", "general.delivery.copy"])
        XCTAssertEqual(SettingsChoices.delivery.map(\.value), [true, false])
        let delivery = try XCTUnwrap(SettingsSearch.catalog.first { $0.id == "general.delivery" })
        XCTAssertEqual(delivery.title, "Paste into active app or copy to the clipboard")
        #endif
        let protected = try XCTUnwrap(SettingsSearch.matches("Protected items").first)
        XCTAssertEqual(protected.part?.id, "part.security.history")
        XCTAssertEqual(protected.part?.title, "Protected items")
    }

    func testCaptureHeadingsRouteToOneMatchingGroup() throws {
        let headings = ["Menu bar", "Images", "Videos", "Audio"]
        for (query, expected) in [("capture media", "Menu bar"), ("video", "Videos"),
                                  ("folder", "Images"), ("ocr", "Images"), ("audio", "Audio")] {
            let item = try XCTUnwrap(SettingsSearch.matches(query).first)
            XCTAssertEqual(item.part?.id, "part.capture.media", query)
            XCTAssertEqual(headings.filter(item.targets), [expected], query)
        }
    }

    func testEachMediaKindHasItsOwnCopyAndFolderResults() {
        for (query, id, heading) in [
            ("copied images", "capture.media", "Images"), ("copied videos", "capture.videos", "Videos"),
            ("image folders", "capture.folders", "Images"), ("video folders", "capture.videoFolders", "Videos")
        ] {
            let first = SettingsSearch.matches(query).first
            XCTAssertEqual(first?.id, id, query)
            XCTAssertEqual(first?.group, heading, query)
        }
    }

    func testMovedControlsOnlyHighlightTheirCurrentHeading() throws {
        let headings = ["Setup & updates", "Get started", "App appearance", "Ice Fold", "History appearance",
                        "History filters", "On row click", "Row actions", "Open History in", "Full History", "Quick strip"]
        for (query, pane, expected) in [
            ("setup", "general.setup", "Get started"),
            ("app appearance", "view.layout", "App appearance"),
            ("icon appearance", "view.layout", "Ice Fold"),
            ("wrap filters", "view.layout", "History filters"),
            ("paste on click", "view.strip", "Quick strip"),
            ("click menu", "view.rows", "On row click"),
            ("inline actions", "view.rows", "On row click"),
            ("preview pane", "view.content", "Full History"),
            ("space peek", "view.content", "Full History"),
            ("open as quick strip", "view.strip", "Quick strip")
        ] {
            let item = try XCTUnwrap(SettingsSearch.matches(query).first)
            XCTAssertEqual(item.part?.id, "part." + pane, query)
            XCTAssertEqual(headings.filter(item.targets), [expected], query)
        }
    }

    @MainActor
    func testSearchPublishesTheHeadingContainingTheControl() throws {
        func check(_ query: String, _ expected: String, in pane: some View) throws {
            let result = try XCTUnwrap(SettingsSearch.matches(query).first)
            let heading = OSAllocatedUnfairLock(initialState: Optional<String>.none)
            let host = NSHostingView(rootView: pane
                .environment(\.settingsPart, result.part?.slug)
                .environment(\.settingsSearchTarget, result)
                .onPreferenceChange(SettingsSearchAnchor.self) { value in
                    heading.withLock { $0 = value }
                })
            host.frame = NSRect(x: 0, y: 0, width: 508, height: 1100)
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(heading.withLock { $0 }, expected, query)
        }

        let view = ViewTab(settings: .constant(.default), onRestoreSize: nil, onOpenHistory: nil)
        try check("app appearance", "App appearance", in: view)
        try check("Open History in", "Open History in", in: view)
        try check("icon appearance", "Ice Fold", in: view)
        let capture = CaptureTab(settings: .constant(.default))
        try check("Use proxies for all media", "Proxy copy", in: capture)
        try check("Custom transforms", "Transforms",
                  in: LibrarySettingsPane(settings: .constant(.default), transforms: .constant(.empty), mode: .transforms))
        try check("video", "Videos", in: capture)
        try check("folder", "Images", in: capture)
        try check("ocr", "Images", in: capture)
        try check("capture media", "Menu bar", in: capture)
        try check("save to file shortcut", "File",
                  in: LocalShortcutSettings(preferences: .constant(ShortcutPreferences()), peekEnabled: false))
    }

    func testFormerHeadingsRemainSearchableWithoutBecomingAnchors() throws {
        for (query, id) in [("Setup & updates", "general.setup"), ("App appearance", "view.icon"),
                            ("History appearance", "view.wrap"), ("Open History in", "view.preview"),
                            ("Images and video", "capture.mediaGate")] {
            let item = try XCTUnwrap(SettingsSearch.matches(query).first { $0.id == id })
            XCTAssertFalse(item.targets(query), id)
        }
    }

    func testInWindowLinksResolveToTheirSpecificPanes() throws {
        for (id, pane, heading) in [
            ("permissions.recording", "permissions.macos", "Managed by macOS"),
            ("capture.folders", "capture.media", "Images"),
            ("capture.videoFolders", "capture.media", "Videos"),
            ("capture.ignored", "capture.excluded", "Never capture from these apps"),
            ("keyboard.global", "keyboard.keys", "Global shortcuts"),
            ("view.actions", "view.rows", "On row click"),
            ("transforms.pinned", "transforms.pinned", "Transforms")
        ] {
            let item = try XCTUnwrap(SettingsSearch.catalog.first { $0.id == id })
            XCTAssertEqual(item.part?.id, "part." + pane, id)
            XCTAssertTrue(item.targets(heading), id)
        }
    }

    func testCatalogOnlyContainsAvailableSectionsAndUniqueKeys() {
        let items = SettingsSearch.catalog
        XCTAssertEqual(Set(items.map(\.section)), Set(SettingsSection.allCases))
        XCTAssertEqual(Set(items.map(\.id)).count, items.count)
        XCTAssertTrue(SettingsSearch.matches("sync").isEmpty)
        #if DEBUG && COPYFROST_TELEMETRY
        XCTAssertEqual(SettingsSearch.matches("telemetry").first?.section, .telemetry)
        #else
        XCTAssertTrue(SettingsSearch.matches("telemetry").isEmpty)
        #endif
    }

    func testSearchUsesOnlyStaticTermsAndAvailableActions() {
        for query in ["", "  \n", "!!!", "Synthetic-Private-Recipe-854", "com.example.SyntheticPrivateApp"] {
            XCTAssertTrue(SettingsSearch.matches(query).isEmpty)
        }
        XCTAssertEqual(SettingsSearch.matches("RESET ALL SETTINGS").first?.id, "general.reset")
        XCTAssertTrue(SettingsSearch.matches("reset all settings", excluding: ["general.reset"]).isEmpty)
        XCTAssertEqual(SettingsSearch.matches("  PrÉview   PANE ").first?.id, "view.preview")
    }

    func testNavigationWrapsResetsAndNeverSelectsAnEmptyResult() {
        var search = SettingsSearch()
        search.update("security")
        XCTAssertGreaterThan(search.results.count, 1)
        XCTAssertEqual(search.selected, search.results.first)
        search.move(-1)
        XCTAssertEqual(search.selected, search.results.last)
        search.move(1)
        XCTAssertEqual(search.selected, search.results.first)
        search.move(1)
        XCTAssertEqual(search.selected, search.results.dropFirst().first)
        search.update("ttl")
        XCTAssertEqual(search.selected?.id, "security.expiration")
        search.update("unmatchedxyz")
        search.move(1)
        XCTAssertTrue(search.isSearching)
        XCTAssertNil(search.selected)
        search.update("")
        XCTAssertFalse(search.isSearching)
        XCTAssertNil(search.selected)
    }
}
#endif
