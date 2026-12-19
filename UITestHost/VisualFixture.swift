// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import SwiftUI
import CopyNestCore
import CopyNestUI

@MainActor
final class VisualFixture {
    private let history: FixtureHistory
    private var options: FixtureConfiguration { history.options }
    private var window: NSWindow?
    private var menu: MenuBarController?
    private var recent: [HistoryRow] = []
    private var selected: UUID?
    private var masked: Bool
    private var manualOrder = false
    private var generation = UUID()

    init(history: FixtureHistory) {
        self.history = history
        masked = history.options.masked
    }

    func show() async throws {
        NSApp.activate()
        if let section = options.scene.section {
            let logs = section == .logs ? try await sampleLogs() : nil
            showWindow("CopyNest Settings", view: FixtureSettings(initial: options.settings, logs: logs),
                       size: NSSize(width: SettingsLayout.windowIdealWidth, height: SettingsLayout.windowIdealHeight))
        } else if options.scene == .terminalReview || options.scene == .colorReview {
            let terminal = options.scene == .terminalReview
            let input = terminal
                ? "- Finished. Reviewed the lake guide and the route. - Verified. The trail is open. - Next. Print the map."
                : "#0A84FF"
            var proposal = TransformOptions()
            proposal.terminalWidth = .columns(64)
            proposal.colorFormat = .cmyk
            let review = TransformPreviewPane(
                original: input, transform: .builtin(terminal ? .terminalLayout : .colorFormat), options: proposal,
                onUse: { _, _ in NSApp.terminate(nil) }, onReplace: { _ in NSApp.terminate(nil) },
                onCancel: { [weak self] in self?.window?.orderOut(nil) }
            )
            showWindow("Transform", view: review, size: NSSize(width: 560, height: 500))
        } else if options.scene == .about {
            showWindow("About CopyNest", view: AboutView(
                versionLine: "Version 0.1.0 (build 1)", onWebsite: {}, onSource: {}, onLicense: {},
                onWhatsNew: {}, onAcknowledgements: {}
            ))
        } else {
            try await showMenu()
        }
    }

    private func sampleLogs() async throws -> LogsViewModel {
        let store = LogStore(dbQueue: history.store.dbQueue, policy: .debug)
        let now = Date()
        let notice = UserNotice.clipboardAccessNeeded()
        let timeline = [
            LogEntry(timestamp: now.addingTimeInterval(-240), level: .info, category: "lifecycle",
                     source: .app, message: "CopyNest started"),
            LogEntry(timestamp: now.addingTimeInterval(-180), level: .info, category: "settings",
                     source: .app, message: "Preview pane enabled"),
            LogStore.makeEntry(for: NoticeLogEvent(notice: notice, transition: .posted),
                               now: now.addingTimeInterval(-120)),
            LogEntry(timestamp: now.addingTimeInterval(-60), level: .debug, category: "maintenance",
                     source: .app, message: "History maintenance completed")
        ]
        for entry in timeline { await store.append(entry) }
        let resolved = options.after
        if resolved {
            await store.append(LogStore.makeEntry(for: NoticeLogEvent(notice: notice, transition: .resolved), now: now))
        }
        let entries = try await store.readRecent(limit: 10, source: nil, minLevel: nil)
        guard entries.count == timeline.count + (resolved ? 1 : 0) else {
            throw FixtureConfiguration.Failure.inconsistentSeed
        }
        return LogsViewModel(store: store, live: { resolved ? [] : [NoticeEntry(notice: notice)] })
    }

    private func showMenu() async throws {
        let controller = MenuBarController { [weak self] action in
            switch action {
            case .quit, .pasteClip: NSApp.terminate(nil)
            case .about:
                guard let self else { return }
                self.showWindow("About CopyNest", view: AboutView(
                    versionLine: "Version 0.1.0 (build 1)", onWebsite: {}, onSource: {}, onLicense: {},
                    onWhatsNew: {}, onAcknowledgements: {}
                ))
            default: break
            }
        }
        menu = controller
        if options.scene == .mediaMenu {
            controller.thumbnailProvider = { [weak self] id in
                guard let self, !masked, !options.locked, let row = recent.first(where: { $0.id == id })
                else { return nil }
                return await self.history.thumbnail(for: row)
            }
        }
        controller.onPlainPaste = { _ in NSApp.terminate(nil) }
        controller.onRepeatTransform = { _ in NSApp.terminate(nil) }
        controller.onClipAction = { [weak self] action in self?.handle(action) }
        controller.onToggleMaskRecords = { [weak self] in
            guard let self else { return }
            masked.toggle()
            selected = nil
            recent = []
            publish()
            refresh()
        }
        controller.onPopoverDidClose = { [weak self] in
            self?.generation = UUID()
            self?.recent = []
            self?.selected = nil
        }
        try await reload()
        controller.onPopoverWillShow = { [weak self] in
            guard let self else { return }
            if recent.isEmpty && !options.locked && options.scene != .firstUse { refresh() }
            else { publish() }
        }
        if options.scene == .menu || options.scene == .proxies || options.scene == .mediaMenu {
            // The status bar button gets its screen coordinates after AppKit has presented it.
            // Avoid anchoring the popover to the temporary offscreen window used at launch.
            for _ in 0..<80 {
                if controller.hasVisibleStatusAnchor { break }
                try await Task.sleep(for: .milliseconds(50))
            }
            guard controller.hasVisibleStatusAnchor else { throw FixtureConfiguration.Failure.inconsistentSeed }
            controller.openPopover(focusing: nil)
        }
    }

