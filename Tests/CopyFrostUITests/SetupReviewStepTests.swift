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
final class SetupReviewStepTests: XCTestCase {
    private let catalog = GuideFixture.catalog
    private let waiting = SetupStatus(awaitingSetup: true)
    private let paused = SetupStatus(awaitingSetup: true, paused: true)
    private let later = SetupStatus()

    // MARK: Words

    func testOnlyAFirstRunThatIsNotPausedPromisesToStartSaving() {
        XCTAssertEqual(SetupStep.activities.detail(firstRun: true, status: waiting),
                       "Choose activities for suggested shortcuts or skip setup to use Basic. " +
                       "CopyFrost starts saving new copies when you finish or skip.")
        XCTAssertEqual(SetupStep.activities.detail(firstRun: true, status: paused),
                       "Choose activities for suggested shortcuts or skip setup to use Basic.")
        XCTAssertEqual(SetupStep.activities.detail(firstRun: false, status: later),
                       "Choose activities for suggested shortcuts. Your current settings stay in place until you apply changes.")
        XCTAssertTrue(waiting.captureNote.hasPrefix("CopyFrost starts saving when you finish or skip setup. "))
        XCTAssertFalse(later.captureNote.contains("finish or skip"))
        XCTAssertEqual(paused.captureTitle, "Monitoring paused")
        XCTAssertEqual(paused.captureNote, "Resume from the menu bar to save new copies.")
        XCTAssertTrue(waiting.finishNote.hasPrefix("CopyFrost starts saving new copies when you finish."))
        XCTAssertTrue(later.finishNote.hasPrefix("CopyFrost saves new copies automatically."))
        XCTAssertEqual(paused.finishNote,
                       "Monitoring will stay paused. Choose Resume in the menu bar when you’re ready.")
    }

    func testTheClosingMessageNeverClaimsThatAPauseEnded() {
        XCTAssertEqual(SetupOutcome.finished.message(paused: false, historyFull: false),
                       "Setup complete. New copies are saved automatically.")
        XCTAssertEqual(SetupOutcome.skipped(basic: true).message(paused: false, historyFull: false),
                       "Basic is active. New copies are saved automatically.")
        XCTAssertEqual(SetupOutcome.skipped(basic: false).message(paused: false, historyFull: false),
                       "Setup skipped. New copies are saved automatically.")
        for outcome in [SetupOutcome.finished, .skipped(basic: true), .skipped(basic: false)] {
            for full in [true, false] {
                XCTAssertTrue(outcome.message(paused: true, historyFull: full).hasSuffix(" Monitoring is still paused."))
            }
            XCTAssertTrue(outcome.message(paused: false, historyFull: true)
                .hasSuffix(" Not enough storage. Saving is paused."))
        }
        XCTAssertEqual(SetupOutcome.closed.message(paused: true, historyFull: true), "Setup closed. Your earlier choices are intact.")
    }

    func testTheMessageWindowTakesNoClicksAndIsReplacedAndDismissed() throws {
        let message = SetupMessage()
        message.show(.closed, paused: false, historyFull: false)
        let first = try XCTUnwrap(message.window)
        XCTAssertTrue(first.ignoresMouseEvents)
        XCTAssertFalse(first.canBecomeKey)
        XCTAssertTrue(first.styleMask.contains(.nonactivatingPanel))
        message.show(.finished, paused: true, historyFull: false)
        XCTAssertFalse(first.isVisible)
        XCTAssertFalse(message.window === first)
        message.dismiss()
        XCTAssertNil(message.window)
    }

    func testHelpFollowsTheDraftAndTheStatus() throws {
        var draft = SetupDraft(snapshot: GuideFixture.snapshot, catalog: catalog, firstRun: true)
        for step in SetupStep.allCases {
            let help = SetupHelp(step, draft: draft, catalog: catalog, status: waiting)
            XCTAssertGreaterThanOrEqual(help.sections.count, 3)
            XCTAssertEqual(Set(help.sections.map(\.id)).count, help.sections.count)
        }
        func text(_ step: SetupStep, _ status: SetupStatus) -> String {
            SetupHelp(step, draft: draft, catalog: catalog, status: status).sections.map(\.text).joined(separator: " ")
        }
        XCTAssertTrue(text(.capture, waiting).contains("Nothing is saved until you finish or skip setup."))
        XCTAssertFalse(text(.capture, later).contains("Nothing is saved until"))
        XCTAssertTrue(text(.review, waiting).contains("start saving new copies"))
        XCTAssertFalse(text(.review, paused).contains("start saving new copies"))
        XCTAssertTrue(text(.activities, waiting).contains("You’ll start with 1 filter and 1 transform."))
        draft.value.settings.allowMultipleFilterMatches = false
        XCTAssertTrue(SetupHelp(.filters, draft: draft, catalog: catalog, status: waiting).sections
            .contains { $0.title == "One best match is on" })
    }

