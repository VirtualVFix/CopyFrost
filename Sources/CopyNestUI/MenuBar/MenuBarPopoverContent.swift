// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

/// What the popover renders, assembled by AppDelegate from already-gated data: the most
/// recent visible rows (their `preview` is already empty for a secret, the feature-01 gate),
/// the live recording-mask flag, and the menu-bar state. The popover decrypts NOTHING; it
/// only renders this value and sends actions up through onAction.
struct MenuBarPopoverModel: Equatable {
    var recentClips: [HistoryRow]
    let isMaskedForRecording: Bool
    let secretMaskStyle: SecretMaskStyle
    let paused: Bool
    let captureEnabled: Bool
    let captureClipboardImages: Bool
    let captureVideo: Bool
    let captureAudio: Bool
    let captureMediaEnabled: Bool
    let watchFolderVideos: Bool
    let screenshotAutoCaptureEnabled: Bool
    let watchedFolderCount: Int
    let isLocked: Bool
    let menuOnlyLock: Bool
    let itemCount: Int
    let historyFull: Bool
    let setupSkipped: Bool
    let appearance: CopyNestAppearance
    let updateAvailable: Bool
    let inbox: [NoticeEntry]
    var focusedNoticeID: String?
    let menuRecentItemCount: Int
    let menuPasteOnSelect: Bool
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

    init(
        recentClips: [HistoryRow] = [], isMaskedForRecording: Bool = false,
        secretMaskStyle: SecretMaskStyle = .hideAll, paused: Bool = false,
        captureEnabled: Bool = true, captureClipboardImages: Bool = false,
        captureVideo: Bool? = nil, watchFolderVideos: Bool = true,
        screenshotAutoCaptureEnabled: Bool = false, watchedFolderCount: Int = 0,
        isLocked: Bool = false, itemCount: Int = 0, updateAvailable: Bool = false,
        inbox: [NoticeEntry] = [], focusedNoticeID: String? = nil,
        menuRecentItemCount: Int = 15, menuPasteOnSelect: Bool = false,
        showImageThumbnails: Bool = true, isRecordingDetected: Bool = false,
        maskRecords: Bool? = nil, manualMenuOrder _: Bool = false,
        selectedClipID: UUID? = nil, revealedClipID: UUID? = nil, revealedText: String? = nil,
        shortcuts: ShortcutPreferences = .init(), availableTransforms: [Transform] = [],
        menuRowButtons: RowButtonPreferences = .menu,
        contentFont: ContentFont = .system, contentFontSize: Int = AppSettings.default.contentFontSize,
        captureMediaEnabled: Bool = true, captureAudio: Bool = false,
        historyFull: Bool = false, setupSkipped: Bool = false, appearance: CopyNestAppearance = .system,
        menuOnlyLock: Bool = false
    ) {
        transformOptions = isLocked || isMaskedForRecording || !captureEnabled
            ? [] : availableTransforms.map(ClipTransformOption.init)
        self.recentClips = isLocked || !captureEnabled ? [] : recentClips
        self.menuRecentItemCount = min(15, max(0, menuRecentItemCount))
        self.menuPasteOnSelect = menuPasteOnSelect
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
        self.captureEnabled = captureEnabled
        self.captureClipboardImages = captureClipboardImages
        self.captureVideo = captureVideo ?? captureClipboardImages
        self.captureMediaEnabled = captureMediaEnabled
        self.captureAudio = captureAudio
        self.watchFolderVideos = watchFolderVideos
        self.screenshotAutoCaptureEnabled = screenshotAutoCaptureEnabled
        self.watchedFolderCount = watchedFolderCount
        self.isLocked = isLocked
        self.menuOnlyLock = isLocked && menuOnlyLock
        self.itemCount = itemCount
        self.historyFull = historyFull
        self.setupSkipped = setupSkipped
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
        guard !isLocked, captureEnabled, menuRecentItemCount > 0 else { return [] }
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
        case .move, .moveToSecure, .moveOutOfSecrets, .editItem, .transform:
            return !isMaskedForRecording
        }
    }

    var nextExpiry: Date? {
        visibleRows.compactMap { $0.pinned ? nil : $0.expiresAt }.min()
    }

    mutating func removeExpired(at now: Date) {
        recentClips.removeAll { !$0.isLive(at: now) }
        if !visibleRows.contains(where: isRevealed) { clearReveal() }
    }

    /// Keyboard navigation and the next command can arrive in a single run-loop turn.
    mutating func selectClip(_ id: UUID, revision: UUID, at now: Date) -> Bool {
        guard !isLocked, captureEnabled,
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
        !isLocked && captureEnabled && row.id == revealedClipID && row.isAvailable
    }

    func permitsTransform(_ choice: TransformID, id: UUID, revision: UUID, now: Date) -> Bool {
        guard !isLocked, !isMaskedForRecording, transformOptions.contains(where: { $0.id == choice }),
              let row = visibleRows.first(where: { $0.id == id }) else { return false }
        return row.revision == revision && row.isAvailable && row.isLive(at: now) && row.canTransformText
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

    func saveAction(for row: HistoryRow, at now: Date) -> MenuBarController.ClipAction? {
        let action = MenuBarController.ClipAction.saveToFile(row.id)
        return permits(action, target: actionTarget(for: row), at: now) ? action : nil
    }

    var lockExplanation: String {
        if menuOnlyLock { return "Open History to authenticate and view saved items." }
        return "Capture is paused."
    }

    var status: String {
        if menuOnlyLock { return "Menu previews locked" }
        if isLocked { return "Locked" }
        if historyFull { return "History full" }
        if isMaskedForRecording { return "Masked" }
        if !captureEnabled { return "Capture off" }
        if paused { return "Paused" }
        return itemCountLabel(itemCount)
    }

    var canCleanUp: Bool { historyFull && !isLocked && !isMaskedForRecording }
    var showsSetupReminder: Bool { setupSkipped && !isLocked }

    struct Command: Sendable {
        let title: String
        let symbol: String
        let action: MenuBarController.Action
    }

    static let allApplicationCommands = [
        Command(title: "What’s New", symbol: "sparkles", action: .whatsNew),
        Command(title: "Set Up CopyFrost…", symbol: "slider.horizontal.3", action: .openSetup),
        Command(title: "About CopyFrost", symbol: "info.circle", action: .about),
        Command(title: "Quit CopyFrost", symbol: "power", action: .quit)
    ]

    var applicationCommands: [Command] {
        Self.allApplicationCommands.filter { !isLocked || $0.action != .about }
    }

    var captureAction: MenuBarController.Action { captureEnabled ? .togglePause : .enableCapture }
    var captureTitle: String { captureEnabled ? (paused ? "Resume capture" : "Pause") : "Enable capture" }
    var hasMediaSources: Bool { captureClipboardImages || captureVideo || captureAudio || screenshotAutoCaptureEnabled }
    var screenshotCaptureEnabled: Bool { captureMediaEnabled && hasMediaSources }
    var mediaCaptureLabel: String { "Capture media" }

    func mediaSwitchAction(enabled: Bool) -> MenuBarController.Action? {
        guard captureEnabled, !isLocked, enabled != screenshotCaptureEnabled else { return nil }
        return hasMediaSources ? .toggleScreenshotCapture : .openCaptureMediaSettings
    }

    var imageSettingsSummary: String {
        guard hasMediaSources else { return "Choose sources in Capture settings" }
        var labels = captureMediaEnabled ? [] : ["Off"]
        if captureClipboardImages && captureVideo { labels.append("Images and videos") }
        else if captureClipboardImages { labels.append("Images") }
        else if captureVideo { labels.append("Videos") }
        if captureAudio { labels.append("Audio") }
        if screenshotAutoCaptureEnabled {
            if watchedFolderCount == 0 { labels.append("Watched folders (no folders selected)") }
            else { labels.append(watchFolderVideos ? "Watched folders" : "Watched folders (images only)") }
        }
        return labels.joined(separator: " · ")
    }
}

