// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import XCTest
import SwiftUI
import CryptoKit
@testable import CopyFrostCore
@testable import CopyFrostUI

final class PolishSettingsTests: XCTestCase {
    func testAutomaticLockNoteDescribesWhenLockingStarts() {
        let note = SettingsSection.automaticLockNote
        XCTAssertTrue(note.contains("both History and the menu are closed"))
    }

    func testLargeFileProxyRuleIncludesTheThresholdOnlyWhenEnabled() {
        var policy = AppSettings.default.proxyPolicy
        policy.largeFilesEnabled = true
        policy.thresholdBytes = 84 * ProxyPolicy.bytesPerMB
        XCTAssertFalse(policy.matchesSize(83_999_999))
        XCTAssertTrue(policy.matchesSize(84_000_000))
        XCTAssertTrue(policy.matchesSize(84_000_001))
        policy.largeFilesEnabled = false
        XCTAssertFalse(policy.matchesSize(84_000_001))
    }

    func testMediaProxyRuleAcceptsOnlySupportedTypesAndPositiveThresholds() {
        var policy = ProxyPolicy(largeFilesEnabled: false, mediaTypes: [.image, .video, .music])
        XCTAssertTrue(policy.isValid)
        policy.mediaTypes.insert(.text)
        XCTAssertFalse(policy.isValid)
        policy.mediaTypes.remove(.text)
        policy.thresholdBytes = 0
        XCTAssertFalse(policy.isValid)
    }

    func testProxyCleanupIsOptInAndPreservesPinsAndUnavailableReferences() {
        var policy = AppSettings.default.proxyPolicy
        XCTAssertFalse(FileAvailability.inBin.shouldRemoveReference(after: .available, policy: policy, pinned: false))
        XCTAssertFalse(FileAvailability.deleted.shouldRemoveReference(after: .available, policy: policy, pinned: false))
        policy.removeOnBin = true
        XCTAssertTrue(FileAvailability.inBin.shouldRemoveReference(after: .available, policy: policy, pinned: false))
        XCTAssertFalse(FileAvailability.deleted.shouldRemoveReference(after: .available, policy: policy, pinned: false))
        policy.removeOnDelete = true
        XCTAssertTrue(FileAvailability.deleted.shouldRemoveReference(after: .inBin, policy: policy, pinned: false))
        XCTAssertFalse(FileAvailability.deleted.shouldRemoveReference(after: .inBin, policy: policy, pinned: true))
        XCTAssertFalse(FileAvailability.unavailable.shouldRemoveReference(after: .available, policy: policy, pinned: false))
    }

    @MainActor
    func testPermissionsLeadWithSystemDecisionsAndKeepAppControlsSeparate() {
        let model = PermissionsViewModel(accessibilityGranted: { true }, clipboardAccess: { .deny })
        model.onAppear()
        let sections = model.sections
        let rows = sections.flatMap(\.rows)
        XCTAssertEqual(rows.first { $0.id == .accessibility }?.status, AppSettings.offersAutoPaste ? .on : nil)
        XCTAssertEqual(rows.first { $0.id == .clipboard }?.status, .blocked)
        XCTAssertEqual(rows.first { $0.id == .autoPaste }?.control, AppSettings.offersAutoPaste ? .toggle : nil)
        XCTAssertEqual(sections.map(\.group), [.systemManaged, .appManaged, .alwaysOn])
    }

