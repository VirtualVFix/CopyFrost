// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import XCTest
@testable import CopyFrostUI

final class SettingsWildcardSearchTests: XCTestCase {
    func testSidebarKeywordsAndRankedResultsShareOneOrderedSetOfSections() {
        var search = SettingsSearch()
        for query in ["privacy", "  PrÍvacy  ", "priv?c*"] {
            search.update(query)
            XCTAssertEqual(search.sections, [.security, .permissions], query)
            XCTAssertEqual(search.results.map(\.id), ["permissions.clipboard"], query)
            XCTAssertEqual(search.selected?.id, "permissions.clipboard", query)
            XCTAssertNil(search.selectedSection, query)
        }
        search.update("privacy", excluding: ["permissions.clipboard"])
        XCTAssertEqual(search.sections, [.security])
        XCTAssertEqual(search.selectedSection, .security)
        search.update("workflow", excluding: ["activities.sets"])
        XCTAssertTrue(search.sections.isEmpty)

        var keywords: [(String, SettingsSection)] = [
            ("guide assistant", SettingsSection.general), ("window icons", .view),
            ("workflow", .activities), ("rules library", .filters), ("steps library", .transforms),
            ("clipboard proxies", .capture), ("expiry secrets", .security),
            ("shortcut save", .keyboard), ("folders file", .permissions),
            ("Last*h?ur", .filters), ("Remove*colors", .transforms)
        ]
        #if COPYFROST_LOGS
        keywords.append(("events", .logs))
        #endif
        for (query, section) in keywords {
            search.update(query)
            XCTAssertEqual(search.sections.filter { $0 == section }, [section], query)
        }
        search.update("*")
        XCTAssertEqual(search.sections, SettingsSection.allCases)
    }

    func testSectionOnlyNavigationAndEmptySearch() {
        var search = SettingsSearch()
        for query in ["assistant", "ass?st*", "SISTANT"] {
            search.update(query)
            XCTAssertEqual(search.sections, [.general], query)
            XCTAssertEqual(search.selectedSection, .general, query)
            XCTAssertNil(search.selected, query)
        }
        for query in ["library", "l?br*ry"] {
            search.update(query)
            XCTAssertEqual(search.sections, [.filters, .transforms], query)
            XCTAssertTrue(search.results.isEmpty, query)
            XCTAssertEqual(search.selectedSection, .filters, query)
            search.move(1)
            XCTAssertEqual(search.selectedSection, .transforms, query)
            search.update(query, autoPasteEnabled: false)
            XCTAssertEqual(search.selectedSection, .transforms, query)
        }
        for query in ["sync", "assistant*launch", "sistant*", #"assistant\*"#, "＊",
                      "Synthetic Private Activity", "Synthetic*Recipe", String(repeating: "*", count: 4097)] {
            search.update(query)
            XCTAssertTrue(search.sections.isEmpty, query)
            XCTAssertNil(search.selectedSection, query)
        }
        search.update("  ")
        XCTAssertEqual(search.sections, SettingsSection.allCases)
        XCTAssertNil(search.selectedSection)
    }

    func testSidebarFocusMovesOnlyWithinMatchesAndPreservesQueryUntilActivation() {
        var search = SettingsSearch()
        XCTAssertNil(search.moveInSidebar(from: .general, offset: 1))
        search.update("library")
        XCTAssertNil(search.moveInSidebar(from: .general, offset: 1))
        XCTAssertNil(search.moveInSidebar(from: .filters, offset: -1))
        XCTAssertEqual(search.moveInSidebar(from: .filters, offset: 1), .transforms)
        XCTAssertEqual(search.selectedSection, .transforms)
        XCTAssertNil(search.moveInSidebar(from: .transforms, offset: 1))
        XCTAssertEqual(search.moveInSidebar(from: .transforms, offset: -1), .filters)
        XCTAssertEqual(search.selectedSection, .filters)
        XCTAssertEqual(search.query, "library")

        // Ranked setting results remain separate from keyboard focus in the sidebar.
        search.update("priv*")
        XCTAssertEqual(search.moveInSidebar(from: .security, offset: 1), .permissions)
        XCTAssertEqual(search.selected?.id, "permissions.clipboard")
        XCTAssertEqual(search.query, "priv*")
        XCTAssertNil(search.moveInSidebar(from: .keyboard, offset: 1))
    }