func itemCountLabel(_ count: Int) -> String {
    count == 1 ? "1 item" : "\(count) items"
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
            return LockControlSpec(title: model.menuOnlyLock ? "Open History" : "Unlock",
                                   systemImage: "lock.open.fill", action: lockedPlaceholderAction)
        }
        return LockControlSpec(title: "Lock", systemImage: "lock.fill", action: .lockNow)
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
        VStack(alignment: .leading, spacing: 7) {
            if model.showsSetupReminder {
                prompt("Setup skipped", symbol: "slider.horizontal.3", button: "Finish setup", action: .openSetup)
            }
            if model.historyFull {
                prompt("History is full", symbol: "exclamationmark.triangle.fill",
                       detail: model.canCleanUp ? "New copies are paused." : "Unlock and show History before cleanup.",
                       button: "Clean Up History…", action: .cleanUpHistory, enabled: model.canCleanUp)
            }
            RecordingWarning(detected: model.isRecordingDetected, masked: model.isMaskedForRecording,
                             compact: true, onSettings: model.isLocked ? nil : { onAction(.openRecordingSettings) })
            NoticeSummary(entries: model.inbox, concealed: model.isLocked || model.isMaskedForRecording,
                          focusedID: model.focusedNoticeID, onAction: onNoticeAction)
            switch Self.recentBlockState(for: model) {
            case .hidden: EmptyView()
            case .locked: lockedPlaceholderRow
            case .clips(let rows): list(rows)
            }
            if !model.captureEnabled && !model.isLocked {
                Text("Enable capture to save new copies in history.").font(.callout)
            }
            Divider()
            quickRow.padding(.horizontal, 5).padding(.vertical, 2)
            if model.captureEnabled && !model.isLocked {
                Divider()
                screenshotCaptureRow.padding(.horizontal, 6)
            }
            if !model.isLocked, let mask = model.maskRecords {
                Divider()
                HStack(spacing: 7) {
                    Image(systemName: "eye.slash").frame(width: 18).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mask records")
                        Text(mask ? "Reveal one item at a time." : "Records are visible on screen.")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Toggle("Mask records", isOn: Binding(get: { mask }, set: { enabled in
                        if enabled != mask { onToggleMaskRecords() }
                    }))
                    .labelsHidden().toggleStyle(.switch).accessibilityLabel("Mask records")
                    .controlSize(.small).tint(.green)
                    .accessibilityIdentifier("menu.maskRecords")
                }
                .font(.system(size: 12.5))
                .padding(.horizontal, 6)
            }
            Divider()
            HStack {
                Text("CopyFrost · \(model.status)").font(.system(size: 11.5))
                    .accessibilityIdentifier("menu.status")
                Spacer()
                Text("On this Mac").font(.system(size: 10, weight: .medium))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 4))
            }.foregroundStyle(.secondary).padding(.horizontal, 6)
            VStack(spacing: 0) {
                if !model.isLocked {
                    commandRow("Open history…", systemImage: "clock", action: .openHistory,
                               shortcut: GlobalHotkey.historyLabel)
                    Divider().padding(.vertical, 4)
                }
                ForEach(model.applicationCommands, id: \.symbol) { command in
                    commandRow(command.title, systemImage: command.symbol, action: command.action,
                               shortcut: command.action == .quit ? "⌘Q" : nil)
                }
            }
        }
        .padding(8)
        .frame(width: 380)
        .background { HistorySurface() }
        .paperNestAppearance(model.appearance)
        .onExitCommand {
            if drag.dragging { drag.cancel() } else { onClose() }
        }
    }

    private func prompt(_ title: String, symbol: String, detail: String? = nil, button: String,
                        action: MenuBarController.Action, enabled: Bool = true) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).foregroundStyle(.orange).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12, weight: .semibold))
                if let detail {
                    Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            Button(button) { onAction(action) }
                .buttonStyle(ReviewButtonStyle(compact: true)).disabled(!enabled)
        }
        .padding(8)
        .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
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

    private var lockedPlaceholderRow: some View {
        let unlock = Self.lockControlSpec(for: model)
        return prompt(model.menuOnlyLock ? "Menu previews locked" : "History is locked",
                      symbol: unlock.systemImage, detail: model.lockExplanation,
                      button: unlock.title + "…", action: unlock.action)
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
            thumbnails: model.showImageThumbnails, pasteOnClick: model.menuPasteOnSelect, isMenu: true,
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
            transformOptions: model.transformOptions,
            onTransform: { choice in
                guard let revision = row.revision, !drag.blocksActivation,
                      model.permitsTransform(choice, id: row.id, revision: revision, now: Date()) else { return }
                onClipAction(.transform(row.id, revision, choice))
            }
        )
        return content.contextMenu {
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
                quickButton(model.captureTitle,
                            systemImage: !model.captureEnabled || model.paused ? "play.fill" : "pause.fill",
                            action: model.captureAction)
                quickButton(lockControl.title, systemImage: lockControl.systemImage, action: lockControl.action)
            }
            quickButton("Settings", systemImage: "gearshape", action: .openSettings)
            if model.isLocked { quickButton("About", systemImage: "info.circle", action: .about) }
        }
    }

    private func quickButton(_ title: String, systemImage: String, action: MenuBarController.Action) -> some View {
        Button { onAction(action) } label: {
            VStack(spacing: 4) {
                Image(systemName: systemImage).font(.system(size: 16))
                Text(title).font(.system(size: 12, weight: .medium)).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(ReviewButtonStyle(compact: true, rowHeight: 53))
        .accessibilityIdentifier("menu.action." + systemImage)
    }

    private var screenshotCaptureRow: some View {
        let hint = model.hasMediaSources ? "Turn the selected media sources on or off together."
            : "Choose sources in Capture settings"
        return HStack(spacing: 7) {
            Image(systemName: "photo.on.rectangle").foregroundStyle(.secondary).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.mediaCaptureLabel).font(.system(size: 12.5))
                Button { onAction(.openCaptureMediaSettings) } label: {
                    Text(model.imageSettingsSummary).font(.system(size: 11))
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.link)
                .accessibilityIdentifier("menu.mediaSettings")
                .accessibilityHint("Open Capture media in Settings.")
                .help("Configure media in Capture settings")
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
                Image(systemName: systemImage).foregroundStyle(.secondary).frame(width: 18)
                Text(title)
                Spacer(minLength: 0)
                if let shortcut {
                    Text(verbatim: shortcut).font(.system(size: 11)).foregroundStyle(.secondary)
                }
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
#endif
