// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import Combine
import SwiftUI
import CopyNestCore
import CopyNestUI

@MainActor
private final class HistoryCleanupWindow: NSWindow {
    var presentation: Task<Void, Never>?
    var protection: AnyCancellable?
    var permission: @Sendable () -> Bool = { false }
}

extension AppDelegate {
    // Recovery outlives the sheet. A newer full-store signal must supersede a pending probe.
    private static let historyFullValidity = ContentLifetime()

    private var canShowHistoryCleanup: Bool {
        !session.isLocked && !presentationBlocked && !recording.isMasked(settings)
            && panelVM?.isLocked != true && panelVM?.isMaskedForRecording != true
            && !previewController.isEditing && !previewController.isSaving && !savingFile && !changingLimit
            && activeSheet == nil && modalDepth == 0
    }

    func openHistoryCleanup() {
        guard let store, canShowHistoryCleanup else {
            closeHistoryCleanup()
            return
        }
        if let window = cleanupWindow as? HistoryCleanupWindow, window.permission() {
            showCleanupWindow(window)
            return
        }
        closeHistoryCleanup()
        cancelDelivery()
        menuActionTask?.cancel()
        panelVM?.clearMenuReveal()
        let current = cleanupValidity.ticket()
        let permitted = session.commitPermission()
        let window = HistoryCleanupWindow(
            contentRect: NSRect(x: 0, y: 0, width: 860, height: 610),
            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false
        )
        window.permission = { current() && permitted() }
        window.title = "Clean Up History"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 790, height: 540)
        let loading = NSHostingController(rootView: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity))
        loading.sizingOptions = []
        window.contentViewController = loading
        window.setContentSize(NSSize(width: 860, height: 610))
        window.center()
        cleanupWindow = window
        cleanupObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] notification in
            let closing = notification.object as? NSWindow
            MainActor.assumeIsolated {
                guard let self, let closing, self.cleanupWindow === closing else { return }
                self.releaseCleanupWindow(closing)
            }
        }
        observeCleanupProtection()
        guard cleanupWindow === window else { return }
        showCleanupWindow(window)
        window.presentation = Task { @MainActor [weak self, weak window] in
            guard let self, let window, self.cleanupWindow === window else { return }
            defer { window.presentation = nil }
            guard await self.authorizeCleanup(.open, in: window), self.cleanupWindow === window,
                  window.permission(), self.canShowHistoryCleanup else {
                if self.cleanupWindow === window { self.closeHistoryCleanup() }
                return
            }
            let sheet = HistoryCleanupSheet(
                store: store, ifCurrent: window.permission,
                authorize: { [weak self, weak window] review in
                    guard let self, let window else { return false }
                    let action = HistoryCleanupAccess.delete(includesProtected: review.protectedCount > 0)
                    guard await self.authorizeCleanup(action, in: window), self.cleanupWindow === window,
                          window.permission(), self.canShowHistoryCleanup else { return false }
                    self.cancelDelivery()
                    return true
                },
                onCommitted: { [weak self] receipt in
                    self?.didCleanHistory(receipt)
                },
                onCancel: { [weak self, weak window] in
                    guard let self, let window, self.cleanupWindow === window else { return }
                    self.closeHistoryCleanup()
                }
            )
            let hosting = NSHostingController(rootView: sheet)
            hosting.sizingOptions = [.minSize]
            window.contentViewController = hosting
        }
    }

    /// Settings may show Cleanup before History has ever been opened.
    func observeCleanupProtection() {
        guard let window = cleanupWindow as? HistoryCleanupWindow, let panelVM else { return }
        window.protection = panelVM.$isLocked.combineLatest(panelVM.$isMaskedForRecording)
            .sink { [weak self, weak window] locked, masked in
                guard let self, let window, self.cleanupWindow === window, locked || masked else { return }
                self.closeHistoryCleanup()
            }
    }

    private func showCleanupWindow(_ window: NSWindow) {
        ScreenCaptureExclusion.apply(to: window)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        appMenus?.install()
        window.makeKeyAndOrderFront(nil)
        attemptStartRecordingDetector()
    }

    private func authorizeCleanup(_ action: HistoryCleanupAccess, in window: HistoryCleanupWindow) async -> Bool {
        let policy = settings
        return await action.authorize(settings: policy, gate: SystemAuthGate()) {
            self.cleanupWindow === window && window.isVisible && window.permission()
                && self.canShowHistoryCleanup && self.settings == policy
        }
    }

    func closeHistoryCleanup() {
        guard let window = cleanupWindow else { return }
        releaseCleanupWindow(window)
        window.close()
    }

    private func releaseCleanupWindow(_ window: NSWindow) {
        cleanupValidity.invalidate()
        cleanupWindow = nil
        if let cleanupObserver {
            NotificationCenter.default.removeObserver(cleanupObserver)
            self.cleanupObserver = nil
        }
        if let cleanup = window as? HistoryCleanupWindow {
            cleanup.presentation?.cancel()
            cleanup.protection?.cancel()
        }
        window.contentViewController = nil
        recordingDetectorDidClose()
        restoreAccessoryUnlessOtherPolicyWindowVisible(closing: window)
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
        if let selection, !removed.contains(selection), panel?.isVisible == true, canShowHistoryCleanup {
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
