// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class PresentationPreferencesTests: XCTestCase {
    func testSaveToFileRemainsReservedAndMigrationPreservesOtherBindings() throws {
        var settings = AppSettings.default
        settings.shortcuts.bindings[.find] = .init(key: "y", modifiers: .command)
        settings.shortcuts.bindings[.remove] = .init(key: "s", modifiers: [.shift, .command])
        XCTAssertNotNil(settings.shortcuts.issue(for: .remove))
        let restored = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(restored.shortcuts[.remove], LocalCommand.remove.standard)
        XCTAssertEqual(restored.shortcuts[.find], settings.shortcuts[.find])
        XCTAssertTrue(restored.shortcuts.isValid)
        settings.shortcuts.bindings[.reveal] = LocalCommand.remove.standard
        let reserved = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(reserved.shortcuts[.reveal], LocalCommand.remove.standard)
        XCTAssertEqual(reserved.shortcuts[.find], settings.shortcuts[.find])
        XCTAssertTrue(reserved.shortcuts.isValid)
    }

    func testReservedSaveMigrationSearchesBeyondOccupiedPinAlternatives() throws {
        var old = AppSettings.default
        let reserved: [LocalCommand: ShortcutModifiers] = [
            .find: .command, .plain: .control, .actions: .option,
            .remove: [.option, .control], .repeatTransform: [.shift, .command]
        ]
        for (command, modifiers) in reserved {
            old.shortcuts.bindings[command] = .init(key: "p", modifiers: modifiers)
        }
        old.shortcuts.bindings[.pin] = .init(key: "s", modifiers: [.shift, .command])
        let updated = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(old))
        XCTAssertTrue(updated.shortcuts.isValid)
        for command in reserved.keys { XCTAssertEqual(updated.shortcuts[command], old.shortcuts[command]) }
        XCTAssertFalse(updated.shortcuts.matches(.pin, key: "s", modifiers: [.shift, .command]))
    }

    func testFreshPreferencesAndRoundTrip() throws {
        var settings = AppSettings.default
        XCTAssertEqual(settings.recordingMode, .exclude)
        XCTAssertFalse(settings.lockOnScreenLock)
        XCTAssertFalse(settings.promoteAfterPaste)
        XCTAssertFalse(settings.menuPasteOnSelect)
        XCTAssertFalse(settings.peekOnClick)
        XCTAssertTrue(settings.quickStripShowsIcons)
        XCTAssertEqual(settings.quickStripRows, 1)
        XCTAssertTrue(settings.showImageThumbnails)
        XCTAssertTrue(settings.renderMarkdown)
        XCTAssertEqual(settings.credentialRevealPolicy, .onceUntilLock)
        XCTAssertEqual(settings.proxyPolicy.thresholdBytes, 10_000_000)
        XCTAssertTrue(settings.proxyPolicy.largeFilesEnabled)
        XCTAssertEqual(settings.proxyPolicy.mediaTypes, [.image, .video, .music])
        XCTAssertFalse(settings.proxyPolicy.removeOnDelete)
        XCTAssertFalse(settings.proxyPolicy.removeOnBin)
        settings.recordingMode = .manualMask
        settings.proxyPolicy.mediaTypes = [.music, .video]
        settings.quickStripRows = 4
        settings.showImageThumbnails = false
        settings.credentialRevealPolicy = .everyTime
        settings.categoryTTLs[.data] = .months(1)
        let encoded = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: encoded), settings)
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).lowercased().contains("telemetry"))
    }

    func testOldRecordingSettingAndNewOverridesAreIndependent() throws {
        var s = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"maskWhileRecording":true}"#.utf8))
        var state = RecordingPresentation()
        XCTAssertEqual(s.recordingMode, .excludeAndMask)
        XCTAssertFalse(state.isMasked(s))
        state.recordDetection(true)
        XCTAssertTrue(state.isMasked(s))
        state.toggle(&s)
        XCTAssertFalse(state.isMasked(s))
        state.recordDetection(true)
        XCTAssertFalse(state.isMasked(s))
        state.recordDetection(false)
        state.recordDetection(true)
        XCTAssertTrue(state.isMasked(s))
        s.recordingMode = .manualMask
        XCTAssertFalse(s.recordingMode.requestsExclusion)
        state.recordDetection(false)
        XCTAssertTrue(state.isMasked(s))
        state.toggle(&s)
        XCTAssertFalse(state.isMasked(s))
        state.recordDetection(true)
        XCTAssertFalse(state.isMasked(s))
        s.recordingMode = .exclude
        state.toggle(&s)
        XCTAssertTrue(s.recordingMode.requestsExclusion)
        XCTAssertFalse(s.recordingMode.supportsMasking)
        XCTAssertFalse(state.isMasked(s))
    }

    func testCustomMonthsAreCalendarDurations() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let january = try XCTUnwrap(calendar.date(from: DateComponents(year: 2028, month: 1, day: 31)))
        let february = try XCTUnwrap(calendar.date(from: DateComponents(year: 2028, month: 2, day: 29)))
        XCTAssertEqual(TTLOption.months(1).expiration(from: january, calendar: calendar), february)
        XCTAssertEqual(TTLOption.weeks(3).ttl(), 21 * 86400)
        XCTAssertTrue(TTLOption.months(12).isValid)
        XCTAssertFalse(TTLOption.months(0).isValid)
        XCTAssertFalse(TTLOption.weeks(Int.max).isValid)
        XCTAssertNil(TTLOption.forever.expiration(from: january))
    }

    func testShortcutValidationAndNumberedKeys() {
        var config = ShortcutPreferences()
        XCTAssertTrue(config.isValid)
        XCTAssertTrue(config.matches(.numbered, key: "9", modifiers: .command))
        XCTAssertFalse(config.matches(.numbered, key: "0", modifiers: .command))
        XCTAssertTrue(config.matches(.numberedPlain, key: "1", modifiers: [.command, .option]))
        XCTAssertFalse(config.matches(.numbered, key: "2", modifiers: []))
        XCTAssertTrue(config.matches(.find, key: "F", modifiers: .command))
        config.bindings[.find] = .init(key: "p", modifiers: .command)
        XCTAssertFalse(config.isValid)
        config.bindings[.find] = .init(key: "1", modifiers: .command)
        XCTAssertFalse(config.isValid)
        config.bindings[.find] = .init(key: "w", modifiers: .command)
        XCTAssertFalse(config.isValid)
        config.bindings[.find] = .init(key: "k", modifiers: [])
        XCTAssertFalse(config.isValid)
        config.bindings[.find] = .init(key: "k", modifiers: [.control, .option])
        XCTAssertTrue(config.isValid)
        XCTAssertTrue(config.matches(.find, key: "k", modifiers: [.control, .option]))
        XCTAssertFalse(config.matches(.find, key: "f", modifiers: .command))
    }

    func testChangesAreScopedAndCorruptionIsIsolated() throws {
        var settings = AppSettings.default
        settings.proxyPolicy.removeOnDelete = true
        XCTAssertTrue(settings.changesCapturePolicy(from: .default))
        settings = .default
        settings.captureAudio = false
        XCTAssertTrue(settings.changesCapturePolicy(from: .default))
        let invalid = Data(#"{"quickStripRows":9,"maxItems":423,"proxyPolicy":{"thresholdBytes":-1},"shortcuts":[]}"#.utf8)
        let loaded = try JSONDecoder().decode(AppSettings.self, from: invalid)
        XCTAssertEqual(loaded.maxItems, 423)
        XCTAssertEqual(loaded.quickStripRows, 1)
        XCTAssertEqual(loaded.proxyPolicy, ProxyPolicy())
        XCTAssertTrue(loaded.shortcuts.isValid)
    }
}
