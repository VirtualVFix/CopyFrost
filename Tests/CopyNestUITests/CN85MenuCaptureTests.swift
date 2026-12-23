// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
@testable import CopyNestCore
@testable import CopyNestUI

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
        XCTAssertEqual(sources.imageSettingsSummary, "Images and videos · Watched folders")
        XCTAssertEqual(empty.imageSettingsSummary, "Choose sources in Capture settings")
        XCTAssertTrue(sources.screenshotCaptureEnabled)
        XCTAssertFalse(empty.screenshotCaptureEnabled)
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
        XCTAssertEqual(all.imageSettingsSummary, "Off · Images and videos · Audio · Watched folders")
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
        let full = MenuBarPopoverModel(recentClips: [row], historyFull: true, setupSkipped: true)
        XCTAssertEqual(full.visibleRows.map(\.id), [row.id])
        XCTAssertEqual(full.status, "History full")
        XCTAssertTrue(full.canCleanUp && full.showsSetupReminder)
        XCTAssertEqual(full.applicationCommands.map(\.action), [.whatsNew, .openSetup, .about, .quit])
        XCTAssertEqual(full.applicationCommands.map(\.title),
                       ["What’s New", "Set Up CopyFrost…", "About CopyFrost", "Quit CopyFrost"])
        let locked = MenuBarPopoverModel(isLocked: true, historyFull: true, setupSkipped: true)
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
        XCTAssertTrue(model.permits(.showInFinder(id), target: target, at: now))
        XCTAssertFalse(model.permits(.relinkProxy(id), target: target, at: now))
        let newer = MenuBarPopoverModel(recentClips: [row(.available)])
        XCTAssertFalse(newer.permits(.saveToFile(id), target: target, at: now))
        let masked = MenuBarPopoverModel(recentClips: [file], isMaskedForRecording: true,
                                         selectedClipID: id, revealedClipID: id)
        XCTAssertNil(masked.saveAction(for: file, at: now))
        XCTAssertFalse(masked.permits(.showInFinder(id), target: masked.actionTarget(for: file), at: now))
        XCTAssertNil(MenuBarPopoverModel(recentClips: [file], isLocked: true).saveAction(for: file, at: now))
        let expired = row(.available, expiry: now.addingTimeInterval(-1))
        XCTAssertNil(MenuBarPopoverModel(recentClips: [expired]).saveAction(for: expired, at: now))
        for state in [FileAvailability.unavailable, .inBin, .deleted] {
            let missing = row(state)
            let menu = MenuBarPopoverModel(recentClips: [missing])
            let missingTarget = menu.actionTarget(for: missing)
            XCTAssertNil(menu.saveAction(for: missing, at: now))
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
