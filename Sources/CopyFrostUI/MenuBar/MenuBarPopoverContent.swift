// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

/// What the popover renders, assembled by AppDelegate from already-gated data: the most
/// recent visible rows (their `preview` is already empty for a secret, the feature-01 gate),
/// the live recording-mask flag, and the menu-bar state. The popover decrypts NOTHING; it
/// only renders this value and sends actions up through onAction.
struct MenuBarPopoverModel: Equatable {
    var recentClips: [HistoryRow]
    let isMaskedForRecording: Bool
    let secretMaskStyle: SecretMaskStyle
    let paused: Bool
    /// A new install before Finish or Skip. Nothing is saved yet.
    let awaitingSetup: Bool
    let captureClipboardImages: Bool
    let captureVideo: Bool
    let captureAudio: Bool
    let captureMediaEnabled: Bool
    let watchFolderVideos: Bool
    let screenshotAutoCaptureEnabled: Bool
    let watchedFolderCount: Int
    let watchedVideoFolderCount: Int
    let isLocked: Bool
    let menuOnlyLock: Bool
    let itemCount: Int
    let historyFull: Bool
    let setupReminder: SetupReminder?
    let appearance: AppearanceChoice
    let updateAvailable: Bool
    let inbox: [NoticeEntry]
    var focusedNoticeID: String?
    let menuRecentItemCount: Int
    let menuPasteOnSelect: Bool
    let autoPasteEnabled: Bool
    let menuRowButtons: RowButtonPreferences
    let contentFont: ContentFont
    let contentFontSize: Int
    let showImageThumbnails: Bool
    let isRecordingDetected: Bool
    let maskRecords: Bool?
    let shortcuts: ShortcutPreferences
    private(set) var selectedClipID: UUID?
    var transformOptions: [ClipTransformOption]
    private(set) var revealedClipID: UUID?
    var revealedText: String?
    /// An alert or a file panel is waiting for an answer. Only Lock works until then.
    var dialogOpen = false

    init(
        recentClips: [HistoryRow] = [], isMaskedForRecording: Bool = false,
        secretMaskStyle: SecretMaskStyle = .hideAll, paused: Bool = false,
        captureClipboardImages: Bool = false,
        captureVideo: Bool? = nil, watchFolderVideos: Bool = false,
        screenshotAutoCaptureEnabled: Bool = false, watchedFolderCount: Int = 0,
        watchedVideoFolderCount: Int = 0,
        isLocked: Bool = false, itemCount: Int = 0, updateAvailable: Bool = false,
        inbox: [NoticeEntry] = [], focusedNoticeID: String? = nil,
        menuRecentItemCount: Int = 15, menuPasteOnSelect: Bool = false,
        autoPasteEnabled: Bool = true,
        showImageThumbnails: Bool = true, isRecordingDetected: Bool = false,
        maskRecords: Bool? = nil, manualMenuOrder _: Bool = false,
        selectedClipID: UUID? = nil, revealedClipID: UUID? = nil, revealedText: String? = nil,
        shortcuts: ShortcutPreferences = .init(), availableTransforms: [Transform] = [],
        menuRowButtons: RowButtonPreferences = .menu,
        contentFont: ContentFont = .system, contentFontSize: Int = AppSettings.default.contentFontSize,
        captureMediaEnabled: Bool = true, captureAudio: Bool = false,
        historyFull: Bool = false, setupReminder: SetupReminder? = nil, appearance: AppearanceChoice = .system,
        menuOnlyLock: Bool = false, awaitingSetup: Bool = false
    ) {
        transformOptions = isLocked || isMaskedForRecording ? [] : availableTransforms.map(ClipTransformOption.init)
        self.recentClips = isLocked ? [] : recentClips
        self.menuRecentItemCount = min(15, max(0, menuRecentItemCount))
        self.menuPasteOnSelect = menuPasteOnSelect
        self.autoPasteEnabled = autoPasteEnabled
        self.menuRowButtons = menuRowButtons
        self.contentFont = contentFont
        self.contentFontSize = contentFontSize
        self.showImageThumbnails = showImageThumbnails
        self.isRecordingDetected = isRecordingDetected
        self.maskRecords = maskRecords
        self.shortcuts = shortcuts
        self.selectedClipID = selectedClipID
        self.revealedClipID = selectedClipID == revealedClipID ? revealedClipID : nil
        self.revealedText = nil
        self.isMaskedForRecording = isMaskedForRecording
        self.secretMaskStyle = secretMaskStyle
        self.paused = paused
        self.awaitingSetup = awaitingSetup
        self.captureClipboardImages = captureClipboardImages
        self.captureVideo = captureVideo ?? captureClipboardImages
        self.captureMediaEnabled = captureMediaEnabled
        self.captureAudio = captureAudio
        self.watchFolderVideos = watchFolderVideos
        self.screenshotAutoCaptureEnabled = screenshotAutoCaptureEnabled
        self.watchedFolderCount = watchedFolderCount
        self.watchedVideoFolderCount = watchedVideoFolderCount
        self.isLocked = isLocked
        self.menuOnlyLock = isLocked && menuOnlyLock
        self.itemCount = itemCount
        self.historyFull = historyFull
        self.setupReminder = setupReminder
        self.appearance = appearance
        self.updateAvailable = updateAvailable
        self.inbox = NoticeSummary.unresolved(inbox)
        self.focusedNoticeID = focusedNoticeID
        if visibleRows.contains(where: isRevealed) {
            self.revealedText = revealedText
        } else {
            self.revealedClipID = nil
        }
    }

