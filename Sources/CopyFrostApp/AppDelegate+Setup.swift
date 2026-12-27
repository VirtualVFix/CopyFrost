// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import CopyFrostCore
import CopyFrostUI
import SwiftUI

extension AppDelegate {
    var activityCatalog: SetupCatalog {
        PaperNestCatalog.make(available: transformConfig.availableTransforms(), custom: settings.userFilterChoices)
    }

    var setupSnapshot: SetupSnapshot {
        activityCatalog.snapshot(settings)
    }

    func openMediaSettings() {
        openSettings(to: .captureMedia)
    }

    /// Finish and Skip start saving on a new install. A pause or a lock stays, and the new
    /// baseline keeps out whatever was copied while the guide was open.
    private func endSetupWait(_ ending: LoginItemOffer.SetupEnding, saving save: () -> Void) {
        let starting = session.awaitingSetup
        captureTransitions.completeSetup(saving: save)
        if starting { reconcileProxies(restart: true) }
        applyLoginItemOffer(ending)
    }

    private func applyLoginItemOffer(_ ending: LoginItemOffer.SetupEnding) {
        guard loginItemOffer.isOpen else { return }
        if let enabled = loginItemOffer.end(ending, choice: settings.launchAtLogin) {
            loginItems.reconcile(enabled: enabled)
        } else {
            settings.launchAtLogin = loginItems.isEnabled
        }
    }

    func openSetup() {
        guard !session.isLocked else { openPanel(); return }
        guard !setupLocked, !previewController.isEditing, !changingLimit,
              !exportPanel.isPresenting else { return }
        if let setupWindow {
            NSApp.activate(ignoringOtherApps: true)
            setupWindow.makeKeyAndOrderFront(nil)
            return
        }
        let initial = setupSnapshot
        let first = settings.setupState == .pending
        let guide = SetupView.makeWindow(
            catalog: activityCatalog, snapshot: { [weak self] in self?.setupSnapshot ?? initial },
            status: { [weak self] in self?.setupStatus ?? SetupStatus() }, firstRun: first, resume: setupVisit.draft,
            onLaunchAtLogin: { [weak self] enabled in
                guard let self, self.loginItemOffer.isOpen else { return }
                var current = self.settings
                current.launchAtLogin = enabled
                self.update(settings: current)
            },
            onFinish: { [weak self] next in
                guard let self, await self.applySetup(next, finishing: true) else { return false }
                self.finishSetupPresentation()
                self.showSetupMessage(.finished)
                return true
            }, onSkip: { [weak self] draft in
                guard let self else { return }
                self.finishSetupPresentation()
                let lists = self.settings.activitySelections
                let outcome = self.setupVisit.end(
                    .skip(basic: lists.filters == "basic" && lists.transforms == "basic"), saved: draft)
                var current = self.settings
                current.setupState = .skipped
                self.endSetupWait(.skipped) { self.update(settings: current) }
                self.refreshSetupReminder()
                self.showSetupMessage(outcome)
            }, onCancel: { [weak self] draft in
                guard let self else { return }
                self.finishSetupPresentation()
                self.showSetupMessage(self.setupVisit.end(.close, saved: draft))
                self.refreshSetupReminder()
            }
        )
        setupMessage.dismiss()
        setupWindow = guide
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        guide.makeKeyAndOrderFront(nil)
    }

    private var setupStatus: SetupStatus {
        var finished = settings
        finished.setupState = .finished
        finished.autoPasteEnabled = true
        return SetupStatus(awaitingSetup: session.awaitingSetup, paused: session.paused,
                           canPaste: AccessibilityPermission.isGranted,
                           asksForPaste: PasteAccessQuestion.asks(from: settings, to: finished),
                           offersLogin: loginItemOffer.isOpen, namesHidden: guidesRestricted)
    }

    private func showSetupMessage(_ outcome: SetupOutcome?) {
        guard let outcome else { return }
        setupMessage.show(outcome, paused: session.paused, historyFull: historyFull)
    }

    private func finishSetupPresentation() {
        guideValidity.invalidate()
        let closing = setupWindow
        setupWindow = nil
        restoreAccessoryUnlessOtherPolicyWindowVisible(closing: closing)
    }

    func deferSetup() {
        setupVisit.postpone()
        refreshSetupReminder()
    }

    /// Later hides the reminder until the next launch. It never hides that nothing is saved yet.
    var setupReminder: SetupReminder? {
        setupVisit.postponed ? nil : session.setupReminder(for: settings.setupState)
    }

    func dismissSetupReminder() {
        guard setupReminder == .skipped, !session.isLocked else { return }
        var current = settings
        current.setupState = .finished
        update(settings: current)
        refreshSetupReminder()
    }

