// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

// NoticeAction moved to CopyFrostCore (feature-15) so UserNotice.actions can be computed there.

extension UserNotice {
    /// SF Symbol + accent for a notice, shared by the card and the banner. A notice carries
    /// metadata only, so these depend on `kind`, never on content.
    var iconName: String {
        switch kind {
        case .oversizedImageSkipped: return "exclamationmark.triangle.fill"
        case .clipboardCaptureFailed: return "xmark.octagon.fill"
        case .watchedFolderAccessLost: return "folder.badge.questionmark"
        case .clipboardAccessNeeded: return "hand.raised.fill"
        case .screenRecordingNeeded: return "record.circle.fill"
        case .settingsReset: return "arrow.counterclockwise.circle.fill"
        case .oversizedTextSkipped: return "exclamationmark.triangle.fill"
        case .decryptFailure: return "lock.trianglebadge.exclamationmark.fill"
        case .secureEnclaveFallback: return "lock.slash.fill"
        }
    }

    /// The banner draws the symbol as an outline.
    var bannerIconName: String { iconName.replacingOccurrences(of: ".fill", with: "") }

    var accent: Color {
        severity == .permission ? .red : .orange
    }
}

/// The visual treatment for a notice action button, mapped purely from the data role
/// (`NoticeActionRole`). Kept as a small UI enum, not a raw SwiftUI style, so the mapping is
/// unit-testable headlessly; the view applies the matching style. Mirrors maskedDisplay ->
/// RowDisplayText: a pure decision the body renders, never a per-kind branch.
enum NoticeActionStyle: Equatable { case prominent, bordered, destructive, deemphasized }

func noticeActionStyle(for role: NoticeActionRole) -> NoticeActionStyle {
    switch role {
    case .primary:     return .prominent
    case .standard:    return .bordered
    case .destructive: return .destructive   // "Don't show again", "Turn off folder watching"
    case .cancel:      return .deemphasized   // "Later"
    }
}

public enum NoticeSurfaceDensity: Equatable {
    case popover
    case compact
    public var truncatesLabels: Bool { false }
}

/// The per-action overlay ui-19 (Settings ▸ Logs) feeds the otherwise-unchanged action loop. A live
/// surface (popover card, panel banner) passes nothing, so every action stays `.enabled` and the
/// loop renders exactly as ui-18 shipped. The Logs feed it per descriptor so an already-taken action
/// reads disabled with its past-tense label, and an action that no longer applies dims out. Metadata
/// only: `label` is a fixed spelled-out string, `at` is a transition timestamp, never content.
public enum NoticeActionState: Equatable {
    case enabled                        // live + not used: the button dispatches, ui-18's behaviour
    case used(label: String, at: Date)  // already taken: disabled, a check + past-tense label + time
    case notApplicable                  // dimmed + disabled (resolved/closed, or no live notice)
}

/// The spelled-out past-tense label for an action the user already took, shown on the disabled
/// button in the Logs (mirrors `LogStore.actionMessage`, shorter for a button). Pure + total over
/// `NoticeAction`, so a new case must add a label here (the map test fails otherwise). Metadata only.
public func noticeActionPastTenseLabel(for action: NoticeAction) -> String {
    switch action {
    case .stopWatchingFolder:    return "You stopped watching"
    case .grantFolderAccess:     return "You granted access"
    case .disableFolderWatching: return "You turned off folder watching"
    case .disableCapture:        return "Stopped saving copied images"
    case .raiseLimit:            return "You raised the limit"
    case .suppressAdvisory:      return "Muted"
    case .later:                 return "Snoozed"
    case .dismiss:               return "Closed"
    case .reviewPermissions:     return "Opened permissions"
    case .grantClipboardAccess:  return "Requested access"
    case .openScreenRecordingSettings: return "Opened settings"
    }
}

