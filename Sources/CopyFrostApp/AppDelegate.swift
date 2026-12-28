// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
import Combine
import CryptoKit
import GRDB
import os
import CopyFrostCore
import CopyFrostUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    @Published var settings: AppSettings = .default
    @Published var presentationBlocked = false {
        didSet {
            if presentationBlocked && !oldValue {
                OpenMenus.shared.close()
                if setupLocked {
                    discardProtectedGuides()
                } else {
                    guideValidity.invalidate()
                    discardUpdateTour()
                }
                #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
                supportWindows.removeLogs()
                #endif
            }
            SetupView.refreshStatus(in: setupWindow)
        }
    }
    @Published var historyFull = false
    lazy var supportWindows = makeSupportWindows()
    var storageRetry: Task<Void, Never>?
    private(set) lazy var cleanup = makeCleanupController()
    var cleanupProtection: AnyCancellable?
    let limitReview = HistoryLimitReview()
    /// What the last confirmed limit change removed, shown next to the limit until Settings closes.
    @Published var limitReceipt: String?
    @Published var historyCounts: ClipStore.CapacityCounts?
    let exportPanel = HistoryExportPanel()
    let fileSaved = FileSavedPanel()
    let exportValidity = ContentLifetime()
    var exportTask: Task<Void, Never>?
    var pendingMenuExport: MenuExportAuthorization?
    var setupWindow: NSWindow?
    let setupMessage = SetupMessage()
    var setupVisit = SetupVisit()
    let guideValidity = ContentLifetime()
    let guideCapacity = GuideCapacityCommit()
    var committingGuide = false
    var recording = RecordingPresentation()
    var menuSelection: UUID? {
        didSet {
            if menuSelection != oldValue, menuSelection != nil {
                panelVM?.menuSelectionDidChange()
            }
        }
    }
    var menuOrderIsManual = false
    var menuRevealObserver: AnyCancellable?
    var menuActionTask: Task<Void, Never>?
    var changingLimit = false
    /// A limit change that is past its review, or has none. Quit and other History changes wait for it.
    var applyingLimit: Bool { changingLimit && !limitReview.isOpen }
    var savingFile = false
    var panelRefreshPending = false
    var activeSheet: NSWindow?
    var transformReview: TransformReviewWindow?
    let contentDialog = ContentDialog()
    var modalDepth = 0
    let fileMonitor = ProxyMonitor()
    var activePresentation: Task<Void, Never>?
    var appMenus: CopyFrostMenus?
    let selectionValidity = ContentLifetime()
    let menuValidity = ContentLifetime()
    var presentedHistory = false
    let previewController = PreviewController()
    var selectionObserver: AnyCancellable?
    var callbackCancellables: Set<AnyCancellable> = []
    #if DEBUG && COPYFROST_TELEMETRY
    var usageSubscriptions: Set<AnyCancellable> = []
    #endif

    /// Maintenance logging (the panel-open purge cadence). Same discipline as the
    /// capture logger: error TYPE only, never content or localizedDescription
    /// (CLAUDE.md §6 telemetry rule; a GRDB description can embed SQL and bound args).
    private static let log = Logger(subsystem: "ai.copyfrost.CopyFrost", category: "maintenance")

    /// Folder-grant diagnostics: which branch the "Grant Access…" flow takes and whether the
    /// freshly picked bookmark verifies as readable. Metadata only (a folder UUID + booleans),
    /// never a path or content, so it's safe to leave in. Pairs with the watcher's
    /// "folder-access" log so one run localizes a stuck access-lost notice to grant vs. notify.
    private static let grantLog = Logger(subsystem: "ai.copyfrost.CopyFrost", category: "folder-access")

    private(set) var menuBar: MenuBarController?
    private var poller: PasteboardPoller?
    private var workspace: WorkspaceObserver?
    private(set) var coordinator: CaptureCoordinator?
    private(set) var store: ClipStore?
    private var dbQueue: DatabaseQueue?
    private var crypto: CryptoBox?
    /// feature-16: the metadata-only activity-log store + the AppLog shim the capture/watcher/VM/
    /// security/settings paths write to. Built in bootstrap; the onLog seam and the AppLog both feed
    /// `logStore`. Never carries clipboard content.
    private var logStore: LogStore?
    private(set) var appLog: AppLog?
    private(set) var historyQuery: HistoryQuery?
    private(set) var historyRevision: HistoryRevision?
    private(set) var searchIndex: SearchIndex?
    private(set) var panel: PanelWindow?
    private(set) var panelVM: HistoryPanelViewModel?
    /// Resizes the window when the panel's display mode flips (strip ↔ full). The app
    /// owns the window, so the app maps a mode to an `NSSize`; the VM/View stay window-free.
    private var displayModeObserver: AnyCancellable?
    /// Mirrors ScreenRecordingDetector.isRecording into the panel VM's mask flag.
    private var recordingMaskObserver: AnyCancellable?
    private(set) var pasteCoordinator: PasteCoordinator?
    private var recordingDetector: ScreenRecordingDetector?
    private var screenshotWatcher: ScreenshotWatcher?
    /// ui-12: the single live-notice center the menu bar + panel observe. Owned here; the
    /// capture coordinator and screenshot watcher post into it via their callbacks.
    private(set) var noticeCenter: NoticeCenter?
    /// Mirrors the center's current notice (permission outranks advisory) into the panel VM
    /// and re-badges the menu bar, like recordingMaskObserver.
    private var noticeObserver: AnyCancellable?
    let session = HistorySession()
    private(set) lazy var captureTransitions = makeCaptureTransitions()
    private var settingsAuthorization: Task<Void, Never>?
    private var menuRefresh: Task<Void, Never>?
    private var delivery: Task<Void, Never>?
    private var popoverDelivery: Task<Void, Never>?
    private var indexBuild: Task<Void, Never>?
    private var expiryTimer: Task<Void, Never>?
    private var startupItem: NSStatusItem?
    private(set) var hidingForDelivery = false
    /// Row revisions, only while the clipboard menu is visible.
    var menuFeed: [UUID: UUID] = [:]
    let pasteAccess = PasteAccessQuestion()
    let loginItems = LoginItemController(manager: SMAppServiceLoginItemManager())
    let loginItemOffer = LoginItemOffer()
    private(set) lazy var language = AppLanguageModel(
        onChoose: { [weak self] in self?.appLog?.info("settings", "Setting changed: Language \($0 ?? "same as macOS")") },
        restart: { [weak self] in self?.restart() })
    /// The quit in progress opens CopyFrost again.
    var restarting = false
    var openingAgain = false
    private let settingsStore = SettingsStore()
    /// The paste-transform engine and its persisted config (feature-06). The engine runs off the
    /// main actor; the config holds the user scripts + per-source-app rules loaded in bootstrap.
    /// Both are nil/empty until bootstrap so a paste before launch finishes simply doesn't transform.
    private(set) var transformEngine: TransformEngine?
    @Published var transformConfig: TransformConfig = .empty
    let transformStore = TransformStore()

    // Update notes (ui-10). The loader reads the bundled release-notes.json once (Bundle.module
    // in production); the store holds the lastSeenVersion marker the launch check advances. The
    // window is built once and retained, like the Settings window.
    private let updateNotesStore = UpdateNotesStore()
    private let releaseNotes = ReleaseNotesLoader()
    private var whatsNewWindow: NSWindow?
    // The custom About window + the bundled-license Acknowledgements reader (ui-11). Each is built
    // once, retained, and flips .regular while up; each gets its OWN close observer so closing one
    // can't clobber another's .accessory restore (the ui-10 Dock-icon bug).
    private var aboutWindow: NSWindow?
    private var aboutCloseObserver: NSObjectProtocol?
    private var acknowledgementsWindow: NSWindow?
    private var acknowledgementsCloseObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        _ = OpenMenus.shared
        // Remembers the language of this launch, whatever is chosen later.
        _ = language
        retryStartup()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !savingFile, !applyingLimit, !previewController.isSaving else { return .terminateCancel }
        guard previewController.requestClose() else {
            panel?.makeKeyAndOrderFront(nil)
            return .terminateCancel
        }
        guard !restarting else { return openAgain() }
        closeForQuit()
        return .terminateNow
    }

    func closeForQuit() {
        limitReview.dismiss()
        cleanup.close()
        cancelHistoryExport()
        endContentPresentation()
        fileMonitor.stop()
    }

    @objc private func retryStartup() {
        do {
            try bootstrap()
            if let startupItem { NSStatusBar.system.removeStatusItem(startupItem) }
            startupItem = nil
        } catch {
            // Leave retry and quit reachable even when the key or store cannot be opened.
            let item = startupItem ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            startupItem = item
            item.button?.title = "CopyFrost ⚠"
            let menu = NSMenu()
            menu.addItem(withTitle: String(localized: "History unavailable. Capture stopped."), action: nil, keyEquivalent: "")
            menu.addItem(withTitle: String(localized: "Check Keychain access and the installed app."), action: nil, keyEquivalent: "")
            menu.addItem(.separator())
            menu.addItem(withTitle: String(localized: "Retry"), action: #selector(retryStartup), keyEquivalent: "r").target = self
            menu.addItem(withTitle: String(localized: "Quit CopyFrost"), action: #selector(NSApplication.terminate(_:)),
                         keyEquivalent: "q").target = NSApp
            item.menu = menu
            Self.log.error("History startup failed: \(String(describing: type(of: error)), privacy: .public)")
        }
    }

    func update(settings proposed: AppSettings) {
        settingsAuthorization?.cancel()
        let current = settings
        guard proposed.weakensProtection(from: current) else {
            apply(settings: proposed)
            return
        }
        if let panelVM { previewController.applyPanelSettings(current, to: panelVM) }
        guard !session.isLocked else { openPanel(); return }
        let ticket = session.generation
        settingsAuthorization = Task { [weak self] in
            guard await SystemAuthGate().authenticate(reason: String(localized: "change your clipboard protection")),
                  let self, self.session.permitsDelivery(ticket), self.settings == current else { return }
            self.apply(settings: proposed)
        }
    }

    func apply(settings: AppSettings, resetting: Bool = false) {

        let previous = self.settings
        let previousLaunchAtLogin = previous.launchAtLogin
        if previous != settings {
            guideValidity.invalidate()
            cancelHistoryExport()
        }
        self.settings = settings
        limitReceipt = historyLimitReceipt(limitReceipt, from: previous, to: settings)
        if resetting || settings.menuIconPreset != previous.menuIconPreset {
            SetupView.updateMenuIconPreset(settings.menuIconPreset, retained: &setupVisit.draft, window: setupWindow)
        }
        if settings != previous {
            SetupView.refreshFromSettings(in: setupWindow)
            SetupView.refreshStatus(in: setupWindow)
        }
        if settings.appAppearance != previous.appAppearance || settings.iconAppearance != previous.iconAppearance {
            CopyFrostAppearance.shared.apply(settings)
            WhatsNewView.refreshAppearance(in: whatsNewWindow)
            if let host = aboutWindow?.contentViewController as? NSHostingController<AboutView> {
                host.rootView = makeAboutView()
            }
        }
        appMenus?.updateBindings()
        settingsStore.save(settings)
        // feature-16: the single persist choke point logs every changed field, metadata only. Launch
        // hydration sets self.settings directly (not through here), so only real user edits log.
        for message in settings.changeMessages(since: previous) {
            appLog?.info("settings", message)
        }
        // Reflect a Settings-window change in an open panel live (and re-affirm a
        // popover change harmlessly). Setting it directly, not via setSettings, so
        // this push doesn't loop back through onSettingsChange.
        if let panelVM { previewController.applyPanelSettings(settings, to: panelVM) }
        if settings.credentialRevealPolicy != previous.credentialRevealPolicy ||
            settings.lockOnScreenLock != previous.lockOnScreenLock ||
            settings.requireTouchIDOnOpen != previous.requireTouchIDOnOpen ||
            settings.requireTouchIDForCredentials != previous.requireTouchIDForCredentials ||
            settings.secretMaskStyle != previous.secretMaskStyle ||
            settings.autoPasteEnabled != previous.autoPasteEnabled {
            session.invalidate()
            cancelDelivery()
            if settings.requireTouchIDOnOpen && !previous.requireTouchIDOnOpen {
                lockNow()
            }
        }
        if previous.recordingMode != settings.recordingMode || previous.maskRecords != settings.maskRecords {
            recording.resetOverride()
            ScreenCaptureExclusion.configure(for: settings.recordingMode)
            refreshProtection()
            if let recordingDetector {
                noticeCenter?.reviewRecordingAccess(mode: settings.recordingMode,
                                                    granted: recordingDetector.isScreenRecordingGranted())
            }
        }
        #if DEBUG && COPYFROST_TELEMETRY
        if previous.renderMarkdown != settings.renderMarkdown { DebugUsage.shared.count(.markdown) }
        #endif
        if previous.proxyPolicy != settings.proxyPolicy || previous.requireTouchIDOnOpen != settings.requireTouchIDOnOpen {
            reconcileProxies(restart: true)
        }
        if settings.changesCapturePolicy(from: previous) || previous.shortcuts != settings.shortcuts {
            cancelDelivery()
        }
        // The records can depend on what just changed. The filters stay as they are.
        if previous != settings { cleanup.settingsChanged() }
        refreshMenuBarCount()
        // Only touch the OS login item when the flag actually changed; this method
        // fires on every settings write. reconcile is idempotent regardless.
        // Before setup ends the switch is only a choice.
        if settings.launchAtLogin != previousLaunchAtLogin && !loginItemOffer.isOpen {
            loginItems.reconcile(enabled: settings.launchAtLogin)
        }
        pasteAccess.settingsChanged(from: previous, to: settings)
        scheduleCaptureTransition(rebaseline: settings.changesCapturePolicy(from: previous)) { [weak self] in
            guard let self else { return }

            let outcome = await SecretMaskPolicy.applyStyleChange(
                old: previous.secretMaskStyle,
                new: settings.secretMaskStyle,
                updateCoordinator: { await self.coordinator?.updateSettings(settings) },
                clearStoredFragments: { try await self.store?.clearMaskFragments() }
            )
            switch outcome {
            case .notApplicable:
                break
            case .purged:
                // Fact-only (feature-16): never a count or any content.
                self.appLog?.info("security", "Mask fragments cleared")
            case .purgeFailed:
                // F4: distinct from the success line above -- a swallowed `try?` used to log
                // "cleared" even when the purge threw, hiding a real storage failure.
                self.appLog?.error("security", "Mask fragments clear FAILED")
            }
        }
    }

    /// Bug E: a permission the user may have just granted (in our prompt or in System Settings)
    /// should clear its notice without needing a panel reopen. macOS calls this on every app
    /// activation, so re-check OS truth and resolve a now-satisfied permission notice here. The
    /// probe is read-only (no prompt, no content read).
    func applicationDidBecomeActive(_ notification: Notification) {
        retryStorageIfNeeded()
        appMenus?.install()
        #if DEBUG && COPYFROST_TELEMETRY
        DebugUsage.shared.refresh()
        #endif
        reconcileProxies()
        language.refresh()
        // The user may come back from allowing Accessibility in System Settings.
        SetupView.refreshStatus(in: setupWindow)
        panelVM?.showsAccessibilityHint = !AccessibilityPermission.isGranted
        guard noticeCenter?.contains(kind: .screenRecordingNeeded) == true,
              recordingDetector?.isScreenRecordingGranted() == true else { return }
        resolveScreenRecordingGranted(log: "Screen recording granted")
    }

    /// Clear the screen-recording notice now the OS reports it granted, and engage the mask detector
    /// if a panel is currently visible. We only start the detector's timer when there's a panel to
    /// mask: starting it with no panel open would leave a timer running with no `onHide` to stop it
    /// (the panel-open path, attemptStartRecordingDetector, starts it normally otherwise). Idempotent.
    private func resolveScreenRecordingGranted(log: String) {
        resolvePermissionNotice(.screenRecordingNeeded, log: log)
        if panel?.isVisible == true || menuBar?.isPopoverShown == true || cleanup.isOpen || exportPanel.isPresenting || fileSaved.isOpen {
            recordingDetector?.start()
        }
    }

    private func bootstrap() throws {
        // ui-15 invariant: applicationDidFinishLaunching must bring up the menu bar, poller (detect-
        // only: changeCount + types() never prompt), and stores with NO TCC-triggering call. The
        // clipboard read is deferred (the coordinator skips .ask as .accessUndecided), and the
        // recording-mask detector is NOT started here (it preflights + starts on first panel open).
        // Do not add a launch-time content read or a recordingDetector.start() back into this path.
        //
        // Load persisted settings before building anything that reads them, so the
        // poller, coordinator, and watcher start from the user's saved values rather
        // than the in-memory defaults. The login-item flag is re-hydrated from OS
        // state below, since that registration can drift from the stored flag.
        //
        // fix-17: loadReporting() (not the plain load()) so a corrupt blob or a corrupt field
        // within it is visible instead of silent. The report is metadata-only (field names, never
        // a value); it is posted as one advisory notice + one log line once noticeCenter/appLog
        // exist, further down.
        let settingsLoad = settingsStore.loadReporting()
        self.settings = settingsLoad.settings
        CopyFrostAppearance.shared.apply(settings)
        ScreenCaptureExclusion.configure(for: settings.recordingMode)
        #if DEBUG && COPYFROST_TELEMETRY
        DebugUsage.shared.setLocked(session.isLocked)
        #endif

        transformConfig = transformStore.load()
        transformEngine = TransformEngine()

        let dbURL = try Self.databaseDirectory().appendingPathComponent("clipboard.sqlite")
        // Before ClipStore creates the file: afterwards a new install looks like an older one.
        let launch = session.resolveLaunch(
            hasSavedSettings: settingsStore.hasSavedSettings,
            historyExists: FileManager.default.fileExists(atPath: dbURL.path)
        )
        let firstLaunch = launch == .awaitingSetup && !settingsStore.hasSavedSettings
        if firstLaunch { settings = .fresh }
        loginItemOffer.resolve(newInstall: session.isNewInstall, awaitingSetup: session.awaitingSetup,
                               hasSavedSettings: settingsStore.hasSavedSettings)
        // Saved now, so settings that are missing later mean a loss and not a first launch.
        if firstLaunch {
            settingsStore.save(settings)
            // Setup takes this launch, so the notes of the first update need their starting point now.
            updateNotesStore.lastSeenVersion = currentVersion
        }
        let requiresKey = try HistoryOpening.requiresExistingKey(at: dbURL)
        let keyStore = MasterKeyStoreFactory.make(requiresExistingKey: requiresKey)
        Self.log.info("key store: \(String(describing: type(of: keyStore)), privacy: .public)")
        // fix-21 C3/F6: loadOrCreateReporting(), not the plain loadOrCreate(), so the launch log
        // line below can be truthful about what actually unwrapped the key (the type-check it
        // replaces lied on a software-fallback launch: it named the FACTORY's selection, not the
        // provenance). The report also carries the DP-migration-deferred events.
        let keyReport = try keyStore.loadOrCreateReporting()
        let crypto = CryptoBox(key: keyReport.key, keyID: keyReport.keyID)
        let store = try ClipStore(databasePath: dbURL.path, crypto: crypto)
        self.crypto = crypto

        self.store = store
        // Before anything can capture or evict.
        settings = try settingsStore.restoringLimit(settings, after: settingsLoad.report, unpinned: store.unpinnedCount())
        // Share the store's configured queue so HistoryQuery sees the same prepareDatabase
        // (and, once enabled, the SQLCipher key) as writers.
        self.dbQueue = store.dbQueue
        // One query instance, reused by the panel and the paste path (same dbQueue + crypto).
        self.historyRevision = HistoryRevision(queue: store.dbQueue)
        self.historyQuery = HistoryQuery(store: store)

        // feature-16: the metadata-only activity log over the shared queue (the v3 app_log table).
        // The build picks the policy (LogRetentionPolicy.current). The AppLog shim forwards each app-action line to the store off the caller's path.
        let logStore = LogStore(dbQueue: store.dbQueue, policy: .current)
        self.logStore = logStore
        let appLog = AppLog { entry in Task { await logStore.append(entry) } }
        self.appLog = appLog
        // One "Database migrated (vN)" per migration that ran this launch (empty on a no-op launch).
        store.appliedMigrationsThisLaunch.forEach { appLog.info("maintenance", "Database migrated (\($0))") }
        // Which key store actually unwrapped the master key (metadata only, never the key), from
        // TRUE provenance now (fix-21 C4), not the factory-type inference that lied on a fallback
        // launch (a signed-but-degraded SE store still reported "(Secure Enclave)" before this).
        let provenanceText: String
        switch keyReport.provenance {
        case .secureEnclave: provenanceText = "(Secure Enclave)"
        case .software: provenanceText = "(software)"
        case .softwareFallback(let status): provenanceText = "(software fallback from Secure Enclave, status \(status))"
        }
        appLog.info("security", "Master key unwrapped \(provenanceText)")
        // fix-21 C3: the DP-migration-deferred log line -- .info, metadata only (role + OSStatus),
        // self-heals by retry next launch. Expected steady state of every unsigned dev run.
        for event in keyReport.events {
            switch event {
            case .dpMigrationDeferred(let role, let status):
                appLog.info("security", "Data-protection migration deferred (\(role) key, status \(status)); will retry next launch")
            }
        }

        // fix-26: self-heals a partial->hideAll fragment purge (applyStyleChange, in update(settings:))
        // that threw or never ran because the app quit before its fire-and-forget Task landed. Unlike
        // that settings-time purge, firing this one-shot is safe: reconcileStoredFragmentsAtLaunch is
        // idempotent (a clean table is a no-op UPDATE) and re-runs every launch, so a lost race here
        // just gets caught next time instead of leaving stale plaintext fragments at rest forever.
        Task { [style = settings.secretMaskStyle] in
            let outcome = await SecretMaskPolicy.reconcileStoredFragmentsAtLaunch(
                style: style,
                clearStoredFragments: { try await store.clearMaskFragments() }
            )
            switch outcome {
            case .notApplicable, .swept(changed: false):
                break
            case .swept(changed: true):
                appLog.info("security", "Mask fragments cleared at launch")
            case .sweepFailed:
                appLog.error("security", "Mask fragments clear FAILED at launch")
            }
        }

        // The in-memory FTS5 search index (feature-03). Built before the coordinator,
        // which writes new captures into it; populated in the background below.
        let searchIndex = SearchIndex(query: historyQuery)
        self.searchIndex = searchIndex

        // ui-12: one notice center, created before the coordinator/watcher so their callbacks
        // can post into it. It reads/writes settings through closures so Core never imports the
        // store; mutate persists via update(settings:), which also re-feeds the capture pipeline.
        let noticeCenter = NoticeCenter(
            settings: { [weak self] in self?.settings ?? .default },
            mutate: { [weak self] transform in
                guard let self else { return }
                var updated = self.settings
                transform(&updated)
                self.update(settings: updated)
            }
        )
        self.noticeCenter = noticeCenter
        // feature-16: the center fires a metadata-only event on every post/transition/action; persist
        // it to the activity log. The entry is STAMPED SYNCHRONOUSLY here (onLog runs on the main
        // actor in post order) so near-simultaneous transitions keep their order even though each
        // append rides its own Task. The event carries a UserNotice (metadata only by construction),
        // never clipboard content.
        noticeCenter.onLog = { event in
            let entry = LogStore.makeEntry(for: event, now: Date())
            Task { await logStore.append(entry) }
        }
        // fix-21 D: the non-suppressible standing-downgrade advisory, posted at most once per
        // launch. The provenance LOG line above fires in every build.
        #if DEBUG
        let isDebugBuild = true
        #else
        let isDebugBuild = false
        #endif
        if secureEnclaveFallbackNoticeShouldPost(provenance: keyReport.provenance, isDebugBuild: isDebugBuild) {
            noticeCenter.post(.secureEnclaveFallback())
        }

        // fix-21 B5: the decrypt-failure sink, feature-16's standard shape -- one appLog.error line
        // (the unmuteable audit trail: it fires every pass, mute or not) and one coalescing
        // noticeCenter.post (dropped by shouldPresent if the user suppressed the advisory kind).
        // HistoryQuery is an actor; setFailureSink hops there once. historyQuery/noticeCenter/appLog
        // are already set on self by this point, so the closure's lazy self? lookups are safe.
        //
        // Review FIX C: plan B4 decided the up-to-5 itemIDs and the distinct mismatch keyIDs stay
        // in the LOG channel (row metadata, not content -- the log is the audit trail); the NOTICE stays
        // count-only (unchanged, no pin weakened). This line renders both so the code matches the plan.
        let reportFailures: @Sendable (DecryptFailureSummary) -> Void = { [weak self] summary in
            Task { @MainActor in
                guard let self else { return }
                self.appLog?.error(
                    "security",
                    "decrypt failures observed: \(summary.newRowCount) new "
                        + "(keyMismatch=\(summary.perClass[.keyMismatch] ?? 0), "
                        + "authFailure=\(summary.perClass[.authFailure] ?? 0), "
                        + "corruptPayload=\(summary.perClass[.corruptPayload] ?? 0)), "
                        + "staleKeyIDMetadata=\(summary.staleKeyIDCount), "
                        + "itemIDs=[\(summary.itemIDs.map(\.uuidString).joined(separator: ", "))], "
                        + "mismatchKeyIDs=[\(summary.mismatchKeyIDs.map(\.uuidString).joined(separator: ", "))]"
                )
                if summary.newRowCount > 0 {
                    self.noticeCenter?.post(.decryptFailure(count: summary.newRowCount))
                }
            }
        }
        store.setFailureSink(reportFailures)
        if let historyQuery { Task { await historyQuery.setFailureSink(reportFailures) } }

        // Re-badge the menu bar (from the Active slice) and refresh the panel banner (from the
        // Listed slice) whenever the entries change. $entries replays its current value on subscribe.
        noticeObserver = noticeCenter.$entries
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.panelVM?.listedNotices = self.noticeCenter?.listed ?? []   // Active ∪ Snoozed
                self.refreshMenuBarCount()                                       // feeds badge + listed + inbox
            }

        // fix-17: a security-relevant settings fallback (a corrupt blob, or a corrupt field within
        // it) gets exactly ONE advisory notice, never silence and never one per field. This writes
        // two metadata-only log lines, not one: the explicit line below, and the standard
        // notice-trail entry noticeCenter.onLog appends for every post. `SettingsResetNotice.mapping`
        // is the pure, unit-tested decision; this is the thin caller. A clean load or a cosmetic-only
        // fallback (e.g. rowDensity) maps to nil, so nothing is posted or logged.
        if let (notice, logMessage) = SettingsResetNotice.mapping(for: settingsLoad.report) {
            noticeCenter.post(notice)
            appLog.info("security", logMessage)
        }

        let classifier = Classifier()
        // The coordinator logs skips and store failures itself (reason + UTI types only, never
        // content). onSkip forwards an oversize skip to the notice center as the req-3 advisory;
        // onFailure forwards a non-size failure as the req-4 action-needed notice. Both hop to
        // the main actor (the coordinator is an actor) before touching the @MainActor center.
        let coordinator = CaptureCoordinator(
            settings: settings,
            store: store,
            classifier: classifier,
            crypto: crypto,
            indexer: searchIndex,
            ocr: VisionOCRExtractor(),
            appLog: appLog,
            onSkip: { [weak self] reason, _ in
                switch reason {
                case .oversizedImage:  Task { @MainActor in self?.postOversizeNotice() }
                case .oversizedText:   Task { @MainActor in self?.postOversizedTextNotice() }
                case .oversizedMedia: Task { @MainActor in self?.noticeCenter?.post(.captureFailed(reason: .oversizedMedia)) }
                case .originalFileNeeded: Task { @MainActor in self?.noticeCenter?.post(.captureFailed(reason: .originalFileNeeded)) }
                case .accessUndecided: Task { @MainActor in self?.noticeCenter?.post(.clipboardAccessNeeded()) }
                default: break
                }
            },
            onFailure: { [weak self] failure, _ in
                Task { @MainActor in self?.postCaptureFailureNotice(failure) }
            },
            // Every committed capture (fresh insert or dedup-bump, from any path) refreshes the
            // open panel + header count and pulses the icon. Replaces the old count-grew guess.
            onStorageFull: { [weak self] in Task { @MainActor in self?.markHistoryFull() } },
            onHistoryCommit: { [weak self] in
                Task { @MainActor in self?.scheduleExpiry() }
            },
            onCapture: { [weak self] category in
                Task { @MainActor in await self?.handleCaptureCommitted(category: category) }
            },
            // ui-15: the .ask-blocked -> usable flip (a flip to any proceed state -- .allow,
            // .systemDefault, .unknown -- or an explicit .deny). Resolve the pending
            // clipboardAccessNeeded notice and log the transition, once, metadata only.
            onClipboardAccessResolved: { [weak self] in
                Task { @MainActor in
                    self?.resolvePermissionNotice(.clipboardAccessNeeded, log: "Clipboard access resolved, capture unblocked")
                }
            }
        )
        self.coordinator = coordinator

        let workspace = WorkspaceObserver { [weak self] _, _ in
            Task { await self?.poller?.boost() }
        }
        workspace.start()
        self.workspace = workspace

        let poller = PasteboardPoller(settings: settings)
        self.poller = poller


        // fix-13 D5: register the self-write with the poller BEFORE the synchronous pasteboard
        // write (onBeforePasteboardWrite -> beginSelfWrite), then confirm its changeCount after
        // (onPasteboardWrite -> endSelfWrite), so no poll tick can land in between and re-capture
        // our own re-place as a duplicate top row.
        self.pasteCoordinator = PasteCoordinator(
            onBeforePasteboardWrite: { [weak poller] in await poller?.beginSelfWrite() },
            onPasteboardWrite: { [weak poller] count in await poller?.endSelfWrite(count) },
            onPasteboardWriteAborted: { [weak poller] in await poller?.abortSelfWrite() }
        )
        // fix-09 S2: hide the panel just before the synthesized ⌘V. The nonactivating panel
        // holds key focus without activating CopyFrost, so a keystroke posted while it is up
        // lands in the panel (beep), not the target app. The coordinator fires this only when
        // a keystroke will actually be sent.
        // The isVisible guard keeps a popover-initiated paste (panel built but hidden) from
        // re-running panelDidHide and re-arming the idle lock for nothing.
        self.pasteCoordinator?.onBeforeKeystroke = { [weak self] in
            guard let self, let panel = self.panel, panel.isVisible else { return }
            self.hidingForDelivery = true
            defer { self.hidingForDelivery = false }
            panel.hide()
        }

        let recordingDetector = ScreenRecordingDetector()
        self.recordingDetector = recordingDetector
        // A popover can be the first history surface, before any panel exists.
        recordingMaskObserver = recordingDetector.$isRecording
            .removeDuplicates()
            .sink { [weak self] isRecording in
                guard let self else { return }
                guard self.recording.isDetected != isRecording else { return }
                self.recording.recordDetection(isRecording)
                self.refreshProtection()
                self.appLog?.info("security", isRecording ? "Recording detected" : "Recording detection ended")
            }
        if !recordingDetector.isScreenRecordingGranted() {
            appLog.info("permissions", "Started dormant: screen recording not granted")
        }
        if #available(macOS 15.4, *), SystemPasteboardSnapshot().pasteboardAccess == .ask {
            appLog.info("permissions", "Started dormant: clipboard access undecided")
        }

        let screenshotWatcher = ScreenshotWatcher(
            coordinator: coordinator,
            settings: settings,
            onNotice: { [weak self] notice in
                Task { @MainActor in self?.noticeCenter?.post(notice) }
            },
            // The watcher is the authority on folder access: it clears its own access-lost notice
            // once a folder is readable again, dropped, or capture is turned off, so the notice
            // never lingers past the condition that raised it.
            onResolveNotice: { [weak self] folderID in
                Task { @MainActor in
                    self?.noticeCenter?.resolvePermission(id: UserNotice.watchedFolderAccessLostID(folderID: folderID))
                }
            },
            appLog: appLog
        )
        self.screenshotWatcher = screenshotWatcher
        scheduleCaptureTransition(rebaseline: true)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil
        )
        scheduleExpiry(purgeNow: true)

        configureMenuBar()
        connectApplication()

        // Settings are loaded above, but the OS login-item registration is the
        // authoritative state for this one flag: the user can change it in System
        // Settings independently of the app. Read OS state INTO settings to reconcile
        // any drift, rather than forcing the stored flag onto the OS (which could
        // unregister an item the user enabled, or miss one they removed outside the app).
        // A new install keeps its choice until setup ends.
        settings.launchAtLogin = loginItemOffer.shows(choice: settings.launchAtLogin, system: loginItems.isEnabled)

        // Populate the search index in the background; search falls back to the
        // preview-substring predicate until it lands. Build it at launch only when the
        // panel itself is ungated; with Touch-ID-on-open set, the first build waits for
        // the first successful unlock (nothing decrypts before auth, ux #9).
        if !settings.requireTouchIDOnOpen && !session.isLocked { rebuildSearchIndexIfNeeded() }

        // Seed the menu-bar header with the real count at launch (metadata-only, no decrypt),
        // fixing the "0 items" header against a populated DB. The first feed leaves
        // lastKnownCount set, so no spurious capturing pulse fires for the launch seed.
        refreshMenuBarCount()

        // feature-16 lifecycle: one launch line per session (+ the build).
        let versionLine = AboutCopy.versionLine(
            short: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
            build: Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        )
        #if DEBUG
        // And a line with the escape hatches that are live, so a debug session records what was enabled:
        // the capture-protection opt-in and Apple's pasteboard-privacy developer preview (CLAUDE.md §5).
        appLog.info("lifecycle", "Launched \(versionLine) · debug")
        let captureOptIn = ScreenCapturePolicy.allowsCaptureOfProtectedWindows ? "ON" : "off"
        let pasteboardPreview = UserDefaults.standard.bool(forKey: "EnablePasteboardPrivacyDeveloperPreview") ? "ON" : "off"
        appLog.debug("lifecycle", "Debug flags: screen-capture opt-in \(captureOptIn), pasteboard-privacy preview \(pasteboardPreview)")
        #else
        appLog.info("lifecycle", "Launched \(versionLine)")
        #endif

        // Decide whether to pop the What's New notes, badge, or silently advance the marker
        // (ui-10). Runs last in bootstrap, after the menu is up; re-feeds the menu bar itself.
        // A waiting install must keep its guide and reminder, or nothing could ever start saving.
        if firstLaunch || (session.awaitingSetup && settings.setupState != .pending) {
            settings.setupState = .pending
            settingsStore.save(settings)
        }
        if settings.setupState == .pending && !session.isLocked { openSetup() }
        else { runUpdateNotesCheckAtLaunch() }
        reopenGeneral()
    }

    /// Build (or rebuild after lock/degrade) the in-memory search index in the
    /// background. The entries provider runs the mask+expiry-gated decrypt loop in
    /// HistoryQuery; the panel searches via the fallback predicate until this lands.
    private func rebuildSearchIndexIfNeeded() {
        guard !session.isLocked, let searchIndex, let query = historyQuery else { return }
        indexBuild = Task(priority: .utility) {
            guard !Task.isCancelled else { return }
            await searchIndex.rebuildIfNeeded { try await query.indexableEntries(now: Date()) }
        }
    }

    private func configureMenuBar() {
        self.menuBar = MenuBarController { [weak self] action in
            guard let self else { return }
            switch action {
            case .openHistory: self.showOrToggleStrip()
            case .lockNow: self.lockNow(reason: .menu)
            case .togglePause: self.togglePause()
            case .deferSetup: self.deferSetup()
            case .dismissSetup: self.dismissSetupReminder()
            case .toggleScreenshotCapture: self.toggleScreenshotCapture()
            case .openCaptureMediaSettings: self.openMediaSettings()
            case .openSetup: self.openSetup()
            case .cleanUpHistory: self.openHistoryCleanup()
            case .openSettings: self.openSettings()
            case .openRecordingSettings: self.openSettings(to: .recording)
            case .about: self.showAbout()
            case .quit: NSApp.terminate(nil)
            case .pasteClip(let id): self.pasteClip(id: id)
            case .copyWithoutPasting(let id): self.pasteClip(id: id, copyWithoutPasting: true)
            case .whatsNew: self.showWhatsNew()
            }
        }
        // Refresh the count + last-clip model just before the popover opens, so a capture that
        // landed while the menu sat idle is reflected (the count feed also runs on every capture).
        // Also remember the paste target NOW (the click moment): the previously-focused app is
        // still frontmost, so a one-tap Paste auto-pastes into it, not a stale target. Mirrors
        // the panel's PanelShowPolicy.rememberPasteTarget; rememberActiveApp ignores our own pid.
        //
        wireStatusMenu()
        // ui-18: the popover inbox + fallback-menu actions route through the same per-notice handler
        // the panel banner uses; a menu title click opens the popover focused on that notice.
        self.menuBar?.onNoticeAction = { [weak self] action, notice in self?.handleNoticeAction(action, on: notice) }
        self.menuBar?.onNoticeOpen = { [weak self] notice in self?.handleNoticeOpen(notice) }

        // Global ⌥⌘V and the menu both run the same toggle (previously the hotkey was
        // unwired and the menu called openPanel directly).
        GlobalHotkey.registerShowHistory { [weak self] in self?.showOrToggleStrip() }
        // Global ⌃⌥⌘L panic: fires with the panel closed and CopyFrost not frontmost.
        // The menu's Lock Now shares the same forceReauthOnNextOpen: true path.
        GlobalHotkey.registerPanicLock { [weak self] in self?.lockNow(reason: .panic) }
    }

    /// The one popover-lock predicate, read on the main actor from the live VM + auth settings.
    /// Shared by the feed gate (`refreshMenuBarCount`) and the paste route (`pasteClip`,
    /// Decision 2); the pure, unit-tested decision lives in `PopoverLockPolicy`.
    var popoverIsLocked: Bool {
        PopoverLockPolicy.isLocked(
            vmIsLocked: panelVM?.isLocked ?? false,
            mustAuthenticateOnOpen: session.isLocked,
            requireTouchIDOnOpen: settings.requireTouchIDOnOpen
        )
    }

    func refreshMenuBarCount(popoverOpening: Bool = false, afterUnlock: Bool = false) {
        guard let query = historyQuery else { return }
        menuRefresh?.cancel()
        let locked = popoverIsLocked
        let visible = popoverOpening || menuBar?.isPopoverShown == true
        let masking = recording.isMasked(settings)
        let limit = PopoverLockPolicy.recentFetchLimit(
            isLocked: locked, popoverVisible: visible, configured: settings.menuRecentItemCount
        )
        // Publish the new lock state before pulsing, even if an open popover is waiting for rows.
        if locked || !visible || afterUnlock { applyMenuState(count: 0, recent: []) }
        // Settings shows the counts, so they follow the same rule as the menu's previews.
        if locked && historyCounts != nil { historyCounts = nil }
        menuRefresh = Task { [weak self] in
            do {
                let count = try await query.count()
                // A failed count only drops them.
                var counts = try? await self?.store?.capacityCounts()
                guard !Task.isCancelled else { return }
                if self?.popoverIsLocked != false { counts = nil }
                if self?.historyCounts != counts { self?.historyCounts = counts }
                let recent = limit == 0 ? [] : try await query.recent(limit: limit, includePreviews: !masking)
                let manual = limit == 0 ? false : try await query.manualMenuOrder()
                guard let self, !Task.isCancelled, self.recording.isMasked(self.settings) == masking else { return }
                self.menuOrderIsManual = manual
                let showPreviews = !self.popoverIsLocked && self.menuBar?.isPopoverShown == true
                self.applyMenuState(count: count, recent: showPreviews ? recent.filter { $0.isLive(at: Date()) } : [])
            } catch {
                guard !Task.isCancelled else { return }
                self?.applyMenuState(count: 0, recent: [])
                self?.appLog?.error("history", "Could not refresh the menu")
            }
        }
    }

    func applyMenuState(count: Int, recent: [HistoryRow]) {
        let visible = !popoverIsLocked && menuBar?.isPopoverShown == true
        var clips = visible ? recent : []
        let priorRevision = menuSelection.flatMap { menuFeed[$0] }
        menuFeed = Dictionary(uniqueKeysWithValues: clips.compactMap { row -> (UUID, UUID)? in
            guard let revision = row.revision else { return nil }
            return (row.id, revision)
        })
        if let id = menuSelection, menuFeed[id] == nil || menuFeed[id] != priorRevision {
            menuValidity.invalidate()
            menuActionTask?.cancel()
            panelVM?.menuSelectionDidChange()
            if menuFeed[id] == nil { menuSelection = nil }
        }
        let revealed = panelVM?.menuRevealedRow
        if let row = revealed, let i = clips.firstIndex(where: { $0.id == row.id && row.revision != nil && $0.revision == row.revision }),
           menuSelection == row.id, row.quickNumber == clips[i].quickNumber,
           row.isLive(at: Date()), panelVM?.isRevealed(row.id) == true {
            clips[i] = row
        } else if revealed != nil { panelVM?.clearMenuReveal() }
        let shownID = panelVM?.menuRevealedRow?.id
        let masked = recording.isMasked(settings)
        menuBar?.updateState(
            itemCount: count, paused: session.paused,
            isLocked: popoverIsLocked, recentClips: clips,
            isMaskedForRecording: masked,
            captureClipboardImages: settings.captureClipboardImages,
            captureVideo: settings.captureVideo, watchFolderVideos: settings.watchFolderVideos,
            screenshotAutoCaptureEnabled: settings.screenshotAutoCaptureEnabled,
            watchedFolderCount: settings.watchedFolders.count,
            watchedVideoFolderCount: settings.watchedVideoFolders.count,
            secretMaskStyle: settings.secretMaskStyle, updateAvailable: hasUnseenUpdateNotes,
            listedNotices: noticeCenter?.listed ?? [], inbox: noticeCenter?.inbox ?? [],
            badgeSeverity: noticeCenter?.badgeSeverity,
            menuRecentItemCount: settings.menuRecentItemCount, menuPasteOnSelect: settings.menuPasteOnSelect,
            autoPasteEnabled: pastes,
            showImageThumbnails: settings.showImageThumbnails, isRecordingDetected: recording.isDetected,
            maskRecords: settings.recordingMode.supportsMasking && !popoverIsLocked ? masked : nil,
            manualMenuOrder: menuOrderIsManual, selectedClipID: menuSelection, revealedClipID: shownID,
            revealedText: shownID.flatMap { panelVM?.revealedContent[$0] }, shortcuts: settings.shortcuts,
            availableTransforms: visible && !masked ? settings.orderedTransforms(transformConfig.availableTransforms()) : [],
            menuRowButtons: settings.menuRowButtons,
            contentFont: settings.contentFont, contentFontSize: settings.contentFontSize,
            captureMediaEnabled: settings.captureMediaEnabled, captureAudio: settings.captureAudio,
            historyFull: historyFull, setupReminder: setupReminder, awaitingSetup: session.awaitingSetup,
            appearance: settings.appAppearance, menuIconPreset: settings.menuIconPreset,
            animationsEnabled: settings.captureAnimationEnabled,
            historyLocked: session.isLocked
        )
    }

    // MARK: - User notifications (ui-12)

    /// An image over the cap was skipped: post the req-3 advisory. Metadata only (the cap), and
    /// suppressed kinds are dropped inside the center, so a muted advisory never reappears.
    private func postOversizeNotice() {
        noticeCenter?.post(.oversizedImage(limitBytes: settings.maxImageBytes))
    }

    /// fix-19: a text-only clip whose every representation was over the inline-text cap. Same
    /// metadata-only shape as `postOversizeNotice`, keyed off `maxInlineTextBytes` instead.
    private func postOversizedTextNotice() {
        noticeCenter?.post(.oversizedText(limitBytes: settings.maxInlineTextBytes))
    }

    /// A capture failed for a non-size reason: post the req-4 action-needed notice (no mute).
    private func postCaptureFailureNotice(_ failure: CaptureCoordinator.CaptureFailure) {
        let reason: CaptureFailureReason = failure == .storeWriteFailed ? .storeWrite : .unreadable
        noticeCenter?.post(.captureFailed(reason: reason))
    }

    /// One handler for every notice surface (popover inbox, fallback menu, panel banner), so they
    /// stay in lockstep. ui-18 carries the SPECIFIC notice the button belongs to, so Later/✕/suppress
    /// and the folder actions act on exactly that notice, not a single "current" winner. feature-15
    /// split the old combined hide path: `.later` is snooze (badge clears, stays listed), `.dismiss`
    /// is the ✕ close (leaves listed, stays in the inbox). suppress reads `notice.kind`, but only the
    /// advisory kind ever offers that button, and the Core guard rejects a permission kind regardless.
    private func handleNoticeAction(_ action: NoticeAction, on notice: UserNotice) {
        guard let noticeCenter else { return }
        switch action {
        case .raiseLimit:
            noticeCenter.noteAction(.raiseLimit, on: notice)
            openSettings(to: .captureReview(for: notice))
        case .disableCapture:
            noticeCenter.disableClipboardImageCapture()
        case .suppressAdvisory:
            noticeCenter.suppress(notice.kind)   // advisory-only; the guard rejects a permission kind
        case .later:
            noticeCenter.snooze(notice)
        case .dismiss:
            noticeCenter.dismiss(notice)
        case .grantFolderAccess:
            Task { await grantWatchedFolderAccess(notice) }
        case .stopWatchingFolder:
            stopWatchingFolderFromNotice(notice)
        case .disableFolderWatching:
            noticeCenter.disableFolderWatching(for: notice)
        case .reviewPermissions:
            noticeCenter.noteAction(.reviewPermissions, on: notice)
            openSettings(to: .reviewPermissions)
        case .grantClipboardAccess:
            noticeCenter.noteAction(.grantClipboardAccess, on: notice)
            requestClipboardAccessOnce()
        case .openScreenRecordingSettings:
            noticeCenter.noteAction(.openScreenRecordingSettings, on: notice)
            requestOrOpenScreenRecording()
        }
    }

    /// The "Grant access…" action on the screen-recording notice. Trigger the in-process grant
    /// first: CGRequestScreenCaptureAccess() shows the system prompt AND registers the app in the
    /// Screen Recording TCC list. If it grants, start the mask detector and resolve the notice at
    /// once. If it can't (already denied, so macOS won't re-prompt), fall back to the System Settings
    /// deep-link -- and now the app is listed there, so the toggle is actionable; the
    /// applicationDidBecomeActive re-check clears the notice when the user returns. Replaces the old
    /// settings-only deep-link, which neither granted nor surfaced the app (the user's bug report).
    func requestOrOpenScreenRecording() {
        if recordingDetector?.requestAccess() == true {
            resolveScreenRecordingGranted(log: "Screen recording granted")   // clear the notice, mask if a panel is up
            return
        }
        if let url = URL(string: PermissionsViewModel.screenRecordingURL) {
            NSWorkspace.shared.open(url)
        }
    }

    private func requestClipboardAccessOnce() {
        // Never read the current clipboard merely to prompt for access.
        if let url = URL(string: PermissionsViewModel.clipboardURL) {
            NSWorkspace.shared.open(url)
        }
    }

    /// A click on a notice (a banner body or a fallback-menu title) opens the popover focused on it
    /// WITHOUT changing its state: the badge stays lit, it stays listed. `noteOpened` logs the open;
    /// `openPopover(focusing:)` scrolls/highlights to it. Opening is never a dismissal.
    private func handleNoticeOpen(_ notice: UserNotice) {
        noticeCenter?.noteOpened(notice)
        menuBar?.openPopover(focusing: notice.id)
    }

    /// The folder id a watched-folder-access notice carries, or nil for any other kind. The folder
    /// actions read this off the SPECIFIC notice the button belongs to, so with two folders lost
    /// each banner's Grant/Stop targets its own folder (the latent bug the old "last listed folder
    /// notice" lookup had).
    private func folderID(from notice: UserNotice) -> UUID? {
        if case .watchedFolderAccessLost(let folderID, _) = notice.detail { return folderID }
        return nil
    }

    /// "Grant Access…": re-run the directory picker, re-bookmark, and replace the folder's stale
    /// bookmark in settings (same id). update(settings:) restarts the watcher. We then confirm the
    /// new bookmark is actually usable (FolderAccess.isAccessible: resolves + scope activates + the
    /// directory lists, the same capability test the watcher uses so they can't disagree). On
    /// success we clear the notice here rather than waiting on the watcher's async reconcile. On
    /// failure access genuinely didn't take: we keep the notice and show an error, so the button
    /// never reads as a silent no-op (the user's recurring complaint).
    @MainActor
    private func grantWatchedFolderAccess(_ notice: UserNotice) async {
        guard let folderID = folderID(from: notice) else {
            Self.grantLog.info("grant: notice carries no folder id; nothing to grant")
            return
        }
        // The folder was removed from settings since the notice posted (e.g. via Settings): the
        // notice is stale, so clear it rather than prompt a picker that would resurrect a folder
        // the user dropped.
        guard settings.watchedFolder(id: folderID) != nil else {
            Self.grantLog.info("grant: folder \(folderID, privacy: .public) gone from settings; resolving stale notice")
            noticeCenter?.resolve(notice)
            return
        }
        guard let url = await FolderAccess.presentPicker(
            message: String(localized: "Choose the folder again to resume watching it with your existing capture settings.")
        ) else {
            Self.grantLog.info("grant: folder \(folderID, privacy: .public) picker cancelled; notice kept")
            return
        }
        guard let bookmark = try? FolderAccess.makeBookmark(for: url) else {
            // makeBookmark throwing means security-scoped bookmarking failed (the app isn't signed
            // with an effective bookmarks.app-scope entitlement on this machine). Not a user
            // cancel, so tell the user instead of leaving a dead button + a stuck notice.
            Self.grantLog.error("grant: folder \(folderID, privacy: .public) makeBookmark FAILED")
            await presentFolderGrantFailed(folderName: url.lastPathComponent)
            return
        }
        var updated = settings
        // Look again after the async picker; settings may have changed while it was open.
        guard updated.watchedFolder(id: folderID) != nil else {
            Self.grantLog.info("grant: folder \(folderID, privacy: .public) index gone after picker; resolving notice")
            noticeCenter?.resolve(notice)
            return
        }
        guard FolderAccess.isAccessible(bookmark: bookmark) else {
            await presentFolderGrantFailed(folderName: url.lastPathComponent)
            return
        }
        updated.grantFolderAccess(id: folderID, bookmark: bookmark, displayName: url.lastPathComponent)
        update(settings: updated)
        noticeCenter?.noteAction(.grantFolderAccess, on: notice)
        noticeCenter?.resolve(notice)
    }

    /// A folder grant the user actively made didn't take: macOS handed back a folder CopyFrost
    /// still can't read (most often because this build isn't code-signed with effective
    /// folder-access entitlements). Shown only after a real pick (never on cancel), so
    /// "Grant Access…" never reads as a silent no-op. The access-lost notice stays up on purpose:
    /// access really did fail, and the user can retry or turn folder watching off from it.
    private func presentFolderGrantFailed(folderName: String) async {
        let alert = NSAlert.question(String(localized: "CopyFrost still can’t read “\(folderName)”."), String(localized: """
            macOS didn’t grant access to that folder, so CopyFrost can’t resume watching it. \
            Try choosing it again, or turn off folder watching. If this keeps happening, the app \
            may not be signed with folder-access permissions on this Mac.
            """), cancel: String(localized: "OK"), choices: [])
        modalDepth += 1
        defer { modalDepth -= 1 }
        _ = await contentDialog.run(alert)
    }

    /// "Stop watching": drop the folder from both lists (restarts the watcher without it) and
    /// resolve the notice for good. The notice is about the folder, whose one bookmark serves
    /// both. Unlike the grant path, resolving here is unconditional: a
    /// removed folder can't become readable on its own, so we clear it on this runloop tick for
    /// immediate feedback. The watcher's reconcile-drop sweep also resolves the same id moments
    /// later (a harmless idempotent no-op), kept so removal via Settings is covered too.
    private func stopWatchingFolderFromNotice(_ notice: UserNotice) {
        guard let folderID = folderID(from: notice) else { return }
        var updated = settings
        updated.watchedFolders.removeAll { $0.id == folderID }
        updated.watchedVideoFolders.removeAll { $0.id == folderID }
        update(settings: updated)
        noticeCenter?.noteAction(.stopWatchingFolder, on: notice)
        noticeCenter?.resolve(notice)
    }

    func pasteClip(id: UUID, plain: Bool = false, transform: TransformID? = nil, copyWithoutPasting: Bool = false) {
        guard !popoverIsLocked else { openPanel(); return }
        guard !recording.isMasked(settings), let expected = menuFeed[id],
              !previewController.isEditing, activeSheet == nil,
              buildPanelIfNeeded() != nil, let vm = panelVM,
              !vm.isLocked, !vm.isMaskedForRecording else { return }
        cancelDelivery()
        let context = vm.deliveryContextTicket()
        let original = accessTicket()
        guard let intent = pasteCoordinator?.beginIntent() else { return }
        popoverDelivery = Task {
            guard context(), original() else { return }
            await vm.pasteFromPopover(id: id, intent: intent, asPlainText: plain,
                                      transform: transform, expectedRevision: expected,
                                      copyWithoutPasting: copyWithoutPasting, ifCurrent: original)
        }
    }

    private func showOrToggleStrip() {
        guard previewController.requestClose(), activeSheet == nil else { return }
        let visible = panel?.isVisible == true
        for step in PanelShowPolicy.steps(isVisible: visible, mode: panelVM?.displayMode ?? .full) {
            switch step {
            case .rememberPasteTarget: pasteCoordinator?.rememberActiveApp()
            case .openFromClosed: openPanel()
            case .expandToFull: panelVM?.expandToFull()
            case .raise: panel?.show()
            }
        }
    }

    func sizeWindowToMode() {
        if let panelVM { panel?.configure(for: panelVM) }
    }

    func openPanel(mode: PanelDisplayMode? = nil) {
        scheduleExpiry(purgeNow: true)                       // metadata-only deletion; safe while locked
        let opensLocked = settings.requireTouchIDOnOpen || session.isLocked
        // The post-lock rebuild moves behind the gate (the feature-03 hand-off):
        // building the index decrypts every non-secret row, which must not happen
        // before the user authenticates.
        if !opensLocked { rebuildSearchIndexIfNeeded() }
        guard let panel = buildPanelIfNeeded(), let vm = panelVM else { return }
        // Re-derive the mode from settings on every open-from-hidden, then size the
        // window to it BEFORE show so a quick-strip user sees the strip each fresh open
        // (the panel is built once and retained, so this re-show branch must re-pick).
        // The grant can change in System Settings, and a dev rebuild can revoke it (TCC identity
        // churn), so every open reads it again. Paste or Copy on every label follows it.
        vm.showsAccessibilityHint = !AccessibilityPermission.isGranted
        vm.setLocked(opensLocked, sessionLocked: session.isLocked)
        vm.requestOpen()
        if let mode, !opensLocked { vm.displayMode = mode }
        #if DEBUG && COPYFROST_TELEMETRY
        DebugUsage.shared.setLocked(opensLocked || recording.isMasked(settings))
        if !opensLocked { DebugUsage.shared.count(vm.displayMode == .strip ? .strip : .history) }
        #endif
        sizeWindowToMode()
        panel.show()
        attemptStartRecordingDetector()           // ui-15: start the mask detector on show, gated by preflight
        vm.onAppear()
        if opensLocked { vm.requestUnlock(mode: mode) }
    }

    /// Try to bring up the recording-mask detector for the visible panel. start() preflights with no
    /// prompt: granted -> it runs (and we resolve any pending notice + log the first transition);
    /// ungranted in the mode that masks on detection -> we post screenRecordingNeeded once (deduped by inbox id).
    /// The heuristic is a best-effort aid and cannot guarantee capture exclusion.
    func attemptStartRecordingDetector() {
        guard let recordingDetector else { return }
        if recordingDetector.start() {
            recordingDetector.probeNow()
            resolvePermissionNotice(.screenRecordingNeeded, log: "Screen recording granted, detector started")
            return
        }
        noticeCenter?.reviewRecordingAccess(mode: settings.recordingMode, granted: false)
    }

    /// Resolve a pending permission notice (if live) and log the grant, once. The `contains` guard is
    /// what keeps the log line from firing on every panel open; `resolvePermission` is already an
    /// idempotent no-op for an absent id. Shared by the clipboard (capture-tick) and screen-recording
    /// (panel-open) resolve paths.
    private func resolvePermissionNotice(_ kind: NoticeKind, log: String) {
        guard let center = noticeCenter, center.contains(kind: kind) else { return }
        center.resolvePermission(id: kind.rawValue)
        appLog?.info("permissions", log)
    }

    /// Build the panel window + VM once and retain them, returning the window. Idempotent:
    /// a second call returns the existing window without rebuilding (so `openPanel` and the
    /// popover's gated paste share the ONE VM, the single source of truth for paste/reveal
    /// state). Construction only; showing and the per-open mode/lock re-derivation stay in
    /// `openPanel`. nil only if the query isn't ready yet (pre-bootstrap).
    @discardableResult
    func buildPanelIfNeeded() -> PanelWindow? {
        if let panel { return panel }
        guard let query = historyQuery else { return nil }
        let vm = HistoryPanelViewModel(
            query: query,
            settings: settings,
            searchIndex: searchIndex,
            authGate: SystemAuthGate(),
            onClose: { [weak self] in self?.panel?.hide() },
            onSettingsChange: { [weak self] in self?.update(settings: $0) },
            onPaste: { [weak self] id, asPlainText, transform in
                self?.paste(rowID: id, asPlainText: asPlainText, transform: transform)
            },
            onPin: { [weak self] id in self?.pin(rowID: id) },
            onDelete: { [weak self] id in self?.delete(rowID: id) },
            onCopy: { [weak self] id in self?.copy(rowID: id) },
            onSetTTL: { [weak self] id, interval in self?.setTTL(rowID: id, interval: interval) },
            onMoveToSecure: { [weak self] id in self?.moveToSecure(rowID: id) },
            availableTransforms: transformConfig.availableTransforms(),
            onUnlock: { [weak self] in
                self?.captureTransitions.unlock()
                self?.presentationBlocked = self?.recording.isMasked(self?.settings ?? .default) ?? false
                #if DEBUG && COPYFROST_TELEMETRY
                DebugUsage.shared.setLocked(self?.presentationBlocked ?? true)
                #endif
                self?.reconcileProxies(restart: true)
                self?.rebuildSearchIndexIfNeeded()
                // Re-feed the popover model. This clears the lock badge only when
                // requireTouchIDOnOpen is off; when it's on, popoverIsLocked stays true by the
                // unified predicate, so the badge deliberately stays lit through this session
                // (Decision 1).
                self?.refreshMenuBarCount(afterUnlock: true)
                self?.pulse(.unlock)
                // The gate is deviceOwnerAuthentication (Touch ID or password); LAContext doesn't
                // reliably report which, so the line stays honest at "Unlocked".
                self?.appLog?.info("security", "Unlocked")
            },
            onIdleLock: { [weak self] in self?.lockNow(reason: .idle) },
            appLog: appLog
        )
        // The popover can deliver through this model before the panel was ever shown, and its
        // prompts name Paste or Copy from the hint. openPanel refreshes it before every show.
        vm.showsAccessibilityHint = !AccessibilityPermission.isGranted
        self.panelVM = vm
        observeCleanupProtection()
        // fix-11 re-review MINOR: seed the fresh VM as never-opened. pasteClip can reach
        // this builder and call reload() for a popover one-tap paste WITHOUT ever showing the
        // panel; openPanel's own requestOpen()/onAppear() (called right after, on every real
        // show) clear this immediately, so a legitimate open is unaffected.
        vm.beginDelivery = { [weak self] in
            self?.delivery?.cancel()
            return self?.pasteCoordinator?.beginIntent()
        }
        vm.markNeverOpened()
        if menuBar?.isPopoverShown == true { vm.menuDidShow() }
        // fix-10 (Decision 2, belt and braces): seed the fresh VM locked whenever either auth
        // setting is on, so NO caller can ever meet a born-unlocked VM. pasteClip's own policy
        // check already routes to openPanel() before reaching this builder, but this closes the
        // hole structurally rather than relying on every future caller remembering the check.
        // A wipe on an empty, never-loaded VM is harmless; openPanel's own setLocked (per-open)
        // still applies on every real show.
        vm.setLocked(settings.requireTouchIDOnOpen || session.isLocked, sessionLocked: session.isLocked)
        // ui-18: seed the banners with the current Listed slice and route each banner's actions +
        // body-tap through the same per-notice handlers the menu-bar surfaces use. The noticeObserver
        // keeps `listedNotices` live after.
        vm.listedNotices = noticeCenter?.listed ?? []
        vm.onNoticeAction = { [weak self] action, notice in self?.handleNoticeAction(action, on: notice) }
        // The panel surfaces the notice card itself, so a banner tap
        // only LOGS the open here. It must NOT call handleNoticeOpen, which opens the menu-bar popover
        // anchored at the status item -- away from the panel, and it would dismiss the floating panel.
        // The menu-bar icon + right-click fallback keep handleNoticeOpen (menuBar?.onNoticeOpen).
        vm.onNoticeOpen = { [weak self] notice in self?.noticeCenter?.noteOpened(notice) }
        vm.onRecordingSettings = { [weak self] in self?.openSettings(to: .recording) }
        vm.onTurnOffMasking = { [weak self] in self?.unmaskFromPanel() }
        vm.capturePaused = session.paused
        wirePanel(vm)
        let window = PanelWindow(rootView: HistoryPanelView(
            viewModel: vm, previewController: previewController,
            openSettings: { [weak self] route in self?.openSettings(to: route) }
        ))
        self.panel = window
        // fix-09 #3: while a reveal/paste/unlock auth sheet is up, the panel must not read its
        // resignKey (the sheet took NSApp.keyWindow) as a click-away and close out from under it.
        window.suppressAutoHide = { [weak self, weak vm] in
            vm?.isAuthenticating == true || self?.previewController.isEditing == true ||
                self?.activeSheet != nil || (self?.modalDepth ?? 0) > 0
        }
        // Every hide path funnels through PanelWindow.hide() (including the resignKey
        // click-away the app never sees), so this one hook cancels the VM's pending
        // expiry reload on every dismiss.
        window.onHide = { [weak self] in
            if self?.hidingForDelivery == false { self?.cancelDelivery() }
            self?.endContentPresentation()
            self?.panelVM?.panelDidHide()
            self?.endRegularHistory()
            if self?.menuBar?.isPopoverShown != true { self?.recordingDetectorDidClose() }
            if self?.settings.requireTouchIDOnOpen == true { self?.fileMonitor.stop() }
        }
        displayModeObserver = window.observeLayout(of: vm)
        vm.isRecordingDetected = recording.isDetected
        vm.isMaskedForRecording = recording.isMasked(settings)
        return window
    }

    func cancelDelivery() {
        pasteCoordinator?.invalidateIntents()
        delivery?.cancel()
        popoverDelivery?.cancel()
        delivery = nil
        popoverDelivery = nil
    }

    private func paste(rowID: UUID, asPlainText: Bool, transform: TransformID? = nil) {
        deliver(rowID, mode: asPlainText ? .plainTextOnly : .fullFormats, transform: transform)
    }

    private func copy(rowID: UUID) {
        deliver(rowID, mode: nil, transform: nil)
    }

    private func deliver(_ id: UUID, mode: PasteCoordinator.Mode?, transform: TransformID?) {
        guard let query = historyQuery, let pasteCoordinator, !session.isLocked,
              activeSheet == nil, !previewController.isEditing,
              !recording.isMasked(settings), let vm = panelVM,
              !vm.isLocked, !vm.isMaskedForRecording,
              let approval = vm.deliveryApproval, approval.id == id,
              let approvedRevision = approval.revision, let intent = approval.intent,
              let historyRevision else { return }

        delivery?.cancel()
        let ticket = session.generation
        let config = transformConfig
        let pasting = approval.pastes
        let original = accessTicket()
        let context = approval.isCurrent
        let selection: @Sendable () -> Bool = { original() && context() }
        let authorized = deliveryAuthorization(in: vm, history: historyRevision)
        let valid = { @MainActor in authorized() && selection() }

        delivery = Task { [weak self] in
            guard let self, valid() else { return }
            do {
                guard let live = try await query.deliveryRow(for: id),
                      DeliveryCheck.allows(live, revision: approvedRevision, protected: approval.isProtected, at: Date()),
                      valid() else {
                    if valid() { await self.refreshPanelIfNeeded() }
                    return
                }
                if let transform {
                    guard config.textReviewChoices(for: live).contains(where: { $0.id == transform }) else { return }
                }
                guard var request = try await query.pasteRequest(for: id, revision: approvedRevision),
                      live.isProtected == request.concealed, valid() else {
                    if valid() { await self.refreshPanelIfNeeded() }
                    return
                }
                var appliedTransform: TransformID?
                // A caption that fails to decode must not bypass an active source rule.
                let eligible = mode != nil && live.hasPlainText && !request.concealed && !live.isProxy
                if transform != nil && !eligible { return }
                if eligible {
                    switch config.resolve(explicit: transform, bundleID: request.sourceBundleID,
                                          for: live, autoPasteEnabled: pasting) {
                    case .noRule:
                        break
                    case .cancel:
                        return
                    case .incompatibleRule(let message):
                        guard let checked = try await query.deliveryRow(for: id), checked == live,
                              checked.isLive(at: Date()), valid(), self.activeSheet == nil,
                              self.modalDepth == 0 else { return }
                        self.modalDepth += 1
                        defer { self.modalDepth -= 1 }
                        await self.reportFailure(message, logged: "This source app rule can’t transform a caption.")
                        return
                    case .review(let choice):
                        guard let engine = self.transformEngine, let text = request.plainText else { return }
                        var proposed = config.options
                        if let format = approval.colorFormat {
                            guard choice.id == BuiltinTransform.colorFormat.id, live.primaryType == .color,
                                  !self.recording.isMasked(self.settings) else { return }
                            proposed.colorFormat = format
                        }
                        let decision = await self.reviewTransform(
                            choice, row: live, input: text, options: proposed, canPaste: pasting,
                            textIsCurrent: valid
                        )
                        guard valid(),
                              let checked = try await query.deliveryRow(for: id),
                              checked == live, valid() else { return }
                        switch decision {
                        case .cancel: return
                        case .replace(let selected, let output):
                            guard config.transform(withID: selected.id) == selected else { return }
                            if await self.saveText(live, text: output, replacingTransform: true,
                                                   ifCurrent: selection) {
                                self.panelVM?.recordReviewedTransform(selected.id)
                                #if DEBUG && COPYFROST_TELEMETRY
                                DebugUsage.shared.count(.transform, category: live.primaryType)
                                #endif
                            }
                            return
                        case .use(let selected, let approved, let options):
                            guard config.transform(withID: selected.id) == selected else { return }
                            let result = try await engine.preparePaste(request, transform: selected, options: options)
                            guard valid(), self.transformConfig == config, let output = result.plainText,
                                  output.utf8.elementsEqual(approved.utf8) else { return }
                            if result.concealed && self.settings.requireTouchIDForCredentials {
                                let reason = DeliveryWording(autoPasteEnabled: pasting).protectedConversionReason
                                guard await SystemAuthGate().authenticate(reason: reason),
                                      valid(), self.transformConfig == config else { return }
                            }
                            request = result
                            appliedTransform = selected.id
                        }
                    }
                }
                guard valid(),
                      let current = try await query.deliveryRow(for: id),
                      current == live, valid() else { return }

                var dispatching = false
                var hiddenContext: (@Sendable () -> Bool)?
                let hide = vm.$isPanelHidden.dropFirst().sink { [weak self] hidden in
                    dispatching = hidden && self?.hidingForDelivery == true
                }
                defer { hide.cancel() }

                let canDispatch = { @MainActor in
                    guard authorized(),
                          DeliveryCheck.allows(current, revision: approvedRevision,
                                               protected: approval.isProtected, at: Date()),
                          self.activeSheet == nil else { return false }
                    if !dispatching { return selection() }
                    guard vm.isPanelHidden, self.panel?.isVisible == false else { return false }
                    if hiddenContext == nil { hiddenContext = vm.deliveryContextTicket() }
                    return hiddenContext?() == true
                }

                let result: AutoPasteResult
                if let mode {
                    result = await pasteCoordinator.paste(
                        request, mode: mode, autoPasteEnabled: pasting,
                        intent: intent, isCurrent: canDispatch
                    )
                } else {
                    result = await pasteCoordinator.copyToClipboard(
                        request, intent: intent, isCurrent: canDispatch
                    )
                }
                guard self.session.permitsDelivery(ticket) else { return }
                self.panelVM?.notePasteResult(result)
                if let appliedTransform, result.retainsDeliveredCopy {
                    self.panelVM?.recordReviewedTransform(appliedTransform)
                }
                #if DEBUG && COPYFROST_TELEMETRY
                if result == .posted || result == .copied || result == .notPermitted || result == .disabled {
                    let feature: DebugUsage.Feature = result == .posted ? (mode == .plainTextOnly ? .plain : .paste) : .copy
                    DebugUsage.shared.count(feature, category: live.primaryType, protected: request.concealed)
                    if appliedTransform != nil && !request.concealed { DebugUsage.shared.count(.transform, category: live.primaryType) }
                }
                #endif
                switch result {
                case .posted:
                    self.pulse(.paste)
                    if self.settings.promoteAfterPaste, !current.pinned, let store = self.store {
                        do {
                            let permit = self.session.commitPermission()
                            if try await store.recordSuccessfulPaste(id: id, revision: approvedRevision, ifCurrent: permit) {
                                await self.refreshPanelIfNeeded()
                                self.refreshMenuBarCount()
                                self.scheduleExpiry()
                            }
                        } catch {
                            self.appLog?.warning("history", "Paste command sent. The saved item could not be updated.")
                        }
                    }
                    self.appLog?.info("paste", LogMessage.paste(request: request,
                        targetApp: pasteCoordinator.targetAppDisplayName ?? "an app"))
                case .copied, .disabled, .notPermitted:
                    self.pulse(.copy)
                    self.appLog?.info("paste", LogMessage.copyToClipboard(request: request))
                    self.panel?.hide()
                case .eventCreationFailed, .targetUnavailable:
                    await self.reportFailure(localized: "Copied to the clipboard. Press ⌘V in the intended app.")
                case .unsupportedFormat, .writeFailed:
                    await self.reportFailure(localized: "Could not copy this format. Select another item or format.")
                case .clipboardChanged:
                    await self.reportFailure(localized: "The clipboard changed. Paste was cancelled.")
                case .cancelled, .cancelledAfterWrite:
                    break
                }
            } catch {
                if valid() {
                    await self.reportFailure(localized: "Could not prepare this item. Try again without a transform.")
                }
            }
        }
    }

    func reportFailure(localized message: LocalizedStringResource, locked: Bool = false) async {
        await reportFailure(String(localized: message), logged: message.key, locked: locked)
    }

    /// Names nothing from History, so a lock leaves it open. `logged` is the English log line.
    /// `locked` shows it while CopyFrost is locked too.
    func reportFailure(_ message: String, logged: String, locked: Bool = false) async {
        appLog?.error("history", logged)
        guard locked || !session.isLocked else { return }
        let alert = NSAlert.question("CopyFrost", message, cancel: String(localized: "OK"), choices: [])
        _ = await ContentDialog.modal { alert.runModal() }
    }

    /// Whether using an item pastes it right now.
    var pastes: Bool { settings.pastes(allowed: AccessibilityPermission.isGranted) }

    func menuRefreshDidClose() {
        invalidateMenuOnDismissal()
        panelVM?.menuDidClose()
        menuRefresh?.cancel()
        menuSelection = nil
        menuFeed.removeAll()
        panelVM?.clearMenuReveal()
    }

    func recordingDetectorDidClose() {
        if activeSheet == nil && !cleanup.isOnScreen && exportTask == nil && !exportPanel.isPresenting && !fileSaved.isOpen && panel?.isVisible != true && menuBar?.isPopoverShown != true {
            recordingDetector?.stop()
        }
    }

    private static let unconfirmedChangeMessage =
        LocalizedStringResource("Could not update history. The change was not confirmed.")

    func mutate(
        _ operation: @escaping @MainActor (ClipStore, HistoryQuery, @escaping @Sendable () -> Bool) async throws -> Bool
    ) {
        guard let store, let query = historyQuery, !session.isLocked else { return }
        guard !applyingLimit else {
            Task { await reportFailure(localized: Self.unconfirmedChangeMessage) }
            return
        }
        cancelDelivery()
        let valid = session.commitPermission()
        Task { [weak self] in
            guard let self, valid() else { return }
            do {
                let changed = try await operation(store, query, valid)
                if !changed {
                    self.appLog?.info("history", "The selected item is no longer available")
                }
                await self.refreshPanelIfNeeded()
                self.refreshMenuBarCount()
                self.scheduleExpiry()
            } catch is CancellationError {
                return
            } catch {
                await self.reportFailure(localized: Self.unconfirmedChangeMessage)
                await self.refreshPanelIfNeeded()
            }
        }
    }

    func pin(rowID: UUID) {
        let cap = settings.maxItems
        mutate { [weak self] store, query, valid in
            guard let self, let row = try await query.deliveryRow(for: rowID), valid() else { return false }
            if row.pinned {
                guard let plan = try await store.planUnpin(id: rowID, maxItems: cap) else { return false }
                if plan.removalCount > 0 {
                    self.modalDepth += 1
                    defer { self.modalDepth -= 1 }
                    guard await self.allowRemoval(plan.removalCount, protected: plan.includesProtected,
                                                  action: String(localized: "Unpin and remove items?"),
                                                  confirmation: String(localized: "Unpin"),
                                                  formerPin: plan.removesFormerPin) else { return false }
                }
                guard valid(), self.settings.maxItems == cap else { return false }
                let removed = try await store.unpin(confirming: plan, ifCurrent: valid)
                if !removed.isEmpty { await self.afterRemoval(removed) }
            } else {
                guard try await store.setPinned(true, id: rowID, ifCurrent: valid) else { return false }
            }
            self.pulse(row.pinned ? .unpin : .pin)
            #if DEBUG && COPYFROST_TELEMETRY
            DebugUsage.shared.count(.pin, category: row.primaryType, protected: row.isProtected)
            #endif
            return true
        }
    }

    func delete(rowID: UUID, revision: UUID? = nil, isCurrent: @escaping @Sendable () -> Bool = { true }) {
        let row = panelVM?.rows.first(where: { $0.id == rowID })
        let expected = revision ?? row?.revision
        mutate { [weak self] store, _, valid in
            let deleted: Bool
            if let expected {
                deleted = try await store.delete(id: rowID, expectedRevision: expected, ifCurrent: { valid() && isCurrent() })
            } else {
                guard row?.isDamaged == true else { return false }
                deleted = try await store.deleteDamaged(id: rowID, ifCurrent: { valid() && isCurrent() })
            }
            if deleted {
                self?.pulse(.delete)
                self?.reconcileProxies()
                await self?.searchIndex?.remove(ids: [rowID])
            }
            return deleted
        }
    }

    private func setTTL(rowID: UUID, interval: TimeInterval?) {
        mutate { store, _, valid in
            try await store.setExpiry(interval.map { Date().addingTimeInterval($0) }, id: rowID, ifCurrent: valid)
        }
    }

    func moveToSecure(rowID: UUID, revision: UUID? = nil) {
        let style = settings.secretMaskStyle
        let ttl = settings.categoryTTLs[.credential] ?? .minutes(10)
        let expected = revision ?? panelVM?.rows.first(where: { $0.id == rowID })?.revision ?? menuFeed[rowID]
        mutate { [weak self] store, _, valid in
            guard let expected else { return false }
            let changed = try await store.reclassifyAsCredential(id: rowID, style: style, revision: expected, secretRetention: ttl, ifCurrent: valid)
            if changed {
                await self?.searchIndex?.remove(ids: [rowID])
                self?.appLog?.info("security", "Reclassified a clip to Secret")
            }
            return changed
        }
    }

    @objc private func didWake() {
        retryStorageIfNeeded()
        reconcileProxies()
        scheduleExpiry(purgeNow: true)
    }

    func scheduleExpiry(purgeNow: Bool = false) {
        expiryTimer?.cancel()
        guard let query = historyQuery, let store else { return }
        expiryTimer = Task { [weak self] in
            await HistoryExpiryMaintenance.run(
                purgeNow: purgeNow,
                nextExpiry: { try await query.nextExpiry() },
                purge: {
                    let purged = try await store.purgeExpired(now: Date())
                    await self?.searchIndex?.remove(ids: purged)
                    if !purged.isEmpty {
                        self?.appLog?.info("maintenance", "Purged \(purged.count) expired clips")
                        await self?.refreshPanelIfNeeded()
                        self?.refreshMenuBarCount()
                    }
                    await self?.logStore?.purge(now: Date())
                },
                onFailure: { failure in
                    self?.appLog?.error("maintenance", failure == .lookup
                        ? "Could not determine the next history expiry" : "Could not purge expired history")
                    self?.refreshMenuBarCount()
                }
            )
        }
    }

    func refreshPanelIfNeeded() async {
        guard let panelVM, panel?.isVisible == true, !session.isLocked else { return }
        // While a draft is open, a refresh for a different row must not discard that draft.
        if previewController.isEditing, let id = panelVM.selectedID, let query = historyQuery,
           let current = panelVM.rows.first(where: { $0.id == id }), current.revision != nil,
           let live = try? await query.deliveryRow(for: id), current.revision == live.revision,
           live.isAvailable, live.isLive(at: Date()), previewController.isEditing {
            panelRefreshPending = true
            return
        }
        panelRefreshPending = false
        await panelVM.reload()
    }

    private var captureRefreshInFlight = false
    private var captureRefreshPending = false

    /// A capture was committed (fresh insert or dedup-bump), from any path. Pulse the menu-bar
    /// icon (per commit, unless muted), then refresh the open panel + header count. The single
    /// capture→UI hook. The panel/count refresh is trailing-coalesced: a burst (folder-watch
    /// drop, rapid re-copy) collapses to one in-flight refresh plus one final pass, so N commits
    /// don't trigger N store reads, while the last commit still sees final state.
    @MainActor
    private func handleCaptureCommitted(category: PrimaryType) async {
        // ui-14: pulse only when the master animation is on AND this category is animated. The
        // category is consumed HERE and never passed to pulseCapture()/MenuBarController, so the
        // pulse can't vary by category (a per-category visual would signal "a secret was copied").
        guard session.canCapture else { return }
        if settings.shouldAnimateCapture(for: category) { menuBar?.pulseCapture() }
        // feature-16: trim the activity log on the capture cadence (the other neighbour of the
        // ClipStore purge), so the ring-buffer rides the same high-frequency hook.
        if let logStore { Task { await logStore.purge(now: Date()) } }
        guard !captureRefreshInFlight else { captureRefreshPending = true; return }
        captureRefreshInFlight = true
        defer { captureRefreshInFlight = false }
        repeat {
            captureRefreshPending = false
            reconcileProxies()
            await refreshPanelIfNeeded()
            refreshMenuBarCount()
        } while captureRefreshPending
    }

    func scheduleCaptureTransition(
        rebaseline: Bool,
        beforeUpdate: @escaping @MainActor () async -> Void = {}
    ) {
        captureTransitions.schedule(rebaseline: rebaseline, beforeUpdate: beforeUpdate)
    }

    private func makeCaptureTransitions() -> CaptureTransitions {
        CaptureTransitions(session: session, policy: { [unowned self] in
            .init(settings: settings, transforms: transformConfig, historyFull: historyFull)
        }, parts: { [weak self] in
            guard let self, let coordinator, let poller, let screenshotWatcher else { return nil }
            return .init(coordinator: coordinator, clipboard: poller, folders: screenshotWatcher) { [weak self] board in
                let source = await MainActor.run { () -> (String?, String?)? in
                    guard self?.historyFull == false, self?.session.canCapture == true else { return nil }
                    let active = NSWorkspace.shared.frontmostApplication
                    return (active?.bundleIdentifier, active?.localizedName)
                }
                guard let source else { return }
                await coordinator.handle(snapshot: board, sourceBundleID: source.0, sourceAppName: source.1)
            }
        })
    }

    enum LockReason { case panic, menu, idle, screen }

    func lockNow(forceReauthOnNextOpen: Bool = true, reason: LockReason = .menu) {
        endContentPresentation()
        menuActionTask?.cancel()
        fileMonitor.stop()
        menuSelection = nil
        presentationBlocked = true
        #if DEBUG && COPYFROST_TELEMETRY
        DebugUsage.shared.setLocked(true)
        #endif
        pulse(.lock)
        cancelHistoryExport()
        cleanup.close()
        limitReview.dismiss()
        discardProtectedGuides()
        menuValidity.invalidate()
        let requiresUnlock = forceReauthOnNextOpen || settings.requireTouchIDOnOpen
        if requiresUnlock {
            captureTransitions.lock()
        } else {
            session.invalidate()
        }
        cancelDelivery()
        settingsAuthorization?.cancel()
        indexBuild?.cancel()
        panel?.hide()
        panelVM?.setLocked(true, sessionLocked: session.isLocked)
        Task { await searchIndex?.wipe() }
        switch reason {
        case .screen: appLog?.info("security", "Locked with screen")
        case .panic: appLog?.warning("security", "Locked (panic)")
        case .menu: appLog?.info("security", "Locked (Lock Now)")
        case .idle: appLog?.info("security", "Idle timeout")
        }
        refreshMenuBarCount()
    }

    private func togglePause() {
        captureTransitions.togglePause()
        panelVM?.capturePaused = session.paused
        SetupView.refreshStatus(in: setupWindow)
        reconcileProxies(restart: true)
        cancelDelivery()
        refreshMenuBarCount()
        if session.paused { pulse(.pause) }
        else if !historyFull && session.canCapture { pulse(.resume) }
    }

    private func toggleScreenshotCapture() {
        guard !popoverIsLocked else { return }
        let next = settings.togglingScreenshotMaster()
        guard next != settings else { openMediaSettings(); return }
        update(settings: next)
        // The popover stays open on this toggle (unlike the other commands), so re-feed the menu-bar
        // model: it rebuilds the open popover's content with the new master state, so the switch
        // reflects the flip in place instead of only on the next open.
        refreshMenuBarCount()
    }

    #if COPYFROST_LOGS
    /// ui-19: build the Settings ▸ Logs view model over the app's real LogStore + the live notice
    /// center. Returns nil before bootstrap (the store isn't up); Settings only opens after bootstrap,
    /// so it is non-nil in practice. `live` and `onNoticeAction` reuse the exact pieces the panel and
    /// menu-bar notice surfaces already use, so a still-live notice stays actionable from the Logs.
    func makeLogsViewModel() -> LogsViewModel? {
        guard let logStore else { return nil }
        return LogsViewModel(
            store: logStore,
            live: { [weak self] in self?.noticeCenter?.inbox ?? [] },
            onNoticeAction: { [weak self] action, notice in self?.handleNoticeAction(action, on: notice) },
            policy: .current
        )
    }
    #endif

    #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
    /// The activity a bug report can attach. Nil when it can't be read.
    func activityLog() async -> SupportLog? {
        guard let entries = try? await logStore?.readRecent(limit: LogRetentionPolicy.current.maxEntries,
                                                            source: nil, minLevel: nil) else { return nil }
        return SupportLog(entries: entries)
    }
    #endif

    /// ui-13: build the Settings ▸ Permissions view model over the app's real permission probes. The
    /// probes are READ-ONLY reflections of OS / login-item / folder state; the VM never grants or
    /// persists anything. The clipboard read uses the VM's 15.4-gated default. `log` routes the two
    /// metadata-only permission lines into the same activity log every other app-action uses. nil
    /// before bootstrap, like makeLogsViewModel.
    func makePermissionsViewModel() -> PermissionsViewModel? {
        guard let appLog else { return nil }
        return PermissionsViewModel(
            accessibilityGranted: { AccessibilityPermission.isGranted },
            loginItemEnabled: { [weak self] in
                guard let self else { return false }
                return loginItemOffer.shows(choice: settings.launchAtLogin, system: loginItems.isEnabled)
            },
            folderStatuses: { [weak self] in self?.watchedFolderHealth() ?? [] },
            settingsSnapshot: { [weak self] in self?.settings ?? .default },
            log: appLog
        )
    }

    /// Map each folder of a switched-on list to whether it is usable right now, for the Permissions
    /// folder-health summary. A folder in both lists counts once. A bookmarked folder uses the
    /// same `isAccessible` capability test the watcher uses (so
    /// they can't disagree); a seeded default with no bookmark (Desktop, resolved directly when
    /// unsandboxed) is treated as accessible. Metadata only (a display name + a bool), never content.
    private func watchedFolderHealth() -> [WatchedFolderHealth] {
        settings.activeWatchedFolders.map { folder in
            let accessible = folder.bookmarkData.map(FolderAccess.isAccessible(bookmark:)) ?? false
            return WatchedFolderHealth(displayName: folder.displayName, isAccessible: accessible)
        }
    }

    private(set) var settingsWindow: NSWindow?

    /// Restore `.accessory` only when this is the LAST policy-window leaving the screen.
    /// Four retained windows (Settings, What's New, About, Acknowledgements) flip the app to
    /// `.regular` while up; each keeps its OWN willClose observer (so closing one can't unhook
    /// another, the ui-10 fix). But the *action* on close must be shared: with two of them open,
    /// dropping to `.accessory` the moment the first closes would kill the Dock icon and the
    /// surviving window's foreground emphasis. So restore only when no OTHER policy-window is
    /// still visible.
    ///
    /// Subtlety: willCloseNotification fires while `closing` is STILL isVisible (it hides AFTER
    /// the notification), so we must exclude it from the check; otherwise the just-closed window
    /// always looks visible and the app would never drop to `.accessory` even when the last
    /// window closes. Each handler passes its own window; we test only the OTHER three.
    func restoreAccessoryUnlessOtherPolicyWindowVisible(closing: NSWindow?) {
        guard !presentedHistory else { return }
        let others = [settingsWindow, whatsNewWindow, aboutWindow, acknowledgementsWindow, setupWindow]
            .compactMap { $0 }
            .filter { $0 !== closing } + supportWindows.windows
        guard !others.contains(where: \.isVisible) else { return }
        NSApp.setActivationPolicy(.accessory)
    }

    /// Section links such as Keyboard Shortcuts keep the window's last visited pane.
    func openSettings(to section: SettingsSection) {
        if let settingsWindow { SettingsView.dismissSearch(in: settingsWindow) }
        UserDefaults.standard.set(section.rawValue, forKey: SettingsSection.selectionDefaultsKey)
        openSettings()
    }

    func openSettings(to route: SettingsRoute) {
        openSettings(to: route.section)
        Task { @MainActor [weak self] in
            await Task.yield()
            guard self?.settingsWindow?.isVisible == true,
                  UserDefaults.standard.string(forKey: SettingsSection.selectionDefaultsKey) == route.section.rawValue
            else { return }
            route.reveal()
        }
    }

    func openSettings() {
        // An .accessory app's window can't become key, so switch to .regular while it's up
        // and drop back to .accessory on close to stay a menu-bar-only app.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        cleanup.windowOpened()
        if let settingsWindow {
            settingsWindow.makeKeyAndOrderFront(nil)
            return
        }

        let hosting = NSHostingController(rootView: SettingsRoot(delegate: self))
        // Drive the window's resize bounds from SettingsView's .frame(minWidth…maxWidth) instead of
        // the NavigationSplitView's unreliable fitting size. Without this the window opened too small,
        // so the content overflowed it: the sidebar was pushed off the left edge and the detail pane
        // clipped on the right (most visible on the wide Logs tab).
        hosting.sizingOptions = [.minSize, .maxSize]
        let window = NSWindow(contentViewController: hosting)
        window.title = String(localized: "CopyFrost Settings")
        // .resizable so the min/ideal/max frame is actually usable; open at the ideal within bounds.
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: SettingsLayout.windowIdealWidth, height: SettingsLayout.windowIdealHeight))
        window.isReleasedWhenClosed = false
        window.center()
        self.settingsWindow = window
        restoreAccessoryPolicyWhenSettingsCloses(window)
        CopyFrostAppearance.prepare(window)
        window.makeKeyAndOrderFront(nil)
    }

    /// The willClose observer for the (reused) Settings window. Registered once when
    /// the window is first created and intentionally never removed: the window lives
    /// for the app's lifetime (isReleasedWhenClosed = false). The previous shape
    /// removed it inside the handler via a mutable `token` local, which was both the
    /// Swift 6 Sendable warning and a bug: after the first close the observer was
    /// gone, so later Settings closes left the .regular policy (lingering Dock icon).
    private var settingsCloseObserver: NSObjectProtocol?

    /// Drops back to .accessory once the Settings window closes, but only if no OTHER
    /// policy-window is still up (the shared guard keeps the Dock icon while another stays open).
    /// The window is reused, not recreated, so this observer is registered once and never removed.
    private func restoreAccessoryPolicyWhenSettingsCloses(_ window: NSWindow) {
        settingsCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] notification in
            // Read the closing window off the task-isolated notification BEFORE hopping onto the
            // main actor: the cast is nonisolated, and capturing `notification` itself into the
            // assumeIsolated block trips Swift 6's sending-risks-data-race check.
            let closing = notification.object as? NSWindow
            MainActor.assumeIsolated {
                self?.cleanup.windowClosed()
                self?.limitReceipt = nil
                self?.restoreAccessoryUnlessOtherPolicyWindowVisible(closing: closing)
            }
        }
    }

    /// Present the custom About window (ux #14), replacing orderFrontStandardAboutPanel. Reuses the
    /// showWhatsNew window pattern exactly: build once, retain in `aboutWindow`, flip to .regular
    /// while up so an .accessory app's window can become key, back to .accessory on its OWN close via
    /// `aboutCloseObserver` (NOT the Settings or What's New observer -- sharing one would clobber the
    /// other's Dock-icon restore, the ui-10 bug). Shows no clipboard content, so no ScreenCapturePolicy
    /// exclusion (the same call ui-10 made for What's New).
    func showAbout() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if let aboutWindow {
            aboutWindow.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: makeAboutView()))
        window.title = String(localized: "About CopyFrost")
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        self.aboutWindow = window
        restoreAccessoryPolicyWhenAboutCloses(window)
        CopyFrostAppearance.prepare(window)
        WindowPlacement.center(window, fittingContent: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeAboutView() -> AboutView {
        let version = AboutCopy.versionLine(
            short: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
            build: Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        )
        return AboutView(
            versionLine: version,
            onWebsite: { [weak self] in self?.showHelp(.website) },
            onSource: { NSWorkspace.shared.open(AboutLinks.sourceRepo) },
            onLicense: { [weak self] in self?.showAcknowledgements(focus: .applicationLicense) },
            onWhatsNew: { [weak self] in self?.showWhatsNew() },
            onAcknowledgements: { [weak self] in self?.showAcknowledgements(focus: nil) },
            onPrivacy: { [weak self] in self?.showHelp(.privacy) },
            onSetup: { [weak self] in self?.openSetup() },
            onSettings: { [weak self] in self?.openSettings() },
            iconAppearance: settings.iconAppearance
        )
    }

    /// Drops back to .accessory once the About window closes (only when no OTHER policy-window
    /// is still up). Stores its OWN observer so the windows can't unhook each other (ui-10), and
    /// shares the guard so an open sibling keeps the Dock icon.
    private func restoreAccessoryPolicyWhenAboutCloses(_ window: NSWindow) {
        aboutCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] notification in
            // Read the closing window off the task-isolated notification BEFORE hopping onto the
            // main actor: the cast is nonisolated, and capturing `notification` itself into the
            // assumeIsolated block trips Swift 6's sending-risks-data-race check.
            let closing = notification.object as? NSWindow
            MainActor.assumeIsolated {
                self?.restoreAccessoryUnlessOtherPolicyWindowVisible(closing: closing)
            }
        }
    }

    /// Present the Acknowledgements window (the bundled-license reader). `focus` pre-selects an
    /// entry: the About "License" button passes `.applicationLicense` so it opens on the app's license;
    /// the "Acknowledgements" button passes nil (starts on the first entry). Same window pattern as
    /// About/What's New, own retained window + observer. No clipboard content.
    func showAcknowledgements(focus: Acknowledgement?) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if let acknowledgementsWindow {
            if let focus {
                acknowledgementsWindow.contentViewController = NSHostingController(
                    rootView: acknowledgements(focus: focus)
                )
            }
            acknowledgementsWindow.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: acknowledgements(focus: focus)))
        window.title = String(localized: "Acknowledgements")
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        self.acknowledgementsWindow = window
        restoreAccessoryPolicyWhenAcknowledgementsCloses(window)
        CopyFrostAppearance.prepare(window)
        WindowPlacement.center(window, fittingContent: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func acknowledgements(focus: Acknowledgement?) -> AcknowledgementsView {
        AcknowledgementsView(focus: focus) { [weak self] in self?.acknowledgementsWindow?.close() }
    }

    /// Drops back to .accessory once the Acknowledgements window closes (only when no OTHER
    /// policy-window is still up). Stores its OWN observer so the windows can't unhook each
    /// other's restore (the ui-10 Dock-icon bug), and shares the guard so an open sibling
    /// (e.g. the About window that spawned this one) keeps the Dock icon.
    private func restoreAccessoryPolicyWhenAcknowledgementsCloses(_ window: NSWindow) {
        acknowledgementsCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] notification in
            // Read the closing window off the task-isolated notification BEFORE hopping onto the
            // main actor: the cast is nonisolated, and capturing `notification` itself into the
            // assumeIsolated block trips Swift 6's sending-risks-data-race check.
            let closing = notification.object as? NSWindow
            MainActor.assumeIsolated {
                self?.restoreAccessoryUnlessOtherPolicyWindowVisible(closing: closing)
            }
        }
    }

    // MARK: - Update notes (ui-10)

    /// SwiftPM builds can lack a marketing version. The placeholder never qualifies for a popup.
    private var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }

    /// The pure update-notes decision for the CURRENT state (version, marker, flag, whether the
    /// version has notes). One place builds the four inputs so the launch check and the badge
    /// query can't drift apart.
    private var currentUpdateOutcome: UpdateNotesDecision.Outcome {
        UpdateNotesDecision.evaluate(
            currentVersion: currentVersion,
            lastSeenVersion: updateNotesStore.lastSeenVersion,
            showUpdateNotesOnLaunch: settings.showUpdateNotesOnLaunch,
            hasNotesForCurrent: releaseNotes.notes.entry(for: currentVersion) != nil
        )
    }

    /// Whether there are notes the user hasn't seen (drives the menu-bar sparkle + What's New
    /// row). A badge-only query the menu feed can call any time; it never auto-shows.
    private var hasUnseenUpdateNotes: Bool { currentUpdateOutcome.badge }

    /// On launch: decide whether to pop the notes, badge, or silently advance the marker. Runs
    /// after the store/menu are up; does not block launch (the notes file is small and bundled).
    private func runUpdateNotesCheckAtLaunch() {
        let outcome = currentUpdateOutcome
        if outcome.storeSilently {
            updateNotesStore.lastSeenVersion = currentVersion   // fresh install / no-notes advance
        }
        if outcome.autoShow {
            showWhatsNew()                                       // writes lastSeenVersion on show
        }
        // The badge needs no extra call beyond this re-feed: refreshMenuBarCount reads
        // hasUnseenUpdateNotes, so the sparkle lights immediately even before the first capture.
        refreshMenuBarCount()
    }

    /// The willClose observer for the (reused) What's New window. Kept SEPARATE from the
    /// Settings observer: both windows flip the policy to .regular while up and restore
    /// .accessory on close, and sharing one observer would let closing one window clobber the
    /// other's restore (a lingering Dock icon). Registered once; never removed (the window
    /// lives for the app's lifetime, isReleasedWhenClosed = false).
    private var whatsNewCloseObserver: NSObjectProtocol?

    private var setupAccess: SetupAccess {
        SetupAccess(locked: session.isLocked, blocked: presentationBlocked, masked: recording.isMasked(settings))
    }

    var guidesRestricted: Bool { setupAccess != .open }
    var setupLocked: Bool { setupAccess == .closed }

    /// Both guides contain custom filter and transform names. Detach the entire hosting tree as soon as
    /// these libraries are no longer available. A first run keeps its choices, like the close button does.
    private func discardProtectedGuides() {
        guideValidity.invalidate()
        let closing = setupWindow
        if closing != nil {
            _ = setupVisit.end(.lock, saved: SetupView.closedDraft(in: closing))
            refreshSetupReminder()
        }
        closing?.orderOut(nil)
        closing?.contentView = nil
        setupWindow = nil
        discardUpdateTour()
        if let closing { restoreAccessoryUnlessOtherPolicyWindowVisible(closing: closing) }
    }

    private func discardUpdateTour() {
        if let observer = whatsNewCloseObserver {
            NotificationCenter.default.removeObserver(observer)
            whatsNewCloseObserver = nil
        }
        guard let closing = whatsNewWindow else { return }
        WhatsNewTour.cancelPending(in: closing)
        closing.orderOut(nil)
        closing.contentView = nil
        whatsNewWindow = nil
        restoreAccessoryUnlessOtherPolicyWindowVisible(closing: closing)
    }

    /// Manual opens always present a window. Only current notes can clear the badge.
    func showWhatsNew() {
        if whatsNewWindow?.isVisible != true { discardUpdateTour() }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let window = whatsNewWindow ?? makeWhatsNewWindow()
        CopyFrostAppearance.prepare(window)
        window.makeKeyAndOrderFront(nil)

        if let shown = releaseNotes.notes.presentation(for: currentVersion),
           let marker = shown.markerToStore(after: updateNotesStore.lastSeenVersion) {
            updateNotesStore.lastSeenVersion = marker
            refreshMenuBarCount()
        }
    }

    private func makeWhatsNewWindow() -> NSWindow {
        // One inversion point per surface: the checkbox is opt-OUT, so it binds to the inverse
        // of showUpdateNotesOnLaunch and routes the write back through update(settings:).
        let suppressBinding = Binding(
            get: { [weak self] in !(self?.settings.showUpdateNotesOnLaunch ?? true) },
            set: { [weak self] suppress in
                guard let self else { return }
                var s = self.settings
                s.showUpdateNotesOnLaunch = !suppress
                self.update(settings: s)
            }
        )
        let window = WhatsNewView.makeWindow(
            currentVersion: currentVersion, notes: releaseNotes.notes, suppressAutoPopup: suppressBinding,
            tour: guidesRestricted ? nil : makeUpdateTour()
        )
        self.whatsNewWindow = window
        restoreAccessoryPolicyWhenWhatsNewCloses(window)
        return window
    }

    /// Drops back to .accessory once the What's New window closes (only when no OTHER
    /// policy-window is still up). Stores its own observer so the windows don't unhook each
    /// other (ui-10), and shares the guard so an open sibling keeps the Dock icon.
    private func restoreAccessoryPolicyWhenWhatsNewCloses(_ window: NSWindow) {
        whatsNewCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] notification in
            let closing = notification.object as? NSWindow
            MainActor.assumeIsolated {
                self?.guideValidity.invalidate()
                self?.restoreAccessoryUnlessOtherPolicyWindowVisible(closing: closing)
            }
        }
    }

    private static func databaseDirectory() throws -> URL {
        let appSupport = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        // The existing history directory must survive changes to the product name.
        let dir = appSupport.appendingPathComponent("CopyFrost", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
#endif
