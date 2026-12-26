// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

@MainActor
final class HistorySessionTests: XCTestCase {
    private func withDefaults(_ body: (UserDefaults) -> Void) {
        let suite = "CopyFrostTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        body(defaults)
    }

    /// A session as the next launch would build it. `existing` stands for saved settings and a history file.
    private func launch(_ defaults: UserDefaults, existing: Bool = true) -> (HistorySession, HistorySession.Launch) {
        let session = HistorySession(defaults: defaults)
        return (session, session.resolveLaunch(hasSavedSettings: existing, historyExists: existing))
    }

    private func stored(_ defaults: UserDefaults, _ key: String) -> Bool? {
        defaults.object(forKey: key) as? Bool
    }

    // MARK: - One test per row of the launch table

    func testNewInstallWaitsForSetupAndSavesNothing() {
        withDefaults { defaults in
            let (session, state) = launch(defaults, existing: false)
            XCTAssertEqual(state, .awaitingSetup)
            XCTAssertTrue(session.awaitingSetup)
            XCTAssertFalse(session.paused)
            XCTAssertFalse(session.canCapture)
            // An older build reads a missing choice as off, so it saves nothing either.
            XCTAssertNil(defaults.object(forKey: HistorySession.consentKey))
            XCTAssertNil(defaults.object(forKey: HistorySession.pauseKey))
        }
    }

    func testStoredOnStaysOn() {
        withDefaults { defaults in
            defaults.set(true, forKey: HistorySession.consentKey)
            let (session, state) = launch(defaults)
            XCTAssertEqual(state, .saving)
            XCTAssertTrue(session.canCapture)
            XCTAssertNil(defaults.object(forKey: HistorySession.pauseKey))
            XCTAssertEqual(launch(defaults, existing: false).1, .saving)
        }
    }

    func testStoredOffBecomesPausedAndResumeIsTheWayBack() {
        withDefaults { defaults in
            defaults.set(false, forKey: HistorySession.consentKey)
            let (session, state) = launch(defaults)
            XCTAssertEqual(state, .paused)
            XCTAssertFalse(session.awaitingSetup)
            XCTAssertFalse(session.canCapture)
            // Stored as on and paused, so an older build opened later stays off as well.
            XCTAssertEqual(stored(defaults, HistorySession.consentKey), true)
            XCTAssertEqual(stored(defaults, HistorySession.pauseKey), true)
            XCTAssertEqual(launch(defaults).1, .paused)
            session.togglePause()
            XCTAssertTrue(session.canCapture)
            XCTAssertEqual(launch(defaults).1, .saving)
        }
    }

    func testMissingChoiceOnAnExistingInstallBecomesPaused() {
        for (settings, history) in [(true, false), (false, true), (true, true)] {
            withDefaults { defaults in
                let session = HistorySession(defaults: defaults)
                XCTAssertEqual(session.resolveLaunch(hasSavedSettings: settings, historyExists: history), .paused)
                XCTAssertFalse(session.awaitingSetup)
                XCTAssertFalse(session.canCapture)
                XCTAssertEqual(stored(defaults, HistorySession.pauseKey), true)
            }
        }
    }

    func testUnreadableChoiceBecomesPausedEvenWithNothingElseStored() {
        for existing in [true, false] {
            withDefaults { defaults in
                defaults.set("yes", forKey: HistorySession.consentKey)
                let (session, state) = launch(defaults, existing: existing)
                XCTAssertEqual(state, .paused)
                XCTAssertFalse(session.canCapture)
                XCTAssertEqual(stored(defaults, HistorySession.pauseKey), true)
            }
        }
        withDefaults { defaults in
            defaults.set("soon", forKey: HistorySession.setupKey)
            XCTAssertEqual(launch(defaults, existing: false).1, .paused)
            XCTAssertNil(defaults.object(forKey: HistorySession.setupKey))
        }
    }

    func testPausedStaysPausedAndAnUnreadablePauseIsAPause() {
        for saved: Any in [true, "paused"] {
            withDefaults { defaults in
                defaults.set(true, forKey: HistorySession.consentKey)
                defaults.set(saved, forKey: HistorySession.pauseKey)
                let (session, state) = launch(defaults)
                XCTAssertEqual(state, .paused)
                XCTAssertTrue(session.paused)
                XCTAssertFalse(session.canCapture)
                XCTAssertEqual(stored(defaults, HistorySession.pauseKey), true)
            }
        }
    }

