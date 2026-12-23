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
        #if DEBUG
        DebugUsage.shared.setLocked(presentationBlocked)
        #endif
        if changed || mask {
            closeHistoryCleanup()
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
        refreshMenuBarCount()
    }

    func toggleMenuMask() {
        guard !popoverIsLocked, settings.recordingMode.supportsMasking else { return }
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
        transformConfig = value
        transformStore.save(value)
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
                var defaults = AppSettings.default
                defaults.launchAtLogin = previous.launchAtLogin
                if plan.removalCount > 0 { defaults.maxItems = previous.maxItems }
                let alert = NSAlert()
                alert.messageText = "Reset all settings?"
                var effects = "Reset shortcuts, recording, view, capture and expiration preferences. Remove source rules and watched folders. Keep custom transforms turned off. History, pins, existing deadlines and system permissions stay unchanged."
                if plan.removalCount > 0 {
                    effects += "\n\nYour current History size will be kept. Review the smaller default in Capture before removing any items."
                }
                #if DEBUG
                effects += "\n\nDebug telemetry will be turned off and cleared."
                #endif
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
                #if DEBUG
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

    func requestHistoryLimit(_ value: Int) {
        guard AppSettings.maxItemsRange.contains(value), value != settings.maxItems,
              !session.isLocked, !changingLimit, let store else { return }
        changingLimit = true
        let previous = settings
        let valid = session.commitPermission()
        Task { [weak self] in
            guard let self else { return }
            defer { changingLimit = false }
            do {
                let plan = try await store.planCapacity(maxItems: value)
                guard valid(), settings == previous else { return }
                if plan.removalCount > 0 {
                    guard await allowRemoval(plan.removalCount, protected: plan.includesProtected,
                                            action: "Set History size to \(value)?",
                                            confirmation: "Apply Limit") else { return }
                }
                guard valid(), settings == previous else { return }
                cancelDelivery()
                coordinator?.invalidatePendingCaptures()
                defer { scheduleCaptureTransition(rebaseline: true) }
                let removed = try await store.enforceCapacity(confirming: plan, ifCurrent: valid)
                if valid() {
                    var next = settings
                    next.maxItems = value
                    update(settings: next)
                }
                await afterRemoval(removed)
            } catch is CancellationError {
                return
            } catch ClipStore.ClearFailure.historyChanged {
                reportFailure("History changed. Review the new removal count before applying this limit.")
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