    // MARK: Privacy choices

    func testPrivacyEffectsNameOnlyWhatGetsWeaker() {
        var old = AppSettings.default
        old.lockOnScreenLock = true
        old.credentialRevealPolicy = .everyTime
        old.recordingMode = .excludeAndMask
        var next = GuideFixture.snapshot
        next.settings = old
        next.settings.lockOnScreenLock = false
        XCTAssertEqual(next.privacyEffects(from: old), ["Locking macOS will no longer lock CopyFrost."])
        next.settings = old
        next.settings.credentialRevealPolicy = .onceUntilLock
        XCTAssertEqual(next.privacyEffects(from: old),
                       ["One verification will cover further reveals until CopyFrost locks."])
        next.settings = old
        next.settings.recordingMode = .exclude
        XCTAssertEqual(next.privacyEffects(from: old),
                       ["CopyFrost will no longer mask items when it detects a recording."])
        next.settings.recordingMode = .manualMask
        XCTAssertEqual(next.privacyEffects(from: old), ["CopyFrost will no longer ask recorders to leave it out."])
    }

    func testAWeakerProposalNamesItsEffectAndWaitsForTheAnswer() {
        var current = GuideFixture.snapshot
        current.settings.lockOnScreenLock = true
        var draft = SetupDraft(snapshot: current, catalog: catalog, firstRun: false)
        draft.value.settings.lockOnScreenLock = false
        draft.visit(.review)
        var submitted = 0
        let session = SetupSession(draft: draft, catalog: catalog, snapshot: { current },
                                   onFinish: { _ in submitted += 1; return false }, onSuccess: {})
        session.submit()
        XCTAssertTrue(session.needsConfirmation)
        XCTAssertEqual(session.privacyEffects, ["Locking macOS will no longer lock CopyFrost."])
        XCTAssertFalse(session.commit.pending)
        XCTAssertEqual(submitted, 0)
    }

    func testSecretTimesKeepAStoredValueAndTheNotesFollowTheChoice() {
        XCTAssertEqual(SetupPreferences.secretTimes(including: .minutes(10)), [.minutes(5), .minutes(10), .hours(1), .forever])
        XCTAssertEqual(SetupPreferences.secretTimes(including: .minutes(30)),
                       [.minutes(5), .minutes(10), .minutes(30), .hours(1), .forever])
        var settings = AppSettings.default
        settings.requireTouchIDForCredentials = false
        XCTAssertEqual(SetupPreferences.revealNote(settings), "Enable authentication for protected items in Security first.")
        settings.recordingMode = .manualMask
        settings.maskRecords = false
        XCTAssertEqual(SetupPreferences.recordingNote(settings), "Masking is off right now. Turn it on in the menu.")
        settings.maskRecords = true
        XCTAssertTrue(SetupPreferences.recordingNote(settings).hasPrefix("Hide all items until you reveal one"))
    }

    // MARK: Review

