// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyNestCore

@MainActor
final class HistorySessionTests: XCTestCase {
    private func withDefaults(_ body: (UserDefaults) -> Void) {
        let suite = "CopyNestTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        body(defaults)
    }

    func testCaptureRequiresConsentAndPanicSurvivesRestart() async {
        withDefaults { defaults in
            let session = HistorySession(defaults: defaults)
            XCTAssertFalse(session.canCapture)
            session.enableCapture()
            XCTAssertTrue(session.canCapture)
            let first = session.generation
            let valid = session.commitPermission()
            XCTAssertTrue(valid())
            session.lock()
            XCTAssertFalse(session.canCapture)
            XCTAssertFalse(session.permitsDelivery(first))
            XCTAssertFalse(valid())
            let restored = HistorySession(defaults: defaults)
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
            let session = HistorySession(defaults: defaults)
            session.enableCapture()
            let pending = session.generation
            session.togglePause()
            XCTAssertFalse(session.permitsDelivery(pending))
            XCTAssertTrue(session.permitsDelivery(session.generation))
            session.lock()
            let restored = HistorySession(defaults: defaults)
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
            let session = HistorySession(defaults: defaults)
            XCTAssertTrue(session.isLocked)
            XCTAssertFalse(session.captureEnabled)
            XCTAssertFalse(session.canCapture)
        }
    }
}
