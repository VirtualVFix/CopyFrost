// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import SwiftUI
import CopyFrostCore
import CopyFrostUI
import CryptoKit

@MainActor
final class GuideFixture: NSObject {
    private let catalog: SetupCatalog
    private var current: SetupSnapshot
    private var pending: SetupDraft?
    private var applied = 0
    private let limitReview = HistoryLimitReview()
    private var rejectNext = CommandLine.arguments.contains("--paper-guide-reject-once")
    private weak var updates: NSWindow?
    private var secondary: NSWindow?

    static func window(tour: Bool) -> NSWindow {
        guard Guest.isEnabled, Bundle.main.bundleIdentifier == Guest.hostID else { exit(EXIT_FAILURE) }
        let fixture = GuideFixture()
        return tour ? fixture.makeTour() : fixture.makeSetup(firstRun: fixture.current.settings.setupState == .pending)
    }

    private override init() {
        let rule = SetupChoice(id: "fixture-rule", name: "Synthetic project", description: "Match any condition",
                               symbol: "line.3.horizontal.decrease.circle", sample: "Test a sample in Filters", isCustom: true)
        let custom = CommandLine.arguments.contains("--paper-guide-custom-rule")
        let catalog = PaperNestCatalog.make(available: TransformConfig.empty.availableTransforms(),
                                            custom: custom ? [rule] : [])
        self.catalog = catalog
        var settings = AppSettings.default
        if let options = try? FixtureConfiguration() {
            if options.design { settings = .fresh }
            settings.appAppearance = options.settings.appAppearance
        }
        settings.autoPasteEnabled = CommandLine.arguments.contains("--paper-guide-paste")
        // The first run of a new install offers the login item.
        settings.launchAtLogin = true
        settings.watchedFolders = []
        settings.screenshotAutoCaptureEnabled = false
        settings.showUpdateNotesOnLaunch = true
        settings.lockOnScreenLock = false
        settings.exportTextPreference = .automatic
        if custom {
            settings.activitySelections.filters = "custom"
            settings.activitySelections.customFilters = ["fixture-rule", "text", "link", "code"]
        }
        if let activity = Self.option("--paper-guide-activity") {
            settings.activitySelections.selectedActivities = [activity]
            settings.activitySelections.filters = activity
            settings.activitySelections.transforms = activity
        }
        let layout = Self.option("--paper-guide-layout").flatMap(SetupLayout.init(rawValue:)) ?? .side
        layout.apply(to: &settings)
        if let rows = Self.option("--paper-guide-rows").flatMap(Int.init) { settings.quickStripRows = rows }
        let skipped = CommandLine.arguments.contains("--paper-guide-skipped")
        settings.setupState = skipped ? .skipped : .pending
        if skipped {
            settings.activitySelections.selectedActivities = ["code"]
            settings.activitySelections.filters = "code"
            settings.activitySelections.transforms = "code"
        }
        current = catalog.snapshot(settings)
        super.init()
        if let step = Self.option("--paper-guide-step").flatMap(Int.init) { pending = openedDraft(at: step - 1) }
    }

    private static func option(_ name: String) -> String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    private var status: SetupStatus {
        SetupStatus(awaitingSetup: current.settings.setupState == .pending,
                    paused: CommandLine.arguments.contains("--paper-guide-paused"),
                    canPaste: CommandLine.arguments.contains("--paper-guide-allowed")
                        || !CommandLine.arguments.contains("--paper-guide-paste"),
                    offersLogin: current.settings.setupState == .pending,
                    namesHidden: CommandLine.arguments.contains("--paper-guide-names-hidden"))
    }

