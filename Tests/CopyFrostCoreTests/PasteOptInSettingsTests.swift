// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class PasteOptInSettingsTests: XCTestCase {
    private func withStore(_ body: (SettingsStore, UserDefaults) throws -> Void) rethrows {
        let suite = "CopyFrostTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(SettingsStore(defaults: defaults, key: "settings"), defaults)
    }

    func testANewInstallAndTheDefaultsOnlyCopy() {
        XCTAssertFalse(AppSettings.default.autoPasteEnabled)
        XCTAssertFalse(AppSettings.fresh.autoPasteEnabled)
        withStore { store, _ in XCTAssertFalse(store.load().autoPasteEnabled) }
    }

    func testResetTurnsPasteOffAgain() {
        var previous = AppSettings.fresh
        previous.autoPasteEnabled = true
        for awaiting in [true, false] {
            XCTAssertFalse(AppSettings.reset(from: previous, awaitingSetup: awaiting, limitRemovesRecords: false)
                .autoPasteEnabled)
        }
    }

    func testDamagedOrMissingValuesNeverTurnPasteOn() {
        for blob in ["{}", "not json", #"{"autoPasteEnabled":"yes"}"#, #"{"autoPasteEnabled":1}"#,
                     #"{"autoPasteEnabled":null}"#, #"{"maxItems":40}"#] {
            withStore { store, defaults in
                defaults.set(Data(blob.utf8), forKey: "settings")
                XCTAssertFalse(store.load().autoPasteEnabled, blob)
            }
        }
    }

    func testASavedOnSurvivesDecodeAndARoundTrip() throws {
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"autoPasteEnabled":true}"#.utf8))
        XCTAssertTrue(decoded.autoPasteEnabled)
        withStore { store, _ in
            var settings = AppSettings.fresh
            settings.autoPasteEnabled = true
            store.save(settings)
            XCTAssertTrue(store.load().autoPasteEnabled)
        }
    }

    func testPastingNeedsTheSwitchAndThePermission() {
        var settings = AppSettings.default
        for allowed in [false, true] { XCTAssertFalse(settings.pastes(allowed: allowed)) }
        settings.autoPasteEnabled = true
        XCTAssertFalse(settings.pastes(allowed: false))
        #if COPYFROST_AUTO_PASTE
        XCTAssertTrue(settings.pastes(allowed: true))
        #else
        XCTAssertFalse(settings.pastes(allowed: true))
        #endif
    }
}
