// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

/// Launch at login is offered once, to a new install. These drive the session, the settings store
/// and the offer together, in the order `AppDelegate.bootstrap` uses them.
@MainActor
final class LoginItemOfferTests: XCTestCase {
    private static let settingsKey = "settings"

    /// What one launch leaves behind. `settings.launchAtLogin` is what the switch shows.
    @MainActor
    private struct Run {
        let session: HistorySession
        let offer: LoginItemOffer
        let store: SettingsStore
        var settings: AppSettings

        mutating func flip(to on: Bool) {
            settings.launchAtLogin = on
            store.save(settings)
        }

        mutating func reset() {
            settings = .reset(from: settings, awaitingSetup: session.awaitingSetup, limitRemovesRecords: false)
            store.save(settings)
        }

        /// Setup completes, the settings are saved, then the offer closes.
        /// Returns what macOS should get.
        func finish() -> Bool? { end(.finished) }

        func end(_ ending: LoginItemOffer.SetupEnding) -> Bool? {
            session.completeSetup()
            store.save(settings)
            return offer.end(ending, choice: settings.launchAtLogin)
        }
    }

    private func withDefaults(_ body: (UserDefaults) -> Void) {
        let suite = "CopyFrostTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        body(defaults)
    }

    /// `history` says the history file is already there, `loginItem` is what macOS holds.
    private func launch(_ defaults: UserDefaults, history: Bool = true, loginItem: Bool = false) -> Run {
        let store = SettingsStore(defaults: defaults, key: Self.settingsKey)
        var settings = store.load()
        let session = HistorySession(defaults: defaults)
        let state = session.resolveLaunch(hasSavedSettings: store.hasSavedSettings, historyExists: history)
        let firstLaunch = state == .awaitingSetup && !store.hasSavedSettings
        if firstLaunch { settings = .fresh }
        let offer = LoginItemOffer(defaults: defaults)
        offer.resolve(newInstall: session.isNewInstall, awaitingSetup: session.awaitingSetup,
                      hasSavedSettings: store.hasSavedSettings)
        if firstLaunch { store.save(settings) }
        settings.launchAtLogin = offer.shows(choice: settings.launchAtLogin, system: loginItem)
        return Run(session: session, offer: offer, store: store, settings: settings)
    }

    /// Settings as a version without the offer saved them.
    private func saveOlderSettings(_ defaults: UserDefaults, setupState: CopyFrostSetupState) {
        var settings = AppSettings.default
        settings.setupState = setupState
        SettingsStore(defaults: defaults, key: Self.settingsKey).save(settings)
    }

    private func assertNoOffer(_ run: Run, loginItem: Bool, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(run.offer.isOpen, file: file, line: line)
        XCTAssertEqual(run.settings.launchAtLogin, loginItem, "the switch follows macOS", file: file, line: line)
        XCTAssertNil(run.finish(), "the login item is left alone", file: file, line: line)
    }

    // MARK: - A new install

    func testNewInstallShowsTheSwitchOnAndAddsTheItemOnceAtFinish() {
        withDefaults { defaults in
            let run = launch(defaults, history: false, loginItem: false)
            // While the offer is open the app does not touch the login item.
            XCTAssertTrue(run.offer.isOpen)
            XCTAssertTrue(run.settings.launchAtLogin, "on, although macOS has no item yet")

            XCTAssertEqual(run.finish(), true)
            XCTAssertFalse(run.offer.isOpen)
            XCTAssertNil(run.finish(), "a second end adds nothing")
        }
    }

    func testAChoiceTurnedOffBeforeSetupEndsAddsNothing() {
        withDefaults { defaults in
            var run = launch(defaults, history: false)
            run.flip(to: false)

            XCTAssertEqual(run.finish(), false)
            XCTAssertNil(run.finish())
        }
    }

    func testSkipNeverAddsTheItemAndTheSwitchThenShowsMacOS() {
        for choice in [true, false] {
            withDefaults { defaults in
                var run = launch(defaults, history: false)
                run.flip(to: choice)

                XCTAssertNotEqual(run.end(.skipped), true)
                XCTAssertFalse(run.offer.isOpen)
                XCTAssertFalse(run.offer.shows(choice: choice, system: false), "off right after Skip")

                // Finishing the guide later is a normal settings change and not a second offer.
                assertNoOffer(launch(defaults), loginItem: false)
            }
        }
    }

    func testTheLastChoiceBeforeFinishCounts() {
        withDefaults { defaults in
            var run = launch(defaults, history: false)
            run.flip(to: false)
            run.flip(to: true)
            XCTAssertTrue(run.offer.isOpen)
            XCTAssertEqual(run.finish(), true)
        }
    }

    func testLaunchesBeforeSetupEndsKeepTheOfferAndTheSavedChoice() {
        for choice in [true, false] {
            withDefaults { defaults in
                var first = launch(defaults, history: false)
                first.flip(to: choice)

                for _ in 0..<3 {
                    let run = launch(defaults)
                    XCTAssertTrue(run.session.awaitingSetup)
                    XCTAssertTrue(run.offer.isOpen)
                    XCTAssertEqual(run.settings.launchAtLogin, choice)
                }
                XCTAssertEqual(launch(defaults).finish(), choice)
            }
        }
    }

