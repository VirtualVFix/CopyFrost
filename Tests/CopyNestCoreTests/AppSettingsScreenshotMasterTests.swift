// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyNestCore

final class AppSettingsScreenshotMasterTests: XCTestCase {
    func testEverySourceCombinationSurvivesPausingAndResumingMedia() {
        for mask in 0..<32 {
            var original = AppSettings.default
            original.captureClipboardImages = mask & 1 != 0
            original.captureVideo = mask & 2 != 0
            original.captureAudio = mask & 4 != 0
            original.screenshotAutoCaptureEnabled = mask & 8 != 0
            original.watchFolderVideos = mask & 16 != 0
            let paused = original.togglingScreenshotMaster()
            var expected = original
            if original.captureClipboardMedia || original.captureAudio {
                expected.captureMediaEnabled = false
            }
            XCTAssertEqual(paused, expected)
            XCTAssertEqual(paused.togglingScreenshotMaster(), original)
        }
    }

    func testMasterDoesNotEnableAnyUnchosenSources() {
        var settings = AppSettings.default
        settings.captureAudio = false
        settings.captureClipboardMedia = false
        settings.watchMediaFolders = false
        XCTAssertEqual(settings.togglingScreenshotMaster(), settings)
        settings.captureMediaEnabled = false
        XCTAssertEqual(settings.togglingScreenshotMaster(), settings)
    }

    func testMediaMasterIsAnAdmissionBoundaryIndependentOfDelivery() {
        let previous = AppSettings.default
        let paused = previous.togglingScreenshotMaster()
        XCTAssertTrue(paused.changesCapturePolicy(from: previous))
        XCTAssertTrue(previous.changesCapturePolicy(from: paused))
        XCTAssertFalse(paused.weakensProtection(from: previous))
        XCTAssertEqual(paused.autoPasteEnabled, previous.autoPasteEnabled)
    }
}