    func testInfixKeepsTitlePriorityAliasesAndExclusions() {
        XCTAssertEqual(SettingsSearch.matches(" TTL ").first?.id, "security.expiration")
        XCTAssertEqual(SettingsSearch.matches("PrÉview PANE").first?.id, "view.preview")
        XCTAssertEqual(SettingsSearch.matches("pYfRo").first?.id, "general.login")
        XCTAssertFalse(SettingsSearch.matches("pYfRo", excluding: ["general.login"]).contains { $0.id == "general.login" })
    }

    func testPatternsMatchWholeSettingsFieldsWithoutTokenizingPunctuation() {
        func findsLogin(_ query: String) -> Bool {
            SettingsSearch.matches(query).contains { $0.id == "general.login" }
        }

        XCTAssertTrue(findsLogin("CopyFrost"))
        XCTAssertFalse(findsLogin("CopyFrost*"))
        XCTAssertTrue(findsLogin("LAUNCH*log?n"))
        XCTAssertFalse(findsLogin("launch*login?"))
        XCTAssertFalse(findsLogin("launch.*login"))
        XCTAssertFalse(findsLogin(#"launch\*"#))
        XCTAssertFalse(findsLogin("launch*startup"))
        XCTAssertFalse(SettingsSearch.matches("launch*", excluding: ["general.login"]).contains { $0.id == "general.login" })
    }

    func testPaperNestDestinationsUseAvailableGroupsAndStableIDs() {
        let cases = [
            ("app settings", "general.app", "General"),
            ("setup", "general.setup", "Get started"),
            ("activity sets", "activities.sets", "Activity sets"),
            ("default folder", "general.save", "Save to File"),
            ("save*file", "general.save", "Save to File"),
            ("save*file…", "keyboard.save", "File"),
            ("what?s new", "general.whatsNew", "Get started"),
            ("protected*exports", "security.protect", "File export"),
            ("paste on click*", "view.actions", "On row click"),
            ("wrapping filters", "view.wrap", "History filters"),
            ("app appearance", "view.appearance", "App appearance"),
            ("icon appearance", "view.icon", "Ice Fold"),
            ("preview pane", "view.preview", "Full History"),
            ("space peek", "view.peek", "Full History"),
            ("open as quick strip", "view.strip", "Quick strip"),
            ("terminal copies", "transforms.terminal", "Terminal copies"),
            ("rules by source app", "transforms.rules", "Rules by source app"),
            ("storage", "capture.history", "History size"),
            ("history cleanup", "cleanup.clean", "Filter records"),
            ("capture media", "capture.mediaGate", "Menu bar")
        ]
        for (query, id, heading) in cases {
            let first = SettingsSearch.matches(query).first
            XCTAssertEqual(first?.id, id, query)
            XCTAssertEqual(first?.targets(heading), true, query)
            XCTAssertFalse(SettingsSearch.matches(query, excluding: [id]).contains { $0.id == id })
        }
    }

    func testTransformSearchChoosesThePaneContainingTheResult() {
        let options = SettingsSearch.catalog.filter { $0.section == .transforms }
        XCTAssertFalse(options.isEmpty)
        for item in options {
            let pinned = item.part?.slug == "pinned"
            XCTAssertEqual(item.showsTransformOptions, !pinned, item.id)
        }
        XCTAssertFalse(SettingsSearch.catalog.contains { $0.showsTransformOptions && $0.section != .transforms })
        XCTAssertEqual(SettingsSearch.matches("pinned transforms").first?.id, "transforms.pinned")
    }

    func testWildcardsCanMatchAnAliasButNeverJoinFields() {
        XCTAssertEqual(SettingsSearch.matches("sta?tup").first?.id, "general.login")
        XCTAssertTrue(SettingsSearch.matches("launch*automatically").isEmpty)
        XCTAssertTrue(SettingsSearch.matches("app.settings").isEmpty)
        XCTAssertTrue(SettingsSearch.matches("save*file").contains { $0.id == "general.save" })
    }

    func testCustomCodeAliasesFollowBuildConfiguration() {
        XCTAssertEqual(SettingsSearch.matches("recipe steps").first?.id, "transforms.custom")
        #if DEBUG && COPYFROST_CODE_TOOLS
        XCTAssertEqual(SettingsSearch.matches("code test").first?.id, "transforms.custom")
        #else
        XCTAssertFalse(SettingsSearch.matches("code test").contains { $0.id == "transforms.custom" })
        #endif
    }
}
#endif
