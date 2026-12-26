// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import os
import XCTest
@testable import CopyFrostCore

/// Drives the type the app uses for every lock, pause and end of setup. The fakes note each step.
@MainActor
final class CaptureTransitionsTests: XCTestCase {
    private enum Step: Equatable, Sendable {
        case invalidate, suspend, admit
        case clipboardPaused(Bool), clipboardStart
        case foldersPaused(Bool), foldersStart, foldersOn(Bool)
        case saved
    }

    private final class Steps: Sendable {
        private let log = OSAllocatedUnfairLock<[Step]>(initialState: [])
        func add(_ step: Step) { log.withLock { $0.append(step) } }
        func take() -> [Step] { log.withLock { steps in defer { steps = [] }; return steps } }
    }

    private struct Coordinator: CaptureAdmitting {
        let steps: Steps
        let live = OSAllocatedUnfairLock(initialState: UUID())
        func invalidatePendingCaptures() -> UUID {
            steps.add(.invalidate)
            return live.withLock { $0 = UUID(); return $0 }
        }
        func setSuspended(_ suspended: Bool, transition: UUID?) async -> Bool {
            guard live.withLock({ $0 == transition }) else { return false }
            steps.add(suspended ? .suspend : .admit)
            return true
        }
        func updateTransformConfig(_ config: TransformConfig) async {}
    }

    private struct Clipboard: ClipboardWatching {
        let steps: Steps
        func setPaused(_ paused: Bool) async { steps.add(.clipboardPaused(paused)) }
        func updateSettings(_ settings: AppSettings) async {}
        func start(tick: @escaping PasteboardPoller.Tick) async { steps.add(.clipboardStart) }
    }

    private struct Folders: FolderWatching {
        let steps: Steps
        func setPaused(_ paused: Bool) async { steps.add(.foldersPaused(paused)) }
        func updateSettings(_ settings: AppSettings) async { steps.add(.foldersOn(settings.watchesAnyFolders)) }
        func start() async { steps.add(.foldersStart) }
    }

    private let stopping: [Step] = [
        .invalidate, .suspend, .clipboardPaused(true), .foldersPaused(true), .foldersOn(false)
    ]
    /// Both paths stop first, so everything copied or saved before the change stays outside the new baseline.
    private let starting: [Step] = [
        .invalidate, .suspend, .clipboardPaused(true), .foldersPaused(true), .foldersOn(true), .foldersStart,
        .admit, .foldersPaused(false), .clipboardPaused(false), .clipboardStart
    ]

    private let steps = Steps()
    private var settings = AppSettings.default
    private var historyFull = false

    private func make(newInstall: Bool = false) throws -> (HistorySession, CaptureTransitions) {
        let suite = "CopyFrostTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: suite) }
        if !newInstall { defaults.set(true, forKey: HistorySession.consentKey) }
        let session = HistorySession(defaults: defaults)
        session.resolveLaunch(hasSavedSettings: !newInstall, historyExists: !newInstall)
        settings.captureMediaEnabled = true
        settings.screenshotAutoCaptureEnabled = true
        XCTAssertTrue(settings.watchesAnyFolders)
        let parts = CaptureTransitions.Parts(
            coordinator: Coordinator(steps: steps), clipboard: Clipboard(steps: steps),
            folders: Folders(steps: steps), tick: { _ in }
        )
        let transitions = CaptureTransitions(session: session, policy: { [unowned self] in
            .init(settings: settings, transforms: .empty, historyFull: historyFull)
        }, parts: { parts })
        return (session, transitions)
    }

    private func settle(_ transitions: CaptureTransitions) async -> [Step] {
        await transitions.current?.value
        return steps.take()
    }

    func testLockWithdrawsAdmissionAtOnceAndStopsBothPaths() async throws {
        let (session, transitions) = try make()
        transitions.lock()
        XCTAssertTrue(session.isLocked)
        let admission = steps.take()
        XCTAssertEqual(admission, [.invalidate], "A copy in progress must lose its permission before any await")
        let rest = await settle(transitions)
        XCTAssertEqual(admission + rest, stopping)
    }

    func testUnlockRenewsTheBaselineBeforeAdmittingCopies() async throws {
        let (session, transitions) = try make()
        transitions.lock()
        _ = await settle(transitions)
        transitions.unlock()
        XCTAssertTrue(session.canCapture)
        let resumed = await settle(transitions)
        XCTAssertEqual(resumed, starting)
    }

    func testPauseStopsBothPathsAndResumeRenewsTheBaseline() async throws {
        let (session, transitions) = try make()
        transitions.togglePause()
        XCTAssertTrue(session.paused)
        let paused = await settle(transitions)
        XCTAssertEqual(paused, stopping)
        transitions.togglePause()
        let resumed = await settle(transitions)
        XCTAssertEqual(resumed, starting)
    }

    func testSetupWaitKeepsBothPathsStoppedUntilFinishSavesTheSettings() async throws {
        let (session, transitions) = try make(newInstall: true)
        transitions.schedule(rebaseline: true)
        let waiting = await settle(transitions)
        XCTAssertEqual(waiting, stopping)
        let steps = steps
        transitions.completeSetup {
            XCTAssertFalse(session.awaitingSetup, "A crash while saving must not hide the wait")
            steps.add(.saved)
        }
        let finished = await settle(transitions)
        XCTAssertEqual(finished, [.saved] + starting)
        // A replayed guide saves its settings and leaves capture alone.
        transitions.completeSetup { steps.add(.saved) }
        let replayed = await settle(transitions)
        XCTAssertEqual(replayed, [.saved])
    }

    func testFinishingSetupKeepsAPauseAndALock() async throws {
        for locks in [true, false] {
            let (session, transitions) = try make(newInstall: true)
            if locks { transitions.lock() } else { transitions.togglePause() }
            _ = await settle(transitions)
            transitions.completeSetup {}
            XCTAssertFalse(session.canCapture)
            let finished = await settle(transitions)
            XCTAssertEqual(finished, stopping, "locks: \(locks)")
        }
    }

    func testALockThatFollowsAResumeWins() async throws {
        let (_, transitions) = try make()
        transitions.togglePause()
        transitions.togglePause()
        transitions.lock()
        let all = await settle(transitions)
        XCTAssertFalse(all.contains(.admit))
        XCTAssertFalse(all.contains(.clipboardStart))
        XCTAssertFalse(all.contains(.foldersOn(true)))
        XCTAssertEqual(all.last, .foldersOn(false))
    }

    func testAFullHistoryStopsBothPathsWithoutChangingTheSession() async throws {
        let (session, transitions) = try make()
        historyFull = true
        transitions.schedule(rebaseline: true)
        let full = await settle(transitions)
        XCTAssertEqual(full, stopping)
        XCTAssertTrue(session.canCapture)
    }
}
#endif
