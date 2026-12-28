// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyFrostCore

/// The options on the left, the sample on the right. The sample never grows past its design width.
struct SetupColumns<Options: View, Preview: View>: View {
    static var gap: CGFloat { 25 }
    static var sampleWidth: CGFloat { 440 }
    @ViewBuilder let options: Options
    @ViewBuilder let preview: Preview

    var body: some View {
        GeometryReader { area in
            let width = max(0, area.size.width - Self.gap)
            let sample = min(Self.sampleWidth, width * 0.54)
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

/// A symbol at the size it has in the design, where every icon is drawn in a square box.
/// System symbols fill their font size in different ways, so each is fitted to the box instead.
struct GuideGlyph: View {
    private let icon: TransformIcon
    private let side: CGFloat

    /// The part of the box a symbol covers in the design, where it isn't the usual one.
    nonisolated private static let coverage: [String: CGFloat] = [
        "sparkle": 0.6, "return": 0.62, "list.bullet": 0.68, "pencil": 0.7, "play.fill": 0.72,
        "slider.horizontal.3": 0.78, "info.circle": 0.78, "square.stack.3d.up": 0.93
    ]

    private init(icon: TransformIcon, side: CGFloat) {
        self.icon = icon
        self.side = side
    }

    init(_ symbol: String, side: CGFloat = 14) {
        let icon: TransformIcon = switch symbol {
        case "doc", "doc.text": .document
        case "paintpalette": .palette
        case "chevron.left.forwardslash.chevron.right": .code
        case "link": .link
        case "terminal": .terminal
        default: TransformIcon(librarySymbol: symbol) ?? .symbol(symbol)
        }
        self.init(icon: icon, side: side)
    }

    init(_ item: SetupChoice, in library: SetupLibrary, side: CGFloat = 14) {
        if let builtin = LibraryGlyph.builtin(item, in: library) {
            self.init(icon: TransformIcon(builtin), side: side)
        } else {
            self.init(item.symbol, side: side)
        }
    }

    var body: some View {
        if case .symbol(let name) = icon {
            let size = side * (Self.coverage[name] ?? 0.86)
            Image(systemName: name).resizable().scaledToFit().frame(width: size, height: size)
                .frame(width: side, height: side).accessibilityHidden(true)
        } else {
            icon.sized(side)
        }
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
        GuideGlyph(symbol, side: side * 0.607)
            .foregroundStyle(.white).fontWeight(.medium)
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
    var identifier = "setup.activity."
    var group = String(localized: "Activities")
    /// Colors by choice ID. The others keep their activity color.
    var colors: [String: Color] = [:]
    let choose: (String) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
            ForEach(choices) { choice in
                let active = selected.contains(choice.id)
                Button { choose(choice.id) } label: {
                    VStack(spacing: 7) {
                        SetupTileIcon(activity: choice.id, symbol: choice.symbol, color: colors[choice.id])
                        Text(choice.name).font(.system(size: 12, weight: .medium))
                            .lineLimit(2).multilineTextAlignment(.center).padding(.horizontal, 4)
                    }
                    .frame(maxWidth: .infinity, minHeight: height)
                    .overlay(alignment: .topTrailing) {
                        if active {
                            Image(systemName: "checkmark.circle.fill").resizable()
                                .foregroundStyle(.white, Color.accentColor)
                                .frame(width: 15, height: 15).padding(7)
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
                GuideGlyph(choice.symbol, side: 17).foregroundStyle(palette.link)
                VStack(alignment: .leading, spacing: 4) {
                    Text(choice.name).font(.system(size: 13, weight: .semibold))
                    Text(choice.description).font(.system(size: 11.5)).foregroundStyle(palette.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
                radio(active)
            }
            .multilineTextAlignment(.leading)
            .padding(9)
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
        case .side: String(localized: "Drag the divider to adjust the preview.")
        case .peek: String(localized: "Click or press ↑ ↓ to expand a row. \(peek) opens or closes it.")
        case .strip: String(localized: "Use the arrow keys to select. \(peek) opens or closes the preview.")
        case .list: String(localized: "Use ↑ ↓ to select. \(peek) opens or closes the preview.")
        }
        return [keys, clickHint(canPaste: canPaste)].asSentences
    }

    private func clickHint(canPaste: Bool) -> String {
        let strip = layout == .strip
        let pastes = settings.pastes(allowed: canPaste)
        let outcome = pastes ? String(localized: "Return pastes into the last app.") : String(localized: "Return copies for ⌘V.")
        if strip && settings.stripAutomaticPeek {
            return [String(localized: "Click or use arrow keys to preview."), outcome].asSentences
        }
        guard pasteOnClick else { return [String(localized: "Click to select."), outcome].asSentences }
        return pastes ? String(localized: "Click or press Return to paste into the last app. Arrows only select.")
            : String(localized: "Click or press Return to copy for ⌘V. Arrows only select.")
    }
}
#endif