    var visibleRows: [HistoryRow] {
        guard !isLocked, menuRecentItemCount > 0 else { return [] }
        let ordered = recentClips.filter(\.pinned) + recentClips.filter { !$0.pinned }
        return Array(ordered.prefix(menuRecentItemCount))
    }

    func actionTarget(for row: HistoryRow) -> RowActionTarget {
        RowActionTarget(row, recordingMask: isMaskedForRecording, revealed: isRevealed(row))
    }

    func permits(_ target: RowActionTarget?, at now: Date) -> Bool {
        guard let target, target.revision != nil, let row = visibleRows.first(where: { $0.id == target.id }),
              row.isLive(at: now) else { return false }
        return target == actionTarget(for: row)
    }

    func permits(_ action: MenuBarController.ClipAction, target: RowActionTarget?, at now: Date) -> Bool {
        guard let target, action.clipID == target.id, permits(target, at: now) else { return false }
        switch action {
        case .select, .togglePin, .toggleReveal, .delete:
            return true
        case .showInFinder:
            return !isMaskedForRecording && !target.protected && target.available && target.fileAvailability == .available
        case .relinkProxy:
            return !isMaskedForRecording && !target.protected && !target.available && target.fileAvailability != nil
        case .saveToFile:
            return !isMaskedForRecording && target.available && (!target.protected || target.revealed)
        case .transform(let id, let revision, let choice):
            return permitsTransform(choice, id: id, revision: revision, now: now)
        case .move, .moveToSecure, .moveOutOfSecrets, .editItem:
            return !isMaskedForRecording
        }
    }

    func permits(_ action: MenuBarController.Action) -> Bool { !dialogOpen || action == .lockNow }

    var nextExpiry: Date? {
        visibleRows.compactMap { $0.pinned ? nil : $0.expiresAt }.min()
    }

    mutating func removeExpired(at now: Date) {
        recentClips.removeAll { !$0.isLive(at: now) }
        if !visibleRows.contains(where: isRevealed) { clearReveal() }
    }

    /// Keyboard navigation and the next command can arrive in a single run-loop turn.
    mutating func selectClip(_ id: UUID, revision: UUID, at now: Date) -> Bool {
        guard !isLocked,
              visibleRows.contains(where: { $0.id == id && $0.revision == revision && $0.isLive(at: now) })
        else { return false }
        if selectedClipID != id {
            clearReveal()
            selectedClipID = id
        }
        return true
    }

    mutating func clearReveal() {
        revealedClipID = nil
        revealedText = nil
    }

