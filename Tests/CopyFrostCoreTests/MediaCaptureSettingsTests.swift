// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class MediaCaptureSettingsTests: XCTestCase {
    func testStatusSwitchPausesSelectedSourcesWithoutRewritingThem() {
        var before = AppSettings.default
        before.screenshotAutoCaptureEnabled = true
        let off = before.togglingScreenshotMaster()
        XCTAssertFalse(off.captureMediaEnabled)
        XCTAssertEqual(before.captureClipboardImages, off.captureClipboardImages)
        XCTAssertEqual(before.captureVideo, off.captureVideo)
        XCTAssertEqual(before.screenshotAutoCaptureEnabled, off.screenshotAutoCaptureEnabled)
        XCTAssertEqual(before.captureAudio, off.captureAudio)
        XCTAssertEqual(off.togglingScreenshotMaster(), before)
    }

    func testLegacyVideoOnlyFirstClickStopsCaptureWithoutEnablingImages() {
        var legacy = AppSettings.default
        legacy.captureClipboardImages = false
        XCTAssertTrue(legacy.captureVideo)
        let off = legacy.togglingScreenshotMaster()
        XCTAssertFalse(off.captureMediaEnabled)
        XCTAssertTrue(off.captureVideo)
        XCTAssertFalse(off.captureClipboardImages)
        XCTAssertFalse(off.screenshotAutoCaptureEnabled)
        XCTAssertEqual(off.togglingScreenshotMaster(), legacy)
    }

    func testChoosingNoMediaNeverGrantsCaptureImplicitly() {
        var old = AppSettings.default
        old.captureClipboardImages = false
        old.captureVideo = false
        old.captureAudio = false
        XCTAssertEqual(old.togglingScreenshotMaster(), old)
        old.screenshotAutoCaptureEnabled = true
        old.watchFolderVideos = true
        XCTAssertEqual(old.togglingScreenshotMaster(), old, "A folder switch with an empty list is not a source")
    }

    func testOlderMediaPreferencesDoNotBroadenOnDecodeOrSave() throws {
        for images in [false, true] {
            for videos in [false, true] {
                var old = AppSettings.default
                old.captureClipboardImages = images
                old.captureVideo = videos
                old.screenshotAutoCaptureEnabled = true
                old.watchedFolders = [self.images]
                var json = try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
                json.removeValue(forKey: "watchFolderVideos")
                json.removeValue(forKey: "watchedVideoFolders")
                let data = try JSONSerialization.data(withJSONObject: json)
                let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
                XCTAssertEqual(decoded.captureClipboardImages, images)
                XCTAssertEqual(decoded.captureVideo, videos)
                XCTAssertTrue(decoded.screenshotAutoCaptureEnabled)
                XCTAssertEqual(decoded.watchedFolders, [self.images])
                XCTAssertFalse(decoded.watchFolderVideos)
                XCTAssertEqual(decoded.watchedVideoFolders, [])
                XCTAssertFalse(decoded.allowsWatchedVideos)
                XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(decoded)), decoded)
            }
        }
    }

    func testNewInstallSavesCopiedMediaAndWatchesNoFolder() throws {
        for settings in [AppSettings.default, try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))] {
            XCTAssertTrue(settings.captureClipboardImages && settings.captureVideo && settings.captureAudio)
            XCTAssertFalse(settings.screenshotAutoCaptureEnabled || settings.watchFolderVideos)
            XCTAssertEqual(settings.watchedFolders, [])
            XCTAssertEqual(settings.watchedVideoFolders, [])
            XCTAssertFalse(settings.watchesAnyFolders)
            XCTAssertEqual(settings.mediaSources, [.images, .videos, .audio])
        }
    }

    func testChangingOneListOrSwitchLeavesTheOtherUntouched() {
        let images = self.images, videos = self.videos
        var base = AppSettings.default
        base.watchedFolders = [images]
        base.watchedVideoFolders = [videos]
        let extra = WatchedFolder(displayName: "Sample extra", bookmarkData: Data([7]))
        for imageOn in [false, true] {
            for videoOn in [false, true] {
                var before = base
                before.screenshotAutoCaptureEnabled = imageOn
                before.watchFolderVideos = videoOn
                let imageEdits: [(inout AppSettings) -> Void] = [
                    { $0.screenshotAutoCaptureEnabled.toggle() },
                    { $0.captureClipboardImages.toggle() },
                    { $0.watchedFolders = [] },
                    { $0.addWatchedFolder(extra, for: .images) },
                    { $0.removeWatchedFolder(id: images.id, from: .images) }
                ]
                for edit in imageEdits {
                    var after = before
                    edit(&after)
                    XCTAssertEqual(after.watchFolderVideos, videoOn)
                    XCTAssertEqual(after.watchedVideoFolders, [videos])
                    XCTAssertEqual(after.captureVideo, before.captureVideo)
                }
                let videoEdits: [(inout AppSettings) -> Void] = [
                    { $0.watchFolderVideos.toggle() },
                    { $0.captureVideo.toggle() },
                    { $0.watchedVideoFolders = [] },
                    { $0.addWatchedFolder(extra, for: .videos) },
                    { $0.removeWatchedFolder(id: videos.id, from: .videos) }
                ]
                for edit in videoEdits {
                    var after = before
                    edit(&after)
                    XCTAssertEqual(after.screenshotAutoCaptureEnabled, imageOn)
                    XCTAssertEqual(after.watchedFolders, [images])
                    XCTAssertEqual(after.captureClipboardImages, before.captureClipboardImages)
                }
            }
        }
    }

    func testAddingAFolderTurnsOnOnlyItsOwnSwitchAndKeepsOneEntryPerList() {
        for media in WatchedMedia.allCases {
            var settings = AppSettings.default
            settings.addWatchedFolder(images, for: media)
            settings.addWatchedFolder(images, for: media)
            XCTAssertEqual(settings.folders(for: media), [images])
            XCTAssertTrue(settings.watchesFolders(for: media))
            let other: WatchedMedia = media == .images ? .videos : .images
            XCTAssertEqual(settings.folders(for: other), [])
            XCTAssertFalse(settings.watchesFolders(for: other))
        }
    }

    func testAddingASharedFolderBringsBothEntriesToTheNewGrant() {
        var settings = AppSettings.default
        settings.addWatchedFolder(images, for: .images)
        let regranted = WatchedFolder(id: images.id, displayName: "Sample renamed", bookmarkData: Data([9]))
        settings.addWatchedFolder(regranted, for: .videos)
        XCTAssertEqual(settings.watchedFolders, [regranted])
        XCTAssertEqual(settings.watchedVideoFolders, [regranted])
    }

    func testRemovingAFolderLeavesTheOtherListItsBookmarkAndBothSwitches() {
        for media in WatchedMedia.allCases {
            var settings = AppSettings.default
            settings.addWatchedFolder(images, for: .images)
            settings.addWatchedFolder(images, for: .videos)
            settings.removeWatchedFolder(id: images.id, from: media)
            let other: WatchedMedia = media == .images ? .videos : .images
            XCTAssertEqual(settings.folders(for: media), [])
            XCTAssertEqual(settings.folders(for: other), [images])
            XCTAssertEqual(settings.folders(for: other).first?.bookmarkData, Data([1, 2, 3]))
            XCTAssertTrue(settings.screenshotAutoCaptureEnabled && settings.watchFolderVideos)
            XCTAssertEqual(settings.watchedFolder(id: images.id), images)
        }
    }

    func testANewGrantUpdatesASharedFolderInBothListsAndNothingElse() {
        var settings = AppSettings.default
        settings.watchedFolders = [images, videos]
        settings.watchedVideoFolders = [images]
        settings.grantFolderAccess(id: images.id, bookmark: Data([8, 8]), displayName: "Sample granted")
        let granted = WatchedFolder(id: images.id, displayName: "Sample granted", bookmarkData: Data([8, 8]))
        XCTAssertEqual(settings.watchedFolders, [granted, videos])
        XCTAssertEqual(settings.watchedVideoFolders, [granted])
        XCTAssertFalse(settings.screenshotAutoCaptureEnabled || settings.watchFolderVideos)
    }

    func testASharedFolderIsOpenedOnceAndOnlySwitchedOnListsOfferKinds() {
        var settings = AppSettings.default
        settings.watchedFolders = [images]
        settings.watchedVideoFolders = [images, videos]
        for imageOn in [false, true] {
            for videoOn in [false, true] {
                settings.screenshotAutoCaptureEnabled = imageOn
                settings.watchFolderVideos = videoOn
                var shared: Set<WatchedMedia> = []
                if imageOn { shared.insert(.images) }
                if videoOn { shared.insert(.videos) }
                XCTAssertEqual(settings.watchedMedia(in: images.id), shared)
                XCTAssertEqual(settings.watchedMedia(in: videos.id), videoOn ? [.videos] : [])
                let open = videoOn ? [images, videos] : (imageOn ? [images] : [])
                XCTAssertEqual(settings.activeWatchedFolders, open)
                XCTAssertEqual(settings.watchesAnyFolders, imageOn || videoOn)
            }
        }
    }

    func testTheWatcherCopyTurnsBothSwitchesOffWhenBlockedAndKeepsTheSavedChoices() {
        var settings = AppSettings.default
        settings.watchedFolders = [images]
        settings.watchedVideoFolders = [videos]
        for (imageOn, videoOn) in [(true, false), (false, true), (true, true)] {
            settings.screenshotAutoCaptureEnabled = imageOn
            settings.watchFolderVideos = videoOn
            settings.captureMediaEnabled = true
            XCTAssertTrue(settings.shouldWatchFolders(canCapture: true, historyFull: false, suspended: false))
            XCTAssertEqual(settings.forFolderWatcher(canCapture: true, historyFull: false, suspended: false), settings)
            var masterOff = settings
            masterOff.captureMediaEnabled = false
            let blocked: [(AppSettings, Bool, Bool, Bool)] = [
                (settings, false, false, false), (settings, true, true, false),
                (settings, true, false, true), (masterOff, true, false, false)
            ]
            for (saved, canCapture, full, suspended) in blocked {
                XCTAssertFalse(saved.shouldWatchFolders(canCapture: canCapture, historyFull: full, suspended: suspended))
                let copy = saved.forFolderWatcher(canCapture: canCapture, historyFull: full, suspended: suspended)
                XCTAssertFalse(copy.screenshotAutoCaptureEnabled || copy.watchFolderVideos)
                XCTAssertEqual(copy.watchedFolders, [images])
                XCTAssertEqual(copy.watchedVideoFolders, [videos])
                XCTAssertEqual(saved.screenshotAutoCaptureEnabled, imageOn)
                XCTAssertEqual(saved.watchFolderVideos, videoOn)
            }
        }
    }

    func testAFolderSourceIsNamedOnlyWhileItsSwitchIsOnAndItsListHasAFolder() {
        var settings = AppSettings.default
        settings.screenshotAutoCaptureEnabled = true
        settings.watchFolderVideos = true
        XCTAssertEqual(settings.mediaSources, [.images, .videos, .audio])
        settings.watchedFolders = [images]
        XCTAssertEqual(settings.mediaSources, [.images, .videos, .audio, .imageFolders])
        settings.watchedVideoFolders = [videos]
        XCTAssertEqual(settings.mediaSources, [.images, .videos, .audio, .imageFolders, .videoFolders])
        settings.screenshotAutoCaptureEnabled = false
        XCTAssertEqual(settings.mediaSources, [.images, .videos, .audio, .videoFolders])
        settings.watchFolderVideos = false
        XCTAssertEqual(settings.mediaSources, [.images, .videos, .audio])
    }

    func testAChangeOfEitherListOrSwitchIsACapturePolicyChange() {
        var base = AppSettings.default
        base.watchedFolders = [images]
        base.watchedVideoFolders = [videos]
        let edits: [(inout AppSettings) -> Void] = [
            { $0.screenshotAutoCaptureEnabled = true },
            { $0.watchFolderVideos = true },
            { $0.watchedFolders = [] },
            { $0.watchedVideoFolders = [] }
        ]
        for edit in edits {
            var changed = base
            edit(&changed)
            XCTAssertTrue(changed.changesCapturePolicy(from: base))
            XCTAssertTrue(base.changesCapturePolicy(from: changed))
        }
    }

    func testUnreadableFolderListsAreBothNamedAsSecurityRelevant() throws {
        let box = SettingsFallbackBox()
        let decoder = JSONDecoder()
        decoder.userInfo[SettingsCodingUserInfo.fallbackReportKey] = box
        let data = Data(#"{"watchedFolders":"bad","watchedVideoFolders":"bad"}"#.utf8)
        let loaded = try decoder.decode(AppSettings.self, from: data)
        XCTAssertEqual(loaded.watchedFolders, [])
        XCTAssertEqual(loaded.watchedVideoFolders, [])
        XCTAssertEqual(box.fields, ["watchedFolders", "watchedVideoFolders"])
        for field in ["watchedFolders", "watchedVideoFolders"] {
            XCTAssertTrue(SettingsFallbackReport(fields: [field]).hasSecurityRelevantFallback, field)
        }
    }

    func testMalformedFolderVideoOptInPreservesImageOnlyConsentAndReportsTheField() throws {
        let data = Data(#"{"screenshotAutoCaptureEnabled":true,"watchFolderVideos":"bad choice"}"#.utf8)
        let decoder = JSONDecoder()
        let box = SettingsFallbackBox()
        decoder.userInfo[SettingsCodingUserInfo.fallbackReportKey] = box
        let loaded = try decoder.decode(AppSettings.self, from: data)
        XCTAssertTrue(loaded.screenshotAutoCaptureEnabled)
        XCTAssertFalse(loaded.watchFolderVideos)
        XCTAssertFalse(loaded.allowsWatchedVideos)
        XCTAssertEqual(loaded.watchedVideoFolders, [])
        XCTAssertTrue(box.fields.contains("watchFolderVideos"))
        XCTAssertTrue(SettingsFallbackReport(fields: ["watchFolderVideos"]).hasSecurityRelevantFallback)
        XCTAssertFalse(loaded.changeMessages(since: .default).joined().contains("bad choice"))
    }

    private let images = WatchedFolder(displayName: "Sample images", bookmarkData: Data([1, 2, 3]))
    private let videos = WatchedFolder(displayName: "Sample videos", bookmarkData: Data([4, 5, 6]))

    private func blob(watching: Bool, includeVideos: Bool, videoList: Any? = nil,
                      box: SettingsFallbackBox? = nil) throws -> AppSettings {
        func object(_ folders: [WatchedFolder]) throws -> Any {
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(folders))
        }
        var json: [String: Any] = ["screenshotAutoCaptureEnabled": watching, "watchFolderVideos": includeVideos,
                                   "watchedFolders": try object([images])]
        if let videoList {
            json["watchedVideoFolders"] = try (videoList as? [WatchedFolder]).map(object) ?? videoList
        }
        let decoder = JSONDecoder()
        if let box { decoder.userInfo[SettingsCodingUserInfo.fallbackReportKey] = box }
        return try decoder.decode(AppSettings.self, from: JSONSerialization.data(withJSONObject: json))
    }

    func testOlderVideoFlagDecidesWhetherTheFolderListIsCopiedToVideos() throws {
        let both = try blob(watching: true, includeVideos: true)
        XCTAssertEqual(both.watchedVideoFolders, [images])
        XCTAssertEqual(both.watchedFolders, [images])
        XCTAssertTrue(both.watchFolderVideos)
        XCTAssertTrue(both.screenshotAutoCaptureEnabled)
        let imagesOnly = try blob(watching: true, includeVideos: false)
        XCTAssertEqual(imagesOnly.watchedFolders, [images])
        XCTAssertEqual(imagesOnly.watchedVideoFolders, [])
    }

    func testOlderBlobWithWatchingOffKeepsTheVideoListButDropsTheVideoFlag() throws {
        let paused = try blob(watching: false, includeVideos: true)
        XCTAssertEqual(paused.watchedVideoFolders, [images])
        XCTAssertEqual(paused.watchedFolders, [images])
        XCTAssertFalse(paused.watchFolderVideos)
        XCTAssertFalse(paused.screenshotAutoCaptureEnabled)
    }

    func testSavedVideoFolderListIsTakenAsItIs() throws {
        let saved = try blob(watching: true, includeVideos: true, videoList: [videos])
        XCTAssertEqual(saved.watchedVideoFolders, [videos])
        XCTAssertEqual(saved.watchedFolders, [images])
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(saved)), saved)
    }

    func testUnreadableVideoFolderListIsEmptyAndSecurityRelevant() throws {
        let box = SettingsFallbackBox()
        let loaded = try blob(watching: true, includeVideos: true, videoList: "bad", box: box)
        XCTAssertEqual(loaded.watchedVideoFolders, [])
        XCTAssertEqual(box.fields, ["watchedVideoFolders"])
        XCTAssertTrue(SettingsFallbackReport(fields: ["watchedVideoFolders"]).hasSecurityRelevantFallback)
    }

    func testTwoDifferentFolderListsAndSwitchesSurviveARoundTrip() throws {
        for imageOn in [false, true] {
            for videoOn in [false, true] {
                var settings = AppSettings.default
                settings.watchedFolders = [images]
                settings.watchedVideoFolders = [videos]
                settings.screenshotAutoCaptureEnabled = imageOn
                settings.watchFolderVideos = videoOn
                let loaded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
                XCTAssertEqual(loaded, settings)
                XCTAssertEqual(loaded.watchedFolders, [images])
                XCTAssertEqual(loaded.watchedVideoFolders, [videos])
                XCTAssertEqual(loaded.screenshotAutoCaptureEnabled, imageOn)
                XCTAssertEqual(loaded.watchFolderVideos, videoOn)
            }
        }
    }

    func testVideoFolderListChangeIsCapturePolicyAndLogsCountsOnly() throws {
        let old = try blob(watching: true, includeVideos: true, videoList: [WatchedFolder]())
        let new = try blob(watching: true, includeVideos: true, videoList: [videos])
        XCTAssertTrue(new.changesCapturePolicy(from: old))
        XCTAssertEqual(new.changeMessages(since: old), ["Setting changed: Watched video folders +1 -0"])

        var watching = AppSettings.default
        watching.watchFolderVideos = true
        var added = watching
        added.watchedFolders = [images]
        XCTAssertEqual(added.changeMessages(since: watching), ["Setting changed: Watched image folders +1 -0"])
        XCTAssertEqual(added.watchedVideoFolders, [])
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
