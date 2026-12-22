// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import CopyNestCore
import CopyNestUI
import SwiftUI

extension AppDelegate {
    func applyAppAppearance() {
        NSApp.appearance = switch settings.appAppearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
        if iconObserver == nil {
            iconObserver = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.refreshPaperNestIcon() }
            }
        }
        refreshPaperNestIcon()
    }

    private func refreshPaperNestIcon() {
        let active = settings.iconAppearance == .system ? settings.appAppearance : settings.iconAppearance
        let isDark = active == .dark || (active == .system &&
            NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        let name = NSImage.Name(isDark ? "PaperNestDark" : "PaperNestLight")
        #if SWIFT_PACKAGE
        let image = Bundle.module.image(forResource: name)
        #else
        let image = NSImage(named: name)
        #endif
        if let image { NSApp.applicationIconImage = image }
    }

    var activityCatalog: SetupCatalog {
        PaperNestCatalog.make(available: transformConfig.availableTransforms(), custom: settings.userFilterChoices)
    }

    var setupSnapshot: SetupSnapshot {
        activityCatalog.snapshot(settings, captureEnabled: session.captureEnabled)
    }

    func openMediaSettings() {
        openSettings(to: .capture)
        Task { @MainActor in
            await Task.yield()
            SettingsView.reveal("capture.mediaGate")
        }
    }

    func setCaptureConsent(_ enabled: Bool) {
        guard !session.isLocked, session.captureEnabled != enabled else { return }
        objectWillChange.send()
        session.setCaptureEnabled(enabled)
        reconcileProxies(restart: true)
        scheduleCaptureTransition(rebaseline: true)
        refreshMenuBarCount()
    }

    func openSetup() {
        guard !session.isLocked else { openPanel(); return }
        guard !guidesRestricted, !previewController.isEditing, !changingLimit,
              cleanupWindow == nil, !exportPanel.isPresenting else { return }
        if let setupWindow {
            NSApp.activate(ignoringOtherApps: true)
            setupWindow.makeKeyAndOrderFront(nil)
            return
        }
        let initial = setupSnapshot
        let first = settings.setupState == .pending
        let guide = SetupView.makeWindow(
            catalog: activityCatalog, snapshot: { [weak self] in self?.setupSnapshot ?? initial },
            firstRun: first, resume: setupDraft,
            onFinish: { [weak self] next in
                guard let self, await self.applySetup(next, finishing: true) else { return false }
                self.finishSetupPresentation()
                return true
            }, onSkip: { [weak self] draft in
                guard let self else { return }
                self.finishSetupPresentation()
                self.setupDraft = draft
                self.setupLater = false
                var current = self.settings
                current.setupState = .skipped
                self.update(settings: current)
                self.refreshSetupReminder()
            }, onCancel: { [weak self] in self?.finishSetupPresentation() }
        )
        setupWindow = guide
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        guide.makeKeyAndOrderFront(nil)
    }

    private func finishSetupPresentation() {
        guideValidity.invalidate()
        let closing = setupWindow
        setupWindow = nil
        restoreAccessoryUnlessOtherPolicyWindowVisible(closing: closing)
    }

    func deferSetup() {
        setupLater = true
        refreshSetupReminder()
    }

    func refreshSetupReminder() {
        panelVM?.showSetupReminder = settings.setupState == .skipped && !setupLater
        refreshMenuBarCount()
    }

    /// A guide only reports success after every required decision and the settings write.
    /// A change to consent, settings, lock state or the source window revokes pending work.
    func applySetup(_ value: SetupSnapshot, finishing: Bool = false) async -> Bool {
        guard !guidesRestricted, !changingLimit, !committingGuide, !Task.isCancelled else { return false }
        guard activityCatalog.permits(value, over: setupSnapshot) else { return false }
        let prior = settings
        let config = transformConfig
        let sessionAccess = session.commitPermission()
        let current = guideValidity.ticket()
        let allowed: @Sendable () -> Bool = { !Task.isCancelled && sessionAccess() && current() }
        func canContinue() -> Bool {
            allowed() && !guidesRestricted && settings == prior && transformConfig == config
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
            guard await SystemAuthGate().authenticate(reason: "change your clipboard protection") else { return false }
        }
        guard canContinue() else { return false }

        var removed: [UUID] = []
        if changingCapacity {
            guard !previewController.isEditing, let store else { return false }
            do {
                let plan = try await store.planCapacity(maxItems: proposed.maxItems)
                guard canContinue() else { return false }
                if plan.removalCount > 0 {
                    guard await allowRemoval(plan.removalCount, protected: plan.includesProtected,
                                             action: "Set History size to \(proposed.maxItems)?",
                                             confirmation: "Apply Limit") else { return false }
                }
                guard canContinue(), !previewController.isEditing else { return false }
                cancelDelivery()
                guideCapacity.begin()
                coordinator?.invalidatePendingCaptures()
                defer { scheduleCaptureTransition(rebaseline: true) }
                removed = try await store.enforceCapacity(confirming: plan, ifCurrent: allowed)
            } catch { return false }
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
                if !guidesRestricted && !Task.isCancelled {
                    reportFailure("The confirmed History cleanup finished. Review the other setup choices before applying them.")
                }
            }
            return false
        }
        if finishing {
            setupDraft = nil
            setupLater = false
        }
        let consentChanged = session.captureEnabled != value.captureEnabled
        if consentChanged { session.setCaptureEnabled(value.captureEnabled) }
        apply(settings: proposed)
        if consentChanged || changingCapacity { scheduleCaptureTransition(rebaseline: true) }
        refreshSetupReminder()
        if !removed.isEmpty { await afterRemoval(removed) }
        return true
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
                            onEditFilter: { [weak self] in self?.openSettings(to: .filters) })
    }
}
#endif
