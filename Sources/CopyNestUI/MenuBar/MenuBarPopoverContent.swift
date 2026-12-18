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

    init(
        recentClips: [HistoryRow] = [], isMaskedForRecording: Bool = false,
        secretMaskStyle: SecretMaskStyle = .hideAll, paused: Bool = false,
        captureEnabled: Bool = true, captureClipboardImages: Bool = false,
        screenshotAutoCaptureEnabled: Bool = false, watchedFolderCount: Int = 0,
        isLocked: Bool = false, itemCount: Int = 0, updateAvailable: Bool = false,
        inbox: [NoticeEntry] = [], focusedNoticeID: String? = nil
    ) {
        self.recentClips = isLocked ? [] : recentClips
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
        self.inbox = inbox.filter { $0.state != .closed }
        self.focusedNoticeID = focusedNoticeID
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
    /// fix-10 (Decision 4): what the recent-clips block renders, exposed as a pure decision so
    /// the view's branch ORDER is unit-tested, not just review-verified (mirrors how `clipPreview`
    /// exposes its per-row decision through the shared `maskedDisplay`). Locked wins over "has
    /// clips": AppDelegate always feeds an empty `recentClips` while locked (`PopoverLockPolicy`
    /// zeroes the fetch), but the view itself must not trust that -- it never renders N rows,
    /// masked or not, while locked. One placeholder row instead, so a locked popover reads as
    /// "locked," never as a fresh, empty history.
    enum RecentBlockState: Equatable {
        case hidden
        case locked
        case clips([HistoryRow])
    }

    static func recentBlockState(for model: MenuBarPopoverModel) -> RecentBlockState {
        if model.isLocked { return .locked }
        if model.recentClips.isEmpty { return .hidden }
        return .clips(model.recentClips)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !model.inbox.isEmpty || Self.recentBlockState(for: model) != .hidden {
                ScrollViewReader { proxy in
                    BoundedScrollView(maximumHeight: 280) {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(model.inbox) { entry in
                                UserNoticeView(notice: entry.notice, state: entry.state, onAction: onNoticeAction)
                                    .id(entry.id)
                                if entry.id != model.inbox.last?.id || Self.recentBlockState(for: model) != .hidden {
                                    Divider()
                                }
                            }
                            switch Self.recentBlockState(for: model) {
                            case .hidden: EmptyView()
                            case .locked: lockedPlaceholderRow
                            case .clips(let rows):
                                ForEach(rows) { row in recentClipRow(row) }
                            }
                        }
                    }
                    .onAppear {
                        if let id = model.focusedNoticeID { proxy.scrollTo(id, anchor: .center) }
                    }
                }
                Divider()
            }
            if !model.captureEnabled {
                Text("Enable capture to save new copies in history.")
                    .font(.callout)
            }
            quickRow
            if model.captureEnabled { screenshotCaptureRow }
            Divider()
            Text("CopyNest · \(itemCountLabel(model.itemCount))")
                .font(.system(size: 11)).foregroundStyle(.secondary)
            commandRow("Open history…", systemImage: "clock", action: .openHistory)
            Divider()
            if model.updateAvailable {
                commandRow("What's New", systemImage: "sparkles", action: .whatsNew)
            }
            commandRow("About CopyNest", systemImage: "info.circle", action: .about)
            commandRow("Quit", systemImage: "power", action: .quit)
        }
        .padding(12)
        .frame(width: 340)
    }

    /// fix-10 (Decision 4): the ONE row a locked popover shows instead of clips. It carries no
    /// clip content (there is none to carry -- `recentClips` is fed empty while locked), so it
    /// cannot leak a preview; the whole row is a click target that routes to the real auth gate,
    /// distinct from `MaskedBlocks`, which is a masked CLIP, not a lock state.
    private var lockedPlaceholderRow: some View {
        Button { onAction(MenuBarPopoverContent.lockedPlaceholderAction) } label: {
            HStack(spacing: 8) {
                Image(systemName: "lock.fill").foregroundStyle(.secondary).font(.system(size: 13))
                Text("Locked, open history to unlock").font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer(minLength: 8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// One recent clip as a click-to-paste row: type icon + masked-aware preview, the whole row is
    /// the hit target. The preview routes through the SHARED `maskedDisplay` gate (never a local if),
    /// so a credential/redacted clip shows masked bullets (and a recording masks every clip) exactly like
    /// a panel row -- no plaintext leak on this surface. Pasting routes the row's id up through
    /// `.pasteClip`, so AppDelegate re-gates it on a fresh snapshot before any secret is delivered.
    @ViewBuilder private func recentClipRow(_ row: HistoryRow) -> some View {
        Button { onAction(.pasteClip(row.id)) } label: {
            HStack(spacing: 8) {
                Image(systemName: row.primaryType.iconName)
                    .foregroundStyle(row.primaryType.indicatorColor)
                    .font(.system(size: 13))
                clipPreview(row)
                Spacer(minLength: 8)
            }
            .contentShape(Rectangle())   // the whole row is the click target, not just the text
        }
        .buttonStyle(.plain)
        .disabled(row.unreadable)
        .accessibilityLabel(clipAccessibilityLabel(row, masked: model.isMaskedForRecording))
        .accessibilityHint("Paste this item")
    }

    @ViewBuilder private func clipPreview(_ row: HistoryRow) -> some View {
        // feature-17 R7: the popover renders through the SAME shim as the panel, fragments
        // included -- fragments are stored row metadata (not a decrypt), so this is compatible
        // with the popover's zero-decrypt-when-locked posture from fix-10 (a locked feed carries
        // no rows to begin with, via PopoverLockPolicy's LIMIT 0).
        switch maskedDisplay(
            for: row, isMasked: model.isMaskedForRecording,
            fragments: SecretMaskPolicy.renderFragments(
                style: model.secretMaskStyle, head: row.maskHead, tail: row.maskTail, charCount: row.charCount
            )
        ) {
        case .masked(let spec):
            MaskedBlocks(count: spec.bulletCount, head: spec.head, tail: spec.tail, fontSize: 12, lineLimit: 2)
        case .text(let preview):
            Text(preview)
                .lineLimit(2)
                .truncationMode(.tail)
                .font(.system(size: 12))
        case .image:
            // The row already draws the single type icon (lastClipRow). Show just the image's
            // name with extension here, no second photo glyph.
            Text(imageDisplayName(for: row))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        case .unreadable:
            Text("Can't read this item")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .truncationMode(.tail)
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
            .padding(.vertical, 9)        // the extra height (icon-over-label column)
        }
        .buttonStyle(.bordered)
    }

    private var screenshotCaptureRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Image capture", isOn: screenshotCaptureBinding)
                .toggleStyle(.switch)
            Text(model.imageSettingsSummary)
            Text(model.screenshotCaptureEnabled
                 ? "Turning off disables both image sources."
                 : "Turning on enables clipboard images only.")
                .foregroundStyle(.secondary)
        }
        .font(.caption)
        .fixedSize(horizontal: false, vertical: true)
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

    private func commandRow(_ title: String, systemImage: String, action: MenuBarController.Action) -> some View {
        Button { onAction(action) } label: {
            Label(title, systemImage: systemImage).frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
    }
}
#endif