    func testLockedStaysLockedAndLeavesLockAndPauseValuesAlone() {
        withDefaults { defaults in
            defaults.set(true, forKey: HistorySession.lockKey)
            defaults.set(true, forKey: HistorySession.consentKey)
            let (session, state) = launch(defaults)
            XCTAssertEqual(state, .saving)
            XCTAssertTrue(session.isLocked)
            XCTAssertFalse(session.canCapture)
            XCTAssertEqual(stored(defaults, HistorySession.lockKey), true)
            XCTAssertNil(defaults.object(forKey: HistorySession.pauseKey))
        }
        withDefaults { defaults in
            defaults.set(true, forKey: HistorySession.lockKey)
            defaults.set(false, forKey: HistorySession.consentKey)
            let (session, state) = launch(defaults)
            XCTAssertEqual(state, .paused)
            XCTAssertTrue(session.isLocked)
            XCTAssertEqual(stored(defaults, HistorySession.lockKey), true)
            session.didAuthenticate()
            XCTAssertTrue(session.paused)
            XCTAssertFalse(session.canCapture)
        }
    }

    func testConvertingAnOlderChoiceStoresThePauseBeforeTheChoice() {
        /// Records whether the pause was already stored when "on" was written.
        final class OrderedDefaults: UserDefaults, @unchecked Sendable {
            var pausedWhenTurnedOn: [Bool] = []
            override func set(_ value: Bool, forKey key: String) {
                if key == HistorySession.consentKey, value {
                    pausedWhenTurnedOn.append(bool(forKey: HistorySession.pauseKey))
                }
                super.set(value, forKey: key)
            }
        }
        for saved in [false, nil] as [Bool?] {
            let suite = "CopyFrostTests.\(UUID().uuidString)"
            let defaults = OrderedDefaults(suiteName: suite)!
            defer { defaults.removePersistentDomain(forName: suite) }
            if let saved { defaults.set(saved, forKey: HistorySession.consentKey) }
            XCTAssertEqual(launch(defaults).1, .paused)
            XCTAssertEqual(defaults.pausedWhenTurnedOn, [true], "A crash after \"on\" alone would start saving")
        }
    }

    func testOnlyTheVeryFirstLaunchIsANewInstall() {
        withDefaults { defaults in
            let (session, _) = launch(defaults, existing: false)
            XCTAssertTrue(session.isNewInstall)
            // A retry after a failed start in the same process.
            XCTAssertEqual(session.resolveLaunch(hasSavedSettings: false, historyExists: true), .awaitingSetup)
            XCTAssertFalse(session.isNewInstall)
            for _ in 0..<2 {
                let (next, state) = launch(defaults)
                XCTAssertEqual(state, .awaitingSetup)
                XCTAssertFalse(next.isNewInstall)
            }
            launch(defaults).0.completeSetup()
            XCTAssertFalse(launch(defaults).0.isNewInstall)
        }
    }

    func testAnUpdateIsNeverANewInstall() {
        // The stored choice and the setup marker of an earlier version.
        for (choice, marker) in [(true, nil), (false, nil), (nil, nil), (nil, true)] as [(Bool?, Bool?)] {
            withDefaults { defaults in
                if let choice { defaults.set(choice, forKey: HistorySession.consentKey) }
                if let marker { defaults.set(marker, forKey: HistorySession.setupKey) }
                XCTAssertFalse(launch(defaults).0.isNewInstall)
            }
        }
    }

    // MARK: - Setup, Reset, unlock and startup retries

    func testNothingIsSavedBeforeTheLaunchIsResolved() {
        withDefaults { defaults in
            defaults.set(true, forKey: HistorySession.consentKey)
            XCTAssertFalse(HistorySession(defaults: defaults).canCapture)
        }
    }

    func testFinishOrSkipStartsSavingOnANewInstallAndTheNextLaunchKeepsIt() {
        withDefaults { defaults in
            let (session, _) = launch(defaults, existing: false)
            let waiting = session.commitPermission()
            session.completeSetup()
            XCTAssertFalse(session.awaitingSetup)
            XCTAssertTrue(session.canCapture)
            XCTAssertFalse(waiting())
            XCTAssertNil(defaults.object(forKey: HistorySession.setupKey))
            let (next, state) = launch(defaults)
            XCTAssertEqual(state, .saving)
            XCTAssertTrue(next.canCapture)
        }
    }

    func testClosingSetupWithoutFinishOrSkipKeepsWaitingAcrossLaunches() {
        withDefaults { defaults in
            _ = launch(defaults, existing: false)
            // The first launch saved settings and created the history file.
            let (session, state) = launch(defaults)
            XCTAssertEqual(state, .awaitingSetup)
            XCTAssertFalse(session.canCapture)
            XCTAssertNil(defaults.object(forKey: HistorySession.consentKey))
            session.completeSetup()
            XCTAssertTrue(session.canCapture)
        }
    }

