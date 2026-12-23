// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import XCTest
@testable import CopyNestUI

final class SettingsWildcardSearchTests: XCTestCase {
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
            ("setup", "general.setup", "Setup & updates"),
            ("activity sets", "activities.sets", "Activity sets"),
            ("default folder", "general.save", "Save to File"),
            ("save*file", "general.save", "Save to File"),
            ("wrapping filters", "view.wrap", "History appearance"),
            ("app appearance", "view.appearance", "App appearance"),
            ("icon appearance", "view.icon", "App appearance"),
            ("preview pane", "view.preview", "Open History in"),
            ("space peek", "view.peek", "Open History in"),
            ("open as quick strip", "view.strip", "Open History in"),
            ("terminal copies", "transforms.terminal", "Terminal copies"),
            ("rules by source app", "transforms.rules", "Rules by source app"),
            ("storage", "capture.history", "History size"),
            ("history cleanup", "capture.storage", "History storage"),
            ("capture media", "capture.mediaGate", "Images and video")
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
            let pinned = item.id == "transforms.pinned"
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
        #if DEBUG
        XCTAssertEqual(SettingsSearch.matches("code test").first?.id, "transforms.custom")
        #else
        XCTAssertFalse(SettingsSearch.matches("code test").contains { $0.id == "transforms.custom" })
        #endif
    }
}
#endif
