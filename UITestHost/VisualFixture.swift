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
    private var notesWindow: NSWindow?
    private var suppressUpdatePopup = false
    private var quitSource: DispatchSourceSignal?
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
        NSApp.activate(ignoringOtherApps: true)
        if let files = history.originals {
            // The visual runner ends each fixture with SIGTERM. Drop only these generated samples.
            signal(SIGTERM, SIG_IGN)
            let quit = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
            quit.setEventHandler {
                files.close()
                NSApp.terminate(nil)
            }
            quitSource = quit
            quit.resume()
            _ = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                                     object: nil, queue: .main) { [weak files] _ in
                files?.close()
            }
        }
        if let section = options.scene.section {
            let logs = section == .logs ? try await sampleLogs() : nil
            showWindow("CopyNest Settings", view: FixtureSettings(
                initial: options.settings, logs: logs, signal: { [weak self] action in
                    self?.window?.setAccessibilityIdentifier("fixture." + action)
                }
            ),
                       size: NSSize(width: options.smallSettings ? SettingsLayout.windowMinWidth : SettingsLayout.windowIdealWidth,
                                    height: options.smallSettings ? SettingsLayout.windowMinHeight : SettingsLayout.windowIdealHeight))
        } else if options.scene == .terminalReview || options.scene == .colorReview {
            let terminal = options.scene == .terminalReview
            // The negative control retains the original link-heavy sample. The standard
            // case is ordinary prose and passes through the same production review policy.
            let route = options.restrictedResult ? "https://example.invalid/guide/lake/west" : "https://example.org"
            let timetable = options.restrictedResult ? "https://example.invalid/sailing/times" : "https://example.com"
            let example = """
            - Finished. Reviewed the lake guide and the route. The next edition includes the boat schedule, \
            meeting point and the access notes for the western trail. A printable version will be available \
            in the morning. Route notes (\(route)) - Verified. The trail is \
            open and the boat runs on the usual timetable. We checked the weather, equipment and the way \
            back to the station. Meet at the western jetty. The last boat leaves before sunset. \
            Schedule (\(timetable)) - Next. Print the map. Pack a notebook, water \
            and a spare flashlight. Confirm the final group number with the guide before leaving the office.
            """
            let input = terminal ? example : "#0A84FF"
            var proposal = TransformOptions()
            proposal.terminalWidth = .columns(options.gallery ? 80 : 64)
            proposal.colorFormat = .cmyk
            let initial = Transform.builtin(terminal ? .terminalLayout : .colorFormat)
            showReview(input: input, initial: initial, proposal: proposal)
        } else if options.scene == .about {
            showAbout()
        } else {
            try await showMenu()
        }
    }

    private func showReview(input: String, initial: Transform, proposal: TransformOptions) {
        let surface = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        let review = TransformReviewContainer(
            original: input, initial: initial, options: proposal,
            transforms: TransformConfig.empty.availableTransforms(), canPaste: true,
            onUse: { _, _, _ in NSApp.terminate(nil) }, onReplace: { _, _ in NSApp.terminate(nil) },
            onCancel: { [weak surface] in surface?.orderOut(nil) },
            onResize: { [weak surface] size in
                if let surface { TransformReviewContainer.resize(surface, to: size) }
            }
        )
        surface.isReleasedWhenClosed = false
        TransformReviewContainer.install(review, in: surface, initial: initial)
        surface.center()
        window = surface
        surface.makeKeyAndOrderFront(nil)
    }

    private func sampleLogs() async throws -> LogsViewModel {
        let store = LogStore(dbQueue: history.store.dbQueue, policy: .debug)
        let now = Date()
        let notice = UserNotice.clipboardAccessNeeded()
        let timeline = [
            LogEntry(timestamp: now.addingTimeInterval(-540), level: .info, category: "settings",
                     source: .app, message: "Recording preferences updated"),
            LogEntry(timestamp: now.addingTimeInterval(-480), level: .info, category: "settings",
                     source: .app, message: "Image thumbnails enabled"),
            LogEntry(timestamp: now.addingTimeInterval(-420), level: .info, category: "settings",
                     source: .app, message: "Quick strip layout updated"),
            LogEntry(timestamp: now.addingTimeInterval(-360), level: .debug, category: "maintenance",
                     source: .app, message: "Expiration check completed"),
            LogEntry(timestamp: now.addingTimeInterval(-300), level: .info, category: "lifecycle",
                     source: .app, message: "CopyNest stopped"),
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

    private func showAbout() {
        showWindow("About CopyNest", view: AboutView(
            versionLine: "Version 0.1.0 (build 1)", onWebsite: {}, onSource: {}, onLicense: {},
            onWhatsNew: { [weak self] in self?.showUpdates() }, onAcknowledgements: {}
        ))
    }

    private func showUpdates() {
        if notesWindow == nil {
            let suppress = Binding(get: { [weak self] in self?.suppressUpdatePopup ?? false },
                                   set: { [weak self] value in
                                       self?.suppressUpdatePopup = value
                                       self?.notesWindow?.setAccessibilityIdentifier(value ? "fixture.updates.off" : "fixture.updates.on")
                                   })
            notesWindow = WhatsNewView.makeWindow(
                currentVersion: options.unversioned ? nil : "0.1.0",
                notes: options.missingNotes ? ReleaseNotes(versions: [:]) : ReleaseNotesLoader().notes,
                suppressAutoPopup: suppress
            )
        }
        NSApp.activate(ignoringOtherApps: true)
        notesWindow?.makeKeyAndOrderFront(nil)
    }

    private func showMenu() async throws {
        let controller = MenuBarController { [weak self] action in
            switch action {
            case .quit, .pasteClip: NSApp.terminate(nil)
            case .about: self?.showAbout()
            case .whatsNew: self?.showUpdates()
            default: break
            }
        }
        menu = controller
        if options.scene == .mediaMenu || options.gallery {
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
        case .transform(let id, let revision, let choice):
            guard !masked, visible.contains(id), let row = recent.first(where: { $0.id == id }),
                  !row.isProtected, row.isAvailable, row.revision == revision,
                  let match = TransformConfig.empty.availableTransforms().first(where: { $0.id == choice }) else {
                NSApp.terminate(nil)
                return
            }
            Task {
                guard let detail = try? await history.query.fullPreview(for: id, revision: revision),
                      case .text(let input) = detail.body else { NSApp.terminate(nil); return }
                showReview(input: input, initial: match, proposal: .init())
            }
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
        else if options.scene == .proxies && !options.gallery { rows = proxyRows() }
        else { rows = try await history.query.recent(limit: 5, includePreviews: !masked) }
        let manual = try await history.query.manualMenuOrder()
        guard generation == current else { return }
        manualOrder = manual
        if options.gallery, selected == nil, !rows.isEmpty {
            let focus = options.scene == .proxies ? (options.after ? 1 : 2) : (options.scene == .menu && options.after ? 1 : 0)
            selected = rows.indices.contains(focus) ? rows[focus].id : rows.first?.id
        }
        recent = rows
        publish()
    }

    /// The small callback-only scene has no file access. Gallery mode uses seeded file references.
    private func proxyRows() -> [HistoryRow] {
        let states: [FileAvailability] = options.after
            ? [.available, .inBin, .deleted, .unavailable] : Array(repeating: .available, count: 4)
        let names = ["Project notes.txt", "Studio assets.zip", "Lake at dusk.png", "Sunset sail.mp4"]
        let types: [PrimaryType] = [.file, .file, .image, .video]
        return states.enumerated().map { index, status in
            HistoryRow(id: history.ids[index], primaryType: types[index], sourceBundleID: nil, sourceAppName: nil,
                       capturedAt: Date().addingTimeInterval(-60), expiresAt: nil, pinned: false, redacted: false,
                       byteSize: 0, preview: "", labels: [], quickNumber: index + 1,
                       revision: history.ids[index], isProxy: true, fileAvailability: status, referenceName: masked ? nil : names[index])
        }
    }

    private func publish() {
        let first = options.scene == .firstUse
        menu?.updateState(
            itemCount: options.scene == .proxies && !options.gallery ? recent.count : history.ids.count,
            paused: false, captureEnabled: !first, isLocked: options.locked, recentClips: recent,
            isMaskedForRecording: masked, captureClipboardImages: options.settings.captureClipboardImages,
            captureVideo: options.settings.captureVideo, watchFolderVideos: options.settings.watchFolderVideos,
            screenshotAutoCaptureEnabled: options.settings.screenshotAutoCaptureEnabled,
            watchedFolderCount: options.settings.watchedFolders.count, updateAvailable: false,
            listedNotices: options.notices, inbox: options.notices.map { NoticeEntry(notice: $0) },
            badgeSeverity: first ? .permission : nil,
            menuRecentItemCount: 5, menuPasteOnSelect: options.pasteOnClick,
            showImageThumbnails: options.settings.showImageThumbnails,
            isRecordingDetected: options.recording,
            maskRecords: first || options.locked || (options.gallery && !options.masked) ? nil : masked,
            manualMenuOrder: manualOrder, selectedClipID: selected,
            availableTransforms: TransformConfig.empty.availableTransforms(),
            menuRowButtons: options.settings.menuRowButtons,
            contentFont: options.settings.contentFont, contentFontSize: options.settings.contentFontSize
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
        NSApp.activate(ignoringOtherApps: true)
        surface.makeKeyAndOrderFront(nil)
        if let offset = options.settingsOffset {
            FixtureScroll.position(surface, at: offset)
        }
    }
}

private struct FixtureSettings: View {
    @State private var settings: AppSettings
    @State private var transforms = TransformConfig.empty
    private let permissions: PermissionsViewModel
    private let logs: LogsViewModel?

    let signal: (String) -> Void

    init(initial: AppSettings, logs: LogsViewModel?, signal: @escaping (String) -> Void) {
        self.signal = signal
        _settings = State(initialValue: initial)
        self.logs = logs
        permissions = PermissionsViewModel(
            accessibilityGranted: { false }, clipboardAccess: { .unknown },
            settingsSnapshot: { initial },
            requestAccessibilityPrompt: { false }, openURL: { _ in }
        )
    }

    var body: some View {
        SettingsView(
            settings: $settings, onClearUnpinned: { signal("clear") },
            makeLogsViewModel: { logs }, makePermissionsViewModel: { permissions }, transforms: $transforms,
            onReviewTerminal: { signal("terminal") }, onReset: { signal("reset") },
            onRestoreSize: { signal("restore") }, onOpenHistory: { signal("history") },
            recordingAccessGranted: { false }, onRequestRecordingAccess: { signal("recording") }
        )
    }
}
#endif