    private func handle(_ action: MenuBarController.ClipAction) {
        guard let menu, menu.isPopoverShown, !options.locked else { return }
        let visible = menu.visibleClipIDs
        switch action {
        case .select(let id) where visible.contains(id):
            selected = id
            publish()
        case .togglePin(let id) where visible.contains(id) && options.scene != .proxies:
            selected = id
            refresh { try await self.history.togglePin(id) }
        case .move(let id, let to) where !masked && options.scene != .proxies:
            guard visible.contains(id), visible.contains(to) else { return }
            refresh {
                guard try await self.history.store.move(id: id, to: to, visibleIDs: visible, menu: true)
                else { throw FixtureConfiguration.Failure.inconsistentSeed }
            }
        default: break
        }
    }

    private func refresh(after mutation: @escaping @MainActor () async throws -> Void = {}) {
        generation = UUID()
        let current = generation
        Task {
            do {
                try await mutation()
                guard generation == current else { return }
                try await reload()
            } catch { NSApp.terminate(nil) }
        }
    }

    private func reload() async throws {
        let current = generation
        let rows: [HistoryRow]
        if options.locked || options.scene == .firstUse { rows = [] }
        else if options.scene == .proxies { rows = proxyRows() }
        else { rows = try await history.query.recent(limit: 5, includePreviews: !masked) }
        let manual = try await history.query.manualMenuOrder()
        guard generation == current else { return }
        manualOrder = manual
        recent = rows
        publish()
    }

    /// Menu presentation only. No path, bookmark, file lookup or Finder action is involved.
    private func proxyRows() -> [HistoryRow] {
        let states: [FileAvailability] = options.after
            ? [.available, .inBin, .deleted, .unavailable] : Array(repeating: .available, count: 4)
        return states.enumerated().map { index, status in
            HistoryRow(id: history.ids[index], primaryType: .file, sourceBundleID: nil, sourceAppName: nil,
                       capturedAt: Date().addingTimeInterval(-60), expiresAt: nil, pinned: false, redacted: false,
                       byteSize: 0, preview: "", labels: [], quickNumber: index + 1,
                       isProxy: true, fileAvailability: status)
        }
    }

    private func publish() {
        let first = options.scene == .firstUse
        menu?.updateState(
            itemCount: options.scene == .proxies ? recent.count : history.ids.count,
            paused: false, captureEnabled: !first, isLocked: options.locked, recentClips: recent,
            isMaskedForRecording: masked, captureClipboardImages: true, updateAvailable: false,
            listedNotices: options.notices, inbox: options.notices.map { NoticeEntry(notice: $0) },
            badgeSeverity: first ? .permission : nil,
            menuRecentItemCount: 5, menuPasteOnSelect: false,
            isRecordingDetected: options.recording, maskRecords: first || options.locked ? nil : masked,
            manualMenuOrder: manualOrder, selectedClipID: selected
        )
    }

    private func showWindow<Content: View>(_ title: String, view: Content, size: NSSize? = nil) {
        let surface = NSWindow(contentViewController: NSHostingController(rootView: view))
        surface.title = title
        surface.styleMask = [.titled, .closable, .resizable]
        surface.isReleasedWhenClosed = false
        if let content = surface.contentView { surface.setContentSize(size ?? content.fittingSize) }
        ScreenCaptureExclusion.apply(to: surface)
        surface.center()
        window = surface
        NSApp.activate()
        surface.makeKeyAndOrderFront(nil)
    }
}

private struct FixtureSettings: View {
    @State private var settings: AppSettings
    @State private var transforms = TransformConfig.empty
    private let permissions: PermissionsViewModel
    private let logs: LogsViewModel?

    init(initial: AppSettings, logs: LogsViewModel?) {
        _settings = State(initialValue: initial)
        self.logs = logs
        permissions = PermissionsViewModel(
            accessibilityGranted: { false }, clipboardAccess: { .unknown },
            requestAccessibilityPrompt: { false }, openURL: { _ in }
        )
    }

    var body: some View {
        SettingsView(settings: $settings, makeLogsViewModel: { logs },
                     makePermissionsViewModel: { permissions }, transforms: $transforms)
    }
}
#endif
