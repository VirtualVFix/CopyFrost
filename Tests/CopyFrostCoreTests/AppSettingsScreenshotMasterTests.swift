// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class AppSettingsScreenshotMasterTests: XCTestCase {
    func testEverySourceCombinationSurvivesPausingAndResumingMedia() {
        for mask in 0..<128 {
            var original = AppSettings.default
            original.captureClipboardImages = mask & 1 != 0
            original.captureVideo = mask & 2 != 0
            original.captureAudio = mask & 4 != 0
            original.screenshotAutoCaptureEnabled = mask & 8 != 0
            original.watchFolderVideos = mask & 16 != 0
            original.watchedFolders = mask & 32 != 0 ? [WatchedFolder(displayName: "Images", bookmarkData: nil)] : []
            original.watchedVideoFolders = mask & 64 != 0 ? [WatchedFolder(displayName: "Videos", bookmarkData: nil)] : []
            let paused = original.togglingScreenshotMaster()
            var expected = original
            let clipboard = mask & 7 != 0
            let imageFolders = mask & 8 != 0 && mask & 32 != 0
            let videoFolders = mask & 16 != 0 && mask & 64 != 0
            if clipboard || imageFolders || videoFolders {
                expected.captureMediaEnabled = false
            }
            XCTAssertEqual(paused, expected, "\(mask)")
            XCTAssertEqual(paused.togglingScreenshotMaster(), original, "\(mask)")
        }
    }

    func testMasterDoesNotEnableAnyUnchosenSources() {
        var settings = AppSettings.default
        settings.captureAudio = false
        settings.captureClipboardImages = false
        settings.captureVideo = false
        XCTAssertEqual(settings.togglingScreenshotMaster(), settings)
        settings.captureMediaEnabled = false
        XCTAssertEqual(settings.togglingScreenshotMaster(), settings)
        settings.screenshotAutoCaptureEnabled = true
        settings.watchFolderVideos = true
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