    func testEveryReviewRowShowsTheProposalAndLeadsToItsStep() {
        var value = GuideFixture.snapshot
        value.layout = .strip
        value.settings.maxItems = 50
        value.settings.lockOnScreenLock = true
        value.settings.recordingMode = .excludeAndMask
        value.settings.autoPasteEnabled = true
        value.settings.allowMultipleFilterMatches = false
        value.settings.categoryTTLs[.credential] = .forever
        let rows = SetupReview.rows(value, catalog: catalog, canPaste: false)
        let paste = AppSettings.offersAutoPaste
        var ids = ["filters", "matching", "transforms", "layout", "appearance", "symbol",
                   "capture", "lock", "expiration", "recording"]
        var steps: [SetupStep] = [.filters, .filters, .transforms, .layout, .layout, .layout,
                                  .capture, .privacy, .privacy, .privacy]
        if paste {
            ids.insert("delivery", at: 6)
            steps.insert(.capture, at: 6)
        }
        XCTAssertEqual(rows.map(\.id), ids)
        XCTAssertEqual(rows.map(\.step), steps)
        let shown = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0.value) })
        XCTAssertEqual(shown["filters"], "Basic · 1")
        XCTAssertEqual(shown["matching"], "One best match")
        XCTAssertEqual(shown["layout"], "Quick strip")
        XCTAssertEqual(shown["capture"], "50 unpinned")
        XCTAssertEqual(shown["delivery"], paste ? "Copy until allowed" : nil)
        XCTAssertEqual(shown["lock"], "On")
        XCTAssertEqual(shown["expiration"], TTLOption.forever.selectionTitle)
        XCTAssertEqual(shown["recording"], "Exclude + mask")
        XCTAssertEqual(SetupReview.rows(value, catalog: catalog, canPaste: true).first { $0.id == "delivery" }?.value,
                       paste ? "Paste into active app" : nil)
    }

    func testTheCustomNoteSaysWhichListChanges() {
        var start = GuideFixture.snapshot
        start.filters.custom = nil
        start.transforms.custom = nil
        var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        XCTAssertNil(SetupReview.customNote(draft.value, saved: start, catalog: catalog))
        draft.togglePin("link", in: .filters, catalog: catalog)
        XCTAssertEqual(SetupReview.customNote(draft.value, saved: start, catalog: catalog),
                       "Only your Custom filters will be updated. The other Custom list stays as it is.")
        draft.togglePin(GuideFixture.quotes, in: .transforms, catalog: catalog)
        XCTAssertEqual(SetupReview.customNote(draft.value, saved: start, catalog: catalog),
                       "Filters and transforms each keep one Custom list. You can change them separately.")
    }

    func testTheReviewSaysWhenSeveralActivitiesReplaceASavedCustomList() {
        let start = GuideFixture.snapshot
        func note(_ draft: SetupDraft) -> String? {
            SetupReview.customNote(draft.finished(over: start, catalog: catalog), saved: start, catalog: catalog)
        }
        var draft = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        draft.toggleActivity("code", catalog: catalog)
        XCTAssertNil(note(draft), "One activity leaves both saved lists alone")
        var edited = draft
        draft.toggleActivity("writing", catalog: catalog)
        XCTAssertEqual(note(draft), "Your saved Custom filters and transforms will be replaced.")
        edited.togglePin("text", in: .filters, catalog: catalog)
        XCTAssertEqual(note(edited), "Your saved Custom filters will be replaced.")
        edited.toggleActivity("writing", catalog: catalog)
        XCTAssertEqual(note(edited), "Your saved Custom filters and transforms will be replaced.")
        var resumed = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        resumed.use(custom: true, for: .filters, catalog: catalog)
        XCTAssertFalse(note(resumed)?.contains("replaced") ?? false, "Using the saved list replaces nothing")
    }

    // MARK: Masked names

    func testAMaskHidesOnlyTheNamesOfCustomRules() {
        let secret = "Synthetic client name"
        let custom = SetupChoice(id: "rule-1", name: secret, description: secret, symbol: "star", sample: secret,
                                 isCustom: true)
        let action = SetupChoice(id: "action-1", name: secret, description: secret, symbol: "star", sample: secret,
                                 result: secret, isCustom: true)
        let full = SetupCatalog(basic: catalog.basic, activities: catalog.activities,
                                filters: catalog.filters + [custom], transforms: catalog.transforms + [action])
        let hidden = full.hidingCustomNames
        XCTAssertFalse(String(describing: hidden).contains(secret))
        XCTAssertEqual(hidden.filters.map(\.id), full.filters.map(\.id), "Pins keep their identity")
        XCTAssertEqual(hidden.transforms.map(\.id), full.transforms.map(\.id))
        XCTAssertEqual(hidden.filters.last?.name, "Custom filter")
        XCTAssertEqual(hidden.transforms.last?.name, "Custom transform")
        XCTAssertEqual(hidden.filters.dropLast().map(\.name), catalog.filters.map(\.name))
    }

    func testAnOpenGuideHidesNamesWhenAMaskStarts() throws {
        var status = SetupStatus()
        let window = SetupView.makeWindow(catalog: catalog, snapshot: { GuideFixture.snapshot }, status: { status },
                                          onFinish: { _ in false }, onSkip: { _ in })
        let session = try XCTUnwrap(window.contentView as? NSHostingView<SetupView>).rootView.session
        XCTAssertFalse(session.status.namesHidden)
        status.namesHidden = true
        SetupView.refreshStatus(in: window)
        XCTAssertTrue(session.status.namesHidden)
        window.close()
    }
}
#endif
