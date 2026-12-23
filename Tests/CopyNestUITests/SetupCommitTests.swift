// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
import CryptoKit
import XCTest
import CopyNestCore
@testable import CopyNestUI

@MainActor
private final class GuideReply {
    private var continuation: CheckedContinuation<Bool, Never>?
    var waiting: Bool { continuation != nil }

    func wait() async -> Bool {
        guard continuation == nil else {
            XCTFail("Duplicate request while waiting for the owner")
            return false
        }
        return await withCheckedContinuation { continuation = $0 }
    }

    func resolve(_ result: Bool) {
        let reply = continuation
        continuation = nil
        reply?.resume(returning: result)
    }
}

@MainActor
final class SetupCommitTests: XCTestCase {
    private let catalog = GuideFixture.catalog

    private func roundTrip(_ settings: AppSettings) throws -> AppSettings {
        try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
    }

    private func skippedSnapshot() throws -> SetupSnapshot {
        var settings = AppSettings.default
        settings.setupState = .skipped
        settings.menuIconPreset = .paws
        settings.activitySelections.selectedActivities = ["writing"]
        settings.activitySelections.filters = "custom"
        settings.activitySelections.customFilters = ["link", "code"]
        settings.activitySelections.transforms = "writing"
        settings.activitySelections.customTransforms = []
        return catalog.snapshot(try roundTrip(settings), captureEnabled: true)
    }

    func testSkippedRelaunchWithoutDraftKeepsConsentAndIndependentListsEvenWithStaleFirstRunFlag() throws {
        let current = try skippedSnapshot()
        XCTAssertTrue(current.captureEnabled)
        XCTAssertEqual(current.filters.ids, ["link", "code"])
        XCTAssertEqual(current.transforms.ids, [GuideFixture.trim, GuideFixture.quotes])
        // The original launch path treated every unfinished installation as a first run.
        for firstRun in [false, true] {
            var draft = SetupDraft(snapshot: current, catalog: catalog, firstRun: firstRun)
            XCTAssertNil(draft.skipped())
            XCTAssertEqual(draft.value, current)
            draft.visit(.review)
            let result = draft.finished(over: current, catalog: catalog)
            XCTAssertTrue(result.captureEnabled)
            XCTAssertEqual(result.appliedSettings.menuIconPreset, .paws)
            XCTAssertEqual(result.appliedSettings.setupState, .skipped)
            XCTAssertEqual(result.activities, ["writing"])
            XCTAssertEqual(result.filters, current.filters)
            XCTAssertEqual(result.transforms, current.transforms)
            XCTAssertEqual(result.appliedSettings.activitySelections, current.settings.activitySelections)
        }
    }

    func testOpeningAndCancellingSkippedSetupDoesNotSubmitOrSkipAgain() throws {
        let current = try skippedSnapshot()
        var cancellations = 0
        let window = SetupView.makeWindow(
            catalog: catalog, snapshot: { current }, firstRun: false, resume: nil,
            onFinish: { _ in XCTFail("Opening setup must not submit preferences"); return false },
            onSkip: { _ in XCTFail("A reopened guide must not overwrite the skipped state") },
            onCancel: { cancellations += 1 }
        )
        let session = try XCTUnwrap(window.contentView as? NSHostingView<SetupView>).rootView.session
        session.draft.visit(.layout)
        session.draft.value.settings.menuIconPreset = .clipboard
        XCTAssertEqual(cancellations, 0)
        window.close()
        XCTAssertEqual(cancellations, 1)
        XCTAssertEqual(current.settings.menuIconPreset, .paws)
    }

