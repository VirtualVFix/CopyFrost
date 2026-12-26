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

    #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
    func testEveryFormSitsBetweenTheGuidesAndTheProjectLinks() {
        let titles = HelpMenu.entries(forms: SupportForm.allCases).map(\.title)
        var forms: [String] = []
        #if COPYFROST_FEEDBACK
        forms.append("Send Feedback…")
        #endif
        #if COPYFROST_BUG_REPORT
        forms.append("Report a Bug…")
        #endif
        #if COPYFROST_FEATURE_REQUEST
        forms.append("Suggest a Feature…")
        #endif
        XCTAssertEqual(titles, ["Getting Started", "Frequently Asked Questions", ""] + forms
            + ["Rate on the App Store…", "", "Support", "Privacy Policy", "Website", "Source Code",
               "About CopyFrost"])
    }

    func testThisBuildOffersFormsOnlyInDebugWhileNoAddressExists() {
        #if DEBUG
        XCTAssertEqual(SupportForm.offered, SupportForm.allCases)
        #else
        XCTAssertEqual(SupportForm.offered, [])
        XCTAssertEqual(HelpMenu.entries().map(\.title), withoutForms)
        #endif
    }
    #else
    func testTheMenuHasNoFormsAndNoGapForThem() {
        XCTAssertEqual(HelpMenu.entries().map(\.title), withoutForms)
    }
    #endif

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

    #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
    @MainActor
    func testCopiedReportIsMarkedSoNoHistoryKeepsIt() throws {
        let board = NSPasteboard(name: .init("ai.copyfrost.tests.support.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        XCTAssertTrue(SupportWindows.copy("Synthetic report", to: board))
        XCTAssertEqual(board.string(forType: .string), "Synthetic report")
        XCTAssertTrue(try XCTUnwrap(board.types).contains(.init(PasteboardMarker.transient.rawValue)))
    }

    @MainActor
    func testCopiedReportStaysOnThisMacAndKeepsItsMarkers() throws {
        let board = NSPasteboard(name: .init("ai.copyfrost.tests.support.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        var used: [NSPasteboard.ContentsOptions] = []

        XCTAssertTrue(SupportWindows.copy("Synthetic report", to: board, prepare: { target, options in
            used.append(options)
            return target.prepareForNewContents(with: options)
        }))

        XCTAssertEqual(used, [.currentHostOnly])
        XCTAssertEqual(board.string(forType: .string), "Synthetic report")
        let types = try XCTUnwrap(board.types)
        XCTAssertTrue(types.contains(.init(PasteboardMarker.transient.rawValue)))
        XCTAssertEqual(board.string(forType: .init(PasteboardMarker.source.rawValue)), Bundle.main.bundleIdentifier)
    }

    @MainActor
    func testCopyFailsWhenAnotherAppTakesTheClipboardFirst() {
        let board = NSPasteboard(name: .init("ai.copyfrost.tests.support.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }

        XCTAssertFalse(SupportWindows.copy("Synthetic report", to: board, prepare: { target, options in
            let count = target.prepareForNewContents(with: options)
            target.clearContents()
            target.setString("Another synthetic copy", forType: .string)
            return count
        }))

        XCTAssertEqual(board.string(forType: .string), "Another synthetic copy")
    }
    #endif
}
#endif
