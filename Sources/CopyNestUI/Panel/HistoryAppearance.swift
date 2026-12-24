// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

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
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11)
        content.background {
            shape.fill(fill)
                .overlay { shape.strokeBorder(contrast == .increased ? Color.primary : edge) }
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
            .foregroundStyle(tone == .info ? palette.link : NoticeTone.warning(scheme))
            .accessibilityHidden(true)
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
        reminder == .skipped ? "Your earlier choices are ready to review." : "Choose your filters and layout."
    }

    /// Includes the gap between each notice and the next strip element.
    var stripHeight: CGFloat {
        (full ? Self.height + Self.spacing : 0) + (setup ? Self.height + Self.spacing : 0)
    }
}

struct HistoryPanelNotices: View {
    enum Action { case cleanup, setup, later, dismiss }

    @ObservedObject var viewModel: HistoryPanelViewModel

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
            VStack(spacing: HistoryNoticeLayout.spacing) {
                if layout.setup {
                    HStack(spacing: 9) {
                        NoticeIcon(tone: .info)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Finish setting up CopyFrost")
                                .font(.system(size: 12, weight: .semibold))
                                .lineLimit(1).minimumScaleFactor(0.8)
                            Text(setupDetail)
                                .font(.system(size: 11.5)).lineLimit(2).minimumScaleFactor(0.9)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Button("Continue setup") { perform(.setup) }
                            .buttonStyle(ReviewButtonStyle(primary: true, compact: true))
                            .fixedSize()
                            .disabled(!enabled(.setup))
                            .accessibilityIdentifier("history.setup")
                        Button("Later") { perform(.later) }
                            .buttonStyle(.link)
                            .fixedSize()
                            .disabled(!enabled(.later))
                            .accessibilityIdentifier("history.setupLater")
                        if canDismiss {
                            Button { perform(.dismiss) } label: {
                                Image(systemName: "xmark").frame(width: 16, height: 16).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!enabled(.dismiss))
                            .help("Dismiss setup reminder")
                            .accessibilityLabel("Dismiss setup reminder")
                            .accessibilityIdentifier("history.setupDismiss")
                        }
                    }
                    .padding(.horizontal, 9)
                    .frame(height: HistoryNoticeLayout.height)
                    .modifier(NoticeCallout(tone: .info))
                }
                if layout.full {
                    HStack(spacing: 9) {
                        HStack(alignment: .top, spacing: 9) {
                            NoticeIcon(tone: .caution)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Not enough storage").font(.system(size: 12, weight: .semibold))
                                Text("Free up space to resume saving clipboard history.")
                                    .font(.system(size: 11.5)).lineLimit(2).foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                        Button("Clean Up History…") { perform(.cleanup) }
                            .buttonStyle(ReviewButtonStyle(compact: true))
                            .fixedSize()
                            .disabled(!enabled(.cleanup))
                            .accessibilityIdentifier("history.cleanup")
                    }
                    .padding(.horizontal, 9)
                    .frame(height: HistoryNoticeLayout.height)
                    .modifier(NoticeCallout(tone: .caution))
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
                Text("T").font(.system(size: max(11, size * 0.53), design: .serif))
            } else {
                Image(systemName: type.iconName)
            }
        }
            .font(.system(size: max(10, size * 0.49), weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background {
                shape.fill(type.indicatorColor)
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

    var body: some View {
        HStack(spacing: tight ? 3 : 5) {
            Text(verbatim: binding)
                .font(.system(size: tight ? 10.5 : 10, weight: .medium))
                .monospacedDigit()
                .padding(.horizontal, tight ? 3 : 4)
                .frame(minHeight: 17)
                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                .foregroundStyle(Color.secondary)
                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(.secondary.opacity(0.28)) }
            if let action {
                Text(verbatim: action).font(.system(size: 11))
                    .foregroundStyle(actionHighlighted ? Color.accentColor : Color.secondary)
            }
        }
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(.secondary)
    }
}

struct HistoryFooterLink: View {
    let title: String
    var binding: String?
    var showsTitle = false
    var helpTitle: String?
    let action: () -> Void
    @State private var hovered = false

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
                            Text(verbatim: title).foregroundStyle(hovered ? Color.accentColor : Color.secondary)
                        }
                    }
                    .fixedSize()
                } else {
                    Text(verbatim: title).foregroundStyle(hovered ? Color.accentColor : Color.secondary)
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
            ShortcutHint(binding: binding, action: "Peek", actionHighlighted: hovered)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(expanded ? "Collapse" : "Peek")
        .accessibilityLabel("Peek")
        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
        .accessibilityHint(expanded ? "Escape also closes the preview" : "Shows a preview of the selected item")
    }
}
#endif
