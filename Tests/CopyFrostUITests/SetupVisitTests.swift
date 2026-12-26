// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// What happens to the guide's draft when its window goes away.
@MainActor
final class SetupVisitTests: XCTestCase {
    private let catalog = GuideFixture.catalog

    private func openGuide(firstRun: Bool, visit: SetupVisit) throws -> (NSWindow, SetupSession) {
        let window = SetupView.makeWindow(catalog: catalog, snapshot: { GuideFixture.snapshot }, firstRun: firstRun,
                                          resume: visit.draft, onFinish: { _ in false }, onSkip: { _ in })
        return (window, try XCTUnwrap(window.contentView as? NSHostingView<SetupView>).rootView.session)
    }

    func testALockDuringAFirstRunComesBackToTheSameStepAndChoices() throws {
        var visit = SetupVisit()
        visit.postpone()
        let (window, session) = try openGuide(firstRun: true, visit: visit)
        session.draft.toggleActivity("code", catalog: catalog)
        session.draft.value.settings.maxItems = 50
        session.draft.visit(.privacy)
        XCTAssertNil(visit.end(.lock, saved: SetupView.closedDraft(in: window)), "A lock says nothing about setup")
        window.contentView = nil
        XCTAssertNil(SetupView.closedDraft(in: window), "Nothing of the guide stays in the window")
        XCTAssertFalse(visit.postponed, "The reminder leads back to the kept choices")

        let (again, resumed) = try openGuide(firstRun: true, visit: visit)
        XCTAssertEqual(resumed.draft.step, .privacy)
        XCTAssertEqual(resumed.draft.value.activities, ["code"])
        XCTAssertEqual(resumed.draft.value.settings.maxItems, 50)
        XCTAssertTrue(resumed.draft.firstRun, "Setup is still pending")
        again.contentView = nil
    }

    func testClosingAndLockingKeepTheSameDraftAndAReopenedGuideKeepsNone() throws {
        let first = SetupDraft(snapshot: GuideFixture.snapshot, catalog: catalog, firstRun: true)
        for exit in [SetupExit.close, .lock] {
            var visit = SetupVisit()
            XCTAssertNil(visit.end(exit, saved: first.closed()))
            XCTAssertEqual(visit.draft?.firstRun, true)
        }
        let later = SetupDraft(snapshot: GuideFixture.snapshot, catalog: catalog, firstRun: false)
        var visit = SetupVisit()
        XCTAssertEqual(visit.end(.close, saved: later.closed()), .closed)
        XCTAssertNil(visit.draft)
        XCTAssertNil(visit.end(.lock, saved: later.closed()))
        XCTAssertNil(visit.draft)
    }

    func testAReopenedGuideLeavesTheDraftOfAnEarlierSkipAlone() throws {
        var visit = SetupVisit()
        var draft = SetupDraft(snapshot: GuideFixture.snapshot, catalog: catalog, firstRun: true)
        draft.visit(.layout)
        XCTAssertEqual(visit.end(.skip(basic: true), saved: draft.skipped()), .skipped(basic: true))
        XCTAssertEqual(visit.draft?.firstRun, false)
        XCTAssertEqual(visit.end(.close), .closed)
        XCTAssertEqual(visit.draft?.step, .layout)
        XCTAssertNil(visit.end(.lock))
        XCTAssertEqual(visit.draft?.step, .layout)
    }

    func testFinishDropsTheDraftAndShowsTheReminderAgain() {
        var visit = SetupVisit()
        visit.draft = SetupDraft(snapshot: GuideFixture.snapshot, catalog: catalog, firstRun: true)
        visit.postpone()
        XCTAssertEqual(visit.end(.finish), .finished)
        XCTAssertNil(visit.draft)
        XCTAssertFalse(visit.postponed)
    }

    func testALockClosesTheGuideWhileAMaskOnlyHidesNames() {
        XCTAssertEqual(SetupAccess(locked: false, blocked: false, masked: false), .open)
        XCTAssertEqual(SetupAccess(locked: false, blocked: false, masked: true), .namesHidden)
        XCTAssertEqual(SetupAccess(locked: false, blocked: true, masked: true), .namesHidden)
        XCTAssertEqual(SetupAccess(locked: false, blocked: true, masked: false), .closed)
        for blocked in [true, false] {
            for masked in [true, false] {
                XCTAssertEqual(SetupAccess(locked: true, blocked: blocked, masked: masked), .closed)
            }
        }
    }
}
#endif