    func testFinishAndSkipNeverEndAPause() {
        let earlier: [Any?] = [false, nil, "invalid"]
        for saved in earlier {
            withDefaults { defaults in
                if let saved { defaults.set(saved, forKey: HistorySession.consentKey) }
                let (session, _) = launch(defaults)
                session.completeSetup()
                XCTAssertTrue(session.paused)
                XCTAssertFalse(session.canCapture)
                XCTAssertEqual(launch(defaults).1, .paused)
            }
        }
        withDefaults { defaults in
            let (session, _) = launch(defaults, existing: false)
            session.togglePause()
            session.completeSetup()
            XCTAssertTrue(session.paused)
            XCTAssertFalse(session.canCapture)
            XCTAssertEqual(launch(defaults).1, .paused)
        }
    }

    func testFinishWhileLockedKeepsTheLock() {
        withDefaults { defaults in
            let (session, _) = launch(defaults, existing: false)
            session.lock()
            session.completeSetup()
            XCTAssertTrue(session.isLocked)
            XCTAssertFalse(session.canCapture)
            XCTAssertEqual(stored(defaults, HistorySession.lockKey), true)
        }
    }

    func testResetNeitherEndsAPauseNorTheWaitForSetup() {
        withDefaults { defaults in
            defaults.set(false, forKey: HistorySession.consentKey)
            let (session, _) = launch(defaults)
            let settings = SettingsStore(defaults: defaults)
            settings.save(.fresh)
            XCTAssertTrue(session.paused)
            XCTAssertFalse(session.canCapture)
            let next = HistorySession(defaults: defaults)
            XCTAssertEqual(next.resolveLaunch(hasSavedSettings: settings.hasSavedSettings, historyExists: true), .paused)
        }
        withDefaults { defaults in
            let (session, _) = launch(defaults, existing: false)
            let settings = SettingsStore(defaults: defaults)
            settings.save(.fresh)
            XCTAssertTrue(session.awaitingSetup)
            let next = HistorySession(defaults: defaults)
            XCTAssertEqual(next.resolveLaunch(hasSavedSettings: settings.hasSavedSettings, historyExists: true),
                           .awaitingSetup)
            XCTAssertFalse(next.canCapture)
        }
    }

    func testUnlockNeverEndsAPauseOrTheWaitForSetup() {
        withDefaults { defaults in
            defaults.set(false, forKey: HistorySession.consentKey)
            let (session, _) = launch(defaults)
            session.lock()
            let (restored, state) = launch(defaults)
            XCTAssertEqual(state, .paused)
            restored.didAuthenticate()
            XCTAssertTrue(restored.paused)
            XCTAssertFalse(restored.canCapture)
        }
        withDefaults { defaults in
            let (session, _) = launch(defaults, existing: false)
            session.lock()
            session.didAuthenticate()
            XCTAssertTrue(session.awaitingSetup)
            XCTAssertFalse(session.canCapture)
        }
    }

    func testStartupRetryKeepsTheFirstAnswerAndAnUndecidedRetryLandsOnPaused() {
        // The first attempt decided "new install" and then failed after the history file appeared.
        withDefaults { defaults in
            let session = HistorySession(defaults: defaults)
            XCTAssertEqual(session.resolveLaunch(hasSavedSettings: false, historyExists: false), .awaitingSetup)
            XCTAssertEqual(session.resolveLaunch(hasSavedSettings: false, historyExists: true), .awaitingSetup)
            XCTAssertFalse(session.canCapture)
        }
        // A converted opt-out stays paused however often startup runs, and a Resume survives a retry.
        withDefaults { defaults in
            defaults.set(false, forKey: HistorySession.consentKey)
            let session = HistorySession(defaults: defaults)
            for _ in 0..<2 {
                XCTAssertEqual(session.resolveLaunch(hasSavedSettings: true, historyExists: true), .paused)
            }
            session.togglePause()
            XCTAssertEqual(session.resolveLaunch(hasSavedSettings: true, historyExists: true), .saving)
        }
        // A history file with no recorded answer cannot be told from an older install.
        withDefaults { defaults in
            let session = HistorySession(defaults: defaults)
            XCTAssertEqual(session.resolveLaunch(hasSavedSettings: false, historyExists: true), .paused)
            XCTAssertFalse(session.canCapture)
        }
    }

    func testSetupReminderStaysUnfinishedWhileANewInstallWaits() {
        withDefaults { defaults in
            let (session, _) = launch(defaults, existing: false)
            for state in [CopyFrostSetupState.pending, .skipped, .finished] {
                XCTAssertEqual(session.setupReminder(for: state), .unfinished)
            }
        }
    }

