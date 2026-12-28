// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import SwiftUI
import Combine
import CopyFrostCore

@MainActor
public final class MenuBarController: NSObject, NSPopoverDelegate {
    public enum Action: Sendable, Equatable {
        case openHistory
        case lockNow
        case togglePause
        case deferSetup
        case dismissSetup
        case toggleScreenshotCapture
        case openSettings
        case openCaptureMediaSettings
        case openSetup
        case cleanUpHistory
        case openRecordingSettings
        case quit
        case about
        case pasteClip(UUID)           // paste a specific recent clip by id (re-gated app-side)
        case copyWithoutPasting(UUID)
        case whatsNew
    }

    public enum ClipAction: Sendable, Equatable {
        case select(UUID), togglePin(UUID), toggleReveal(UUID), moveToSecure(UUID), moveOutOfSecrets(UUID)
        case delete(UUID), editItem(UUID), showInFinder(UUID), relinkProxy(UUID), move(UUID, UUID)
        case saveToFile(UUID)
        case transform(UUID, UUID, TransformID)

        public var clipID: UUID {
            switch self {
            case .select(let id), .togglePin(let id), .toggleReveal(let id), .moveToSecure(let id),
                 .moveOutOfSecrets(let id), .delete(let id), .editItem(let id), .showInFinder(let id),
                 .relinkProxy(let id), .saveToFile(let id), .move(let id, _), .transform(let id, _, _): id
            }
        }
    }

    public enum Activity: Sendable, Equatable, CaseIterable {
        case capture, paste, copy, pin, unpin, delete, lock, unlock, pause, resume, warning

        fileprivate var spokenStatus: String {
            switch self {
            case .capture: String(localized: "status.captured", defaultValue: "Captured", comment: "What the menu bar icon just did, for VoiceOver")
            case .paste: String(localized: "Paste command sent")
            case .copy: String(localized: "Copied")
            case .pin: String(localized: "status.pinned", defaultValue: "Pinned", comment: "What the menu bar icon just did, for VoiceOver")
            case .unpin: String(localized: "Unpinned")
            case .delete: String(localized: "status.deleted", defaultValue: "Deleted", comment: "What the menu bar icon just did, for VoiceOver")
            case .lock: String(localized: "History locked")
            case .unlock: String(localized: "History unlocked")
            case .pause: String(localized: "Capture paused")
            case .resume: String(localized: "Capture resumed")
            case .warning: String(localized: "Warning")
            }
        }

        var symbol: String {
            switch self {
            case .capture: return "doc.on.clipboard.fill"
            case .paste: return "return"
            case .copy: return "doc.on.doc"
            case .pin: return "pin.fill"
            case .unpin: return "pin.slash"
            case .unlock: return "lock.open.fill"
            case .delete: return "trash"
            case .lock: return "lock.fill"
            case .pause: return "pause.circle"
            case .resume: return "play.circle"
            case .warning: return "exclamationmark.triangle"
            }
        }
    }

    private var keyMonitor: Any?
    private var dialogObservation: AnyCancellable?
    private var expiryTask: Task<Void, Never>?
    private let menuDrag = ClipReorder()
    public var onPlainPaste: (@MainActor (UUID) -> Void)?
    public var onRepeatTransform: (@MainActor (UUID) -> Void)?
    public var onFindHistory: (@MainActor () -> Void)?
    public var onClipAction: (@MainActor (ClipAction) -> Void)?
    public var onToggleMaskRecords: (@MainActor () -> Void)?
    public var thumbnailProvider: (@MainActor (UUID) async -> NSImage?)?
    private struct Question {
        let target: RowActionTarget
        let alert: NSAlert
        let reply: CheckedContinuation<Bool, Never>
    }
    private var question: Question?
    public var visibleClipIDs: [UUID] { isPopoverShown ? popoverModel.visibleRows.map(\.id) : [] }

    /// Schedules one MainActor revert after a delay and returns a cancellation handle.
    /// Production wraps a sleeping Task; tests inject a spy that fires on command (the fix-03/
    /// feature-05 injected-scheduler style: the pulse STATE is testable, the timer is not).
    public typealias ButtonPulseScheduler = @MainActor (
        _ after: TimeInterval, _ revert: @escaping @MainActor () -> Void
    ) -> AnyCancellable