    func isRevealed(_ row: HistoryRow) -> Bool {
        !isLocked && row.id == revealedClipID && row.isAvailable
    }

    func textTransformOptions(for row: HistoryRow, at now: Date) -> [ClipTransformOption] {
        guard !isLocked, !isMaskedForRecording, row.revision != nil, row.isAvailable,
              row.isLive(at: now), row.canTransformText else { return [] }
        return transformOptions.filter { row.allowsRowTextTransform($0.id) }
    }

    func permitsTransform(_ choice: TransformID, id: UUID, revision: UUID, now: Date) -> Bool {
        guard let row = visibleRows.first(where: { $0.id == id }), row.revision == revision else { return false }
        return textTransformOptions(for: row, at: now).contains { $0.id == choice }
    }

    func shortcutTarget(index: Int?) -> HistoryRow? {
        guard !isMaskedForRecording else { return nil }
        let target: HistoryRow?
        if let index {
            guard (0..<9).contains(index) else { return nil }
            target = visibleRows.first { $0.shortcutDigit == index + 1 }
        } else {
            target = visibleRows.first { $0.id == selectedClipID }
        }
        guard let target, target.isAvailable else { return nil }
        return target
    }

    static let copyOriginalID = "menu.row.copyOriginal"
    static let copyOriginalHelp = String(localized: "Copy the original without applying source app rules or pasting.")

    var copyOriginalTitle: String {
        RowDeliveryLabels(autoPasteEnabled: autoPasteEnabled).explicitCopy(alongsidePrimary: true).title
    }

    func permitsDelivery(_ target: RowActionTarget?, blocked: Bool, at now: Date) -> Bool {
        !blocked && !isMaskedForRecording && target?.available == true && permits(target, at: now)
    }

    func copyOriginalAction(for row: HistoryRow, at now: Date) -> MenuBarController.Action? {
        guard permitsDelivery(actionTarget(for: row), blocked: false, at: now) else { return nil }
        return .copyWithoutPasting(row.id)
    }

    func saveAction(for row: HistoryRow, at now: Date) -> MenuBarController.ClipAction? {
        let action = MenuBarController.ClipAction.saveToFile(row.id)
        return permits(action, target: actionTarget(for: row), at: now) ? action : nil
    }

    var lockExplanation: String {
        if menuOnlyLock { return String(localized: "Open History to authenticate and view saved items.") }
        return String(localized: "Nothing is saved while locked.")
    }

    var status: String {
        if menuOnlyLock { return String(localized: "Menu previews locked") }
        if isLocked { return String(localized: "Locked") }
        if awaitingSetup { return String(localized: "Setup not finished") }
        if historyFull { return String(localized: "History full") }
        if isMaskedForRecording { return String(localized: "Masked") }
        if paused { return String(localized: "Paused") }
        return itemCountLabel(itemCount)
    }

    var canCleanUp: Bool { historyFull && !isLocked && !isMaskedForRecording }
    var showsSetupReminder: Bool { setupReminder != nil && !isLocked }
    /// A lock already says that nothing is saved.
    var showsPauseAlert: Bool { paused && !isLocked }
    var setupDetail: String { HistoryNoticeLayout.setupDetail(for: setupReminder ?? .unfinished) }
    /// Dismiss finishes setup, and finishing starts saving. Only a skipped setup offers it.
    var canDismissSetup: Bool { showsSetupReminder && setupReminder == .skipped }

    struct Command: Sendable {
        let title: String
        let symbol: String
        let action: MenuBarController.Action
    }

    static let allApplicationCommands = [
        Command(title: String(localized: "What’s New"), symbol: "sparkle", action: .whatsNew),
        Command(title: String(localized: "Set Up CopyFrost…"), symbol: "slider.horizontal.3", action: .openSetup),
        Command(title: String(localized: "About CopyFrost"), symbol: "info.circle", action: .about),
        Command(title: String(localized: "Quit CopyFrost"), symbol: "power", action: .quit)
    ]

    var applicationCommands: [Command] {
        Self.allApplicationCommands.filter { !isLocked || $0.action != .about }
    }