    func testAfterSetupTheSwitchFollowsMacOS() {
        for choice in [true, false] {
            withDefaults { defaults in
                var first = launch(defaults, history: false)
                first.flip(to: choice)
                XCTAssertEqual(first.finish(), choice)

                // Removed in System Settings, then added there again.
                for loginItem in [false, true, false] {
                    assertNoOffer(launch(defaults, loginItem: loginItem), loginItem: loginItem)
                }
            }
        }
    }

    // MARK: - No offer

    func testAnUpdateThatFinishedSetupNeverGetsTheOffer() {
        for loginItem in [false, true] {
            withDefaults { defaults in
                defaults.set(true, forKey: HistorySession.consentKey)
                saveOlderSettings(defaults, setupState: .finished)

                assertNoOffer(launch(defaults, loginItem: loginItem), loginItem: loginItem)
                assertNoOffer(launch(defaults, loginItem: loginItem), loginItem: loginItem)
            }
        }
    }

    func testAnUpdateStillWaitingForSetupNeverGetsTheOffer() {
        for loginItem in [false, true] {
            withDefaults { defaults in
                defaults.set(true, forKey: HistorySession.setupKey)
                saveOlderSettings(defaults, setupState: .pending)

                let run = launch(defaults, loginItem: loginItem)

                XCTAssertTrue(run.session.awaitingSetup)
                assertNoOffer(run, loginItem: loginItem)
            }
        }
    }

    func testSettingsLostWhileSetupWaitsCloseTheOffer() {
        withDefaults { defaults in
            XCTAssertTrue(launch(defaults, history: false).offer.isOpen)
            defaults.removeObject(forKey: Self.settingsKey)

            let run = launch(defaults)

            XCTAssertTrue(run.session.awaitingSetup)
            XCTAssertFalse(run.session.isNewInstall)
            XCTAssertFalse(run.offer.isOpen)
            XCTAssertFalse(run.settings.launchAtLogin)
            // The next launch finds the settings saved again and still has no offer.
            assertNoOffer(launch(defaults), loginItem: false)
        }
    }

    func testUnreadableSettingsNeverAddTheItem() {
        for blob in ["not json", #"{"launchAtLogin":"yes"}"#] {
            withDefaults { defaults in
                _ = launch(defaults, history: false)
                defaults.set(Data(blob.utf8), forKey: Self.settingsKey)

                let run = launch(defaults)

                XCTAssertFalse(run.settings.launchAtLogin, blob)
                XCTAssertNotEqual(run.finish(), true, blob)
            }
        }
    }

    func testHistoryOrSettingsAlreadyThereOnTheFirstLaunchMeanNoOffer() {
        withDefaults { defaults in
            assertNoOffer(launch(defaults, history: true), loginItem: false)
        }
        withDefaults { defaults in
            saveOlderSettings(defaults, setupState: .pending)
            assertNoOffer(launch(defaults, history: false), loginItem: false)
        }
    }

    func testAnOfferValueThatIsNotABoolReadsAsClosed() {
        for value: Any in ["yes", "true", 2, Data([1])] {
            withDefaults { defaults in
                defaults.set(true, forKey: HistorySession.setupKey)
                saveOlderSettings(defaults, setupState: .pending)
                defaults.set(value, forKey: LoginItemOffer.key)

                assertNoOffer(launch(defaults), loginItem: false)
            }
        }
    }

    func testAnOfferLeftOpenAfterSetupEndedClosesWithoutAdding() {
        withDefaults { defaults in
            let first = launch(defaults, history: false)
            // Setup ended, and the app stopped before the offer closed.
            first.session.completeSetup()
            XCTAssertTrue(first.offer.isOpen)

            let run = launch(defaults)

            XCTAssertNil(defaults.object(forKey: LoginItemOffer.key))
            assertNoOffer(run, loginItem: false)
        }
    }

    // MARK: - Reset All Settings

    func testResetKeepsTheChoiceAndNeverOpensTheOffer() {
        for choice in [true, false] {
            withDefaults { defaults in
                var first = launch(defaults, history: false)
                first.flip(to: choice)
                first.reset()
                XCTAssertEqual(first.settings.launchAtLogin, choice)

                let waiting = launch(defaults)
                XCTAssertTrue(waiting.offer.isOpen)
                XCTAssertEqual(waiting.settings.launchAtLogin, choice)
                XCTAssertEqual(waiting.finish(), choice)

                var after = launch(defaults, loginItem: choice)
                after.reset()
                XCTAssertEqual(after.settings.launchAtLogin, choice)
                XCTAssertFalse(after.offer.isOpen)
                assertNoOffer(launch(defaults, loginItem: choice), loginItem: choice)
            }
        }
    }
}
