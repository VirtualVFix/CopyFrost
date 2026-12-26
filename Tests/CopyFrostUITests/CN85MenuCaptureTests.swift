// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class CN85MenuCaptureTests: XCTestCase {
    private func proxy(pinned: Bool, digit: Int) -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: Date(), expiresAt: nil, pinned: pinned, redacted: false,
                   byteSize: 3, preview: "", labels: [], quickNumber: digit, revision: UUID(),
                   fileAvailability: .available)
    }

    func testMaskedMenuBlocksClickAndBothPasteShortcutsEvenAfterReveal() {
        let row = proxy(pinned: true, digit: 4)
        for (masked, revealed) in [(false, false), (true, false), (true, true)] {
            let model = MenuBarPopoverModel(recentClips: [row], isMaskedForRecording: masked,
                                            menuPasteOnSelect: true, selectedClipID: row.id,
                                            revealedClipID: revealed ? row.id : nil)
            XCTAssertEqual(model.isRevealed(row), revealed)
            var requests: [UUID] = []
            let content = MenuBarPopoverContent(model: model, onAction: { action in
                if case .pasteClip(let id) = action { requests.append(id) }
            })
            content.activateRow(row)
            XCTAssertEqual(requests, masked ? [] : [row.id])
            XCTAssertEqual(model.shortcutTarget(index: nil)?.id, masked ? nil : row.id)
            XCTAssertEqual(model.shortcutTarget(index: 3)?.id, masked ? nil : row.id)
        }
    }

    func testPinnedFirstKeepsDigitsAndChosenProxyActionsInMenuOrder() {
        let ordinary = proxy(pinned: false, digit: 1)
        let pinned = proxy(pinned: true, digit: 4)
        var choices = RowButtonPreferences.menu
        choices[.moveToSecrets] = false
        let model = MenuBarPopoverModel(recentClips: [ordinary, pinned], menuRowButtons: choices)
        XCTAssertEqual(model.visibleRows.map(\.id), [pinned.id, ordinary.id])
        XCTAssertEqual(model.visibleRows.compactMap(\.shortcutDigit), [4, 1])
        for row in model.visibleRows {
            var view = HistoryRowView(row: row, isSelected: false, isMasked: false, inlineActions: true,
                                      rowButtons: model.menuRowButtons, isMenu: true)
            XCTAssertEqual(view.visibleActions, [.location, .paste, .pin(pinned: row.pinned), .delete])
            view.rowButtons[.location] = false
            XCTAssertEqual(view.visibleActions, [.paste, .pin(pinned: row.pinned), .delete])
            view = HistoryRowView(row: row, isSelected: false, isMasked: true, inlineActions: true,
                                  rowButtons: model.menuRowButtons, isMenu: true)
            view.recordingMaskEnabled = true
            XCTAssertEqual(view.visibleActions, [.reveal(revealed: false), .paste, .pin(pinned: row.pinned), .more])
        }
    }

    func testMasterHasOneTitleAndSummarizesOnlyChosenSources() {
        let sources = MenuBarPopoverModel(captureClipboardImages: true, captureVideo: true,
                                          screenshotAutoCaptureEnabled: true, watchedFolderCount: 1)
        let empty = MenuBarPopoverModel(captureClipboardImages: false, captureVideo: false)
        XCTAssertEqual(sources.mediaCaptureLabel, "Capture media")
        XCTAssertEqual(empty.mediaCaptureLabel, "Capture media")
        XCTAssertEqual(sources.imageSettingsSummary, "Images · Videos · Image folders")
        XCTAssertEqual(empty.imageSettingsSummary, "Choose sources in Capture settings")
        XCTAssertTrue(sources.screenshotCaptureEnabled)
        XCTAssertFalse(empty.screenshotCaptureEnabled)
    }

    func testMediaSummaryNamesOnlySelectedClipboardKindsWithMasterOnAndOff() {
        let choices = [
            (true, true, true, "Images · Videos · Audio"),
            (true, true, false, "Images · Videos"),
            (true, false, true, "Images · Audio"),
            (false, true, true, "Videos · Audio"),
            (true, false, false, "Images"),
            (false, true, false, "Videos"),
            (false, false, true, "Audio")
        ]
        for enabled in [true, false] {
            for (images, video, audio, expected) in choices {
                let menu = MenuBarPopoverModel(captureClipboardImages: images, captureVideo: video,
                                               captureMediaEnabled: enabled, captureAudio: audio)
                XCTAssertEqual(menu.imageSettingsSummary, enabled ? expected : "Off · " + expected)
                XCTAssertEqual(menu.screenshotCaptureEnabled, enabled)
                let watching = MenuBarPopoverModel(isMaskedForRecording: true, paused: true,
                                                   captureClipboardImages: images, captureVideo: video,
                                                   watchFolderVideos: true, screenshotAutoCaptureEnabled: true,
                                                   captureMediaEnabled: enabled, captureAudio: audio)
                XCTAssertEqual(watching.imageSettingsSummary, menu.imageSettingsSummary, "An empty list is not a source")
                XCTAssertEqual(watching.screenshotCaptureEnabled, enabled)
                XCTAssertEqual(watching.mediaSwitchAction(enabled: !enabled), .toggleScreenshotCapture)
            }
            let empty = MenuBarPopoverModel(captureMediaEnabled: enabled)
            XCTAssertEqual(empty.imageSettingsSummary, "Choose sources in Capture settings")
            XCTAssertFalse(empty.screenshotCaptureEnabled)
            XCTAssertEqual(empty.mediaSwitchAction(enabled: true), .openCaptureMediaSettings)
        }
    }

    func testLegacyImageAndAudioSummaryKeepsWatchedFolderStatusSeparate() {
        let menu = MenuBarPopoverModel(captureClipboardImages: true, captureVideo: false,
                                       watchFolderVideos: false, screenshotAutoCaptureEnabled: true,
                                       watchedFolderCount: 1, captureMediaEnabled: false, captureAudio: true)
        XCTAssertEqual(menu.imageSettingsSummary, "Off · Images · Audio · Image folders")
        XCTAssertEqual(menu.mediaSwitchAction(enabled: true), .toggleScreenshotCapture)
    }

    func testMenuNamesTheSameSourcesAsTheSettingsForEveryCombination() {
        let folder = WatchedFolder(displayName: "Fixture", bookmarkData: Data([1]))
        for mask in 0..<128 {
            var settings = AppSettings.default
            settings.captureClipboardImages = mask & 1 != 0
            settings.captureVideo = mask & 2 != 0
            settings.captureAudio = mask & 4 != 0
            settings.screenshotAutoCaptureEnabled = mask & 8 != 0
            settings.watchFolderVideos = mask & 16 != 0
            settings.watchedFolders = mask & 32 != 0 ? [folder] : []
            settings.watchedVideoFolders = mask & 64 != 0 ? [folder] : []
            let menu = MenuBarPopoverModel(
                captureClipboardImages: settings.captureClipboardImages, captureVideo: settings.captureVideo,
                watchFolderVideos: settings.watchFolderVideos,
                screenshotAutoCaptureEnabled: settings.screenshotAutoCaptureEnabled,
                watchedFolderCount: settings.watchedFolders.count,
                watchedVideoFolderCount: settings.watchedVideoFolders.count, captureAudio: settings.captureAudio
            )
            XCTAssertEqual(menu.mediaSources, settings.mediaSources, "\(mask)")
            XCTAssertEqual(menu.mediaSwitchAction(enabled: !menu.screenshotCaptureEnabled),
                           settings.togglingScreenshotMaster() == settings
                               ? .openCaptureMediaSettings : .toggleScreenshotCapture, "\(mask)")
        }
        XCTAssertEqual(CaptureSource.allCases.map(\.menuName),
                       ["Images", "Videos", "Audio", "Image folders", "Video folders"])
    }

    func testEmptySourceSwitchCannotSilentlyEnableClipboardAndLockedSwitchCannotChangePolicy() {
        let empty = MenuBarPopoverModel(captureClipboardImages: false, captureVideo: false)
        var actions: [MenuBarController.Action] = []
        let content = MenuBarPopoverContent(model: empty, onAction: { actions.append($0) })
        content.screenshotCaptureBinding.wrappedValue = true
        XCTAssertEqual(actions.count, 1, "The empty selection should open media settings")
        XCTAssertEqual(actions, [.openCaptureMediaSettings])
        if case .toggleScreenshotCapture? = actions.first {
            XCTFail("No source was selected")
        }

        actions.removeAll()
        let locked = MenuBarPopoverModel(captureClipboardImages: true, isLocked: true)
        let lockedContent = MenuBarPopoverContent(model: locked, onAction: { actions.append($0) })
        lockedContent.screenshotCaptureBinding.wrappedValue = false
        XCTAssertTrue(actions.isEmpty)

        actions.removeAll()
        let enabled = MenuBarPopoverModel(captureClipboardImages: true)
        let enabledContent = MenuBarPopoverContent(model: enabled, onAction: { actions.append($0) })
        enabledContent.screenshotCaptureBinding.wrappedValue = true
        XCTAssertTrue(actions.isEmpty)
        enabledContent.screenshotCaptureBinding.wrappedValue = false
        XCTAssertEqual(actions.count, 1)
        guard case .toggleScreenshotCapture? = actions.first else { return XCTFail("Expected the master toggle") }
    }

    func testAudioAloneCanBePausedAndRestoredWithoutChangingTheSummarySources() {
        let on = MenuBarPopoverModel(captureAudio: true)
        let off = MenuBarPopoverModel(captureMediaEnabled: false, captureAudio: true)
        XCTAssertEqual(on.imageSettingsSummary, "Audio")
        XCTAssertEqual(off.imageSettingsSummary, "Off · Audio")
        XCTAssertTrue(on.screenshotCaptureEnabled)
        XCTAssertFalse(off.screenshotCaptureEnabled)
        XCTAssertEqual(on.mediaSwitchAction(enabled: false), .toggleScreenshotCapture)
        XCTAssertEqual(off.mediaSwitchAction(enabled: true), .toggleScreenshotCapture)
        XCTAssertNil(off.mediaSwitchAction(enabled: false))
        let all = MenuBarPopoverModel(captureClipboardImages: true, screenshotAutoCaptureEnabled: true,
                                      watchedFolderCount: 2, captureMediaEnabled: false, captureAudio: true)
        XCTAssertEqual(all.imageSettingsSummary, "Off · Images · Videos · Audio · Image folders")
    }

    func testRemovingLastWatchedFolderLeavesMasterOffAndRoutesMenuToSettings() {
        var settings = AppSettings.default
        settings.captureClipboardImages = false
        settings.captureVideo = false
        settings.captureAudio = false
        settings.screenshotAutoCaptureEnabled = true
        settings.watchFolderVideos = false
        let control = CaptureMediaSwitch(settings: Binding(get: { settings }, set: { settings = $0 }))

        for enabled in [true, false] {
            settings.captureMediaEnabled = enabled
            settings.watchedFolders = [WatchedFolder(displayName: "Fixture", bookmarkData: Data([1]))]
            for selected in [true, false] {
                if !selected { settings.watchedFolders.removeAll() }
                let before = settings
                let menu = MenuBarPopoverModel(watchFolderVideos: false, screenshotAutoCaptureEnabled: true,
                                               watchedFolderCount: before.watchedFolders.count,
                                               captureMediaEnabled: enabled)
                var actions: [MenuBarController.Action] = []
                let content = MenuBarPopoverContent(model: menu, onAction: { actions.append($0) })
                XCTAssertEqual(control.master.wrappedValue, selected && enabled)
                XCTAssertEqual(content.screenshotCaptureBinding.wrappedValue, selected && enabled)
                XCTAssertEqual(menu.imageSettingsSummary, selected
                    ? (enabled ? "" : "Off · ") + "Image folders" : "Choose sources in Capture settings")
                content.screenshotCaptureBinding.wrappedValue = !(selected && enabled)
                XCTAssertEqual(actions, [selected ? .toggleScreenshotCapture : .openCaptureMediaSettings])
                control.master.wrappedValue = !enabled
                XCTAssertEqual(settings, before.togglingScreenshotMaster())
                settings = before
            }
        }
    }

    func testMediaSwitchExplanationsTreatAnEmptyFolderListAsNoSource() {
        var settings = AppSettings.default
        settings.captureClipboardImages = false
        settings.captureVideo = false
        settings.captureAudio = false
        let control = CaptureMediaSwitch(settings: Binding(get: { settings }, set: { settings = $0 }))
        XCTAssertEqual(control.note, "Choose a media source below to use this switch.")
        XCTAssertEqual(MenuBarPopoverModel().mediaSwitchHint, "Choose sources in Capture settings")

        settings.screenshotAutoCaptureEnabled = true
        settings.watchFolderVideos = true
        let empty = MenuBarPopoverModel(watchFolderVideos: true, screenshotAutoCaptureEnabled: true)
        XCTAssertEqual(control.note, "Choose a media source below to use this switch.")
        XCTAssertEqual(empty.mediaSwitchHint, "Choose sources in Capture settings")

        settings.captureAudio = true
        let audio = MenuBarPopoverModel(screenshotAutoCaptureEnabled: true, captureAudio: true)
        XCTAssertEqual(control.note, "The menu switch turns your chosen sources on or off together. Your choices below are kept.")
        XCTAssertEqual(audio.mediaSwitchHint, "Turn the selected media sources on or off together.")
        XCTAssertTrue(control.master.wrappedValue)
    }

    func testSettingsMasterOnlyChangesThePersistedMasterBit() throws {
        var settings = AppSettings.default
        settings.captureClipboardImages = false
        settings.captureAudio = false
        settings.screenshotAutoCaptureEnabled = true
        settings.watchFolderVideos = false
        settings.watchedFolders = [WatchedFolder(displayName: "Fixture", bookmarkData: Data([1]))]
        let initial = settings
        let control = CaptureMediaSwitch(settings: Binding(get: { settings }, set: { settings = $0 }))
        control.master.wrappedValue = false
        var expected = initial
        expected.captureMediaEnabled = false
        XCTAssertTrue(settings == expected)
        settings = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertFalse(control.master.wrappedValue)
        control.master.wrappedValue = true
        XCTAssertTrue(settings == initial)
        settings.captureVideo = false
        settings.screenshotAutoCaptureEnabled = false
        let empty = settings
        XCTAssertFalse(control.master.wrappedValue)
        control.master.wrappedValue = true
        XCTAssertTrue(settings == empty)
    }

    func testStatusAndApplicationCommandsRespectLockMaskAndFullHistory() {
        let row = proxy(pinned: true, digit: 1)
        let full = MenuBarPopoverModel(recentClips: [row], historyFull: true, setupReminder: .skipped)
        XCTAssertEqual(full.visibleRows.map(\.id), [row.id])
        XCTAssertEqual(full.status, "History full")
        XCTAssertTrue(full.canCleanUp && full.showsSetupReminder)
        XCTAssertEqual(full.applicationCommands.map(\.action), [.whatsNew, .openSetup, .about, .quit])
        XCTAssertEqual(full.applicationCommands.map(\.title),
                       ["What’s New", "Set Up CopyFrost…", "About CopyFrost", "Quit CopyFrost"])
        let locked = MenuBarPopoverModel(isLocked: true, historyFull: true, setupReminder: .skipped)
        XCTAssertEqual(locked.status, "Locked")
        XCTAssertFalse(locked.canCleanUp || locked.showsSetupReminder)
        XCTAssertEqual(locked.applicationCommands.map(\.action), [.whatsNew, .openSetup, .quit])
        XCTAssertFalse(MenuBarPopoverModel(isMaskedForRecording: true, historyFull: true).canCleanUp)
        XCTAssertEqual(MenuBarPopoverModel(isMaskedForRecording: true, paused: true, itemCount: 42).status, "Masked")
        XCTAssertEqual(MenuBarPopoverModel(itemCount: 1).status, "1 item")
        XCTAssertFalse(MenuBarPopoverModel().showsSetupReminder)
    }

    func testSaveAndFolderActionsRequireTheCurrentVisibleUnmaskedRevision() {
        let now = Date()
        let id = UUID()
        func row(_ availability: FileAvailability, expiry: Date? = nil) -> HistoryRow {
            HistoryRow(id: id, primaryType: .video, sourceBundleID: nil, sourceAppName: nil,
                       capturedAt: now, expiresAt: expiry, pinned: false, redacted: false,
                       byteSize: 1, preview: "", labels: [], revision: UUID(), fileAvailability: availability)
        }
        let file = row(.available)
        let model = MenuBarPopoverModel(recentClips: [file])
        let target = model.actionTarget(for: file)
        XCTAssertEqual(model.saveAction(for: file, at: now), .saveToFile(id))
        XCTAssertEqual(model.copyOriginalAction(for: file, at: now), .copyWithoutPasting(id))
        XCTAssertNil(model.copyOriginalAction(for: row(.available), at: now), "Do not copy a different revision.")
        XCTAssertTrue(model.permits(.showInFinder(id), target: target, at: now))
        XCTAssertFalse(model.permits(.relinkProxy(id), target: target, at: now))
        let newer = MenuBarPopoverModel(recentClips: [row(.available)])
        XCTAssertFalse(newer.permits(.saveToFile(id), target: target, at: now))
        let masked = MenuBarPopoverModel(recentClips: [file], isMaskedForRecording: true,
                                         selectedClipID: id, revealedClipID: id)
        XCTAssertNil(masked.saveAction(for: file, at: now))
        XCTAssertNil(masked.copyOriginalAction(for: file, at: now))
        XCTAssertNil(MenuBarPopoverModel(recentClips: [file], isLocked: true).copyOriginalAction(for: file, at: now))
        XCTAssertFalse(masked.permits(.showInFinder(id), target: masked.actionTarget(for: file), at: now))
        XCTAssertNil(MenuBarPopoverModel(recentClips: [file], isLocked: true).saveAction(for: file, at: now))
        let expired = row(.available, expiry: now.addingTimeInterval(-1))
        XCTAssertNil(MenuBarPopoverModel(recentClips: [expired]).saveAction(for: expired, at: now))
        XCTAssertNil(MenuBarPopoverModel(recentClips: [expired]).copyOriginalAction(for: expired, at: now))
        for state in [FileAvailability.unavailable, .inBin, .deleted] {
            let missing = row(state)
            let menu = MenuBarPopoverModel(recentClips: [missing])
            let missingTarget = menu.actionTarget(for: missing)
            XCTAssertNil(menu.saveAction(for: missing, at: now))
            XCTAssertNil(menu.copyOriginalAction(for: missing, at: now))
            XCTAssertTrue(menu.permits(.relinkProxy(id), target: missingTarget, at: now))
            XCTAssertFalse(menu.permits(.showInFinder(id), target: missingTarget, at: now))
        }
    }

    func testProtectedSaveRequestExpiresWithTheReveal() {
        let row = HistoryRow(id: UUID(), primaryType: .credential, sourceBundleID: nil, sourceAppName: nil,
                             capturedAt: Date(), expiresAt: nil, pinned: false, redacted: true,
                             byteSize: 1, preview: "", labels: [], hasPlainText: true, revision: UUID())
        var menu = MenuBarPopoverModel(recentClips: [row], selectedClipID: row.id, revealedClipID: row.id)
        let presented = menu.actionTarget(for: row)
        XCTAssertEqual(menu.saveAction(for: row, at: Date()), .saveToFile(row.id))
        menu.clearReveal()
        XCTAssertNil(menu.saveAction(for: row, at: Date()))
        XCTAssertFalse(menu.permits(.saveToFile(row.id), target: presented, at: Date()))
    }
}
#endif
