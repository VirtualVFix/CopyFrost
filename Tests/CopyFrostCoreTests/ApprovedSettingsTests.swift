// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class ApprovedSettingsTests: XCTestCase {
    func testFreshDefaultsAndIndependentMenuLimit() throws {
        let fresh = AppSettings.default
        XCTAssertEqual(fresh.menuRecentItemCount, 5)
        XCTAssertTrue(fresh.requireTouchIDForCredentials)
        XCTAssertFalse(fresh.screenshotAutoCaptureEnabled)
        XCTAssertEqual(fresh.maxItems, 25)
        XCTAssertEqual(fresh.idleLockSeconds, 0)
        XCTAssertEqual(fresh.categoryTTLs[.credential]?.ttl(), 600)
        XCTAssertFalse(fresh.maskWhileRecording)
        XCTAssertEqual(AppSettings.maxItemsRange, 5...5_000)
        XCTAssertEqual(AppSettings.historySliderRange, 10...512)
        XCTAssertEqual(AppSettings.maxItemsStep, 1)
        XCTAssertEqual(AppSettings.menuRecentItemRange, 0...15)
    }

    func testNumericRangeAndClampingDoNotRewriteExistingHistoryChoices() throws {
        for value in [5, 9, 10, 15, 25, 256, 257, 2048, 5000] {
            let json = #"{"maxItems":\#(value),"menuRecentItemCount":25,"idleLockSeconds":300,"maskWhileRecording":true}"#
            let saved = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
            XCTAssertEqual(saved.maxItems, value)
            XCTAssertEqual(saved.menuRecentItemCount, 15)
            XCTAssertEqual(saved.idleLockSeconds, 300)
            XCTAssertTrue(saved.maskWhileRecording)
            XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(saved)), saved)
        }
    }

    func testFreshInstallDiffersFromDefaultOnlyByTheTailMaskAndTheLoginItem() throws {
        var expected = AppSettings.default
        expected.secretMaskStyle = .showTail
        expected.launchAtLogin = true
        XCTAssertEqual(AppSettings.fresh, expected)
        XCTAssertEqual(AppSettings.default.secretMaskStyle, .hideAll)
        XCTAssertFalse(AppSettings.default.launchAtLogin)
        for json in ["{}", #"{"secretMaskStyle":"unknown","launchAtLogin":"unknown"}"#] {
            let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
            XCTAssertEqual(decoded.secretMaskStyle, .hideAll, json)
            XCTAssertFalse(decoded.launchAtLogin, json)
        }
    }

    func testResetToFreshWeakensOnlyWhenTheSavedMaskShowsLess() {
        for (style, weakens) in [(SecretMaskStyle.hideAll, true), (.showHead, true), (.showEnds, true),
                                 (.showTail, false)] {
            var old = AppSettings.fresh
            old.secretMaskStyle = style
            XCTAssertEqual(AppSettings.fresh.secretMaskStyle, .showTail)
            XCTAssertEqual(AppSettings.fresh.weakensProtection(from: old), weakens, style.rawValue)
        }
    }

    func testResetWhileSetupIsWaitingKeepsItPending() {
        for state in [CopyFrostSetupState.pending, .skipped, .finished] {
            var previous = AppSettings.fresh
            previous.setupState = state
            let result = AppSettings.reset(from: previous, awaitingSetup: true, limitRemovesRecords: false)
            XCTAssertEqual(result.setupState, .pending, state.rawValue)
        }
    }

    func testResetAfterSetupNeverReturnsToPending() {
        for state in [CopyFrostSetupState.skipped, .finished] {
            var previous = AppSettings.fresh
            previous.setupState = state
            let result = AppSettings.reset(from: previous, awaitingSetup: false, limitRemovesRecords: false)
            XCTAssertEqual(result.setupState, .finished, state.rawValue)
        }
    }

    func testAStoredIgnoreListStaysAsItIsWhenTheDefaultGrows() throws {
        var stored = AppSettings.fresh
        stored.deniedBundleIDs = [
            "com.1password.1password", "com.agilebits.onepassword7", "com.agilebits.onepassword-osx-helper",
            "com.bitwarden.desktop", "com.dashlane.dashlanephonefinal", "org.keepassxc.keepassxc",
            "com.apple.Passwords"
        ]
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(stored))
        XCTAssertEqual(decoded.deniedBundleIDs, stored.deniedBundleIDs)

        let added: Set = ["com.apple.keychainaccess", "com.lastpass.lastpassmacdesktop", "com.lastpass.LastPass"]
        let reset = AppSettings.reset(from: decoded, awaitingSetup: false, limitRemovesRecords: false)
        XCTAssertEqual(reset.deniedBundleIDs, stored.deniedBundleIDs.union(added))
    }

    func testResetKeepsOnlyTheLoginItemAndRestoresEveryOtherSetting() {
        var previous = AppSettings.fresh
        previous.maxItems = 200
        previous.deniedBundleIDs = ["com.example.synthetic"]
        previous.watchedFolders = [WatchedFolder(displayName: "Synthetic", bookmarkData: Data([1]))]
        previous.watchedVideoFolders = previous.watchedFolders
        previous.screenshotAutoCaptureEnabled = true
        previous.recordingMode = .manualMask
        previous.secretMaskStyle = .hideAll
        previous.requireTouchIDForCredentials = false
        for launchAtLogin in [true, false] {
            previous.launchAtLogin = launchAtLogin
            var expected = AppSettings.fresh
            expected.launchAtLogin = launchAtLogin
            XCTAssertEqual(AppSettings.reset(from: previous, awaitingSetup: false, limitRemovesRecords: false),
                           expected)
        }
    }

    func testResetKeepsTheOldHistoryLimitOnlyWhenTheDefaultWouldRemoveRecords() {
        var previous = AppSettings.fresh
        previous.maxItems = 200
        XCTAssertEqual(AppSettings.reset(from: previous, awaitingSetup: false, limitRemovesRecords: true).maxItems, 200)
        XCTAssertEqual(AppSettings.reset(from: previous, awaitingSetup: false, limitRemovesRecords: false).maxItems, 25)
    }

    func testStripClickChoicesDefaultExcludeEachOtherAndRoundTrip() throws {
        XCTAssertTrue(AppSettings.default.stripPasteOnClick)
        XCTAssertFalse(AppSettings.default.stripAutomaticPeek)
        let missing = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertTrue(missing.stripPasteOnClick)
        XCTAssertFalse(missing.stripAutomaticPeek)

        var settings = AppSettings.default
        settings.stripAutomaticPeek = true
        XCTAssertTrue(settings.stripAutomaticPeek)
        XCTAssertFalse(settings.stripPasteOnClick)
        settings.stripPasteOnClick = true
        XCTAssertTrue(settings.stripPasteOnClick)
        XCTAssertFalse(settings.stripAutomaticPeek)
        settings.stripAutomaticPeek = false
        XCTAssertTrue(settings.stripPasteOnClick)
        settings.stripPasteOnClick = false
        XCTAssertFalse(settings.stripAutomaticPeek)
        let neither = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertFalse(neither.stripPasteOnClick)
        XCTAssertFalse(neither.stripAutomaticPeek)

        for json in [#"{"stripAutomaticPeek":true}"#, #"{"stripAutomaticPeek":true,"stripPasteOnClick":true}"#] {
            let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
            XCTAssertTrue(decoded.stripAutomaticPeek, json)
            XCTAssertFalse(decoded.stripPasteOnClick, json)
        }
    }

    func testUnreadableStripChoicesFallBackToOffAndAreReported() throws {
        for key in ["stripPasteOnClick", "stripAutomaticPeek"] {
            let decoder = JSONDecoder()
            let box = SettingsFallbackBox()
            decoder.userInfo[SettingsCodingUserInfo.fallbackReportKey] = box
            let decoded = try decoder.decode(AppSettings.self, from: Data("{\"\(key)\":\"bad\"}".utf8))
            XCTAssertEqual(box.fields, [key])
            XCTAssertFalse(key == "stripPasteOnClick" ? decoded.stripPasteOnClick : decoded.stripAutomaticPeek, key)
        }
    }

    func testStripClickChangesLogOneLineAndLeaveOtherClickChoicesAlone() {
        var peek = AppSettings.default
        peek.stripAutomaticPeek = true
        var selects = AppSettings.default
        selects.stripPasteOnClick = false
        for (new, old, line) in [(peek, AppSettings.default, "click opens Peek"),
                                 (selects, AppSettings.default, "click selects"),
                                 (AppSettings.default, peek, "click pastes"),
                                 (AppSettings.default, selects, "click pastes")] {
            XCTAssertEqual(new.changeMessages(since: old), ["Setting changed: Quick strip " + line])
            XCTAssertEqual(new.pasteOnSelect, old.pasteOnSelect)
            XCTAssertEqual(new.menuPasteOnSelect, old.menuPasteOnSelect)
            XCTAssertEqual(new.peekOnClick, old.peekOnClick)
            XCTAssertFalse(new.changesCapturePolicy(from: old))
        }
    }

    func testVisiblePopoverNeverFetchesMoreThanFifteen() {
        for (requested, expected) in [(0, 0), (5, 5), (15, 15), (16, 15), (5000, 15)] {
            XCTAssertEqual(PopoverLockPolicy.recentFetchLimit(isLocked: false, popoverVisible: true,
                                                             configured: requested), expected)
            XCTAssertEqual(PopoverLockPolicy.recentFetchLimit(isLocked: true, popoverVisible: true,
                                                             configured: requested), 0)
        }
    }
}