    @MainActor
    func testSpaceWorksWithoutSidePreviewAndClickPeekRequiresOptIn() throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
        let row = HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                             capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                             byteSize: 1, preview: "x", labels: [], hasPlainText: true)

        for (pane, peek) in [(false, false), (false, true), (true, false), (true, true)] {
            for paste in [false, true] {
                var settings = AppSettings.default
                settings.previewPaneEnabled = pane
                settings.peekOnClick = peek
                settings.pasteOnSelect = paste
                var delivered: [UUID] = []
                let model = HistoryPanelViewModel(query: query, settings: settings,
                                                  onPaste: { id, _, _ in delivered.append(id) })
                let context = "pane=\(pane) peek=\(peek) paste=\(paste)"
                model.rows = [row]
                model.select(row.id)
                model.togglePeek()
                XCTAssertEqual(model.peekedID, pane ? nil : row.id, context)
                XCTAssertEqual(model.settings.previewPaneEnabled, pane, context)
                model.togglePeek()
                XCTAssertNil(model.peekedID, context)
                XCTAssertTrue(delivered.isEmpty, context)

                model.clickRow(id: row.id)
                XCTAssertEqual(model.peekedID, peek && !pane && !paste ? row.id : nil, context)
                XCTAssertEqual(delivered, paste ? [row.id] : [], context)
            }
        }
    }

    @MainActor
    func testRecordingRequestRequiresDeniedPreflightAndExplicitAction() throws {
        var requests = 0
        var opened: [URL] = []
        let model = PermissionsViewModel(accessibilityGranted: { false }, clipboardAccess: { .unknown },
                                         openURL: { opened.append($0) })
        func pane(_ granted: Bool?) -> PermissionsTab {
            PermissionsTab(settings: .constant(.default), viewModel: model, recordingAccess: granted,
                           onRequestRecordingAccess: { requests += 1 })
        }
        XCTAssertNil(pane(nil).recordingRequest)
        XCTAssertNil(pane(true).recordingRequest)
        XCTAssertNil(PermissionsTab(settings: .constant(.default), viewModel: model,
                                    recordingAccess: false).recordingRequest)
        let request = try XCTUnwrap(pane(false).recordingRequest)
        model.onAppear()
        model.refresh()
        XCTAssertEqual(requests, 0)
        XCTAssertTrue(opened.isEmpty)
        model.reviewScreenRecording()
        XCTAssertEqual(opened.map(\.absoluteString), [PermissionsViewModel.screenRecordingURL])
        XCTAssertEqual(requests, 0)
        request()
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(opened.count, 1)
    }

    func testDeepLinkMovesExistingSidebarFocusWithoutTakingDetailFocus() {
        XCTAssertEqual(SettingsSection.security.sidebarFocus(previous: .general), .security)
        XCTAssertEqual(SettingsSection.keyboard.sidebarFocus(previous: .security), .keyboard)
        #if COPYFROST_LOGS
        XCTAssertEqual(SettingsSection.logs.sidebarFocus(previous: .keyboard), .logs)
        XCTAssertNil(SettingsSection.logs.sidebarFocus(previous: nil))
        #endif
        XCTAssertNil(SettingsSection.keyboard.sidebarFocus(previous: nil))
        XCTAssertEqual(SettingsSection.sync.sidebarFocus(previous: .view), .general)
        var order: [SettingsSection] = [
            .general, .view, .activities, .filters, .transforms, .capture, .cleanup, .security, .keyboard, .permissions
        ]
        #if DEBUG && COPYFROST_TELEMETRY
        order.append(.telemetry)
        #endif
        #if COPYFROST_LOGS
        order.append(.logs)
        #endif
        XCTAssertNil(SettingsSection.general.adjacent(offset: -1))
        for (previous, next) in zip(order, order.dropFirst()) {
            XCTAssertEqual(previous.adjacent(offset: 1), next)
            XCTAssertEqual(next.adjacent(offset: -1), previous)
        }
        XCTAssertNil(order.last?.adjacent(offset: 1))
    }

    @MainActor
    func testRadioArrowsCommitOneChoiceAndRespectDisabledAndRejectedWrites() {
        var settings = AppSettings.default
        settings.recordingMode = .exclude
        var writes: [RecordingMode] = []
        let group = SettingsRadioGroup(title: "Screen recording", selection: Binding(
            get: { settings.recordingMode },
            set: { value in
                writes.append(value)
                // The owner accepts manual masking and exclusion, but declines combined mode.
                if value != .excludeAndMask { settings.recordingMode = value }
            }), choices: SettingsChoices.recording)
        group.move(by: 1, enabled: false)
        XCTAssertTrue(writes.isEmpty)
        group.move(by: 1, enabled: true)
        XCTAssertEqual(settings.recordingMode, .manualMask)
        XCTAssertTrue(settings.maskRecords)
        XCTAssertEqual(writes, [.manualMask])
        group.move(by: 1, enabled: true)
        XCTAssertEqual(writes, [.manualMask, .excludeAndMask])
        XCTAssertEqual(settings.recordingMode, .manualMask)
        group.move(by: -1, enabled: true)
        XCTAssertEqual(settings.recordingMode, .exclude)
        XCTAssertEqual(writes, [.manualMask, .excludeAndMask, .exclude])
        #if COPYFROST_AUTO_PASTE
        XCTAssertEqual(SettingsChoices.delivery.map(\.value), [true, false])
        #endif
        XCTAssertEqual(SettingsChoices.reveal.map(\.value), [.onceUntilLock, .everyTime])
    }

    func testSettingsWindowReservesTheDesignWidthForDetail() {
        XCTAssertEqual(SettingsLayout.windowMinWidth, 680)
        XCTAssertEqual(SettingsLayout.windowMinHeight, 460)
        XCTAssertEqual(720 - SettingsLayout.sidebarWidth, 548)
        XCTAssertEqual(SettingsLayout.windowIdealWidth, 908)
        XCTAssertEqual(SettingsLayout.windowIdealHeight, 616)
        XCTAssertGreaterThanOrEqual(SettingsLayout.windowMaxWidth, SettingsLayout.windowIdealWidth)
        XCTAssertGreaterThanOrEqual(SettingsLayout.windowMaxHeight, SettingsLayout.windowIdealHeight)
    }
}
#endif