    private let statusItem: NSStatusItem
    private let onAction: @MainActor (Action) -> Void
    private let pulse: ButtonPulseScheduler
    private let uptime: @MainActor () -> TimeInterval
    private let reduceMotion: @MainActor () -> Bool
    private let frames: AnyPublisher<Void, Never>
    private var frameHandle: AnyCancellable?
    private var pulseHandle: AnyCancellable?
    private var appearanceObservation: NSKeyValueObservation?
    private var accessibilityObservation: AnyCancellable?
    private var menuIconPreset: MenuIconPreset = .fox
    private var animationsEnabled = true
    private var hasReceivedState = false
    private struct Pulse {
        let id = UUID()
        let action: Activity
        let start: TimeInterval
        let duration: TimeInterval
    }
    private var activePulse: Pulse?
    private var locked = false
    private var menuOnlyLock = false
    private var storageFull = false
    private var updateAvailable = false     // set by ui-10's unseen-notes flag via updateState
    /// ui-18: the Listed slice (Active ∪ Snoozed) drives the right-click fallback-menu rows; the
    /// Inbox slice drives the popover. A snoozed notice stays listed with no badge.
    private var listedNotices: [UserNotice] = []
    /// The click->popover scroll/highlight target, set by `openPopover(focusing:)` and carried into
    /// every popover model build so an async re-feed keeps the focus. Cleared when the popover closes.
    private var focusedNoticeID: String?
    /// feature-15: the badge severity, derived from the ACTIVE slice only, so a snoozed/closed
    /// notice does not light the icon badge.
    private var badgeSeverity: NoticeSeverity?
    private let popover: NSPopover
    private var popoverModel = MenuBarPopoverModel()

    public private(set) var paused: Bool = false
    public private(set) var itemCount: Int = 0
    /// fix-11 D9: read-only visibility seam so AppDelegate can gate the recent-clips feed on
    /// whether the popover is actually up. `popover.isShown` is still false at will-show time
    /// (the moment `onPopoverWillShow` fires), which is why `refreshMenuBarCount` also takes a
    /// `popoverOpening` override rather than relying on this alone.
    public var isPopoverShown: Bool { popover.isShown }
    public var hasVisibleStatusAnchor: Bool {
        guard let button = statusItem.button, let window = button.window, let screen = window.screen,
              !button.bounds.isEmpty, window.isVisible else { return false }
        let bounds = window.convertToScreen(button.convert(button.bounds, to: nil))
        return screen.frame.intersects(bounds) && bounds.midY > screen.frame.maxY - max(48, bounds.height * 2)
    }
    /// Called when the popover is about to show, so the app can refresh the count/model.
    public var onPopoverWillShow: (() -> Void)?
    public var onPopoverDidClose: (() -> Void)?
    /// ui-18: a user choice on a SPECIFIC notice from the popover inbox or the fallback menu. Wired
    /// in AppDelegate to the NoticeCenter; the panel banner shares the same handler. Carries the
    /// notice so Later/✕/suppress/folder-actions act per-notice, not on a single "current" winner.
    public var onNoticeAction: ((NoticeAction, UserNotice) -> Void)?
    /// ui-18: a click on a notice's body (a fallback-menu title row) opens the popover focused on it
    /// WITHOUT changing its state. AppDelegate maps this to `noteOpened` + `openPopover(focusing:)`.
    public var onNoticeOpen: ((UserNotice) -> Void)?

    public convenience init(
        pulse: @escaping ButtonPulseScheduler = MenuBarController.systemPulseScheduler,
        onAction: @escaping @MainActor (Action) -> Void
    ) {
        let start = ContinuousClock.now
        self.init(
            statusItem: NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength),
            pulse: pulse,
            uptime: {
                let elapsed = start.duration(to: .now).components
                return Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
            },
            reduceMotion: { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
            frames: Deferred {
                Timer.publish(every: 1.0 / 60, on: .main, in: .common).autoconnect()
            }.map { _ in () }.eraseToAnyPublisher(),
            onAction: onAction
        )
    }

    // Tests drive the same status button and completion path with a manual main-thread clock.
    init(
        statusItem: NSStatusItem, pulse: @escaping ButtonPulseScheduler,
        uptime: @escaping @MainActor () -> TimeInterval,
        reduceMotion: @escaping @MainActor () -> Bool,
        frames: AnyPublisher<Void, Never>, popover: NSPopover = NSPopover(),
        onAction: @escaping @MainActor (Action) -> Void
    ) {
        self.popover = popover
        self.pulse = pulse
        self.onAction = onAction
        self.statusItem = statusItem
        self.uptime = uptime
        self.reduceMotion = reduceMotion
        self.frames = frames
        super.init()
        configureButton()
        configurePopover()
        applyIcon()                 // idle at first
    }