/// The Core descriptors decide which actions are available, including suppression.
struct NoticeActionButtons: View {
    let notice: UserNotice
    var density: NoticeSurfaceDensity = .popover
    var actionState: (NoticeAction) -> NoticeActionState = { _ in .enabled }
    let onAction: (NoticeAction, UserNotice) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { buttons }.fixedSize()
            VStack(alignment: .leading, spacing: 6) { buttons }
        }
        .controlSize(density == .compact ? .small : .regular)
    }

    private var buttons: some View {
        ForEach(notice.actions) { descriptor in
            actionButton(descriptor)
        }
    }

    @ViewBuilder private func actionButton(_ descriptor: NoticeActionDescriptor) -> some View {
        switch actionState(descriptor.id) {
        case .enabled:
            styledButton(descriptor, enabled: true) { label(for: descriptor) }
        case .used(let text, let at):
            styledButton(descriptor, enabled: false) { usedLabel(text, at: at) }
        case .notApplicable:
            EmptyView()
        }
    }

    /// One place applies the role->style map (unchanged) and the enabled state. A disabled button
    /// never dispatches; an enabled one fires `(descriptor.id, notice)` exactly as ui-18 did.
    @ViewBuilder
    private func styledButton<L: View>(
        _ descriptor: NoticeActionDescriptor, enabled: Bool, @ViewBuilder label: () -> L
    ) -> some View {
        let act: () -> Void = enabled ? { onAction(descriptor.id, notice) } : {}
        switch noticeActionStyle(for: descriptor.role) {
        case .prominent:
            Button(action: act, label: label).buttonStyle(.borderedProminent).help(descriptor.title).disabled(!enabled)
        case .bordered:
            Button(action: act, label: label).buttonStyle(.bordered).help(descriptor.title).disabled(!enabled)
        case .destructive:
            Button(role: .destructive, action: act, label: label).buttonStyle(.bordered).help(descriptor.title).disabled(!enabled)
        case .deemphasized:
            Button(role: .cancel, action: act, label: label).buttonStyle(.borderless).help(descriptor.title).disabled(!enabled)
        }
    }

    private func label(for descriptor: NoticeActionDescriptor) -> some View {
        Text(descriptor.title)
            .lineLimit(density.truncatesLabels ? 1 : nil)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// A used action's disabled label: a check + the spelled-out past tense + the time it happened
    /// ("✓ You stopped watching · 11:03"). The time is a transition timestamp, never content.
    private func usedLabel(_ text: String, at: Date) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "checkmark")
            Text("\(text) · \(at.formatted(date: .omitted, time: .shortened))")
                .lineLimit(density.truncatesLabels ? 1 : nil)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct NoticeDismissButton: View {
    let notice: UserNotice
    let onAction: (NoticeAction, UserNotice) -> Void
    var body: some View {
        Button { onAction(.dismiss, notice) } label: {
            Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
        }
        .buttonStyle(.borderless)
        .help("Dismiss")
        .accessibilityLabel("Dismiss notice")
    }
}

/// A small "Snoozed"/"Closed" pill so an inbox entry's lifecycle state reads at a glance (active
/// entries show no pill). Metadata only.
private extension NoticeLifecycleState {
    var pillLabel: String? {
        switch self {
        case .active:  return nil
        case .snoozed: return "Snoozed"
        case .closed:  return "Closed"
        }
    }
}

/// The popover card / inbox-entry form. Metadata only: title + message + actions, no clipboard
/// content (so it needs no screen-capture exclusion). `state` drives the snoozed/closed pill +
/// dimming for an inbox entry; a body tap fires `onOpen` (nil for entries already inside the
/// popover, so their body is inert).
public struct UserNoticeView: View {
    let notice: UserNotice
    let state: NoticeLifecycleState
    let density: NoticeSurfaceDensity
    let onOpen: (() -> Void)?
    let onAction: (NoticeAction, UserNotice) -> Void

    public init(
        notice: UserNotice,
        state: NoticeLifecycleState = .active,
        density: NoticeSurfaceDensity = .popover,
        onOpen: (() -> Void)? = nil,
        onAction: @escaping (NoticeAction, UserNotice) -> Void
    ) {
        self.notice = notice
        self.state = state
        self.density = density
        self.onOpen = onOpen
        self.onAction = onAction
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: notice.iconName).foregroundStyle(notice.accent)
                Text(notice.title).font(.system(size: 13, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if let pill = state.pillLabel { StatePill(text: pill) }
                Spacer(minLength: 8)
                NoticeDismissButton(notice: notice, onAction: onAction)
            }
            Text(notice.message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            NoticeActionButtons(notice: notice, density: density, onAction: onAction)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(state == .active ? 1.0 : 0.6)   // snoozed/closed read as past-tense
        // A body tap opens the popover focused on this notice WITHOUT changing its state (the
        // buttons + ✕ consume their own hits first). nil onOpen makes the body inert.
        .contentShape(Rectangle())
        .onTapGesture { onOpen?() }
    }
}

/// The lifecycle pill chrome (Snoozed/Closed). A plain rounded capsule; no content.
private struct StatePill: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Capsule().fill(Color.primary.opacity(0.1)))
    }
}

/// The slim panel form, sitting above the row list (same slot shape as MaskedRecordingBanner). A
/// title opens the full notice.
struct NoticeBanner: View {
    let notice: UserNotice
    var density: NoticeSurfaceDensity = .compact
    var onOpen: (() -> Void)? = nil
    let onAction: (NoticeAction, UserNotice) -> Void
    @State private var showCard = false

    static func openDetails(isPresented: inout Bool, onOpen: (() -> Void)?) {
        guard !isPresented else { return }
        isPresented = true
        onOpen?()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    Self.openDetails(isPresented: &showCard, onOpen: onOpen)
                } label: {
                    Label(notice.title, systemImage: notice.iconName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(notice.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain)
                .help(notice.message)
                .popover(isPresented: $showCard, arrowEdge: .top) {
                    UserNoticeView(notice: notice, onAction: onAction)
                        .frame(width: 320)
                }
                Spacer(minLength: 8)
                NoticeDismissButton(notice: notice, onAction: onAction)
            }
            NoticeActionButtons(notice: notice, density: density, onAction: onAction)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(notice.accent.opacity(0.08))
    }
}
#endif