    /// The guide keeps its step private, so a screenshot opens a saved draft that stands on it.
    private func openedDraft(at step: Int) -> SetupDraft? {
        var saved: SetupDraft?
        SetupView.makeWindow(catalog: catalog, snapshot: { self.current }, firstRun: true,
                             onFinish: { _ in false }, onSkip: { _ in }, onCancel: { saved = $0 }).close()
        guard let saved, let bytes = try? JSONEncoder().encode(saved),
              var fields = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] else { return nil }
        fields["step"] = step
        guard let edited = try? JSONSerialization.data(withJSONObject: fields) else { return nil }
        return try? JSONDecoder().decode(SetupDraft.self, from: edited)
    }

    private func acceptsChange() async -> Bool {
        await Task.yield()
        guard !Task.isCancelled else { return false }
        if rejectNext {
            rejectNext = false
            return false
        }
        return true
    }

    /// The app's own review of a smaller history, on 25 records in memory.
    private func confirmsLimit(_ limit: Int) async -> Bool {
        guard limit < current.settings.maxItems else { return true }
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        guard let store = try? ClipStore(databasePath: ":memory:", crypto: crypto),
              (try? await CleanupFixture.seed(store, crypto: crypto)) != nil,
              let plan = try? await store.planCapacity(maxItems: limit) else { return false }
        guard plan.removalCount > 0 else { return true }
        return await limitReview.ask(plan, saved: current.settings.maxItems, needsAuthentication: plan.includesProtected,
                                     on: secondary ?? NSApp.windows.first { $0.title == "Set Up CopyFrost" })
    }

    private func sizeGuide(_ window: NSWindow) {
        guard CommandLine.arguments.contains("--paper-guide-compact"), let screen = window.screen ?? NSScreen.main else {
            return
        }
        let visible = screen.visibleFrame
        let size = NSSize(width: 792, height: 605)
        let origin = NSPoint(x: (visible.midX - size.width / 2).rounded(),
                             y: (visible.midY - size.height / 2).rounded())
        window.setFrame(NSRect(origin: origin, size: size), display: false)
    }

    private func makeSetup(firstRun: Bool) -> NSWindow {
        let window = SetupView.makeWindow(
            catalog: catalog, snapshot: { self.current }, status: { self.status }, firstRun: firstRun, resume: pending,
            onLaunchAtLogin: { self.current.settings.launchAtLogin = $0 },
            onFinish: { value in
                guard await self.acceptsChange(), await self.confirmsLimit(value.settings.maxItems) else { return false }
                var settings = value.appliedSettings
                settings.setupState = .finished
                self.current = self.catalog.snapshot(settings)
                self.pending = nil
                self.showOutcome("finished")
                return true
            },
            onSkip: { draft in
                self.current.settings.setupState = .skipped
                self.pending = draft
                self.showOutcome("skipped")
            },
            onCancel: { draft in
                self.secondary = nil
                if draft != nil { self.pending = draft }
                if let updates = self.updates {
                    self.activate(updates)
                } else {
                    self.showOutcome("cancelled")
                }
            }
        )
        let origin = firstRun ? "first" : pending == nil ? "reopened" : "resumed"
        window.setAccessibilityIdentifier("fixture.guide.setup." + origin)
        sizeGuide(window)
        return window
    }

    private func makeTour() -> NSWindow {
        let tour = WhatsNewTour(
            catalog: catalog, snapshot: { self.current },
            onApply: { change in
                guard await self.acceptsChange() else { return false }
                change.apply(to: &self.current)
                self.current = self.catalog.snapshot(self.current.appliedSettings)
                self.applied += 1
                self.updateTourIdentifier()
                return true
            },
            onSetup: {
                self.updates?.orderOut(nil)
                self.showSecondary(self.makeSetup(firstRun: false))
            },
            // The fixture has no Settings or History window. The links show and do nothing.
            onEditFilter: {}, onEditPins: {}, onOpenHistory: {}, canPaste: { true }
        )
        let notes = ReleaseNotes(versions: [
            "1.0": .init(features: ["Activity sets and History layouts"], fixes: [])
        ])
        let window = WhatsNewView.makeWindow(
            currentVersion: "1.0", notes: notes,
            suppressAutoPopup: Binding(
                get: { !self.current.settings.showUpdateNotesOnLaunch },
                set: { suppressed in
                    self.current.settings.showUpdateNotesOnLaunch = !suppressed
                    self.updateTourIdentifier()
                }
            ), tour: tour
        )
        updates = window
        updateTourIdentifier()
        sizeGuide(window)
        return window
    }

    private func updateTourIdentifier() {
        let automatic = current.settings.showUpdateNotesOnLaunch ? "auto" : "manual"
        let layout = SetupLayout(settings: current.settings).rawValue
        updates?.setAccessibilityIdentifier(
            "fixture.guide.tour.\(applied).\(current.textFormat.rawValue).\(layout).\(automatic)"
        )
    }

    // Setup closes before calling its owner. Keep its outcome observable without saving preferences.
    private func showOutcome(_ event: String) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 135),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Setup result"
        window.isReleasedWhenClosed = false
        let expected = current.activities.isEmpty ? catalog.basic.id : current.activities.first
        let activity: String
        if let expected, let set = catalog.activity(expected), current.activities.count <= 1,
           current.filters.ids == set.filters, current.transforms.ids == set.transforms {
            activity = set.id
        } else {
            activity = "other"
        }
        let layout = SetupLayout(settings: current.settings).rawValue
        window.setAccessibilityIdentifier("fixture.guide.\(event).\(activity).\(layout)")

        let result = NSTextField(labelWithString: "Setup \(event)")
        let stack = NSStackView(views: [result])
        stack.orientation = .vertical
        stack.spacing = 12
        if pending != nil {
            let resume = NSButton(title: "Resume setup", target: self, action: #selector(resumeSetup))
            resume.setAccessibilityIdentifier("fixture.guide.resume")
            stack.addArrangedSubview(resume)
        }
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 380, height: 135))
        content.addSubview(stack)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor)
        ])
        window.contentView = content
        window.center()
        showSecondary(window)
    }

    @objc private func resumeSetup() {
        guard pending != nil else { return }
        secondary?.close()
        showSecondary(makeSetup(firstRun: false))
    }

    private func showSecondary(_ window: NSWindow) {
        secondary = window
        activate(window)
    }

    private func activate(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
#endif
