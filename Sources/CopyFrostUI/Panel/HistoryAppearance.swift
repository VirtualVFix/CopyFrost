// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

struct HistorySurface: View {
    // Both layouts and the status menu use the same material.
    init(strip _: Bool = false) {}

    var body: some View { CopyFrostSurface() }
}

enum NoticeTone {
    case info, caution

    static func warning(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(.sRGB, red: 1, green: 177/255, blue: 58/255)
            : Color(.sRGB, red: 148/255, green: 96/255, blue: 9/255)
    }
}

/// The outlined box of every notice in the menu, History and the Quick strip.
struct NoticeCallout: ViewModifier {
    let tone: NoticeTone
    /// The menu's recording notice is fainter and has a smaller radius.
    var quiet = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: quiet ? 7 : 11)
        content.background {
            shape.fill(quiet ? Color(.sRGB, red: 235/255, green: 158/255, blue: 21/255, opacity: 0.063) : fill)
                .overlay {
                    shape.strokeBorder(contrast == .increased ? Color.primary : quiet
                                       ? Color(.sRGB, red: 230/255, green: 163/255, blue: 43/255, opacity: 0.15) : edge)
                }
                .allowsHitTesting(false)
        }
    }

    private var blue: Color { Color(.sRGB, red: 0, green: 122/255, blue: 1) }

    private var fill: Color {
        switch tone {
        case .info: blue.opacity(scheme == .dark ? 0.208 : 0.086)
        case .caution: Color(.sRGB, red: 232/255, green: 162/255, blue: 37/255, opacity: 0.082)
        }
    }

    private var edge: Color {
        switch tone {
        case .info: blue.opacity(0.2)
        case .caution: Color(.sRGB, red: 223/255, green: 150/255, blue: 31/255, opacity: 0.26)
        }
    }
}

struct NoticeIcon: View {
    let tone: NoticeTone
    var symbol: String?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        Image(systemName: symbol ?? (tone == .info ? "sparkle" : "exclamationmark.triangle"))
            .font(.system(size: symbol == nil && tone == .info ? 9.5 : 12))
            .foregroundStyle(tone == .info ? palette.link : NoticeTone.warning(scheme))
            .frame(width: 16, height: 16)
            .accessibilityHidden(true)
    }
}

/// The alert card of the status menu and History: icon, text, then its actions.
struct NoticeCard<Message: View, Actions: View>: View {
    let tone: NoticeTone
    var symbol: String? = nil
    /// The menu's cards are tighter than History's.
    var compact = false
    var quiet = false
    var topIcon = false
    var height: CGFloat? = nil
    @ViewBuilder let message: Message
    @ViewBuilder let actions: Actions

    var body: some View {
        let inset: CGFloat = compact ? 9 : 12
        Group {
            if compact {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: gap) { text; actions }
                    // Long labels would squeeze the text into a column of single words.
                    VStack(alignment: .trailing, spacing: 8) {
                        text
                        HStack(spacing: gap) { actions }
                    }
                }
            } else {
                HStack(spacing: gap) { text; actions }
            }
        }
        .padding(.horizontal, inset)
        .padding(.vertical, height == nil ? inset : 0)
        .frame(height: height)
        .frame(minHeight: compact ? nil : HistoryNoticeLayout.height)
        .modifier(NoticeCallout(tone: tone, quiet: quiet))
    }

    private var gap: CGFloat { quiet ? 8 : compact ? 7 : 9 }

    private var text: some View {
        HStack(alignment: topIcon ? .top : .center, spacing: gap) {
            NoticeIcon(tone: tone, symbol: symbol)
            message.frame(idealWidth: compact ? 138 : nil, maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct NoticeLinkStyle: ButtonStyle {
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(palette.link)
            .contentShape(Rectangle())
            .opacity(enabled ? configuration.isPressed ? 0.7 : 1 : 0.49)
    }
}

struct NoticeCloseButton: View {
    let side: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 10, weight: .medium))
                .frame(width: side, height: side).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Dismiss setup reminder")
        .accessibilityLabel("Dismiss setup reminder")
    }
}

