// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import Combine
import SwiftUI
import CopyFrostCore
import CopyFrostUI

extension AppDelegate {
    // Recovery outlives the pane. A newer full-store signal must supersede a pending probe.
    private static let historyFullValidity = ContentLifetime()

    private var showsHistoryRecords: Bool {
        !session.isLocked && !presentationBlocked && !recording.isMasked(settings)
            && panelVM?.isLocked != true && panelVM?.isMaskedForRecording != true
    }

    func makeCleanupController() -> HistoryCleanupController {
        HistoryCleanupController(host: .init(
            store: { [weak self] in self?.store },
            permission: { [weak self] in
                guard let self, self.showsHistoryRecords else { return nil }
                return self.session.commitPermission()
            },
            settings: { [weak self] in self?.settings ?? .default },
            gate: SystemAuthGate(),
            allowsDeletion: { [weak self] in
                guard let self else { return false }
                return !self.previewController.isEditing && !self.previewController.isSaving && !self.savingFile
                    && !self.applyingLimit && self.activeSheet == nil && self.modalDepth == 0
            },
            willDelete: { [weak self] in self?.cancelDelivery() },
            willShow: { [weak self] in
                guard let self else { return }
                self.cancelDelivery()
                self.menuActionTask?.cancel()
                self.panelVM?.clearMenuReveal()
                self.attemptStartRecordingDetector()
            },
            didClose: { [weak self] in self?.recordingDetectorDidClose() },
            onCommitted: { [weak self] in self?.didCleanHistory($0) }
        ))
    }

    func openHistoryCleanup() {
        openSettings(to: .cleanup)
        cleanup.unlock()
    }

    /// Settings may show Clean Up History before the History window has ever been opened.
    func observeCleanupProtection() {
        guard let panelVM else { return }
        cleanupProtection = panelVM.$isLocked.combineLatest(panelVM.$isMaskedForRecording)
            .sink { [weak self] locked, masked in
                if locked || masked { self?.cleanup.close() } else { self?.cleanup.protectionEnded() }
            }
    }

    private func didCleanHistory(_ receipt: HistoryCleanupReceipt) {
        cancelDelivery()
        selectionValidity.invalidate()
        menuValidity.invalidate()
        menuActionTask?.cancel()
        let removed = Set(receipt.removedIDs)
        let selection = panelVM?.selectedID
        if let menuSelection, removed.contains(menuSelection) { self.menuSelection = nil }
        panelVM?.clearMenuReveal()
        panelVM?.invalidateContent()
        if let selection, !removed.contains(selection), panel?.isVisible == true, showsHistoryRecords {
            panelVM?.select(selection)
        }
        applyMenuState(count: receipt.remainingCount, recent: [])
        refreshMenuBarCount()
        let recovery = Self.historyFullValidity.ticket()
        let wasFull = historyFull
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.searchIndex?.remove(ids: receipt.removedIDs)
            self.reconcileProxies()
            await self.refreshPanelIfNeeded()
            self.refreshMenuBarCount()
            self.scheduleExpiry()
            if wasFull && recovery() { await self.recheckHistoryStorage() }
        }
    }

    func markHistoryFull() {
        Self.historyFullValidity.invalidate()
        guard !historyFull else { return }
        historyFull = true
        scheduleStorageRetry()
        panelVM?.historyFull = true
        scheduleCaptureTransition(rebaseline: true)
        refreshMenuBarCount()
    }

    /// Recover after the user frees space elsewhere, even if History contains no records.
    /// The successful probe resumes only the usual consent, pause and lock checks.
    private func scheduleStorageRetry() {
        guard storageRetry == nil, historyFull else { return }
        storageRetry = Task { @MainActor [weak self] in
            while self?.historyFull == true {
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
                guard !Task.isCancelled else { return }
                await self?.recheckHistoryStorage()
            }
        }
    }

    func retryStorageIfNeeded() {
        guard historyFull else { return }
        Task { @MainActor [weak self] in await self?.recheckHistoryStorage() }
    }

    func recheckHistoryStorage() async {
        guard historyFull, let store else { return }
        let current = Self.historyFullValidity.ticket()
        do {
            try await store.probeHistoryStorage()
        } catch {
            if current(), self.store === store, HistoryStorageFailure.isFull(error) { markHistoryFull() }
            return
        }
        guard !Task.isCancelled, current(), historyFull, self.store === store else { return }
        Self.historyFullValidity.invalidate()
        historyFull = false
        storageRetry?.cancel()
        storageRetry = nil
        panelVM?.historyFull = false
        scheduleCaptureTransition(rebaseline: true)
        refreshMenuBarCount()
    }
}
#endif