    var captureTitle: String {
        paused ? String(localized: "capture.resume", defaultValue: "Resume", comment: "Start saving copies again")
            : String(localized: "capture.pause", defaultValue: "Pause", comment: "Stop saving copies for now")
    }
    /// Same order and rules as `AppSettings.mediaSources`: a folder source needs its switch
    /// on and a folder in its list.
    var mediaSources: [CaptureSource] {
        CaptureSource.allCases.filter { source in
            switch source {
            case .images: return captureClipboardImages
            case .videos: return captureVideo
            case .audio: return captureAudio
            case .imageFolders: return screenshotAutoCaptureEnabled && watchedFolderCount > 0
            case .videoFolders: return watchFolderVideos && watchedVideoFolderCount > 0
            }
        }
    }
    var hasMediaSources: Bool { !mediaSources.isEmpty }
    var screenshotCaptureEnabled: Bool { captureMediaEnabled && hasMediaSources }
    var mediaCaptureLabel: String { String(localized: "Capture media") }

    var mediaSwitchHint: String {
        hasMediaSources
            ? String(localized: "menu.media.configured",
                     defaultValue: "Turn the selected media sources on or off together.",
                     comment: "Status menu media switch help and spoken hint.")
            : String(localized: "menu.media.noSources",
                     defaultValue: "Choose sources in Capture settings",
                     comment: "Status menu media switch help and spoken hint when no source is chosen.")
    }

    func mediaSwitchAction(enabled: Bool) -> MenuBarController.Action? {
        guard !isLocked, enabled != screenshotCaptureEnabled else { return nil }
        return hasMediaSources ? .toggleScreenshotCapture : .openCaptureMediaSettings
    }

    /// Nil when the recording mode offers no masking. An unmasked row never claims protection,
    /// even while a recording is detected.
    var maskNote: String? {
        maskRecords.map { masked in
            guard masked else { return String(localized: "Records are visible on screen.") }
            return isRecordingDetected ? String(localized: "Applies to this recording.")
                : String(localized: "Use the eye to reveal one item.")
        }
    }

    var imageSettingsSummary: String {
        guard hasMediaSources else {
            return String(localized: "menu.media.noSources", defaultValue: "Choose sources in Capture settings",
                          comment: "Status menu media switch help and spoken hint when no source is chosen.")
        }
        let off: [String] = captureMediaEnabled ? [] : [String(localized: "Off")]
        return (off + mediaSources.map(\.menuName)).joined(separator: " · ")
    }
}

func itemCountLabel(_ count: Int) -> String {
    count == 1 ? String(localized: "1 item") : String(localized: "\(count) items")
}

struct MenuBarPopoverContent: View {
    /// A locked popover shows one placeholder even if an old feed still has rows.
    enum RecentBlockState: Equatable {
        case hidden
        case locked
        case clips([HistoryRow])
    }

    static func recentBlockState(for model: MenuBarPopoverModel) -> RecentBlockState {
        if model.isLocked { return .locked }
        let rows = model.visibleRows
        return rows.isEmpty ? .hidden : .clips(rows)
    }

    /// The locked placeholder row cannot paste (there is nothing decrypted to paste): its only
    /// affordance routes to the real auth gate, the same `.openHistory` the "Open history…"
    /// command row already sends.
    static let lockedPlaceholderAction: MenuBarController.Action = .openHistory

    struct LockControlSpec {
        let title: String
        let systemImage: String
        let action: MenuBarController.Action
    }

    static func lockControlSpec(for model: MenuBarPopoverModel) -> LockControlSpec {
        if model.isLocked {
            return LockControlSpec(title: model.menuOnlyLock ? String(localized: "Open History")
                                       : String(localized: "Unlock"),
                                   systemImage: "lock.open", action: lockedPlaceholderAction)
        }
        return LockControlSpec(title: String(localized: "Lock"), systemImage: "lock", action: .lockNow)
    }

    let model: MenuBarPopoverModel
    let onAction: (MenuBarController.Action) -> Void
    var onNoticeAction: (NoticeAction, UserNotice) -> Void = { _, _ in }