/// The title over the detail of an alert card.
struct NoticeText<Title: View, Detail: View>: View {
    var quiet = false
    @ViewBuilder let title: Title
    @ViewBuilder let detail: Detail
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: quiet ? 1 : 3) {
            title.font(.system(size: 12, weight: .semibold)).lineSpacing(1).padding(.vertical, 0.5)
            detail.font(.system(size: quiet ? 11 : 11.5)).lineSpacing(2).padding(.vertical, 1)
                .foregroundStyle(palette.dim)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct HistoryNoticeLayout {
    static let height: CGFloat = 59
    static let spacing: CGFloat = 8
    let full: Bool
    let setup: Bool

    @MainActor init(_ model: HistoryPanelViewModel) {
        let visible = !model.isLocked && !model.isPanelHidden
        full = visible && model.historyFull
        setup = visible && !model.isMaskedForRecording && model.showSetupReminder
    }

    /// A setup that is still ahead has no earlier choices to name.
    static func setupDetail(for reminder: SetupReminder) -> String {
        reminder == .skipped ? String(localized: "Your earlier choices are ready to review.")
            : String(localized: "Choose your filters and layout.")
    }

    /// Includes the gap between each notice and the next strip element.
    var stripHeight: CGFloat {
        let notice = Self.height + StripLayout.sectionGap
        return (full ? notice : 0) + (setup ? notice : 0)
    }
}

struct HistoryPanelNotices: View {
    enum Action { case cleanup, setup, later, dismiss }

    @ObservedObject var viewModel: HistoryPanelViewModel
    var spacing = HistoryNoticeLayout.spacing

    var layout: HistoryNoticeLayout { HistoryNoticeLayout(viewModel) }

    var setupDetail: String {
        let skipped = viewModel.settings.setupState == .skipped && !viewModel.awaitingSetup
        return HistoryNoticeLayout.setupDetail(for: skipped ? .skipped : .unfinished)
    }

    func enabled(_ action: Action) -> Bool {
        guard !viewModel.isMaskedForRecording, !viewModel.isAuthenticating else { return false }
        switch action {
        case .cleanup: return layout.full && viewModel.onOpenCleanup != nil
        case .setup: return layout.setup && viewModel.onOpenSetup != nil
        case .later: return layout.setup && viewModel.onDeferSetup != nil
        case .dismiss: return canDismiss
        }
    }

    /// Dismiss stores setup as finished. An unfinished first setup must not offer that,
    /// because finishing is what starts saving.
    var canDismiss: Bool {
        layout.setup && viewModel.settings.setupState == .skipped && !viewModel.awaitingSetup
    }

    func perform(_ action: Action) {
        guard enabled(action) else { return }
        switch action {
        case .cleanup: viewModel.onOpenCleanup?()
        case .setup: viewModel.onOpenSetup?()
        case .later: viewModel.onDeferSetup?()
        case .dismiss:
            var settings = viewModel.settings
            settings.setupState = .finished
            viewModel.setSettings(settings)
            viewModel.showSetupReminder = false
        }
    }

    var body: some View {
        if layout.full || layout.setup {
            VStack(spacing: spacing) {
                if layout.setup {
                    NoticeCard(tone: .info, height: HistoryNoticeLayout.height) {
                        NoticeText {
                            Text("Finish setting up CopyFrost").lineLimit(1).minimumScaleFactor(0.8)
                        } detail: {
                            Text(setupDetail).lineLimit(2).minimumScaleFactor(0.9)
                        }
                    } actions: {
                        Button("Continue setup") { perform(.setup) }
                            .buttonStyle(ReviewButtonStyle.notice(primary: true))
                            .fixedSize()
                            .disabled(!enabled(.setup))
                            .accessibilityIdentifier("history.setup")
                        Button("Later") { perform(.later) }
                            .buttonStyle(NoticeLinkStyle())
                            .disabled(!enabled(.later))
                            .accessibilityIdentifier("history.setupLater")
                        if canDismiss {
                            NoticeCloseButton(side: 26) { perform(.dismiss) }
                                .disabled(!enabled(.dismiss))
                                .accessibilityIdentifier("history.setupDismiss")
                        }
                    }
                }
                if layout.full {
                    NoticeCard(tone: .caution, topIcon: true, height: HistoryNoticeLayout.height) {
                        NoticeText {
                            Text("Not enough storage")
                        } detail: {
                            Text("Free up space to resume saving clipboard history.").lineLimit(2)
                        }
                    } actions: {
                        Button("Clean Up History…") { perform(.cleanup) }
                            .buttonStyle(ReviewButtonStyle.notice())
                            .fixedSize()
                            .disabled(!enabled(.cleanup))
                            .accessibilityIdentifier("history.cleanup")
                    }
                }
            }
        }
    }
}

struct ClipCategoryChip: View {
    let type: PrimaryType
    let size: CGFloat
    /// The copied color. Only an open color record passes it.
    var swatch: Color? = nil
    /// The record's content is still hidden, so its lock tile stays the duller red until Reveal.
    var hidden = false
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        if let swatch {
            // The edge keeps a white or window-colored swatch visible.
            Circle().fill(swatch)
                .overlay { Circle().strokeBorder(palette.edge) }
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            tile
        }
    }

    @ViewBuilder private var tile: some View {
        let shape = RoundedRectangle(cornerRadius: max(4, size * 0.22), style: .continuous)
        Group {
            if type == .text {
                Text("T").font(.system(size: max(11, size * 0.53), weight: .light, design: .serif))
            } else if type == .code {
                // The chevrons are far wider than the other symbols at one size.
                Image(systemName: type.iconName).font(.system(size: max(7, size * 0.33), weight: .medium))
            } else {
                Image(systemName: type.iconName)
            }
        }
            .font(.system(size: max(10, size * 0.49), weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background {
                shape.fill(hidden && type == .credential
                           ? Color(.sRGB, red: 210 / 255, green: 68 / 255, blue: 80 / 255) : type.indicatorColor)
                shape.fill(LinearGradient(colors: [.white.opacity(0.13), .black.opacity(0.03)],
                                          startPoint: .top, endPoint: .bottom))
            }
            .overlay { shape.strokeBorder(.white.opacity(0.13)) }
            .accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    /// History without a side preview is narrow. Its footer fits only with these tighter keys.
    @Entry var tightShortcutHints = false
}

struct ShortcutHint: View {
    let binding: String
    var action: String? = nil
    var actionHighlighted = false
    @Environment(\.tightShortcutHints) private var tight
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        HStack(spacing: tight ? 3 : 4) {
            Text(verbatim: binding)
                .font(.system(size: tight ? 11 : 11.5, weight: .medium))
                .monospacedDigit()
                .padding(.horizontal, tight ? 3 : 4)
                .frame(minHeight: 17)
                .background(palette.subtle, in: RoundedRectangle(cornerRadius: 4))
            if let action {
                Text(verbatim: action).font(.system(size: 11))
                    .foregroundStyle(actionHighlighted ? Color.accentColor : palette.dim)
            }
        }
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(palette.dim)
    }
}

struct HistoryFooterLink: View {
    let title: String
    var binding: String?
    var showsTitle = false
    var helpTitle: String?
    let action: () -> Void
    @State private var hovered = false
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        Button(action: action) {
            Group {
                if let binding {
                    HStack(spacing: 5) {
                        ShortcutHint(binding: binding)
                            .overlay {
                                if hovered && (!showsTitle || helpTitle != nil) {
                                    RoundedRectangle(cornerRadius: 4).strokeBorder(Color.accentColor)
                                }
                            }
                        if showsTitle {
                            Text(verbatim: title).foregroundStyle(hovered ? Color.accentColor : palette.dim)
                        }
                    }
                    .fixedSize()
                } else {
                    Text(verbatim: title).foregroundStyle(hovered ? Color.accentColor : palette.dim)
                }
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(PreviewControlFocus(activate: action))
        .onHover { hovered = $0 }
        .help(helpTitle ?? title)
        .accessibilityLabel(title)
        .accessibilityValue(binding ?? "")
    }
}

struct PeekShortcut: View {
    let binding: String
    let expanded: Bool
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            ShortcutHint(binding: binding, action: String(localized: "Peek"), actionHighlighted: hovered)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(expanded ? String(localized: "Collapse") : String(localized: "Peek"))
        .accessibilityLabel("Peek")
        .accessibilityValue(expanded ? String(localized: "Expanded") : String(localized: "Collapsed"))
        .accessibilityHint(expanded ? String(localized: "Escape also closes the preview")
            : String(localized: "Shows a preview of the selected item"))
    }
}
#endif
