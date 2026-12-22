// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import SwiftUI
import CopyNestCore
import CopyNestUI

@MainActor
final class GuideFixture: NSObject {
    private let catalog: SetupCatalog
    private var current: SetupSnapshot
    private var pending: SetupDraft?
    private var applied = 0
    private var rejectNext = CommandLine.arguments.contains("--paper-guide-reject-once")
    private weak var updates: NSWindow?
    private var secondary: NSWindow?

    static func window(tour: Bool) -> NSWindow {
        guard Guest.isEnabled, Bundle.main.bundleIdentifier == Guest.hostID else { exit(EXIT_FAILURE) }
        let fixture = GuideFixture()
        return tour ? fixture.makeTour() : fixture.makeSetup(firstRun: fixture.current.settings.setupState == .pending)
    }

    private override init() {
        let catalog = PaperNestCatalog.make(available: TransformConfig.empty.availableTransforms())
        self.catalog = catalog
        var settings = AppSettings.default
        if let options = try? FixtureConfiguration() { settings.appAppearance = options.settings.appAppearance }
        settings.watchedFolders = []
        settings.screenshotAutoCaptureEnabled = false
        settings.showUpdateNotesOnLaunch = true
        settings.lockOnScreenLock = false
        settings.exportTextPreference = .automatic
        SetupLayout.side.apply(to: &settings)
        let skipped = CommandLine.arguments.contains("--paper-guide-skipped")
        settings.setupState = skipped ? .skipped : .pending
        if skipped {
            settings.activitySelections.selectedActivities = ["code"]
            settings.activitySelections.filters = "code"
            settings.activitySelections.transforms = "code"
        }
        current = catalog.snapshot(settings, captureEnabled: skipped)
        super.init()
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
            catalog: catalog, snapshot: { self.current }, firstRun: firstRun, resume: pending,
            onFinish: { value in
                guard await self.acceptsChange() else { return false }
                var settings = value.appliedSettings
                settings.setupState = .finished
                self.current = self.catalog.snapshot(settings, captureEnabled: value.captureEnabled)
                self.pending = nil
                self.showOutcome("finished")
                return true
            },
            onSkip: { draft in
                self.current.settings.setupState = .skipped
                self.pending = draft
                self.showOutcome("skipped")
            },
            onCancel: {
                self.secondary = nil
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
                self.current = self.catalog.snapshot(self.current.appliedSettings, captureEnabled: self.current.captureEnabled)
                self.applied += 1
                self.updateTourIdentifier()
                return true
            },
            onSetup: {
                self.updates?.orderOut(nil)
                self.showSecondary(self.makeSetup(firstRun: false))
            }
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
        let capture = current.captureEnabled ? "on" : "off"
        let layout = SetupLayout(settings: current.settings).rawValue
        window.setAccessibilityIdentifier("fixture.guide.\(event).\(activity).\(capture).\(layout)")

        let result = NSTextField(labelWithString: "Setup \(event) · Sample capture \(capture)")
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
