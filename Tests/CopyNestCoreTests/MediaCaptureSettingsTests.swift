// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyNestCore

final class MediaCaptureSettingsTests: XCTestCase {
    func testStatusSwitchStopsImagesVideosAndFolderActivityTogether() {
        var before = AppSettings.default
        before.screenshotAutoCaptureEnabled = true
        let off = before.togglingScreenshotMaster()
        XCTAssertFalse(off.captureClipboardImages)
        XCTAssertFalse(off.captureVideo)
        XCTAssertFalse(off.screenshotAutoCaptureEnabled)
        XCTAssertEqual(before.captureAudio, off.captureAudio)
        let on = off.togglingScreenshotMaster()
        XCTAssertTrue(on.captureVideo && on.captureClipboardImages)
        XCTAssertFalse(on.screenshotAutoCaptureEnabled)
        XCTAssertEqual(before.watchedFolders, on.watchedFolders)
    }

    func testLegacyVideoOnlyFirstClickStopsCaptureWithoutEnablingImages() {
        var legacy = AppSettings.default
        legacy.captureClipboardImages = false
        XCTAssertTrue(legacy.captureVideo)
        let off = legacy.togglingScreenshotMaster()
        XCTAssertFalse(off.captureVideo)
        XCTAssertFalse(off.captureClipboardImages)
        XCTAssertFalse(off.screenshotAutoCaptureEnabled)
    }

    func testOffStateOnlyArmsClipboardSources() {
        var old = AppSettings.default
        old.captureClipboardImages = false
        old.captureVideo = false
        old.captureAudio = false
        let on = old.togglingScreenshotMaster()
        XCTAssertTrue(on.captureClipboardImages && on.captureVideo)
        XCTAssertFalse(on.captureAudio)
        XCTAssertFalse(on.screenshotAutoCaptureEnabled)
    }

    func testOlderMediaPreferencesDoNotBroadenOnDecodeOrSave() throws {
        for images in [false, true] {
            for videos in [false, true] {
                var old = AppSettings.default
                old.captureClipboardImages = images
                old.captureVideo = videos
                old.screenshotAutoCaptureEnabled = true
                var json = try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
                json.removeValue(forKey: "watchFolderVideos")
                let data = try JSONSerialization.data(withJSONObject: json)
                let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
                XCTAssertEqual(decoded.captureClipboardMedia, images || videos)
                XCTAssertEqual(decoded.captureClipboardImages, images)
                XCTAssertEqual(decoded.captureVideo, videos)
                XCTAssertTrue(decoded.watchMediaFolders)
                XCTAssertFalse(decoded.allowsWatchedVideos)
                XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(decoded)), decoded)
            }
        }
    }

    func testEditingEitherCombinedSwitchLeavesAllOtherSourcesAlone() throws {
        var settings = AppSettings.default
        settings.captureAudio = false
        let folders = settings.watchedFolders
        settings.captureClipboardMedia = false
        settings.watchMediaFolders = true
        XCTAssertTrue(settings.screenshotAutoCaptureEnabled && settings.allowsWatchedVideos)
        XCTAssertFalse(settings.captureVideo || settings.captureClipboardImages)
        settings.captureClipboardMedia = true
        XCTAssertTrue(settings.captureClipboardImages && settings.captureVideo)
        XCTAssertTrue(settings.allowsWatchedVideos)
        var legacy = settings
        legacy.watchFolderVideos = false
        XCTAssertTrue(settings.changesCapturePolicy(from: legacy))
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)), settings)
        settings.watchMediaFolders = false
        XCTAssertFalse(settings.screenshotAutoCaptureEnabled || settings.watchFolderVideos)
        XCTAssertEqual(folders, settings.watchedFolders)
        XCTAssertFalse(settings.captureAudio)
        XCTAssertTrue(settings.captureClipboardImages && settings.captureVideo)
    }

    func testMalformedFolderVideoOptInPreservesImageOnlyConsentAndReportsTheField() throws {
        let data = Data(#"{"screenshotAutoCaptureEnabled":true,"watchFolderVideos":"bad choice"}"#.utf8)
        let decoder = JSONDecoder()
        let box = SettingsFallbackBox()
        decoder.userInfo[SettingsCodingUserInfo.fallbackReportKey] = box
        let loaded = try decoder.decode(AppSettings.self, from: data)
        XCTAssertTrue(loaded.watchMediaFolders)
        XCTAssertFalse(loaded.allowsWatchedVideos)
        XCTAssertTrue(box.fields.contains("watchFolderVideos"))
        XCTAssertTrue(SettingsFallbackReport(fields: ["watchFolderVideos"]).hasSecurityRelevantFallback)
        XCTAssertFalse(loaded.changeMessages(since: .default).joined().contains("bad choice"))
    }

    func testContentPreferencesPersistAndInvalidValuesFallBackIndependently() throws {
        for family in ContentFont.allCases {
            for size in AppSettings.contentFontSizeRange {
                var edited = AppSettings.default
                edited.contentFont = family
                edited.contentFontSize = size
                XCTAssertFalse(edited.changesCapturePolicy(from: .default))
                XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(edited)), edited)
            }
        }
        let older = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(older.contentFont, .system)
        XCTAssertEqual(older.contentFontSize, 13)
        for size in [0, 10, 21, 100000] {
            let data = Data("{\"contentFont\":\"invalid\",\"contentFontSize\":\(size),\"maxItems\":106}".utf8)
            let recovered = try JSONDecoder().decode(AppSettings.self, from: data)
            XCTAssertEqual(recovered.contentFontSize, 13)
            XCTAssertEqual(recovered.contentFont, .system)
            XCTAssertEqual(recovered.maxItems, 106)
        }
    }
}
