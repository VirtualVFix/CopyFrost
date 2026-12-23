// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import XCTest
@testable import CopyNestUI

final class SettingsSearchTests: XCTestCase {
    @MainActor
    func testSearchBarFitsSidebarWithAndWithoutClearButton() {
        let available = CGSize(width: SettingsLayout.sidebarWidth - 20, height: 27)
        for query in ["", String(repeating: "expiration ", count: 40)] {
            let bar = SettingsSearchBar(query: query, update: { _ in }, move: { _ in }, submit: {}, cancel: {})
            let host = NSHostingController(rootView: bar)
            XCTAssertEqual(host.sizeThatFits(in: available), available)
        }
    }

    func testSynonymsOpenSpecificGroups() {
        let cases: [(String, String, String)] = [
            (" TTL ", "security.expiration", "Expiration by type"),
            ("expiry", "security.expiration", "Expiration by type"),
            ("secret expiration", "security.expiration", "Expiration by type"),
            ("video", "capture.media", "Images and video"),
            ("auto-capture", "capture.folders", "Images and video"),
            ("font size", "view.font", "Font and size"),
            ("folder", "capture.folders", "Images and video"),
            ("audio", "capture.audio", "Audio"),
            ("animations", "general.animations", "General"),
            ("paste on click", "view.actions", "Row actions"),
            ("auto-paste", "permissions.paste", "Managed by CopyFrost"),
            ("terminal width", "transforms.terminal", "Terminal copies"),
            ("keyboard numbered", "keyboard.numbered", "Numbered paste"),
            ("ocr", "capture.ocr", "Images and video"),
            ("encryption", "permissions.protections", "App protections"),
            ("export logs", "logs.export", "Logs")
        ]
        for (query, key, group) in cases {
            let first = SettingsSearch.matches(query).first
            XCTAssertEqual(first?.id, key, query)
            XCTAssertEqual(first?.group, group, query)
        }
    }

    func testDeliveryAndRowClickAreDistinctResults() {
        let ids = SettingsSearch.matches("paste on click").map(\.id)
        XCTAssertTrue(ids.contains("permissions.paste"))
        XCTAssertTrue(ids.contains("view.actions"))
        XCTAssertEqual(SettingsSearch.matches("active app").first?.id, "general.delivery")
        XCTAssertEqual(SettingsSearch.matches("click menu").first?.id, "view.actions")
    }

    func testCaptureHeadingsRouteToOneMatchingGroup() throws {
        let new = ["Images and video", "Audio"]
        for query in ["video", "folder", "ocr", "audio"] {
            let item = try XCTUnwrap(SettingsSearch.matches(query).first)
            XCTAssertEqual(new.filter(item.targets), [query == "audio" ? new[1] : new[0]])
        }
    }

    func testCatalogOnlyContainsAvailableSectionsAndUniqueKeys() {
        let items = SettingsSearch.catalog
        XCTAssertEqual(Set(items.map(\.section)), Set(SettingsSection.allCases))
        XCTAssertEqual(Set(items.map(\.id)).count, items.count)
        XCTAssertTrue(SettingsSearch.matches("sync").isEmpty)
        #if DEBUG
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

    func testNavigationClampsResetsAndNeverSelectsAnEmptyResult() {
        var search = SettingsSearch()
        search.update("security")
        XCTAssertGreaterThan(search.results.count, 1)
        XCTAssertEqual(search.selected, search.results.first)
        search.move(-1)
        XCTAssertEqual(search.selected, search.results.first)
        search.move(1)
        XCTAssertEqual(search.selected, search.results.dropFirst().first)
        search.move(100)
        XCTAssertEqual(search.selected, search.results.last)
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
