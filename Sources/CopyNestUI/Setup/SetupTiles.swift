// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyNestCore

/// The options on the left, the sample on the right. The sample never grows past its design width.
struct SetupColumns<Options: View, Preview: View>: View {
    static var gap: CGFloat { 25 }
    @ViewBuilder let options: Options
    @ViewBuilder let preview: Preview

    var body: some View {
        GeometryReader { area in
            let width = max(0, area.size.width - Self.gap)
            let sample = min(440, width * 0.54)
            HStack(alignment: .top, spacing: Self.gap) {
                options.frame(width: width - sample, height: area.size.height, alignment: .top)
                preview.frame(width: sample, height: area.size.height, alignment: .top)
            }
        }
    }
}

private struct SetupTileSurface: ViewModifier {
    let active: Bool
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        content
            .background(active ? Color.accentColor.opacity(scheme == .dark ? 0.208 : 0.086) : palette.panel, in: shape)
            .overlay(shape.strokeBorder(active ? Color.accentColor : palette.edge, lineWidth: active ? 1.45 : 1))
            .contentShape(Rectangle())
    }
}

struct SetupTileIcon: View {
    let activity: String
    let symbol: String
    var color: Color?
    var side: CGFloat = 28

    nonisolated private static let colors: [String: UInt32] = [
        "code": 0x8d42dc, "ai": 0x2969ef, "docs": 0x3480e2, "writing": 0x008e83, "data": 0x0b9d6f,
        "design": 0xe6517d, "video": 0x6158d7, "audio": 0xd84e71, "media": 0xe07514
    ]

    nonisolated static func color(_ activity: String) -> Color {
        guard let value = colors[activity] else { return .accentColor }
        return Color(.sRGB, red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255,
                     blue: Double(value & 255) / 255)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: side * 2 / 7)
        Image(systemName: symbol)
            .foregroundStyle(.white).font(.system(size: side / 2, weight: .semibold))
            .frame(width: side, height: side)
            .background(LinearGradient(colors: [.white.opacity(0.13), .black.opacity(0.03)], startPoint: .top, endPoint: .bottom),
                        in: shape)
            .background(color ?? Self.color(activity), in: shape)
    }
}

/// The tiles of the first Setup step. What's New uses them for every kind of choice.
struct SetupActivityTiles: View {
    let choices: [SetupChoice]
    let selected: [String]
    var columns = 3
    var height: CGFloat = 77
    /// Many choices take smaller pictures.
    var small = false
    var identifier = "setup.activity."
    var group = "Activities"
    /// Colors by choice ID. The others keep their activity color.
    var colors: [String: Color] = [:]
    let choose: (String) -> Void

    var body: some View {
        let gap: CGFloat = small ? 6 : 8
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap), count: columns), spacing: gap) {
            ForEach(choices) { choice in
                let active = selected.contains(choice.id)
                Button { choose(choice.id) } label: {
                    VStack(spacing: small ? 4 : 7) {
                        SetupTileIcon(activity: choice.id, symbol: choice.symbol, color: colors[choice.id],
                                      side: small ? 21 : 28)
                        Text(choice.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: height)
                    .overlay(alignment: .topTrailing) {
                        if active {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, Color.accentColor)
                                .font(.system(size: 14)).padding(7)
                        }
                    }
                    .modifier(SetupTileSurface(active: active))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(choice.name).accessibilityHint(choice.description)
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier(identifier + choice.id)
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(group)
    }
}

struct SetupLayoutTiles: View {
    let selected: SetupLayout
    let choose: (SetupLayout) -> Void
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        Grid(horizontalSpacing: 7, verticalSpacing: 7) {
            GridRow { tile(.side); tile(.peek) }
            GridRow { tile(.list); tile(.strip) }
        }
    }

    private func tile(_ layout: SetupLayout) -> some View {
        let choice = layout.choice
        let active = layout == selected
        return Button { choose(layout) } label: {
            HStack(spacing: 6) {
                Image(systemName: choice.symbol).font(.system(size: 15)).foregroundStyle(palette.link).frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(choice.name).font(.system(size: 13, weight: .semibold))
                    Text(choice.description).font(.system(size: 11.5)).foregroundStyle(palette.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                radio(active)
            }
            .multilineTextAlignment(.leading)
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 58, maxHeight: .infinity, alignment: .leading)
            .modifier(SetupTileSurface(active: active))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.name).accessibilityHint(choice.description)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("setup.layout." + layout.rawValue)
    }

    private func radio(_ active: Bool) -> some View {
        Circle().fill(active ? Color.accentColor : palette.subtle)
            .overlay {
                if active { Circle().fill(.white).frame(width: 6, height: 6) } else { Circle().strokeBorder(palette.edge) }
            }
            .frame(width: 16, height: 16).accessibilityHidden(true)
    }
}

extension SetupSnapshot {
    /// What the keys and a click do in the chosen layout.
    func layoutHint(canPaste: Bool) -> String {
        let peek = settings.shortcuts[.peek].label
        let keys = switch layout {
        case .side: "Drag the divider to adjust the preview."
        case .peek: "Click or press ↑ ↓ to expand a row. \(peek) opens or closes it."
        case .strip: "Use the arrow keys to select. \(peek) opens or closes the preview."
        case .list: "Use ↑ ↓ to select. \(peek) opens or closes the preview."
        }
        return keys + " " + clickHint(canPaste: canPaste)
    }

    private func clickHint(canPaste: Bool) -> String {
        let strip = layout == .strip
        let pastes = settings.autoPasteEnabled && canPaste
        let outcome = pastes ? "Return pastes into the last app." : "Return copies for ⌘V."
        if strip && settings.stripAutomaticPeek { return "Click or use arrow keys to preview. " + outcome }
        guard pasteOnClick else { return "Click to select. " + outcome }
        return pastes ? "Click or press Return to paste into the last app. Arrows only select."
            : "Click or press Return to copy for ⌘V. Arrows only select."
    }
}
#endif