    func refreshSetupReminder() {
        panelVM?.showSetupReminder = setupReminder != nil
        panelVM?.awaitingSetup = session.awaitingSetup
        refreshMenuBarCount()
    }

    /// A guide only reports success after every required decision and the settings write.
    /// A change to settings, lock state or the source window revokes pending work.
    func applySetup(_ value: SetupSnapshot, finishing: Bool = false) async -> Bool {
        func blocked() -> Bool { finishing ? setupLocked : guidesRestricted }
        guard !blocked(), !changingLimit, !committingGuide, !Task.isCancelled else { return false }
        guard activityCatalog.permits(value, over: setupSnapshot) else { return false }
        let prior = settings
        let config = transformConfig
        let sessionAccess = session.commitPermission()
        let current = guideValidity.ticket()
        let allowed: @Sendable () -> Bool = { !Task.isCancelled && sessionAccess() && current() }
        func canContinue() -> Bool {
            allowed() && !blocked() && settings == prior && transformConfig == config
        }
        var proposed = value.appliedSettings
        if finishing { proposed.setupState = .finished }
        guard AppSettings.maxItemsRange.contains(proposed.maxItems) else { return false }
        committingGuide = true
        let changingCapacity = proposed.maxItems != prior.maxItems
        if changingCapacity { changingLimit = true }
        defer {
            committingGuide = false
            if changingCapacity {
                changingLimit = false
                if let pending = guideCapacity.end() { updateTransforms(pending) }
            }
        }
        if proposed.weakensProtection(from: prior) {
            guard await SystemAuthGate().authenticate(reason: String(localized: "change your clipboard protection")) else { return false }
        }
        guard canContinue() else { return false }

        var removed: [UUID] = []
        if changingCapacity {
            guard !previewController.isEditing, let store else { return false }
            do {
                let plan = try await store.planCapacity(maxItems: proposed.maxItems)
                guard canContinue() else { return false }
                if plan.removalCount > 0 {
                    guard await confirmLimit(plan, saved: prior.maxItems, on: setupWindow) else { return false }
                }
                guard canContinue(), !previewController.isEditing else { return false }
                cancelDelivery()
                guideCapacity.begin()
                coordinator?.invalidatePendingCaptures()
                defer { scheduleCaptureTransition(rebaseline: true) }
                removed = try await store.enforceCapacity(confirming: plan, ifCurrent: allowed)
            } catch ClipStore.ClearFailure.historyChanged {
                await reportFailure(localized: Self.staleLimitMessage)
                return false
            } catch {
                if let remedy = await store.damagedRecordRemedy(for: error) {
                    await reportFailure(remedy, logged: Self.damagedRecordsLog)
                }
                return false
            }
        }
        guard canContinue() else {
            // A lock or dismissal can arrive after a confirmed write. Reconcile only the
            // capacity the user approved. Never apply the rest of a revoked setup draft.
            if !removed.isEmpty {
                if settings.maxItems == prior.maxItems {
                    var reconciled = settings
                    reconciled.maxItems = proposed.maxItems
                    apply(settings: reconciled)
                }
                await afterRemoval(removed)
                if !blocked() && !Task.isCancelled {
                    await reportFailure(localized: "The confirmed History cleanup finished. Review the other setup choices before applying them.")
                }
            }
            return false
        }
        if finishing {
            _ = setupVisit.end(.finish)
        }
        if finishing { endSetupWait(.finished) { apply(settings: proposed) } } else { apply(settings: proposed) }
        if changingCapacity { scheduleCaptureTransition(rebaseline: true) }
        refreshSetupReminder()
        if !removed.isEmpty { await afterRemoval(removed) }
        return true
    }

    private func openFilterEditor() {
        #if COPYFROST_NEW_FILTER
        openSettings(to: .newFilter)
        #else
        openSettings(to: .filters)
        #endif
    }

    func makeUpdateTour() -> WhatsNewTour {
        let current = setupSnapshot
        return WhatsNewTour(catalog: activityCatalog, snapshot: { [weak self] in self?.setupSnapshot ?? current },
                            onApply: { [weak self] change in
                                guard let self, !self.guidesRestricted else { return false }
                                var snapshot = self.setupSnapshot
                                change.apply(to: &snapshot)
                                return await self.applySetup(snapshot)
                            },
                            onSetup: { [weak self] in self?.openSetup() },
                            onEditFilter: { [weak self] in self?.openFilterEditor() },
                            onEditPins: { [weak self] in self?.openSettings(to: .editPins) },
                            onOpenHistory: { [weak self] in self?.showRegularHistory() },
                            canPaste: { AccessibilityPermission.isGranted })
    }
}
#endif
