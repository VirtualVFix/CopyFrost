// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import Combine
import SwiftUI
import CopyNestCore
import CopyNestUI

extension AppDelegate {
    func connectApplication() {
        refreshProtection()
        reconcileProxies(restart: true)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(screenDidLock), name: .init("com.apple.screenIsLocked"), object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(screenDidLock), name: NSWorkspace.sessionDidResignActiveNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowWillDisplay(_:)), name: NSWindow.didBecomeKeyNotification, object: nil
        )
        appMenus = CopyNestMenus(owner: self)
        appMenus?.install()
    }

    private var canPreviewHistoryFilter: Bool {
        !presentationBlocked && !session.isLocked && !recording.isMasked(settings) &&
            !previewController.isEditing && !previewController.isSaving && panelVM?.isAuthenticating != true &&
            activeSheet == nil && modalDepth == 0 && panel?.attachedSheet == nil && !exportPanel.isPresenting
    }

    func previewHistoryFilter(_ id: String) {
        guard canPreviewHistoryFilter, let panel = buildPanelIfNeeded(), let vm = panelVM,
              !vm.isMaskedForRecording, !panel.isVisible || !vm.isLocked,
              vm.libraryFilter(for: id) != nil else { NSSound.beep(); return }
        let wasVisible = panel.isVisible
        let permission = session.commitPermission()
        showRegularHistory()
        guard vm.requestLibraryFilter(id, sessionPermission: permission, ifCurrent: { [weak self, weak panel] in
            guard let self, let panel, self.panel === panel, panel.isVisible else { return false }
            return self.canPreviewHistoryFilter
        }) else {
            if !wasVisible, self.panel === panel, panel.isVisible { panel.hide() }
            NSSound.beep()
            return
        }
    }

    @objc private func windowWillDisplay(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        CopyFrostAppearance.prepare(window)
    }

    @objc private func screenDidLock() {
        // A second lock still revokes a challenge already running for the first one.
        if settings.lockOnScreenLock { lockNow(reason: .screen) }
    }

    func refreshProtection() {
        let mask = recording.isMasked(settings)
        reconcileProxies()
        let changed = panelVM?.isMaskedForRecording != mask
        presentationBlocked = session.isLocked || mask
        #if DEBUG && COPYFROST_TELEMETRY
        DebugUsage.shared.setLocked(presentationBlocked)
        #endif
        if mask {
            limitReview.dismiss()
            cleanup.close()
        }
        if changed || mask {
            cancelHistoryExport()
            menuValidity.invalidate()
            cancelDelivery()
            menuActionTask?.cancel()
            menuSelection = nil
            panelVM?.clearMenuReveal()
            endContentPresentation()
            applyMenuState(count: 0, recent: [])
        }
        panelVM?.isRecordingDetected = recording.isDetected
        panelVM?.isMaskedForRecording = mask
        if !presentationBlocked { cleanup.protectionEnded() }
        refreshMenuBarCount()
    }

    func toggleMenuMask() {
        guard !popoverIsLocked else { return }
        toggleMask()
    }

    /// The panel authorized its own open, so its lock decides here, not the menu's.
    func unmaskFromPanel() {
        guard !session.isLocked, panelVM?.isLocked == false, recording.isMasked(settings) else { return }
        toggleMask()
    }

    private func toggleMask() {
        guard settings.recordingMode.supportsMasking else { return }
        var next = settings
        recording.toggle(&next)
        if next != settings { update(settings: next) }
        else { refreshProtection() }
    }

    func updateTransforms(_ value: TransformConfig) {
        guard !session.isLocked, value != guideCapacity.editingValue(transformConfig) else { return }
        if guideCapacity.deferIfWriting(value) {
            objectWillChange.send()
            return
        }
        guideValidity.invalidate()
        cancelDelivery()
        endContentPresentation(preservingEditor: true)
        let prior = transformConfig
        transformConfig = value
        transformStore.save(value)
        if let updated = settings.removingDeletedRecipePins(from: prior, to: value) {
            update(settings: updated)
        }
        panelVM?.setAvailableTransforms(value.availableTransforms())
        scheduleCaptureTransition(rebaseline: true)
    }

    func restoreLayout() {
        if let panel { panel.resetHistorySize() }
        else { buildPanelIfNeeded()?.resetHistorySize() }
    }

    func confirmReset() {
        guard !changingLimit, !session.isLocked, let store else { return }
        changingLimit = true
        let permitted = session.commitPermission()
        let previous = settings, transforms = transformConfig
        Task { [weak self] in
            guard let self else { return }
            defer { changingLimit = false }
            do {
                let plan = try await store.planCapacity(maxItems: AppSettings.default.maxItems)
                guard permitted(), self.settings == previous, transformConfig == transforms else { return }
                var defaults = AppSettings.reset(from: previous, awaitingSetup: session.awaitingSetup,
                                                 limitRemovesRecords: plan.removalCount > 0)
                let alert = NSAlert()
                alert.messageText = "Reset all settings?"
                var effects = "Restore all preferences. Remove source rules and watched folders. Your custom transforms will be kept but turned off."
                #if DEBUG && COPYFROST_TELEMETRY
                effects += " Debug telemetry will be turned off and cleared."
                #endif
                effects += "\n\nHistory, pins, existing deadlines, logs and macOS permissions stay unchanged."
                if previous.secretMaskStyle != defaults.secretMaskStyle {
                    effects += "\n\nMask style changes to Show tail, which can show the last three characters of protected items. macOS asks you to authenticate first."
                }
                if plan.removalCount > 0 {
                    effects += "\n\nYour current History size will be kept. Review the \(AppSettings.fresh.maxItems)-item limit separately in Capture."
                }
                alert.informativeText = effects
                alert.addButton(withTitle: "Cancel")
                alert.addButton(withTitle: "Reset All Settings").hasDestructiveAction = true
                CopyFrostAppearance.prepare(alert.window)
                guard alert.runModal() == .alertSecondButtonReturn, permitted() else { return }
                if defaults.weakensProtection(from: previous) || previous.requireTouchIDOnOpen {
                    guard await SystemAuthGate().authenticate(reason: "reset your clipboard settings") else { return }
                }
                guard permitted(), self.settings == previous, transformConfig == transforms else { return }
                // Stop admission before the final count. Any pending insert must observe its old
                // ticket revoked before the durable default limit can become smaller.
                coordinator?.invalidatePendingCaptures()
                defer { scheduleCaptureTransition(rebaseline: true) }
                let latest = try await store.planCapacity(maxItems: AppSettings.default.maxItems)
                guard permitted(), self.settings == previous, transformConfig == transforms else { return }
                if latest.removalCount > 0 { defaults.maxItems = previous.maxItems }
                var restored = transforms
                restored.restoreDefaults()
                GlobalHotkey.restoreDefaults()
                restoreLayout()
                #if DEBUG && COPYFROST_TELEMETRY
                DebugUsage.shared.setEnabled(false)
                #endif
                recording.resetOverride()
                updateTransforms(restored)
                apply(settings: defaults, resetting: true)
                refreshProtection()
            } catch {
                reportFailure("History could not be checked. Your preferences were kept.")
            }
        }
    }

    static let staleLimitMessage = "History changed. Review the limit again."

    /// Shows exactly which records a lower limit removes. Authentication comes first when History opens locked.
    func confirmLimit(_ plan: ClipStore.CapacityPlan, saved: Int, on parent: NSWindow?) async -> Bool {
        guard !presentationBlocked else {
            reportFailure("Unlock History and turn off masking to review the affected items.")
            return false
        }
        let policy = settings
        let valid = session.commitPermission()
        let answer = await limitReview.confirm(plan, saved: saved, settings: policy, gate: SystemAuthGate(), on: parent) {
            valid() && !presentationBlocked && settings == policy
        }
        if answer == .stale { reportFailure(Self.staleLimitMessage) }
        return answer == .confirmed
    }

    func requestHistoryLimit(_ value: Int) {
        guard AppSettings.maxItemsRange.contains(value), value != settings.maxItems,
              !session.isLocked, !changingLimit, let store else { return }
        changingLimit = true
        limitReceipt = nil
        let previous = settings
        let valid = session.commitPermission()
        Task { [weak self] in
            guard let self else { return }
            defer { changingLimit = false }
            do {
                let plan = try await store.planCapacity(maxItems: value)
                guard valid(), settings == previous else { throw ClipStore.ClearFailure.historyChanged }
                if plan.removalCount > 0 {
                    guard await confirmLimit(plan, saved: previous.maxItems, on: settingsWindow) else { return }
                }
                guard valid(), settings == previous else { throw ClipStore.ClearFailure.historyChanged }
                cancelDelivery()
                coordinator?.invalidatePendingCaptures()
                defer { scheduleCaptureTransition(rebaseline: true) }
                let removed = try await store.enforceCapacity(confirming: plan, ifCurrent: valid)
                if valid() {
                    var next = settings
                    next.maxItems = value
                    update(settings: next)
                    if !removed.isEmpty { limitReceipt = historyLimitReceipt(plan) }
                }
                await afterRemoval(removed)
            } catch ClipStore.ClearFailure.historyChanged {
                reportFailure(Self.staleLimitMessage)
            } catch is CancellationError {
                // The store refuses the write when the session changed after the review.
                reportFailure(Self.staleLimitMessage)
            } catch {
                reportFailure("The new history limit could not be applied.")
            }
        }
    }

    func allowRemoval(_ count: Int, protected: Bool, action: String, confirmation: String,
                      formerPin: Bool = false) async -> Bool {
        guard !session.isLocked, count > 0 else { return false }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = action
        let affected = count == 1 ? "one unpinned item" : "\(count.formatted()) unpinned items"
        alert.informativeText = "This removes \(affected) from History. " +
            (formerPin ? "The item you are unpinning will also disappear. " : "") +
            "Other pins, original files and the clipboard are unchanged. This cannot be undone."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: confirmation).hasDestructiveAction = true
        CopyFrostAppearance.prepare(alert.window)
        guard alert.runModal() == .alertSecondButtonReturn, !session.isLocked else { return false }
        if settings.requireTouchIDOnOpen || (protected && settings.requireTouchIDForCredentials) {
            return await SystemAuthGate().authenticate(reason: "remove items from clipboard history")
        }
        return true
    }

    func afterRemoval(_ ids: [UUID]) async {
        if !ids.isEmpty {
            panelVM?.invalidateContent()
            await searchIndex?.remove(ids: ids)
            reconcileProxies()
        }
        await refreshPanelIfNeeded()
        refreshMenuBarCount()
        scheduleExpiry()
    }

    func pulse(_ activity: MenuBarController.Activity) {
        if settings.captureAnimationEnabled { menuBar?.pulseAction(activity) }
    }
}
#endif
