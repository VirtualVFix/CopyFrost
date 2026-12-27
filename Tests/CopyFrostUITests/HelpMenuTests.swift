// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import AppKit
import CopyFrostCore
import XCTest
@testable import CopyFrostUI

final class HelpMenuTests: XCTestCase {
    private let withoutForms = ["Getting Started", "Frequently Asked Questions", "", "Rate on the App Store…", "",
                                "Support", "Privacy Policy", "Website", "Source Code", "About CopyFrost"]

    func testTheMenuHasNoFormsAndNoGapForThem() {
        XCTAssertEqual(HelpMenu.entries().map(\.title), withoutForms)
    }

    func testSettingsSearchHasNoEntryForAForm() {
        for form in ["Send Feedback", "Report a Bug", "Suggest a Feature"] {
            XCTAssertFalse(SettingsSearch.catalog.contains { $0.title.contains(form) || $0.id.contains("support") }, form)
            XCTAssertFalse(SettingsSearch.matches(form).contains { $0.title.contains(form) }, form)
        }
        for query in ["feedback", "suggest"] { XCTAssertTrue(SettingsSearch.matches(query).isEmpty, query) }
    }

    @MainActor
    private final class Closes {
        var count = 0
        var withNoHelpWindow = 0
        var support: SupportWindows?
    }

    @MainActor
    func testAnotherPageTakesOverTheOpenWindowSoAHelpWindowIsAlwaysUp() throws {
        let pages = HelpPage.allCases.filter { $0.url == nil }
        try XCTSkipUnless(pages.count > 1, "Every Help page has an address, so no page window opens")
        _ = NSApplication.shared
        let closes = Closes()
        let support = SupportWindows(didClose: { _ in
            closes.count += 1
            // AppDelegate returns to an accessory app here when it finds no visible Help window.
            if closes.support?.windows.contains(where: \.isVisible) != true { closes.withNoHelpWindow += 1 }
        })
        closes.support = support
        defer { support.windows.forEach { $0.close() } }

        support.show(pages[0])
        let first = try XCTUnwrap(support.windows.first)
        try XCTSkipUnless(first.isVisible, "This session cannot put a window on screen")
        XCTAssertEqual(first.title, pages[0].title)

        support.show(pages[1])

        XCTAssertEqual(closes.withNoHelpWindow, 0, "Changing the page must not leave the app without a Help window")
        let titles = Set(pages.map(\.title))
        let visible = NSApp.windows.filter { $0.isVisible && titles.contains($0.title) }
        XCTAssertEqual(visible.map(\.title), [pages[1].title])
        XCTAssertEqual(support.windows.count, 1)

        // Positive control: closing the last page is reported, and then no Help window is left.
        visible.first?.close()
        XCTAssertEqual(closes.count, closes.withNoHelpWindow)
        XCTAssertEqual(closes.withNoHelpWindow, 1)
        XCTAssertTrue(support.windows.isEmpty)
    }

}
#endif