    func testSetupOwnerDoesNotEndPresentationBeforeAwaitingCommit() throws {
        // AppDelegate belongs to the executable and cannot be instantiated by the package UI tests.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Sources/CopyNestApp/AppDelegate+Setup.swift"),
                                encoding: .utf8)
        let start = try XCTUnwrap(source.range(of: "onFinish:")).upperBound
        let end = try XCTUnwrap(source[start...].range(of: "onSkip:")).lowerBound
        let callback = source[start..<end]
        let beforeDismissal = callback[..<(callback.range(of: "finishSetupPresentation()")?.lowerBound ?? end)]
        XCTAssertTrue(beforeDismissal.contains("await "),
                      "Setup must await the owner’s decision before releasing its editing window")
    }

    func testSetupPreservesReviewThroughAuthCancellationAndSettingsConflictThenAcceptsOneRetry() async throws {
        var saved = try skippedSnapshot()
        var draft = SetupDraft(snapshot: saved, catalog: catalog, firstRun: false)
        draft.value.layout = .strip
        draft.value.settings.menuIconPreset = .clipboard
        draft.visit(.review)
        let reply = GuideReply()
        var requests = 0
        var successes = 0
        let session = SetupSession(draft: draft, catalog: catalog, snapshot: { saved }, onFinish: { proposal in
            requests += 1
            let before = saved
            guard await reply.wait(), saved == before else { return false }
            saved = proposal
            return true
        }, onSuccess: { successes += 1 })

        for attempt in 1...3 {
            session.submit()
            let pending = try XCTUnwrap(session.commit.task)
            guard await reachedTestGate({ reply.waiting }) else { return }
            session.submit()
            XCTAssertEqual(requests, attempt)
            XCTAssertTrue(session.commit.pending)
            XCTAssertFalse(session.commit.rejected)
            XCTAssertEqual(successes, 0)
            if attempt == 2 { saved.settings.showUpdateNotesOnLaunch.toggle() }
            reply.resolve(attempt != 1)
            await pending.value
            XCTAssertFalse(session.commit.pending)
            if attempt < 3 {
                XCTAssertTrue(session.commit.rejected)
                XCTAssertEqual(session.draft.step, .review)
                XCTAssertEqual(session.draft.value.layout, .strip)
                XCTAssertEqual(session.draft.value.settings.menuIconPreset, .clipboard)
                XCTAssertEqual(saved.settings.menuIconPreset, .paws)
                XCTAssertEqual(saved.layout, .side)
                XCTAssertEqual(successes, 0)
                session.draft.visit(.layout)
                session.draft.value.settings.quickStripRows = 3
                session.draft.visit(.review)
            }
        }
        XCTAssertEqual(successes, 1)
        XCTAssertFalse(session.commit.rejected)
        XCTAssertEqual(saved.layout, .strip)
        XCTAssertEqual(saved.appliedSettings.menuIconPreset, .clipboard)
        XCTAssertEqual(saved.settings.quickStripRows, 3)
        XCTAssertNotEqual(saved.settings.showUpdateNotesOnLaunch, draft.baseline.settings.showUpdateNotesOnLaunch)
    }

    func testClosingOrOrderingOutSetupInvalidatesEvenAnUncooperativeOwner() async throws {
        for lock in [false, true] {
            let reply = GuideReply()
            var cancellations = 0
            let window = SetupView.makeWindow(
                catalog: catalog, snapshot: { GuideFixture.snapshot },
                onFinish: { _ in await reply.wait() },
                onSkip: { _ in XCTFail("No first-run reminder") }, onCancel: { cancellations += 1 }
            )
            let session = try XCTUnwrap(window.contentView as? NSHostingView<SetupView>).rootView.session
            session.draft.visit(.review)
            session.submit()
            let pending = try XCTUnwrap(session.commit.task)
            guard await reachedTestGate({ reply.waiting }) else { return }
            if lock { window.orderOut(nil) } else { window.close() }
            XCTAssertTrue(pending.isCancelled)
            XCTAssertEqual(cancellations, lock ? 0 : 1)
            reply.resolve(true)
            await pending.value
            XCTAssertFalse(session.commit.pending)
            XCTAssertFalse(session.commit.rejected)
            if lock { window.close() }
            XCTAssertEqual(cancellations, 1, "Late success must not consume the window’s cancellation handler")
        }
    }

    func testTourPreventsDoubleSubmitAndIgnoresSuccessAfterWindowCloseOrLock() async throws {
        for lock in [false, true] {
            let reply = GuideReply()
            var requests = 0
            let tour = WhatsNewTour(catalog: catalog, snapshot: { GuideFixture.snapshot }, onApply: { _ in
                requests += 1
                return await reply.wait()
            }, onSetup: { XCTFail("Navigation is disabled during Apply") })
            let window = WhatsNewView.makeWindow(currentVersion: nil, notes: .init(versions: [:]),
                                                 suppressAutoPopup: .constant(false), tour: tour)
            let host = try XCTUnwrap(window.contentView as? NSHostingView<WhatsNewView>)
            let session = try XCTUnwrap(host.rootView.tourSession)
            session.perform(.go(.save))
            session.draft.choose(SetupTextFormat.markdown.rawValue)
            session.perform(.apply)
            let pending = try XCTUnwrap(session.commit.task)
            guard await reachedTestGate({ reply.waiting }) else { return }
            session.perform(.apply)
            session.perform(.setup)
            session.perform(.next)
            XCTAssertEqual(requests, 1)
            XCTAssertEqual(session.draft.slide, .save)
            XCTAssertFalse(session.draft.applied)
            XCTAssertEqual(session.draft.current.textFormat, .match)
            if lock { WhatsNewTour.cancelPending(in: window) } else { window.close() }
            XCTAssertTrue(pending.isCancelled)
            reply.resolve(true)
            await pending.value
            XCTAssertFalse(session.draft.applied)
            XCTAssertFalse(session.commit.pending)
            XCTAssertFalse(session.commit.rejected)
            XCTAssertEqual(session.draft.current.textFormat, .match)
            if lock { window.close() }
        }
    }

    func testRejectedTourChangeRemainsEditableAndCanBeRetried() async {
        var saved = GuideFixture.snapshot
        var requests: [TourChange] = []
        let tour = WhatsNewTour(catalog: catalog, snapshot: { saved }, onApply: { change in
            requests.append(change)
            // Simulate cancellation on the first attempt. Only the retry reaches storage.
            guard requests.count == 2 else { return false }
            change.apply(to: &saved)
            return true
        }, onSetup: { XCTFail("Apply must not launch setup") })
        let session = TourSession(tour: tour, dismiss: { XCTFail("Apply must not dismiss the tour") })
        session.perform(.go(.save))
        session.draft.choose(SetupTextFormat.markdown.rawValue)
        XCTAssertTrue(requests.isEmpty)
        session.perform(.apply)
        await session.commit.task?.value
        XCTAssertEqual(requests, [.textFormat(.markdown)])
        XCTAssertEqual(saved.textFormat, .match)
        XCTAssertFalse(session.draft.applied, "A rejected request must not show Applied")
        XCTAssertTrue(session.commit.rejected)
        XCTAssertFalse(session.commit.pending)
        XCTAssertEqual(session.draft.current, saved)
        XCTAssertEqual(session.draft.preview.textFormat, .markdown)
        XCTAssertEqual(session.draft.slide, .save)
        session.draft.choose(SetupTextFormat.plain.rawValue)
        XCTAssertEqual(session.draft.preview.textFormat, .plain)
        session.draft.choose(SetupTextFormat.markdown.rawValue)
        session.perform(.apply)
        await session.commit.task?.value
        XCTAssertEqual(requests, [.textFormat(.markdown), .textFormat(.markdown)])
        XCTAssertEqual(saved.textFormat, .markdown)
        XCTAssertTrue(session.draft.applied)
        XCTAssertFalse(session.commit.rejected)
        XCTAssertEqual(session.draft.current, saved)
    }

    func testWizardAndTourSelectingPeekSurvivesPersistenceWithHistoryClickPasteOff() throws {
        var start = GuideFixture.snapshot
        start.settings.pasteOnSelect = true
        start.settings.menuPasteOnSelect = true
        var wizard = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        wizard.value.layout = .peek
        var tour = TourDraft(snapshot: start, catalog: catalog, slide: .layout)
        tour.choose(SetupLayout.peek.rawValue)
        XCTAssertEqual(tour.change, .layout(.peek))
        XCTAssertEqual(tour.current, start)
        for proposal in [wizard.finished(over: start, catalog: catalog), tour.preview] {
            XCTAssertFalse(proposal.settings.pasteOnSelect)
            XCTAssertTrue(proposal.settings.peekOnClick)
            let restored = try roundTrip(proposal.appliedSettings)
            XCTAssertEqual(SetupLayout(settings: restored), .peek)
            XCTAssertTrue(restored.peekOnClick)
            XCTAssertFalse(restored.previewPaneEnabled)
            XCTAssertFalse(restored.pasteOnSelect)
            XCTAssertTrue(restored.menuPasteOnSelect)
        }
    }

    func testEnablingClickPasteRemovesClickPeekBeforeSavingButSpaceStillPeeks() throws {
        var start = GuideFixture.snapshot
        start.layout = .peek
        XCTAssertTrue(start.settings.peekOnClick)
        var wizard = SetupDraft(snapshot: start, catalog: catalog, firstRun: false)
        wizard.value.settings.pasteOnSelect = true
        let proposal = wizard.finished(over: start, catalog: catalog)
        XCTAssertFalse(proposal.settings.peekOnClick)
        XCTAssertEqual(proposal.layout, .list)
        let restored = try roundTrip(proposal.appliedSettings)
        XCTAssertTrue(restored.pasteOnSelect)
        XCTAssertFalse(restored.peekOnClick)
        XCTAssertEqual(SetupLayout(settings: restored), .list)

        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
        let history = HistoryPanelViewModel(query: query, settings: restored)
        XCTAssertTrue(history.allowsPeek)
        XCTAssertEqual(PanelKeyCommand.resolve(key: 49, characters: " ", flags: [], mode: .full,
                                                editing: false, locked: false, preferences: restored.shortcuts,
                                                peekEnabled: history.allowsPeek), .peek)
    }

    func testPasteOnClickControlUpdatesLayoutImmediatelyWithoutChangingMenuDelivery() {
        var value = GuideFixture.snapshot
        value.settings.menuPasteOnSelect = true
        value.layout = .peek
        value.pasteOnClick = true
        XCTAssertEqual(value.layout, .list)
        XCTAssertFalse(value.settings.peekOnClick)
        XCTAssertTrue(value.settings.pasteOnSelect)
        value.layout = .peek
        XCTAssertFalse(value.pasteOnClick)
        XCTAssertTrue(value.settings.peekOnClick)
        XCTAssertTrue(value.settings.menuPasteOnSelect)
    }
}
#endif
