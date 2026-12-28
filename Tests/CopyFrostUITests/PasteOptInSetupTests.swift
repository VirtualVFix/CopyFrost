// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class PasteOptInSetupTests: XCTestCase {
    private let catalog = GuideFixture.catalog

    @MainActor private final class Saved {
        var value = GuideFixture.snapshot
        var reported: [Bool] = []
    }

    private func makeSession(_ saved: Saved, firstRun: Bool, offersLogin: Bool) -> SetupSession {
        let draft = SetupDraft(snapshot: saved.value, catalog: catalog, firstRun: firstRun)
        return SetupSession(draft: draft, catalog: catalog, snapshot: { saved.value },
                            status: { SetupStatus(offersLogin: offersLogin) },
                            onLaunchAtLogin: { saved.reported.append($0) },
                            onFinish: { _ in false }, onSuccess: {})
    }

    func testLaunchAtLoginIsOfferedOnlyInAFirstSetupOfANewInstall() {
        XCTAssertFalse(SetupStatus().offersLogin)
        let saved = Saved()
        saved.value.settings = .fresh
        XCTAssertEqual(makeSession(saved, firstRun: true, offersLogin: true).launchAtLogin, true)
        for (firstRun, offers) in [(true, false), (false, true), (false, false)] {
            XCTAssertNil(makeSession(saved, firstRun: firstRun, offersLogin: offers).launchAtLogin,
                         "firstRun \(firstRun), offers \(offers)")
        }
    }

    func testTheSwitchShowsTheSavedChoiceThatSettingsShows() {
        let saved = Saved()
        saved.value.settings.launchAtLogin = true
        let session = makeSession(saved, firstRun: true, offersLogin: true)
        saved.value.settings.launchAtLogin = false
        XCTAssertEqual(session.launchAtLogin, false, "turned off in Settings while the guide was open")
        XCTAssertFalse(session.draft.finished(over: saved.value, catalog: catalog).settings.launchAtLogin)
    }

    func testTheSwitchReportsTheChoiceAndKeepsItOutOfTheDraft() {
        let saved = Saved()
        saved.value.settings.launchAtLogin = true
        let session = makeSession(saved, firstRun: true, offersLogin: true)
        let draft = session.draft.value
        session.setLaunchAtLogin(false)
        XCTAssertEqual(saved.reported, [false])
        XCTAssertEqual(session.draft.value, draft)
        XCTAssertTrue(session.draft.finished(over: saved.value, catalog: catalog).settings.launchAtLogin,
                      "only the app writes the choice")
    }

    func testTheSetupWindowPassesTheLoginChoiceToTheApp() throws {
        var reported: [Bool] = []
        let window = SetupView.makeWindow(
            catalog: catalog, snapshot: { GuideFixture.snapshot }, status: { SetupStatus(offersLogin: true) },
            firstRun: true, onLaunchAtLogin: { reported.append($0) }, onFinish: { _ in false }, onSkip: { _ in }
        )
        defer { window.close() }
        let session = try XCTUnwrap(window.contentView as? NSHostingView<SetupView>).rootView.session
        session.setLaunchAtLogin(true)
        XCTAssertEqual(reported, [true])
    }

    #if COPYFROST_AUTO_PASTE
    func testTheNoteSaysWhatFinishWillDo() {
        let asks = "CopyFrost presses ⌘V for you. macOS asks for Accessibility when you finish setup."
        let waits = "Until you allow Accessibility, CopyFrost copies the item for you to paste with ⌘V."
        for (canPaste, willAsk, on) in [(false, true, asks), (false, false, waits),
                                        (true, true, "CopyFrost presses ⌘V for you in the app you used last."),
                                        (true, false, "CopyFrost presses ⌘V for you in the app you used last.")] {
            XCTAssertEqual(SetupPreferences.deliveryNote(pastes: true, canPaste: canPaste, asks: willAsk), on)
            XCTAssertEqual(SetupPreferences.deliveryNote(pastes: false, canPaste: canPaste, asks: willAsk),
                           "CopyFrost copies the item. You press ⌘V to paste it.")
        }
    }

    func testTheCaptureGuideStartsWithUsingSavedItems() throws {
        for (pastes, canPaste, asks) in [(false, false, true), (true, false, true), (true, false, false),
                                         (true, true, true)] {
            var snapshot = GuideFixture.snapshot
            snapshot.settings.autoPasteEnabled = pastes
            let draft = SetupDraft(snapshot: snapshot, catalog: catalog, firstRun: true)
            let help = SetupHelp(.capture, draft: draft, catalog: catalog,
                                 status: SetupStatus(canPaste: canPaste, asksForPaste: asks))
            let first = try XCTUnwrap(help.sections.first)
            XCTAssertEqual(first.title, "Using saved items")
            XCTAssertEqual(first.text, SetupPreferences.deliveryNote(pastes: pastes, canPaste: canPaste, asks: asks)
                           + " You can change delivery later in General → Menu & paste.")
            XCTAssertEqual(help.sections.filter { $0.title == "Using saved items" }.count, 1)
        }
    }

    func testReviewNamesDeliveryBeforeTheHistoryLimit() throws {
        var value = GuideFixture.snapshot
        for (pastes, canPaste, expected) in [(false, false, "Copy for ⌘V"), (false, true, "Copy for ⌘V"),
                                             (true, false, "Copy until allowed"),
                                             (true, true, "Paste into active app")] {
            value.settings.autoPasteEnabled = pastes
            let rows = SetupReview.rows(value, catalog: catalog, canPaste: canPaste)
            let delivery = try XCTUnwrap(rows.firstIndex { $0.id == "delivery" })
            XCTAssertEqual(rows[delivery].name, "Using saved items")
            XCTAssertEqual(rows[delivery].value, expected)
            XCTAssertEqual(rows[delivery].step, .capture)
            XCTAssertEqual(rows[delivery + 1].id, "capture")
            XCTAssertEqual(rows[delivery + 1].name, "History limit")
        }
    }

    func testANewInstallReviewsCopyOnly() {
        var value = GuideFixture.snapshot
        value.settings = .fresh
        XCTAssertEqual(SetupReview.rows(value, catalog: catalog, canPaste: true).first { $0.id == "delivery" }?.value,
                       "Copy for ⌘V")
    }
    #endif
}
/// The title bar cuts what is wider than the holder of the label.
extension PasteOptInSetupTests {
    func testTheStepCountKeepsItsWholeTextInTheTitleBar() throws {
        let window = SetupWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 560),
                                 styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.addStepCount()
        defer { window.close() }
        window.orderFrontRegardless()
        let holder = try XCTUnwrap(window.titlebarAccessoryViewControllers.first?.view)
        let label = try XCTUnwrap(holder.subviews.first as? NSTextField)
        XCTAssertEqual(label.accessibilityIdentifier(), "setup.stepCount")
        for text in ["Step 3 of 7", "Passaggio 7 di 7", "Passaggio 7 di 7 della configurazione guidata", "Step 3 of 7"] {
            window.showStepCount(text, color: .labelColor)
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            // A text field's frame is 2 points wider on each side than what constraints place.
            let shown = label.alignmentRect(forFrame: label.frame)
            XCTAssertGreaterThanOrEqual(shown.width, label.intrinsicContentSize.width, text)
            XCTAssertTrue(holder.bounds.contains(shown), "\(text): \(shown) in \(holder.bounds)")
            let place = holder.convert(holder.bounds, to: nil)
            XCTAssertTrue(NSRect(origin: .zero, size: window.frame.size).contains(place), "\(text): \(place)")
        }
        XCTAssertEqual(holder.frame.width, 100)
    }
}
#endif
