// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import Combine
import SwiftUI
import CopyFrostCore
import CopyFrostUI

@MainActor
final class VisualFixture {
    private let history: FixtureHistory
    private var options: FixtureConfiguration { history.options }
    private var window: NSWindow?
    private var notesWindow: NSWindow?
    private var suppressUpdatePopup = false
    private var settings: AppSettings
    private var libraryConfig = TransformConfig.empty
    private var menu: MenuBarController?
    private var recent: [HistoryRow] = []
    var previewHistory: ((AppSettings, TransformConfig, String?) -> Void)?
    private var selected: UUID?
    private var masked: Bool
    private var manualOrder = false
    private var reminderHidden = false
    private var generation = UUID()
    private lazy var cleanup = CleanupFixture.controller(history.store, settings: settings) { [weak self] in
        guard let self else { return true }
        return options.locked || masked
    }

    init(history: FixtureHistory) {
        self.history = history
        settings = history.options.settings
        masked = history.options.masked
    }

    func show() async throws {
        NSApp.activate(ignoringOtherApps: true)
        if let section = options.scene.section {
            if options.libraryExamples {
                // In-memory editor examples. Opening a row must not run or save either recipe.
                let samples = """
                {"userScripts":[],"rulesByBundleID":{},"recipes":[
                    {"id":"551152D8-F7AD-435D-BCA0-65136D38EE79","name":"Review title",
                     "source":"lowercase()","mode":"Steps","enabled":true},
                    {"id":"3259AA63-E4A9-45FC-AA0A-5E147CE9336F","name":"Review code",
                     "source":"def transform(text): return text","mode":"Code","enabled":true}
                ]}
                """
                libraryConfig = try JSONDecoder().decode(TransformConfig.self, from: Data(samples.utf8))
            }
            let logs = section == .logs ? try await sampleLogs() : nil
            if section == .cleanup {
                if options.design {
                    try await history.seedGallery()
                    if options.largeHistory { try await history.seedMany(2_000) }
                } else {
                    _ = try await CleanupFixture.seed(history.store, crypto: history.crypto)
                }
            }
            if section == .capture && options.gallery { try await history.seedGallery() }
            showSettings(logs: logs)
            if section == .capture && options.gallery && options.after {
                Task { @MainActor in await Self.reviewSampleLimit(history, on: window) }
            }
        } else if options.scene == .filterEditor {
            showWindow("New filter", view: ActivityFilterEditor(
                existingNames: [], onSave: { _ in NSApp.terminate(nil) },
                onCancel: { [weak self] in self?.window?.orderOut(nil) }
            ))
        } else if let sample = options.sample {
            var proposal = TransformOptions()
            proposal.colorFormat = .rgb
            showReview(input: sample.input, initial: .builtin(sample.transform), proposal: proposal)
        } else if [.jsonReview, .textReview, .invalidReview].contains(options.scene) {
            let quotes = options.scene == .textReview
            let input = quotes ? "  “Save   the   first draft.”   \n  We’ll meet at   three.  "
                : (options.scene == .invalidReview ? "Hey team. Pushed the fix for the rate-limiter retry storm." :
                    #"{"region":"west","timeout":30,"retry":{"limit":5,"delay":2},"enabled":true}"#)
            showReview(input: input, initial: .builtin(quotes ? .straightQuotes : .jsonPretty),
                       proposal: TransformOptions())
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

    /// The sheet a lower history limit opens, over Settings or Setup, with synthetic records.
    static func reviewSampleLimit(_ history: FixtureHistory, on window: NSWindow?) async {
        guard let plan = try? await history.store.planCapacity(maxItems: 3), plan.removalCount > 0 else {
            NSApp.terminate(nil)
            return
        }
        _ = await HistoryLimitReview().ask(plan, saved: 25, needsAuthentication: plan.includesProtected, on: window)
    }

    func showPanelSettings(_ route: SettingsRoute, in panel: PanelWindow, model: HistoryPanelViewModel) {
        settings = model.settings
        masked = model.isMaskedForRecording
        showSettings(route: route, parent: panel)
    }

    private func showSettings(logs: LogsViewModel? = nil, route: SettingsRoute? = nil, parent: PanelWindow? = nil) {
        if let route {
            UserDefaults.standard.set(route.section.rawValue, forKey: SettingsSection.selectionDefaultsKey)
        }
        // Pictures show the result of the design's sample. Tests keep the missing service.
        var answer: (@Sendable (TransformDraft) -> String)?
        if options.steps != nil {
            answer = { draft in draft.sample.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
        }
        let view = FixtureSettings(
            initial: settings, config: libraryConfig, fallbackPanes: options.fallbackPanes,
            logs: logs, part: options.settingsPart,
            blocked: options.locked || masked, historyFull: options.historyFull, cleanup: cleanup,
            store: history.store, granted: options.design, language: options.language,
            previewHistory: previewHistory,
            changed: { [weak self] in self?.settings = $0 },
            signal: { [weak self] action in self?.window?.setAccessibilityIdentifier("fixture." + action) }
        )
        .environment(\.transformAnswer, answer)
        .onReceive(NotificationCenter.default.publisher(for: SettingsView.navigate)) { [weak self] notice in
            guard let route, notice.object as? String == route.destination else { return }
            self?.window?.setAccessibilityIdentifier("fixture.route." + route.destination)
        }
        let size = NSSize(width: options.smallSettings ? SettingsLayout.windowMinWidth : SettingsLayout.windowIdealWidth,
                          height: options.smallSettings ? SettingsLayout.windowMinHeight : SettingsLayout.windowIdealHeight)
        showWindow("CopyFrost Settings", view: view, size: size, parent: parent)
        if let route {
            Task { @MainActor [weak window] in
                await Task.yield()
                guard window?.isVisible == true,
                      UserDefaults.standard.string(forKey: SettingsSection.selectionDefaultsKey) == route.section.rawValue
                else { return }
                route.reveal()
            }
        }
        if options.recipeOptions {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(130))
                SettingsView.reveal("transforms.custom")
            }
        }
    }

    private func showReview(input: String, initial: Transform, proposal: TransformOptions) {
        let surface = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        let review = TransformReviewContainer(
            original: input, initial: initial, options: proposal,
            transforms: TransformConfig.empty.availableTransforms(), canPaste: options.autoPaste,
            onUse: { _, _, _ in NSApp.terminate(nil) }, onReplace: { _, _ in NSApp.terminate(nil) },
            onCancel: { [weak surface] in surface?.orderOut(nil) },
            onResize: { [weak surface] size in
                if let surface { TransformReviewContainer.resize(surface, to: size) }
            },
            onOpenSettings: { [weak self, weak surface] route in
                surface?.orderOut(nil)
                self?.showSettings(route: route)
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
                     source: .app, message: "CopyFrost stopped"),
            LogEntry(timestamp: now.addingTimeInterval(-240), level: .info, category: "lifecycle",
                     source: .app, message: "CopyFrost started"),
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
        showWindow("About CopyFrost", view: AboutView(
            versionLine: AboutCopy.versionLine(short: "0.9.1", build: "2"), onWebsite: {}, onSource: {}, onLicense: {},
            onWhatsNew: { [weak self] in self?.showUpdates() },
            onAcknowledgements: { [weak self] in
                self?.showWindow("Acknowledgements", view: AcknowledgementsView(focus: nil))
            },
            onPrivacy: {},
            onSetup: { [weak self] in self?.showGuide() }, onSettings: { [weak self] in self?.showSettings() },
            iconAppearance: settings.iconAppearance
        ))
    }

    private func showGuide() {
        let guide = GuideFixture.window(tour: false)
        notesWindow = guide
        guide.makeKeyAndOrderFront(nil)
    }

    private func showUpdates() {
        if notesWindow == nil {
            let suppress = Binding(get: { [weak self] in self?.suppressUpdatePopup ?? false },
                                   set: { [weak self] value in
                                       self?.suppressUpdatePopup = value
                                       self?.notesWindow?.setAccessibilityIdentifier(value ? "fixture.updates.off" : "fixture.updates.on")
                                   })
            notesWindow = WhatsNewView.makeWindow(
                currentVersion: options.unversioned ? nil : "0.9.1",
                notes: options.missingNotes ? ReleaseNotes(versions: [:])
                    : ReleaseNotes(versions: ReleaseNotesLoader().notes.versions.filter { $0.key == "0.9.1" }),
                suppressAutoPopup: suppress
            )
        }
        NSApp.activate(ignoringOtherApps: true)
        notesWindow?.makeKeyAndOrderFront(nil)
    }

    private func showMenu() async throws {
        let controller = MenuBarController { [weak self] action in
            switch action {
            case .quit, .pasteClip, .copyWithoutPasting: NSApp.terminate(nil)
            case .about: self?.showAbout()
            case .whatsNew: self?.showUpdates()
            case .openSetup: self?.showSetup()
            case .cleanUpHistory: self?.showCleanup()
            case .toggleScreenshotCapture:
                guard let self, !options.locked, options.scene != .firstUse else { return }
                let next = settings.togglingScreenshotMaster()
                guard next != settings else { showSettings(route: .captureMedia); return }
                settings = next
                publish()
            case .openCaptureMediaSettings: self?.showSettings(route: .captureMedia)
            case .deferSetup, .dismissSetup:
                self?.reminderHidden = true
                self?.publish()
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
        if [.menu, .proxies, .mediaMenu, .captureMenu].contains(options.scene) ||
            (options.gallery && options.scene == .firstUse) {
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
        case .delete(let id) where visible.contains(id) && options.scene != .proxies:
            guard let revision = recent.first(where: { $0.id == id })?.revision else { return }
            selected = id
            publish()
            Task {
                guard await menu.confirm(.delete, id: id, revision: revision) else { return }
                refresh { _ = try await self.history.store.delete(id: id, expectedRevision: revision) }
            }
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
            paused: options.paused, isLocked: options.locked, recentClips: recent,
            isMaskedForRecording: masked, captureClipboardImages: settings.captureClipboardImages,
            captureVideo: settings.captureVideo, watchFolderVideos: settings.watchFolderVideos,
            screenshotAutoCaptureEnabled: settings.screenshotAutoCaptureEnabled,
            watchedFolderCount: settings.watchedFolders.count,
            watchedVideoFolderCount: settings.watchedVideoFolders.count, updateAvailable: false,
            listedNotices: options.notices, inbox: options.notices.map { NoticeEntry(notice: $0) },
            badgeSeverity: first ? .permission : nil,
            menuRecentItemCount: 5, menuPasteOnSelect: options.pasteOnClick,
            autoPasteEnabled: settings.autoPasteEnabled,
            showImageThumbnails: settings.showImageThumbnails,
            isRecordingDetected: options.recording,
            maskRecords: first || options.locked || (options.gallery && !options.masked) ? nil : masked,
            manualMenuOrder: manualOrder, selectedClipID: selected,
            availableTransforms: TransformConfig.empty.availableTransforms(),
            menuRowButtons: settings.menuRowButtons,
            contentFont: settings.contentFont, contentFontSize: settings.contentFontSize,
            captureMediaEnabled: settings.captureMediaEnabled, captureAudio: settings.captureAudio,
            historyFull: options.historyFull,
            setupReminder: reminderHidden ? nil : first ? .unfinished : options.setupSkipped ? .skipped : nil,
            awaitingSetup: first,
            appearance: settings.appAppearance,
            menuIconPreset: settings.menuIconPreset, animationsEnabled: settings.captureAnimationEnabled,
            historyLocked: options.locked && !options.menuOnlyLock
        )
    }

    private func showSetup() {
        let catalog = PaperNestCatalog.make(available: TransformConfig.empty.availableTransforms())
        let snapshot = catalog.snapshot(settings)
        let setup = SetupView.makeWindow(catalog: catalog, snapshot: { snapshot },
                                         onFinish: { [weak self] next in
                                             guard let self else { return false }
                                             self.settings = next.appliedSettings
                                             return true
                                         },
                                         onSkip: { _ in })
        window = setup
        setup.makeKeyAndOrderFront(nil)
    }

    private func showCleanup() {
        guard options.historyFull, !masked, !options.locked else { return }
        showSettings(route: .cleanUpHistory)
    }

    private func showWindow<Content: View>(_ title: String, view: Content, size: NSSize? = nil,
                                           parent: PanelWindow? = nil) {
        let surface = NSWindow(contentViewController: NSHostingController(rootView: view))
        surface.title = title
        surface.styleMask = [.titled, .closable, .resizable]
        surface.isReleasedWhenClosed = false
        if let content = surface.contentView { surface.setContentSize(size ?? content.fittingSize) }
        CopyFrostAppearance.prepare(surface)
        surface.center()
        window = surface
        if let parent {
            // Keep the strip and its accessibility signal alive while Settings takes key focus.
            surface.level = parent.level
            parent.addChildWindow(surface, ordered: .above)
        }
        NSApp.activate(ignoringOtherApps: true)
        surface.makeKeyAndOrderFront(nil)
        if let offset = options.settingsOffset {
            FixtureScroll.position(surface, at: offset)
        }
    }
}

private struct FixtureSettings: View {
    @State private var settings: AppSettings
    @State private var transforms: TransformConfig
    let fallbackPanes: Bool
    private let permissions: PermissionsViewModel
    /// macOS already allows key presses in the scenes that start with paste on.
    private let pasteAllowed: Bool
    private let logs: LogsViewModel?
    let part: String?
    let blocked: Bool
    let historyFull: Bool
    let cleanup: HistoryCleanupController
    private let store: ClipStore
    private let granted: Bool
    private let language: AppLanguageModel
    @State private var counts: ClipStore.CapacityCounts?
    let changed: (AppSettings) -> Void
    let previewHistory: ((AppSettings, TransformConfig, String?) -> Void)?

    let signal: (String) -> Void

    init(initial: AppSettings, config: TransformConfig, fallbackPanes: Bool,
         logs: LogsViewModel?, part: String?, blocked: Bool, historyFull: Bool, cleanup: HistoryCleanupController,
         store: ClipStore, granted: Bool, language: String?,
         previewHistory: ((AppSettings, TransformConfig, String?) -> Void)?,
         changed: @escaping (AppSettings) -> Void, signal: @escaping (String) -> Void) {
        self.signal = signal
        self.part = part
        self.previewHistory = previewHistory
        self.blocked = blocked
        self.historyFull = historyFull
        self.cleanup = cleanup
        self.store = store
        self.granted = granted
        self.language = Self.languages(chosen: language, signal: signal)
        self.changed = changed
        _settings = State(initialValue: initial)
        _transforms = State(initialValue: config)
        self.fallbackPanes = fallbackPanes
        self.logs = logs
        let pasteAllowed = initial.autoPasteEnabled
        self.pasteAllowed = pasteAllowed
        permissions = PermissionsViewModel(
            accessibilityGranted: { pasteAllowed }, clipboardAccess: { .unknown },
            loginItemEnabled: { initial.launchAtLogin }, settingsSnapshot: { initial },
            requestAccessibilityPrompt: { false }, openURL: { _ in }
        )
    }

    /// Preferences of their own, so a test never changes the language of the host. The launch language stands for macOS.
    private static func languages(chosen: String?, signal: @escaping (String) -> Void) -> AppLanguageModel {
        let suite = "ai.copyfrost.fixture.language"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.removePersistentDomain(forName: suite)
        let language = AppLanguage(defaults: defaults, domain: suite, system: { Bundle.main.preferredLocalizations })
        let model = AppLanguageModel(language, restart: { signal("restart") })
        if let chosen {
            language.choice = chosen
            model.refresh()
        }
        return model
    }

    var body: some View {
        SettingsView(
            settings: $settings, makePermissionsViewModel: { permissions }, transforms: $transforms,
            onReviewTerminal: { signal("terminal") }, onReset: { signal("reset") },
            onRestoreSize: { signal("restore") }, onOpenHistory: { signal("history") },
            onPreviewTransforms: fallbackPanes ? nil : { if !blocked { previewHistory?(settings, transforms, nil) } },
            onPreviewFilter: { id in if !blocked { previewHistory?(settings, transforms, id) } },
            onOpenQuickStrip: { signal("strip") },
            recordingAccessGranted: { granted }, onRequestRecordingAccess: { signal("recording") },
            pasteAccessGranted: { pasteAllowed },
            contentBlocked: blocked, onSetup: { signal("setup") }, onUpdates: { signal("updates") },
            onAbout: fallbackPanes ? nil : { signal("about") },
            cleanup: cleanup, savesCopies: !historyFull, historyFull: historyFull,
            historyCounts: counts, language: language, initialPart: part
        )
        .logs { logs }
        .onChange(of: settings) { _, value in changed(value) }
        .task { counts = try? await store.capacityCounts() }
    }
}
#endif