    var onClipAction: (MenuBarController.ClipAction) -> Void = { _ in }
    var onToggleMaskRecords: () -> Void = {}
    var thumbnailProvider: (@MainActor (UUID) async -> NSImage?)? = nil
    var onClose: () -> Void = {}
    @ObservedObject var drag = ClipReorder()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                alerts
                Group {
                    switch Self.recentBlockState(for: model) {
                    case .hidden: Color.clear.frame(height: 0)
                    case .locked: lockedPlaceholderRow
                    case .clips(let rows): list(rows)
                    }
                }
                .padding(.bottom, 5)
            }.disabled(model.dialogOpen)
            Divider()
            quickRow.padding(.horizontal, 5).padding(.top, 9).padding(.bottom, 10)
            Divider()
            commands.disabled(model.dialogOpen)
        }
        .padding(8)
        .frame(width: 380)
        // An open popover doesn't grow when a text starts to wrap, unless the height is fixed.
        .fixedSize(horizontal: false, vertical: true)
        .background { HistorySurface() }
        .paperNestAppearance(model.appearance)
        .onExitCommand {
            if drag.dragging { drag.cancel() } else { onClose() }
        }
    }

    @ViewBuilder
    private var alerts: some View {
        if model.showsSetupReminder { setupReminder.padding(.bottom, 5) }
        if model.historyFull { storageNotice.padding(.bottom, 5) }
        if model.isRecordingDetected {
            RecordingWarning(detected: true, masked: model.isMaskedForRecording, compact: true,
                             onSettings: model.isLocked ? nil : { onAction(.openRecordingSettings) })
                .padding(.bottom, 4)
        }
        if model.showsPauseAlert { pauseAlert.padding(.bottom, 5) }
        if !model.inbox.isEmpty {
            NoticeSummary(entries: model.inbox, concealed: model.isLocked || model.isMaskedForRecording,
                          focusedID: model.focusedNoticeID, boxed: true, onAction: onNoticeAction)
                .padding(.bottom, 5)
        }
    }

    @ViewBuilder
    private var commands: some View {
        if !model.isLocked {
            toggleRow { screenshotCaptureRow }
        }
        if !model.isLocked, let mask = model.maskRecords {
            toggleRow {
                HStack(spacing: 7) {
                    MenuGlyph("eye.slash")
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Mask records").font(.system(size: 12.5)).frame(height: 17)
                        Text(model.maskNote ?? "")
                            .font(.system(size: 11)).modifier(MenuDim()).frame(minHeight: 15)
                    }
                    Spacer(minLength: 4)
                    Toggle("Mask records", isOn: Binding(get: { mask }, set: { enabled in
                        if enabled != mask { onToggleMaskRecords() }
                    }))
                    .labelsHidden().toggleStyle(.switch).accessibilityLabel("Mask records")
                    .controlSize(.small).tint(.green)
                    .accessibilityIdentifier("menu.maskRecords")
                }
            }
        }
        MenuStatusLine(status: model.status)
        VStack(spacing: 0) {
            if !model.isLocked {
                commandRow(String(localized: "Open history…"), systemImage: "clock", action: .openHistory,
                           shortcut: GlobalHotkey.historyLabel)
            }
            Divider().padding(.vertical, 5)
            ForEach(model.applicationCommands, id: \.symbol) { command in
                commandRow(command.title, systemImage: command.symbol, action: command.action,
                           shortcut: command.action == .quit ? "⌘Q" : nil)
            }
        }
    }

    /// A switch row and the rule under it.
    @ViewBuilder private func toggleRow<Row: View>(@ViewBuilder _ content: () -> Row) -> some View {
        content().padding(.horizontal, 6).padding(.vertical, 8.5)
        Divider()
    }

    private var setupReminder: some View {
        NoticeCard(tone: .info, compact: true) {
            NoticeText {
                Text("Finish setting up CopyFrost")
            } detail: {
                Text(model.setupDetail)
            }
        } actions: {
            Button("Continue setup") { onAction(.openSetup) }
                .buttonStyle(ReviewButtonStyle.notice(primary: true)).fixedSize()
                .accessibilityIdentifier("menu.setup")
            Button("Later") { onAction(.deferSetup) }
                .buttonStyle(NoticeLinkStyle()).fixedSize()
                .accessibilityIdentifier("menu.setupLater")
            if model.canDismissSetup {
                NoticeCloseButton(side: 16) { onAction(.dismissSetup) }
                    .accessibilityIdentifier("menu.setupDismiss")
            }
        }
    }

    private var storageNotice: some View {
        NoticeCard(tone: .caution, compact: true, topIcon: true) {
            NoticeText {
                Text("Not enough storage")
            } detail: {
                Text(model.canCleanUp ? String(localized: "Free up space to resume saving clipboard history.")
                     : String(localized: "Unlock and show History before cleanup."))
            }
        } actions: {
            Button("Clean Up…") { onAction(.cleanUpHistory) }
                .buttonStyle(ReviewButtonStyle.notice()).disabled(!model.canCleanUp)
                .accessibilityLabel("Clean Up History…")
        }
    }

    /// It has no close button: it stays until capture resumes, here or from the quick action.
    private var pauseAlert: some View {
        NoticeCard(tone: .caution, symbol: "pause.fill", compact: true) {
            NoticeText {
                Text("Capture paused")
            } detail: {
                Text("New copies aren’t saved.")
            }
        } actions: {
            Button(String(localized: "capture.resume", defaultValue: "Resume", comment: "Start saving copies again")) {
                onAction(.togglePause)
            }
                .buttonStyle(ReviewButtonStyle.notice())
                .accessibilityLabel("Resume capture")
                .accessibilityIdentifier("menu.pauseAlert.resume")
        }
    }

    private func list(_ rows: [HistoryRow]) -> some View {
        let ids = rows.map(\.id)
        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        recentClipRow(row)
                            .frame(height: 47)
                            .background(selected(row) ? HistorySelection.background : .clear,
                                        in: RoundedRectangle(cornerRadius: 6))
                            .reorderItem(row.id, ids: ids, drag: drag)
                    }
                }
            }
            .frame(height: CGFloat(min(5, rows.count)) * 47)
            .modifier(ReorderRegion(drag: drag, ids: ids, proxy: proxy, enabled: !model.isMaskedForRecording,
                                    move: { source, destination in
                                        guard let from = rows.first(where: { $0.id == source }),
                                              let to = rows.first(where: { $0.id == destination }),
                                              from.pinned == to.pinned else { return }
                                        onClipAction(.move(source, destination))
                                    }))
            .onChange(of: model.selectedClipID) { _, id in
                if let id { proxy.scrollTo(id) }
            }
            .onChange(of: ids) { _, visible in
                if let id = model.selectedClipID, visible.contains(id) { proxy.scrollTo(id) }
            }
        }
    }

    /// A closed lock states what is so. The button says what happens next.
    private var lockedPlaceholderRow: some View {
        let unlock = Self.lockControlSpec(for: model)
        return NoticeCard(tone: .info, symbol: "lock", topIcon: true) {
            NoticeText {
                Text(model.menuOnlyLock ? String(localized: "Menu previews locked")
                     : String(localized: "History is locked"))
            } detail: {
                Text(model.lockExplanation)
            }
        } actions: {
            Button(model.menuOnlyLock ? String(localized: "Open History…") : String(localized: "Unlock…")) {
                onAction(unlock.action)
            }
                .buttonStyle(ReviewButtonStyle())
        }
    }

    private func selected(_ row: HistoryRow) -> Bool {
        !model.menuPasteOnSelect && row.id == model.selectedClipID
    }

    func activateRow(_ row: HistoryRow) {
        guard model.visibleRows.contains(row), !row.unreadable, row.isLive(at: Date()) else { return }
        if row.originalUnavailable {
            if row.proxyLabel(masked: model.isMaskedForRecording) != nil {
                onClipAction(.relinkProxy(row.id))
            }
        } else if model.menuPasteOnSelect {
            guard !model.isMaskedForRecording, row.isAvailable else { return }
            onAction(.pasteClip(row.id))
        } else {
            onClipAction(.select(row.id))
        }
    }

    private func recentClipRow(_ row: HistoryRow) -> some View {
        let revealed = model.isRevealed(row)
        let hidden = model.isMaskedForRecording && !revealed
        let fragments = hidden ? nil : SecretMaskPolicy.renderFragments(
            style: model.secretMaskStyle, head: row.maskHead, tail: row.maskTail, charCount: row.charCount
        )
        let content = HistoryRowView(
            row: row, isSelected: selected(row), isMasked: hidden,
            typography: ContentTypography(font: model.contentFont, size: model.contentFontSize),
            quickNumber: row.shortcutDigit, inlineActions: true, rowButtons: model.menuRowButtons,
            revealedText: revealed ? model.revealedText : nil, fragments: fragments,
            onSelectRow: { if !drag.blocksActivation { activateRow(row) } },
            onPasteRow: {
                guard !drag.blocksActivation, !model.isMaskedForRecording, row.isAvailable,
                      row.isLive(at: Date()), model.visibleRows.contains(row) else { return }
                onAction(.pasteClip(row.id))
            },
            onPinRow: { onClipAction(.togglePin(row.id)) },
            onMoveToSecureRow: { onClipAction(.moveToSecure(row.id)) },
            onDeleteRow: { onClipAction(.delete(row.id)) },
            onToggleReveal: { onClipAction(.toggleReveal(row.id)) },
            thumbnailProvider: { await thumbnailProvider?($0.id) },
            thumbnails: model.showImageThumbnails, pasteOnClick: model.menuPasteOnSelect,
            autoPasteEnabled: model.autoPasteEnabled, isMenu: true,
            recordingMaskEnabled: model.isMaskedForRecording, revealed: revealed,
            onShowInFinder: {
                guard !drag.blocksActivation, row.proxyLabel(masked: model.isMaskedForRecording) != nil,
                      row.isAvailable else { return }
                onClipAction(.showInFinder(row.id))
            },
            onRelink: {
                guard !drag.blocksActivation, row.proxyLabel(masked: model.isMaskedForRecording) != nil,
                      row.originalUnavailable else { return }
                onClipAction(.relinkProxy(row.id))
            },
            onEdit: { onClipAction(.editItem(row.id)) },
            transformOptions: model.textTransformOptions(for: row, at: Date()),
            onTransform: { choice in
                guard let revision = row.revision, !drag.blocksActivation,
                      model.permitsTransform(choice, id: row.id, revision: revision, now: Date()) else { return }
                onClipAction(.transform(row.id, revision, choice))
            }
        )
        return content.contextMenu {
            if let action = model.copyOriginalAction(for: row, at: Date()) {
                Button(model.copyOriginalTitle) {
                    if !drag.blocksActivation { onAction(action) }
                }
                .help(MenuBarPopoverModel.copyOriginalHelp)
                .accessibilityIdentifier(MenuBarPopoverModel.copyOriginalID)
            }
            content.itemCommands
            if !model.isMaskedForRecording && row.isProtected && row.isAvailable {
                Button("Move out of Secrets…") { onClipAction(.moveOutOfSecrets(row.id)) }
            }
            if let action = model.saveAction(for: row, at: Date()) {
                Button("Save to File…") { onClipAction(action) }
                    .accessibilityIdentifier("menu.row.saveToFile")
            }
        }
    }

    private var quickRow: some View {
        let lockControl = Self.lockControlSpec(for: model)
        return HStack(spacing: 7) {
            if !model.isLocked {
                quickButton(model.captureTitle, systemImage: model.paused ? "play.fill" : "pause.fill",
                            action: .togglePause)
                quickButton(lockControl.title, systemImage: lockControl.systemImage, action: lockControl.action,
                            identifier: "lock.fill")
            }
            quickButton(String(localized: "Settings"), systemImage: "gearshape", action: .openSettings)
            if model.isLocked {
                quickButton(String(localized: "About"), systemImage: "info.circle", action: .about)
            }
        }
    }

    private func quickButton(_ title: String, systemImage: String, action: MenuBarController.Action,
                             identifier: String? = nil) -> some View {
        Button { onAction(action) } label: {
            VStack(spacing: 4) {
                Image(systemName: systemImage).font(.system(size: 15)).frame(height: 18)
                Text(title).font(.system(size: 12, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                    .frame(height: 15)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(ReviewButtonStyle(compact: true, rowHeight: 53))
        .disabled(!model.permits(action))
        .accessibilityIdentifier("menu.action." + (identifier ?? systemImage))
    }

    private var screenshotCaptureRow: some View {
        let hint = model.mediaSwitchHint
        return HStack(spacing: 7) {
            MenuGlyph("photo")
            VStack(alignment: .leading, spacing: 3) {
                Text(model.mediaCaptureLabel).font(.system(size: 12.5)).frame(height: 17)
                MenuMediaSummaryLink(summary: model.imageSettingsSummary) { onAction(.openCaptureMediaSettings) }
                .accessibilityIdentifier("menu.mediaSettings")
                .accessibilityHint("Configure media in Capture settings")
                .help("Configure media in Capture settings")
                .frame(minHeight: 15)
            }
            Spacer(minLength: 4)
            Toggle(model.mediaCaptureLabel, isOn: screenshotCaptureBinding)
                .labelsHidden().toggleStyle(.switch).controlSize(.small).tint(.green)
                .accessibilityLabel(model.mediaCaptureLabel)
                .accessibilityHint(hint)
                .accessibilityIdentifier("menu.visualMedia")
                .help(hint)
        }
    }

    var screenshotCaptureBinding: Binding<Bool> {
        Binding(
            get: { model.screenshotCaptureEnabled },
            set: { enabled in
                if let action = model.mediaSwitchAction(enabled: enabled) { onAction(action) }
            }
        )
    }

    private func commandRow(_ title: String, systemImage: String, action: MenuBarController.Action,
                            shortcut: String? = nil) -> some View {
        Button { onAction(action) } label: {
            HStack(spacing: 7) {
                MenuGlyph(systemImage)
                Text(title)
                Spacer(minLength: 0)
                if let shortcut { MenuShortcut(binding: shortcut) }
            }
            .font(.system(size: 13))
            .frame(minHeight: 28)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .buttonStyle(.plain)
        .padding(.horizontal, 6)
    }
}

private struct MenuDim: ViewModifier {
    @Environment(\.paperNestPalette) private var palette

    func body(content: Content) -> some View { content.foregroundStyle(palette.dim) }
}

private struct MenuStatusLine: View {
    let status: String
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        HStack {
            Text(verbatim: "CopyFrost · \(status)").font(.system(size: 11.5))
                .accessibilityIdentifier("menu.status")
            Spacer()
            Text("On this Mac").font(.system(size: 10, weight: .medium))
                .padding(.horizontal, 6).frame(height: 17)
                .background(palette.subtle, in: RoundedRectangle(cornerRadius: 5))
        }
        .frame(height: 17)
        .foregroundStyle(palette.dim)
        .padding(EdgeInsets(top: 9, leading: 6, bottom: 3, trailing: 6))
    }
}

/// The leading icon of a command or switch row.
private struct MenuGlyph: View {
    let symbol: String
    @Environment(\.paperNestPalette) private var palette

    init(_ symbol: String) { self.symbol = symbol }

    var body: some View {
        Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(palette.dim).frame(width: 18)
    }
}

private struct MenuShortcut: View {
    let binding: String
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        Text(verbatim: binding).font(.system(size: 12, weight: .medium)).foregroundStyle(palette.dim)
    }
}

/// Quiet text at rest. Hover and keyboard focus show that it opens Settings.
private struct MenuMediaSummaryLink: View {
    let summary: String
    let action: () -> Void
    @State private var hovered = false
    @FocusState private var focused: Bool
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        let active = hovered || focused
        Button(action: action) {
            Text(summary).font(.system(size: 11)).underline(active)
                .foregroundStyle(active ? palette.link : palette.dim)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.plain)
        .focused($focused)
        .onHover { hovered = $0 }
    }
}
#endif
