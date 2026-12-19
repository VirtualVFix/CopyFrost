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
    let screenshotAutoCaptureEnabled: Bool
    let watchedFolderCount: Int
    let isLocked: Bool
    let itemCount: Int
    let updateAvailable: Bool
    let inbox: [NoticeEntry]
    var focusedNoticeID: String?
    let menuRecentItemCount: Int
    let menuPasteOnSelect: Bool
    let showImageThumbnails: Bool
    let isRecordingDetected: Bool
    let maskRecords: Bool?
    let manualMenuOrder: Bool
    let shortcuts: ShortcutPreferences
    let selectedClipID: UUID?
    private(set) var revealedClipID: UUID?
    var revealedText: String?

    init(
        recentClips: [HistoryRow] = [], isMaskedForRecording: Bool = false,
        secretMaskStyle: SecretMaskStyle = .hideAll, paused: Bool = false,
        captureEnabled: Bool = true, captureClipboardImages: Bool = false,
        screenshotAutoCaptureEnabled: Bool = false, watchedFolderCount: Int = 0,
        isLocked: Bool = false, itemCount: Int = 0, updateAvailable: Bool = false,
        inbox: [NoticeEntry] = [], focusedNoticeID: String? = nil,
        menuRecentItemCount: Int = 15, menuPasteOnSelect: Bool = false,
        showImageThumbnails: Bool = true, isRecordingDetected: Bool = false,
        maskRecords: Bool? = nil, manualMenuOrder: Bool = false,
        selectedClipID: UUID? = nil, revealedClipID: UUID? = nil, revealedText: String? = nil,
        shortcuts: ShortcutPreferences = .init()
    ) {
        self.recentClips = isLocked || !captureEnabled ? [] : recentClips
        self.menuRecentItemCount = min(15, max(0, menuRecentItemCount))
        self.menuPasteOnSelect = menuPasteOnSelect
        self.showImageThumbnails = showImageThumbnails
        self.isRecordingDetected = isRecordingDetected
        self.maskRecords = maskRecords
        self.manualMenuOrder = manualMenuOrder
        self.shortcuts = shortcuts
        self.selectedClipID = selectedClipID
        self.revealedClipID = selectedClipID == revealedClipID ? revealedClipID : nil
        self.revealedText = nil
        self.isMaskedForRecording = isMaskedForRecording
        self.secretMaskStyle = secretMaskStyle
        self.paused = paused
        self.captureEnabled = captureEnabled
        self.captureClipboardImages = captureClipboardImages
        self.screenshotAutoCaptureEnabled = screenshotAutoCaptureEnabled
        self.watchedFolderCount = watchedFolderCount
        self.isLocked = isLocked
        self.itemCount = itemCount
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
        let ordered = manualMenuOrder ? recentClips : recentClips.filter(\.pinned) + recentClips.filter { !$0.pinned }
        return Array(ordered.prefix(menuRecentItemCount))
    }

    var nextExpiry: Date? {
        visibleRows.compactMap { $0.pinned ? nil : $0.expiresAt }.min()
    }

    mutating func removeExpired(at now: Date) {
        recentClips.removeAll { !$0.isLive(at: now) }
        if !visibleRows.contains(where: isRevealed) { clearReveal() }
    }

    mutating func clearReveal() {
        revealedClipID = nil
        revealedText = nil
    }

    func isRevealed(_ row: HistoryRow) -> Bool {
        !isLocked && captureEnabled && row.id == revealedClipID && row.isAvailable
    }

    func shortcutTarget(index: Int?) -> HistoryRow? {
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

    var captureAction: MenuBarController.Action { captureEnabled ? .togglePause : .enableCapture }
    var captureTitle: String { captureEnabled ? (paused ? "Resume" : "Pause") : "Enable capture" }
    var screenshotCaptureEnabled: Bool { captureClipboardImages || screenshotAutoCaptureEnabled }

    var imageSettingsSummary: String {
        let images = captureClipboardImages ? "on" : "off"
        let folders = screenshotAutoCaptureEnabled ? (watchedFolderCount == 0 ? "on (no folders)" : "on") : "off"
        return "Clipboard images \(images) · Folder watch \(folders)"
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

    /// fix-24: what the quick-row Lock/Unlock control renders and routes to, a pure decision
    /// (mirrors `recentBlockState`) so the branch is unit-tested, not just review-verified.
    /// Locked routes to the SAME `.openHistory` gate the locked placeholder row uses (fix-10):
    /// opening the panel while locked auto-fires `requestUnlock`, so there is no second,
    /// popover-local auth path to build or audit.
    struct LockControlSpec {
        let title: String
        let systemImage: String
        let action: MenuBarController.Action
    }

    static func lockControlSpec(for model: MenuBarPopoverModel) -> LockControlSpec {
        if model.isLocked {
            return LockControlSpec(title: "Unlock", systemImage: "lock.open.fill", action: .openHistory)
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
            RecordingWarning(detected: model.isRecordingDetected, masked: model.isMaskedForRecording)
            NoticeSummary(entries: model.inbox, concealed: model.isLocked || model.isMaskedForRecording,
                          focusedID: model.focusedNoticeID, onAction: onNoticeAction)
            switch Self.recentBlockState(for: model) {
            case .hidden: EmptyView()
            case .locked: lockedPlaceholderRow
            case .clips(let rows): list(rows)
            }
            if !model.captureEnabled {
                Text("Enable capture to save new copies in history.").font(.callout)
            }
            Divider()
            quickRow
            if model.captureEnabled {
                Divider()
                screenshotCaptureRow
            }
            if let mask = model.maskRecords {
                HStack(spacing: 8) {
                    Image(systemName: "eye.slash").frame(width: 16).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mask records")
                        Text(mask ? "Use the eye to reveal one item." : "Cover every record, even without detection.")
                            .font(.system(size: 10.5)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Toggle("Mask records", isOn: Binding(get: { mask }, set: { enabled in
                        if enabled != mask { onToggleMaskRecords() }
                    }))
                    .labelsHidden().toggleStyle(.switch).accessibilityLabel("Mask records")
                    .controlSize(.small).tint(.green)
                    .accessibilityIdentifier("menu.maskRecords")
                }
                .font(.system(size: 12))
            }
            Divider()
            HStack {
                Text("CopyNest · \(status)").font(.system(size: 11))
                Spacer()
                Text("On this Mac").font(.system(size: 10, weight: .medium))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 4))
            }.foregroundStyle(.secondary)
            commandRow("Open history…", systemImage: "clock", action: .openHistory,
                       shortcut: GlobalHotkey.historyLabel)
            Divider()
            commandRow("What's New", systemImage: "sparkles", action: .whatsNew)
            commandRow("Logs…", systemImage: "list.bullet.rectangle", action: .openLogs)
            commandRow("About CopyNest", systemImage: "info.circle", action: .about)
            commandRow("Quit CopyNest", systemImage: "power", action: .quit, shortcut: "⌘Q")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(width: 380)
        .background { HistorySurface() }
        .onExitCommand {
            if drag.dragging { drag.cancel() } else { onClose() }
        }
    }

    private var status: String {
        if model.isLocked { return "Locked" }
        if !model.captureEnabled { return "Capture off" }
        if model.isMaskedForRecording { return "Masked" }
        if model.paused { return "Paused" }
        return itemCountLabel(model.itemCount)
    }

    private func list(_ rows: [HistoryRow]) -> some View {
        let ids = rows.map(\.id)
        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        recentClipRow(row)
                            .frame(height: 42)
                            .background(row.id == model.selectedClipID ? Color.accentColor.opacity(0.2) : .clear,
                                        in: RoundedRectangle(cornerRadius: 6))
                            .reorderItem(row.id, ids: ids, drag: drag)
                    }
                }
            }
            .frame(height: min(210, CGFloat(rows.count) * 42))
            .modifier(ReorderRegion(drag: drag, ids: ids, proxy: proxy, enabled: !model.isMaskedForRecording,
                                    move: { onClipAction(.move($0, $1)) }))
            .onChange(of: model.selectedClipID) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    private var lockedPlaceholderRow: some View {
        Button { onAction(Self.lockedPlaceholderAction) } label: {
            Label("Locked, open history to unlock", systemImage: "lock.fill")
                .font(.system(size: 12)).foregroundStyle(.secondary)
        }.buttonStyle(.plain)
    }

    func activateRow(_ row: HistoryRow) {
        guard model.visibleRows.contains(row), !row.unreadable else { return }
        if row.originalUnavailable {
            if row.proxyLabel(masked: model.isMaskedForRecording && !model.isRevealed(row)) != nil {
                onClipAction(.relinkProxy(row.id))
            }
        } else if model.menuPasteOnSelect {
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
        return HistoryRowView(
            row: row, isSelected: row.id == model.selectedClipID, isMasked: hidden,
            quickNumber: row.shortcutDigit, inlineActions: true,
            revealedText: revealed ? model.revealedText : nil, fragments: fragments,
            onSelectRow: { if !drag.blocksActivation { activateRow(row) } },
            onPasteRow: { if row.isAvailable { onAction(.pasteClip(row.id)) } },
            onPinRow: { onClipAction(.togglePin(row.id)) },
            onMoveToSecureRow: { onClipAction(.moveToSecure(row.id)) },
            onDeleteRow: { onClipAction(.delete(row.id)) },
            onToggleReveal: { onClipAction(.toggleReveal(row.id)) },
            thumbnailProvider: { await thumbnailProvider?($0.id) },
            thumbnails: model.showImageThumbnails, pasteOnClick: model.menuPasteOnSelect, isMenu: true,
            recordingMaskEnabled: model.isMaskedForRecording, revealed: revealed,
            onShowInFinder: { onClipAction(.showInFinder(row.id)) },
            onRelink: { onClipAction(.relinkProxy(row.id)) },
            onEdit: { onClipAction(.editItem(row.id)) }
        )
        .contextMenu {
            if !hidden && !row.unreadable && row.isProtected && row.isAvailable {
                Button("Move out of Secrets…") { onClipAction(.moveOutOfSecrets(row.id)) }
            }
        }
    }

    /// Pause · Lock · Settings. Per the design (ux-design.html `.qbtn`): each button takes an equal
    /// share of the full width (`flex: 1`) and stacks an icon over its label, which makes them several
    /// times taller than a plain text button. (Was a row of small text-only buttons hugging their
    /// labels.)
    private var quickRow: some View {
        let lockControl = Self.lockControlSpec(for: model)
        return HStack(spacing: 8) {
            quickButton(model.captureTitle,
                        systemImage: !model.captureEnabled || model.paused ? "play.fill" : "pause.fill",
                        action: model.captureAction)
            quickButton(lockControl.title, systemImage: lockControl.systemImage, action: lockControl.action)
            quickButton("Settings", systemImage: "gearshape.fill", action: .openSettings)
        }
    }

    private func quickButton(_ title: String, systemImage: String, action: MenuBarController.Action) -> some View {
        Button { onAction(action) } label: {
            VStack(spacing: 5) {
                Image(systemName: systemImage).font(.system(size: 15))
                Text(title).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)   // each button shares the width equally (the design's flex:1)
            .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
    }

    private var screenshotCaptureRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "photo").foregroundStyle(.secondary).frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text("Image capture").font(.system(size: 12))
                Text(model.imageSettingsSummary).font(.system(size: 10.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Toggle("Image capture", isOn: screenshotCaptureBinding)
                .labelsHidden().toggleStyle(.switch).controlSize(.small).tint(.green)
                .accessibilityLabel("Image capture")
                .help(model.screenshotCaptureEnabled
                      ? "Turning off disables both image sources."
                      : "Turning on enables clipboard images only.")
        }
    }

    var screenshotCaptureBinding: Binding<Bool> {
        Binding(
            get: { model.screenshotCaptureEnabled },
            set: { enabled in
                guard model.captureEnabled, enabled != model.screenshotCaptureEnabled else { return }
                onAction(.toggleScreenshotCapture)
            }
        )
    }

    private func commandRow(_ title: String, systemImage: String, action: MenuBarController.Action,
                            shortcut: String? = nil) -> some View {
        Button { onAction(action) } label: {
            HStack(spacing: 8) {
                Image(systemName: systemImage).foregroundStyle(.secondary).frame(width: 16)
                Text(title)
                Spacer(minLength: 0)
                if let shortcut {
                    Text(verbatim: shortcut).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 12.5))
            .frame(minHeight: 20)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .buttonStyle(.plain)
    }
}
#endif
