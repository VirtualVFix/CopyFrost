// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

struct HistorySurface: View {
    @Environment(\.paperNestPalette) private var palette

    // Both layouts and the status menu use the same material.
    init(strip _: Bool = false) {}

    var body: some View {
        palette.glass
            .background {
                if palette.usesMaterial { Rectangle().fill(.regularMaterial) }
            }
            .overlay { palette.desktopShade }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct HistoryNoticeLayout {
    static let fullHeight: CGFloat = 44
    static let setupHeight: CGFloat = 32
    static let spacing: CGFloat = 8
    let full: Bool
    let setup: Bool

    @MainActor init(_ model: HistoryPanelViewModel) {
        let visible = !model.isLocked && !model.isPanelHidden
        full = visible && model.historyFull
        setup = visible && !model.isMaskedForRecording && model.showSetupReminder
    }

    /// Includes the gap between each notice and the next strip element.
    var stripHeight: CGFloat {
        (full ? Self.fullHeight + Self.spacing : 0) + (setup ? Self.setupHeight + Self.spacing : 0)
    }
}

struct HistoryPanelNotices: View {
    enum Action { case cleanup, setup, later }

    @ObservedObject var viewModel: HistoryPanelViewModel
    @Environment(\.colorSchemeContrast) private var contrast

    var layout: HistoryNoticeLayout { HistoryNoticeLayout(viewModel) }

    func enabled(_ action: Action) -> Bool {
        guard !viewModel.isMaskedForRecording, !viewModel.isAuthenticating else { return false }
        switch action {
        case .cleanup: return layout.full && viewModel.onOpenCleanup != nil
        case .setup: return layout.setup && viewModel.onOpenSetup != nil
        case .later: return layout.setup && viewModel.onDeferSetup != nil
        }
    }

    func perform(_ action: Action) {
        guard enabled(action) else { return }
        switch action {
        case .cleanup: viewModel.onOpenCleanup?()
        case .setup: viewModel.onOpenSetup?()
        case .later: viewModel.onDeferSetup?()
        }
    }

    var body: some View {
        if layout.full || layout.setup {
            VStack(spacing: HistoryNoticeLayout.spacing) {
                if layout.full {
                    HStack(spacing: 7) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("History is full").font(.system(size: 12, weight: .semibold))
                            Text("New copies are paused").font(.system(size: 11))
                        }
                        Spacer(minLength: 0)
                        Button("Clean Up History…") { perform(.cleanup) }
                            .buttonStyle(ReviewButtonStyle(compact: true))
                            .fixedSize()
                            .disabled(!enabled(.cleanup))
                            .accessibilityIdentifier("history.cleanup")
                    }
                    .padding(.horizontal, 8)
                    .frame(height: HistoryNoticeLayout.fullHeight)
                    .background { noticeBackground(.orange) }
                }
                if layout.setup {
                    HStack(spacing: 8) {
                        Button { perform(.setup) } label: {
                            Label("Finish setup", systemImage: "sparkles")
                        }
                        .buttonStyle(.link)
                        .disabled(!enabled(.setup))
                        .accessibilityIdentifier("history.setup")
                        Spacer(minLength: 0)
                        Button("Later") { perform(.later) }
                            .buttonStyle(ReviewButtonStyle(compact: true))
                            .disabled(!enabled(.later))
                            .accessibilityIdentifier("history.setupLater")
                    }
                    .padding(.horizontal, 8)
                    .frame(height: HistoryNoticeLayout.setupHeight)
                    .background { noticeBackground(.accentColor) }
                }
            }
        }
    }

    private func noticeBackground(_ tint: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7)
        return shape.fill(tint.opacity(0.10))
            .overlay { shape.strokeBorder(contrast == .increased ? Color.primary : tint.opacity(0.3)) }
            .allowsHitTesting(false)
    }
}

struct ClipCategoryChip: View {
    let type: PrimaryType
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: max(4, size * 0.22), style: .continuous)
        let tint = type.indicatorColor == .secondary ? Color.gray : type.indicatorColor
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
            .background(tint.gradient, in: shape)
            .overlay { shape.strokeBorder(.white.opacity(0.13)) }
            .accessibilityHidden(true)
    }
}

struct ShortcutHint: View {
    let binding: String
    var action: String? = nil
    var highlighted = false

    var body: some View {
        HStack(spacing: 5) {
            Text(verbatim: binding)
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .padding(.horizontal, 4)
                .frame(minHeight: 17)
                .background((highlighted ? Color.accentColor : Color.secondary).opacity(highlighted ? 0.22 : 0.08),
                            in: RoundedRectangle(cornerRadius: 4))
                .foregroundStyle(highlighted ? Color.accentColor : Color.secondary)
                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(.secondary.opacity(0.28)) }
            if let action { Text(verbatim: action).font(.system(size: 11)) }
        }
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(.secondary)
    }
}

struct PeekShortcut: View {
    let binding: String
    let expanded: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ShortcutHint(binding: binding, action: "Peek", highlighted: expanded)
        }
        .buttonStyle(.plain)
        .help(expanded ? "Collapse" : "Peek")
        .accessibilityLabel("Peek")
        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
        .accessibilityHint(expanded ? "Escape also closes the preview" : "Shows a preview of the selected item")
    }
}
#endif