    func testSetupReminderFollowsTheSavedStateOnceSetupNoLongerGatesSaving() {
        for paused in [false, true] {
            withDefaults { defaults in
                defaults.set(true, forKey: HistorySession.consentKey)
                defaults.set(paused, forKey: HistorySession.pauseKey)
                let (session, state) = launch(defaults)
                XCTAssertEqual(state, paused ? .paused : .saving)
                XCTAssertEqual(session.setupReminder(for: .pending), .unfinished)
                XCTAssertEqual(session.setupReminder(for: .skipped), .skipped)
                XCTAssertNil(session.setupReminder(for: .finished))
            }
        }
    }

    func testPanicLockSurvivesRestartAndRevokesOlderPermits() async {
        withDefaults { defaults in
            defaults.set(true, forKey: HistorySession.consentKey)
            let (session, _) = launch(defaults)
            XCTAssertTrue(session.canCapture)
            let first = session.generation
            let valid = session.commitPermission()
            XCTAssertTrue(valid())
            session.lock()
            XCTAssertFalse(session.canCapture)
            XCTAssertFalse(session.permitsDelivery(first))
            XCTAssertFalse(valid())
            let (restored, _) = launch(defaults)
            XCTAssertTrue(restored.isLocked)
            XCTAssertFalse(restored.canCapture)
            let locked = restored.generation
            restored.didAuthenticate()
            XCTAssertTrue(restored.canCapture)
            XCTAssertFalse(restored.permitsDelivery(locked))
            XCTAssertTrue(restored.permitsDelivery(restored.generation))
            XCTAssertFalse(HistorySession(defaults: defaults).isLocked)
        }
    }

    func testUnlockRespectsPriorPauseAndFreshManualRestore() async {
        withDefaults { defaults in
            defaults.set(true, forKey: HistorySession.consentKey)
            let (session, _) = launch(defaults)
            let pending = session.generation
            session.togglePause()
            XCTAssertFalse(session.permitsDelivery(pending))
            XCTAssertTrue(session.permitsDelivery(session.generation))
            session.lock()
            let (restored, _) = launch(defaults)
            restored.didAuthenticate()
            XCTAssertTrue(restored.paused)
            XCTAssertFalse(restored.canCapture)
            restored.togglePause()
            XCTAssertTrue(restored.canCapture)
        }
    }

    func testCapturePolicyChangesRequireImmediateRevocationButViewSettingsDoNot() async {
        let old = AppSettings.default
        var denied = old
        denied.deniedBundleIDs.insert("com.example.excluded")
        var image = old
        image.captureClipboardImages = false
        var view = old
        view.previewPaneEnabled.toggle()
        XCTAssertTrue(denied.changesCapturePolicy(from: old))
        XCTAssertTrue(image.changesCapturePolicy(from: old))
        XCTAssertFalse(view.changesCapturePolicy(from: old))
    }

    func testWeakeningGatesNeedsFreshAuthorization() async {
        var old = AppSettings.default
        old.requireTouchIDOnOpen = true
        old.maskWhileRecording = true
        for property in [\AppSettings.requireTouchIDOnOpen, \.requireTouchIDForCredentials, \.maskWhileRecording] {
            var next = old
            next[keyPath: property] = false
            XCTAssertTrue(next.weakensProtection(from: old))
            XCTAssertFalse(old.weakensProtection(from: next))
        }
        var next = old
        next.secretMaskStyle = .showEnds
        XCTAssertTrue(next.weakensProtection(from: old))
        XCTAssertFalse(old.weakensProtection(from: next))
        next = old
        next.previewPaneEnabled.toggle()
        XCTAssertFalse(next.weakensProtection(from: old))
    }

    func testEveryScreenLockRevokesOlderSessionsAndRepeatedEventsAreNotIgnored() async {
        withDefaults { defaults in
            let session = HistorySession(defaults: defaults)
            let active = session.commitPermission()
            session.lock()
            let pending = session.generation
            session.lock()
            XCTAssertFalse(active())
            XCTAssertTrue(session.isLocked)
            XCTAssertNotEqual(session.generation, pending)
            XCTAssertFalse(session.permitsDelivery(pending))
        }
    }

    func testCorruptProtectionStateFailsClosed() async {
        withDefaults { defaults in
            defaults.set("invalid", forKey: HistorySession.lockKey)
            defaults.set("yes", forKey: HistorySession.consentKey)
            let (session, state) = launch(defaults)
            XCTAssertTrue(session.isLocked)
            XCTAssertEqual(state, .paused)
            XCTAssertFalse(session.canCapture)
            session.didAuthenticate()
            XCTAssertFalse(session.canCapture)
        }
    }
}