    public func updateState(
        itemCount: Int,
        paused: Bool,
        isLocked: Bool,
        recentClips: [HistoryRow] = [],
        isMaskedForRecording: Bool,
        captureClipboardImages: Bool = false,
        captureVideo: Bool? = nil,
        watchFolderVideos: Bool = false,
        screenshotAutoCaptureEnabled: Bool = false,
        watchedFolderCount: Int = 0, watchedVideoFolderCount: Int = 0,
        secretMaskStyle: SecretMaskStyle = .hideAll,   // feature-17 R7: popover parity with the panel
        updateAvailable: Bool,         // ui-10: unseen-notes flag (was a hard-coded-false stub)
        listedNotices: [UserNotice] = [],   // ui-18: Active ∪ Snoozed -> the fallback-menu rows
        inbox: [NoticeEntry] = [],          // ui-18: the popover Inbox slice
        badgeSeverity: NoticeSeverity? = nil,
        menuRecentItemCount: Int = 5, menuPasteOnSelect: Bool = false,
        autoPasteEnabled: Bool = true,
        showImageThumbnails: Bool = true, isRecordingDetected: Bool = false,
        maskRecords: Bool? = nil, manualMenuOrder: Bool = false,
        selectedClipID: UUID? = nil, revealedClipID: UUID? = nil, revealedText: String? = nil,
        shortcuts: ShortcutPreferences = .init(), availableTransforms: [Transform] = [],
        menuRowButtons: RowButtonPreferences = .menu,
        contentFont: ContentFont = .system, contentFontSize: Int = AppSettings.default.contentFontSize,
        captureMediaEnabled: Bool = true, captureAudio: Bool = false,
        historyFull: Bool = false, setupReminder: SetupReminder? = nil, awaitingSetup: Bool = false,
        appearance: AppearanceChoice = .system,
        menuIconPreset: MenuIconPreset = .fox, animationsEnabled: Bool = true,
        historyLocked: Bool? = nil
    ) {
        // AppDelegate sends successful actions explicitly, including category-gated captures.
        // Only active notice severity has no action callback. Ignore initial and repeated feeds.
        let newWarning = hasReceivedState && badgeSeverity != nil && badgeSeverity != self.badgeSeverity
        hasReceivedState = true
        let changedPreset = self.menuIconPreset != menuIconPreset
        let endedLock = self.locked && !isLocked
        let endedPause = self.paused && !paused
        let clearedNotice = self.badgeSeverity != nil && badgeSeverity == nil
        self.menuIconPreset = menuIconPreset
        self.animationsEnabled = animationsEnabled
        if appearance != popoverModel.appearance {
            popover.appearance = CopyFrostAppearance.windowAppearance(for: appearance)
        }
        self.itemCount = itemCount
        self.paused = paused
        self.locked = isLocked
        // Requiring authentication on every open keeps recent clips out of the menu
        // even while the owner is reading a successfully authenticated History window.
        self.menuOnlyLock = isLocked && historyLocked == false
        self.storageFull = historyFull
        self.updateAvailable = updateAvailable     // resolve() maps this to the indigo sparkle
        self.listedNotices = listedNotices
        self.badgeSeverity = badgeSeverity
        if let action = activePulse?.action,
           changedPreset || !canPulse(action) || (endedLock && action == .lock) ||
           (endedPause && action == .pause) || (clearedNotice && action == .warning) {
            cancelPulse()
        }
        self.popoverModel = MenuBarPopoverModel(
            recentClips: recentClips,
            isMaskedForRecording: isMaskedForRecording,
            secretMaskStyle: secretMaskStyle,
            paused: paused,
            captureClipboardImages: captureClipboardImages,
            captureVideo: captureVideo, watchFolderVideos: watchFolderVideos,
            screenshotAutoCaptureEnabled: screenshotAutoCaptureEnabled,
            watchedFolderCount: watchedFolderCount, watchedVideoFolderCount: watchedVideoFolderCount,
            isLocked: isLocked,
            itemCount: itemCount,
            updateAvailable: updateAvailable,       // drives the popover's What's New row
            inbox: inbox,                           // drives the popover's notice Inbox
            focusedNoticeID: focusedNoticeID,
            menuRecentItemCount: menuRecentItemCount, menuPasteOnSelect: menuPasteOnSelect,
            autoPasteEnabled: autoPasteEnabled,
            showImageThumbnails: showImageThumbnails, isRecordingDetected: isRecordingDetected,
            maskRecords: maskRecords, manualMenuOrder: manualMenuOrder, selectedClipID: selectedClipID,
            revealedClipID: revealedClipID, revealedText: revealedText, shortcuts: shortcuts,
            availableTransforms: availableTransforms, menuRowButtons: menuRowButtons,
            contentFont: contentFont, contentFontSize: contentFontSize,
            captureMediaEnabled: captureMediaEnabled, captureAudio: captureAudio,
            historyFull: historyFull, setupReminder: setupReminder, appearance: appearance,
            menuOnlyLock: menuOnlyLock, awaitingSetup: awaitingSetup
        )
        // If the popover is open, reflect the fresh model live (e.g. a capture while it's up).
        if popover.isShown {
            popoverModel.removeExpired(at: Date())
            refreshContent()
            scheduleExpiry()
            dropStaleQuestion()
        }
        if newWarning && canPulse(.warning) && activePulse?.action != .capture && activePulse?.action != .lock {
            pulseAction(.warning)
        } else {
            applyIcon()
        }
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.toolTip = "CopyFrost"
        // The menu bar may have a different appearance from the app or change with the desktop.
        appearanceObservation = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.applyIcon() }
        }
        accessibilityObservation = NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshIconDisplay() }
        // Off statusItem.menu (which fired actions during menu tracking, fix-01/ui-06) and onto
        // a button action: left-click toggles the popover, right-click pops the fallback menu.
        button.target = self
        button.action = #selector(statusItemClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func configurePopover() {
        popover.behavior = .transient           // click-outside dismisses, like a menu
        popover.delegate = self                 // popoverDidShow backstops the exclusion viewWillAppear already applied (decision 1)
        // contentViewController set/refreshed on each open from the current model.
    }

    @objc private func statusItemClicked() {
        guard let event = NSApp.currentEvent else { return togglePopover() }
        if event.type == .rightMouseUp { showFallbackMenu() } else { togglePopover() }
    }

    private func togglePopover() {
        if popover.isShown { popover.performClose(nil); return }
        showPopover()
    }

    private func showPopover() {
        onPopoverWillShow?()        // app refreshes the count + model just-in-time
        popoverModel.removeExpired(at: Date())
        popover.contentViewController = makeContentController()
        guard let button = statusItem.button else { return }
        // LSUIElement (.accessory) apps stay inactive when their status item is clicked, so the
        // popover never takes key focus and AppKit's transient monitor doesn't reliably dismiss it
        // on an outside click. Activate first so the popover opens focused and closes like a menu.
        NSApp.activate(ignoringOtherApps: true)
        popover.appearance = CopyFrostAppearance.windowAppearance(for: popoverModel.appearance)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // AppKit drops the mouse for every other window while an alert or a file panel is open, unless the window is
        // a panel that asks for it. The popover window is one.
        (popover.contentViewController?.view.window as? NSPanel)?.worksWhenModal = true
        dialogObservation = NotificationCenter.default.publisher(for: NSApplication.didUpdateNotification)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.dialogDidChange() } }
    }

    /// ui-18 click->popover: open (or refresh, if already open) the popover scrolled/highlighted to
    /// `noticeID`. The focus is stored so the async re-feed (`updateState`) keeps it. Opening does
    /// NOT change the notice's state; AppDelegate fires `noteOpened` alongside this for the log.
    public func openPopover(focusing noticeID: String?) {
        focusedNoticeID = noticeID
        popoverModel.focusedNoticeID = noticeID
        if popover.isShown {
            refreshContent()
        } else {
            showPopover()
        }
    }

    private func scheduleExpiry() {
        expiryTask?.cancel()
        guard let deadline = popoverModel.nextExpiry else { return }
        expiryTask = Task { @MainActor [weak self] in
            let delay = max(0, deadline.timeIntervalSinceNow) + 0.01
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, self.isPopoverShown else { return }
            self.popoverModel.removeExpired(at: Date())
            self.refreshContent()
            self.scheduleExpiry()
            self.dropStaleQuestion()
        }
    }

    public func selectClip(_ id: UUID, revision: UUID) -> Bool {
        let changed = popoverModel.selectedClipID != id
        guard isPopoverShown, !locked, popoverModel.selectClip(id, revision: revision, at: Date()) else { return false }
        if changed { refreshContent() }
        return true
    }

    /// Asks over the open menu, so Cancel returns to the same row. Losing the menu or the row means no.
    public func confirm(_ action: RowConfirmation.Action, id: UUID, revision: UUID) async -> Bool {
        guard question == nil, isPopoverShown, !locked,
              let window = popover.contentViewController?.view.window, window.attachedSheet == nil,
              let row = popoverModel.visibleRows.first(where: { $0.id == id && $0.revision == revision }) else { return false }
        let target = popoverModel.actionTarget(for: row)
        let alert = RowConfirmation(action, row: row, target: target).alert(over: window)
        let confirmed = await withCheckedContinuation { reply in
            question = Question(target: target, alert: alert, reply: reply)
            alert.beginSheetModal(for: window) { [weak self] response in
                guard self?.question?.alert === alert else { return }
                self?.answer(response == .alertSecondButtonReturn)
            }
        }
        return confirmed && isPopoverShown && !locked && popoverModel.permits(target, at: Date())
    }

    private func answer(_ confirmed: Bool) {
        guard let pending = question else { return }
        question = nil
        let sheet = pending.alert.window
        sheet.sheetParent?.endSheet(sheet, returnCode: .cancel)
        sheet.orderOut(nil)
        pending.reply.resume(returning: confirmed)
    }

    private func dropStaleQuestion() {
        guard let question, locked || !popoverModel.permits(question.target, at: Date()) else { return }
        answer(false)
    }

    /// An alert or a file panel runs its own event loop. The menu stays reachable then, so that Lock works, but
    /// nothing in it may reach a record or change what the open question is about.
    private var behindDialog: Bool { NSApp.modalWindow != nil }

    // Tests read what the open menu shows.
    var shownContent: MenuBarPopoverContent? {
        (popover.contentViewController as? NSHostingController<MenuBarPopoverContent>)?.rootView
    }
    var shownWindow: NSWindow? { popover.contentViewController?.view.window }

    private func dialogDidChange() {
        guard isPopoverShown, popoverModel.dialogOpen != behindDialog else { return }
        refreshContent()
    }

    private func refreshContent() {
        if let existing = popover.contentViewController as? ScreenCaptureExcludedHostingController<MenuBarPopoverContent> {
            existing.rootView = content()
        } else {
            popover.contentViewController = makeContentController()
        }
    }

    private func makeContentController() -> NSViewController {
        // fix-22: a plain NSHostingController only gets a window at `popoverDidShow`, one frame
        // after the popover is already on screen. This subclass applies the SAME exclusion at
        // `viewWillAppear`, ahead of that -- the earliest point the view's window is reachable.
        ScreenCaptureExcludedHostingController(rootView: content())
    }

    private func content() -> MenuBarPopoverContent {
        popoverModel.dialogOpen = behindDialog
        let mediaWasOn = popoverModel.screenshotCaptureEnabled
        let presented = popoverModel.visibleRows.reduce(into: [UUID: RowActionTarget]()) { result, row in
            result[row.id] = popoverModel.actionTarget(for: row)
        }
        return MenuBarPopoverContent(
            model: popoverModel,
            onAction: { [weak self] action in
                guard let self, !self.behindDialog || action == .lockNow else { return }
                if action == .cleanUpHistory && !self.popoverModel.canCleanUp { return }
                // The capture switch flips in place: the popover stays open and AppDelegate
                // re-feeds it live, so the switch shows the new state without drift. Every other
                // command dismisses the popover first.
                switch action {
                case .toggleScreenshotCapture:
                    guard self.isPopoverShown,
                          self.popoverModel.mediaSwitchAction(enabled: !mediaWasOn) == action else { return }
                    self.onAction(action)
                case .deferSetup, .dismissSetup:
                    // The reminder leaves in place, like the switch above.
                    guard self.isPopoverShown, self.popoverModel.showsSetupReminder,
                          action == .deferSetup || self.popoverModel.canDismissSetup else { return }
                    self.onAction(action)
                case .pasteClip(let id), .copyWithoutPasting(let id):
                    self.deliver(action, target: presented[id])
                default:
                    self.popover.performClose(nil)
                    self.onAction(action)
                }
            },
            // A notice action does NOT close the popover: the inbox is the home the notice
            // persists in, so a Later/✕/suppress restyles the entry in place (the $entries
            // re-feed rebuilds the content while shown). Actions that open another window
            // (Settings, the folder picker) dismiss the transient popover on their own.
            onNoticeAction: { [weak self] action, notice in
                guard let self, !self.behindDialog else { return }
                self.onNoticeAction?(action, notice)
            },
            onClipAction: { [weak self] action in
                guard let self, self.isPopoverShown, !self.locked, !self.behindDialog,
                      self.popoverModel.permits(action, target: presented[action.clipID], at: Date()) else { return }
                if case .move(_, let destination) = action {
                    guard !self.popoverModel.isMaskedForRecording,
                          self.popoverModel.permits(presented[destination], at: Date()) else { return }
                } else if self.menuDrag.blocksActivation { return }
                if case .transform(let id, let revision, let choice) = action {
                    self.chooseTransform(choice, id: id, revision: revision)
                    return
                }
                self.onClipAction?(action)
            },
            onToggleMaskRecords: { [weak self] in
                guard let self, self.isPopoverShown, !self.locked, !self.behindDialog,
                      self.popoverModel.maskRecords != nil else { return }
                self.onToggleMaskRecords?()
            },
            thumbnailProvider: { [weak self] id in
                guard let self, self.visibleClipIDs.contains(id), !self.locked else { return nil }
                return await self.thumbnailProvider?(id)
            },
            onClose: { [weak self] in self?.popover.performClose(nil) },
            drag: menuDrag
        )
    }

    /// NSPopoverDelegate: the content window exists once shown, so set its sharingType HERE too
    /// (belt-and-suspenders alongside `ScreenCaptureExcludedHostingController`'s earlier
    /// `viewWillAppear` application below -- redundant application is harmless). The popover shows
    /// clipboard content, so it gets the SAME exclusion as the panel, through the SAME choke point
    /// (`ScreenCaptureExclusion`). Never hard-code .none here: the policy decides.
    public func popoverDidShow(_ notification: Notification) {
        let window = popover.contentViewController?.view.window
        if let window { CopyFrostAppearance.prepare(window) }
        // Make the popover key now that its window exists: gives keyboard focus on open and lets
        // the transient behavior dismiss it on an outside click (see showPopover's activate call).
        window?.makeKey()
        // No button starts out focused. Space right after opening would press the first one.
        window?.makeFirstResponder(nil)
        scheduleExpiry()
        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let handled = MainActor.assumeIsolated { self?.handleKey(event) ?? false }
                return handled ? nil : event
            }
        }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        guard question == nil, popover.isShown, let window = popover.contentViewController?.view.window,
              window === event.window, !(window.firstResponder is NSTextView),
              let command = PanelKeyCommand.resolve(
                key: event.keyCode, characters: event.charactersIgnoringModifiers, flags: event.modifierFlags,
                mode: .full, editing: false, locked: locked, preferences: popoverModel.shortcuts
              ) else { return false }
        if behindDialog {
            if command == .close { popover.performClose(nil) }
            return true
        }
        if menuDrag.dragging {
            if command == .close { menuDrag.cancel() }
            return true
        }
        if event.isARepeat {
            guard case .navigate = command else { return true }
        }
        popoverModel.removeExpired(at: Date())
        let rows = popoverModel.visibleRows
        let current = rows.firstIndex { $0.id == popoverModel.selectedClipID }
        switch command {
        case .close: popover.performClose(nil)
        case .unlock:
            popover.performClose(nil)
            onAction(.openHistory)
        case .search:
            popover.performClose(nil)
            if let onFindHistory { onFindHistory() } else { onAction(.openHistory) }
        case .navigate(let offset):
            let target = current.map { $0 + offset } ?? (offset > 0 ? 0 : rows.count - 1)
            if rows.indices.contains(target) { onClipAction?(.select(rows[target].id)) }
        case .reorder(let offset):
            guard !popoverModel.isMaskedForRecording, let current, rows.indices.contains(current + offset) else { return true }
            onClipAction?(.move(rows[current].id, rows[current + offset].id))
        case .paste(let slot, let plain):
            guard let row = popoverModel.shortcutTarget(index: slot) else { return true }
            if plain {
                guard row.hasPlainText, let onPlainPaste else { return true }
                onPlainPaste(row.id)
                popover.performClose(nil)
            } else {
                onAction(.pasteClip(row.id))
                popover.performClose(nil)
            }
        case .peek: return false
        default:
            guard let current else { return false }
            let row = rows[current]
            switch command {
            case .pin: onClipAction?(.togglePin(row.id))
            case .delete: onClipAction?(.delete(row.id))
            case .reveal:
                if row.canRevealInRow(recording: popoverModel.isMaskedForRecording) {
                    onClipAction?(.toggleReveal(row.id))
                }
            case .actions: showClipCommands(row, in: window)
            case .repeatTransform:
                guard !popoverModel.textTransformOptions(for: row, at: Date()).isEmpty,
                      let onRepeatTransform else { return true }
                onRepeatTransform(row.id)
                popover.performClose(nil)
            default: break
            }
        }
        return true
    }

    private func chooseTransform(_ choice: TransformID, id: UUID, revision: UUID) {
        guard isPopoverShown, !locked, !behindDialog, !menuDrag.blocksActivation,
              popoverModel.permitsTransform(choice, id: id, revision: revision, now: Date()) else { return }
        onClipAction?(.transform(id, revision, choice))
        popover.performClose(nil)
    }

    private func deliver(_ action: Action, target: RowActionTarget?) {
        let now = Date()
        popoverModel.removeExpired(at: now)
        guard isPopoverShown, !locked, !behindDialog,
              popoverModel.permitsDelivery(target, blocked: menuDrag.blocksActivation, at: now) else { return }
        // The owner binds the approved revision while the visible feed still exists.
        onAction(action)
        popover.performClose(nil)
    }

    static func copyOriginalItem(
        for row: HistoryRow, in model: MenuBarPopoverModel,
        deliver: @escaping @MainActor (Action, RowActionTarget) -> Void
    ) -> NSMenuItem? {
        guard let action = model.copyOriginalAction(for: row, at: Date()) else { return nil }
        let target = model.actionTarget(for: row)
        let item = ClosureMenuItem(title: model.copyOriginalTitle) { deliver(action, target) }
        item.identifier = NSUserInterfaceItemIdentifier(MenuBarPopoverModel.copyOriginalID)
        item.toolTip = MenuBarPopoverModel.copyOriginalHelp
        return item
    }

    private func showClipCommands(_ row: HistoryRow, in window: NSWindow) {
        let presented = popoverModel.actionTarget(for: row)
        let menu = NSMenu()
        func add(_ title: String, _ action: ClipAction) {
            addItem(menu, title: title, keyEquivalent: "") { [weak self] in
                guard let self, self.isPopoverShown, !self.behindDialog, !self.menuDrag.blocksActivation,
                      self.popoverModel.permits(action, target: presented, at: Date()) else { return }
                self.onClipAction?(action)
            }
        }
        if let copy = Self.copyOriginalItem(for: row, in: popoverModel, deliver: { [weak self] action, target in
            self?.deliver(action, target: target)
        }) {
            menu.addItem(copy)
        }
        add(row.pinned ? String(localized: "Unpin") : String(localized: "Pin"), .togglePin(row.id))
        if row.canRevealInRow(recording: popoverModel.isMaskedForRecording) {
            add(popoverModel.isRevealed(row) ? String(localized: "Hide item") : String(localized: "Reveal item"),
                .toggleReveal(row.id))
        } else if !popoverModel.isMaskedForRecording && !row.isProtected && row.isAvailable {
            add(String(localized: "Move to Secrets"), .moveToSecure(row.id))
        }
        if row.proxyLabel(masked: popoverModel.isMaskedForRecording) != nil {
            if row.originalUnavailable { add(String(localized: "Locate original…"), .relinkProxy(row.id)) }
            else { add(String(localized: "Go to Folder"), .showInFinder(row.id)) }
        }
        if !popoverModel.isMaskedForRecording && !row.isProtected && row.canEditInline {
            add(String(localized: "Edit item"), .editItem(row.id))
        }
        if let revision = row.revision {
            let choices = NSMenu(title: String(localized: "Transform"))
            let id = row.id
            for option in popoverModel.textTransformOptions(for: row, at: Date()) {
                addItem(choices, title: option.label, keyEquivalent: "") { [weak self] in
                    self?.chooseTransform(option.id, id: id, revision: revision)
                }
            }
            if choices.numberOfItems > 0 {
                let item = NSMenuItem(title: choices.title, action: nil, keyEquivalent: "")
                item.submenu = choices
                menu.addItem(item)
            }
        }
        if !popoverModel.isMaskedForRecording && row.isProtected && row.isAvailable {
            add(String(localized: "Move out of Secrets…"), .moveOutOfSecrets(row.id))
        }
        if let action = popoverModel.saveAction(for: row, at: Date()) {
            add(String(localized: "Save to File…"), action)
        }
        add(String(localized: "Delete"), .delete(row.id))
        menu.popUp(positioning: nil, at: NSPoint(x: 18, y: window.frame.height - 32), in: window.contentView)
    }

    /// Drop the click->popover focus when the popover closes so a later open doesn't resurrect a
    /// stale highlight. fix-11 D9(b): also empty the retained recent-clip previews and drop the
    /// hosting-view tree, so neither outlives the popover they were rendered in. Accepted UX:
    /// the next open's recent block appears one async hop after the popover (the will-show feed
    /// is a Task); `recentBlockState` already renders `.hidden` for the empty frame in between.
    public func popoverDidClose(_ notification: Notification) {
        answer(false)
        expiryTask?.cancel()
        expiryTask = nil
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        dialogObservation = nil
        menuDrag.reset()
        focusedNoticeID = nil
        popoverModel.focusedNoticeID = nil
        popoverModel.recentClips = []
        popoverModel.transformOptions = []
        popoverModel.clearReveal()
        popover.contentViewController = nil
        onPopoverDidClose?()
    }

    /// Right-click escape hatch: the few "just get me out" commands, in case the popover can't
    /// surface under some Space configs. Built with the SHARED ClosureMenuItem (so that type
    /// stays used and ui-07's RowMenuPresenter keeps compiling). Popped, not assigned to
    /// statusItem.menu, so it never reinstates the during-tracking action firing fix-01 removed.
    private func showFallbackMenu() {
        let menu = NSMenu()
        if !locked {
            let title = popoverModel.captureTitle
            addItem(menu, title: title, keyEquivalent: "") { [weak self] in
                guard let self, !self.locked, self.popoverModel.captureTitle == title else { return }
                self.onAction(.togglePause)
            }
            menu.addItem(.separator())
        }
        if let leading = listedNotices.first {
            let count = Set(listedNotices.map(\.id)).count
            let notice = locked || popoverModel.isMaskedForRecording ? leading.concealedPresentation : leading
            let title = count == 1 ? notice.title : String(localized: "\(notice.title) · Review all (\(count))")
            addItem(menu, title: title, keyEquivalent: "") { [weak self] in
                self?.onNoticeOpen?(leading)
            }
            menu.addItem(.separator())
        }
        addItem(menu, title: String(localized: "Open history…"), keyEquivalent: "") { [weak self] in
            self?.onAction(.openHistory)
        }
        addItem(menu, title: String(localized: "Settings…"), keyEquivalent: ",") { [weak self] in
            self?.onAction(.openSettings)
        }
        menu.addItem(.separator())
        for command in MenuBarPopoverModel.allApplicationCommands {
            addItem(menu, title: command.title, keyEquivalent: command.action == .quit ? "q" : "") { [weak self] in
                self?.onAction(command.action)
            }
        }
        guard let button = statusItem.button else { return }
        // Pop just under the status item; popUp(positioning:) blocks while tracking but does
        // NOT reinstate statusItem.menu, so the during-tracking firing fix-01 removed stays gone.
        let origin = NSPoint(x: 0, y: button.bounds.height + 4)
        menu.popUp(positioning: nil, at: origin, in: button)
    }

    private func currentIconState() -> MenuBarIconState {
        MenuBarIconState.resolve(
            paused: paused,
            locked: locked,
            capturing: activePulse?.action == .capture,
            syncBusy: false,
            updateAvailable: updateAvailable,
            notice: badgeSeverity,
            recording: popoverModel.isRecordingDetected,
            masked: popoverModel.isMaskedForRecording
        )
    }

    private func canPulse(_ action: Activity) -> Bool {
        guard animationsEnabled, !(action == .resume && storageFull) else { return false }
        if locked { return action == .lock }
        // A category-authorized capture retains its established priority over permission.
        // Other marks must never replace a red action-needed badge.
        return action == .capture || action == .lock || badgeSeverity != .permission
    }

    private func applyIcon() {
        guard let button = statusItem.button else { return }
        let state = currentIconState()
        let motionOff = reduceMotion()
        let phase: Double
        if let activePulse, !motionOff {
            phase = min(1, max(0, (uptime() - activePulse.start) / activePulse.duration))
        } else {
            phase = 1
        }
        let activity = activePulse?.action
        let appearance = button.effectiveAppearance
        let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        // Animate pixels inside a fixed image. Never transform or replace the button, its
        // click target, the popover anchor or the key monitor while the user is interacting.
        appearance.performAsCurrentDrawingAppearance {
            button.image = MenuIconRenderer.image(
                preset: menuIconPreset, state: state, activity: activity, phase: phase,
                reduceMotion: motionOff, dark: dark, size: 22
            )
        }
        let status = menuOnlyLock ? String(localized: "Menu previews locked")
            : (activity?.spokenStatus ?? state.spokenStatus)
        let label = status.map { String(localized: "CopyFrost, \($0)") } ?? "CopyFrost"
        if button.accessibilityLabel() != label { button.setAccessibilityLabel(label) }
    }

    public func pulseCapture() { pulseAction(.capture) }

    public func pulseAction(_ action: Activity) {
        guard canPulse(action) else { return }
        cancelPulse()
        let duration = MenuIconRenderer.duration(for: action, preset: menuIconPreset)
        let next = Pulse(action: action, start: uptime(), duration: duration)
        activePulse = next
        refreshIconDisplay()
        pulseHandle = pulse(next.duration) { [weak self] in
            guard let self, self.activePulse?.id == next.id else { return }
            self.cancelPulse()
            self.applyIcon()
        }
    }

    private func cancelPulse() {
        activePulse = nil
        frameHandle = nil
        pulseHandle = nil
    }

    // Display changes redraw the current frame without extending the original deadline.
    func refreshIconDisplay() {
        frameHandle = nil
        applyIcon()
        guard let activePulse, !reduceMotion() else { return }
        frameHandle = frames.sink { [weak self] in
            guard let self, self.activePulse?.id == activePulse.id else { return }
            self.applyIcon()
        }
    }

    private func addItem(_ menu: NSMenu, title: String, keyEquivalent: String, modifiers: NSEvent.ModifierFlags = [.command], action: @escaping @MainActor () -> Void) {
        let item = ClosureMenuItem(title: title, keyEquivalent: keyEquivalent, action: action)
        item.keyEquivalentModifierMask = modifiers
        menu.addItem(item)
    }

    /// Production scheduler: one cancellable Task that sleeps `after` seconds, then reverts on
    /// the MainActor. The twin of HistoryPanelViewModel.systemExpiryScheduler. Cancellation
    /// (a re-pulse) aborts the sleep; a cancel landing after sleep-end is caught by isCancelled.
    @MainActor
    public static func systemPulseScheduler(
        after: TimeInterval,
        revert: @escaping @MainActor () -> Void
    ) -> AnyCancellable {
        let task = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(after)) } catch { return }
            guard !Task.isCancelled else { return }
            revert()
        }
        return AnyCancellable { task.cancel() }
    }
}

/// NSMenuItem that owns its handler (target-action over a stored closure), so callers
/// need no shared mutable target table. A @MainActor NSMenuItem subclass keeps the @objc
/// action main-actor-isolated under Swift 6 strict concurrency. Shared by the status-bar
/// right-click fallback menu here and the ui-07 row action menu (RowMenuPresenter).
@MainActor
final class ClosureMenuItem: NSMenuItem {
    private let handler: @MainActor () -> Void

    init(title: String, keyEquivalent: String = "", action: @escaping @MainActor () -> Void) {
        self.handler = action
        super.init(title: title, action: #selector(invoke), keyEquivalent: keyEquivalent)
        self.target = self
    }

    required init(coder: NSCoder) { fatalError("not supported") }

    @MainActor @objc private func invoke() {
        handler()
    }
}

/// fix-22: applies `ScreenCaptureExclusion` at `viewWillAppear`, ahead of `popoverDidShow`'s
/// notification (which only fires once the popover is already on screen for a frame). Generic
/// over `Content` purely to host `MenuBarPopoverContent` without a type-erased rootView.
@MainActor
private final class ScreenCaptureExcludedHostingController<Content: View>: NSHostingController<Content> {
    override func viewWillAppear() {
        super.viewWillAppear()
        if let window = view.window {
            CopyFrostAppearance.prepare(window)
        }
    }
}
#endif
