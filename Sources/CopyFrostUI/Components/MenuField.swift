// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI

/// The form popup of the design: a flat field with a plain chevron instead of the system's accent arrows.
/// It fills the width it is given and is as wide as its longest choice when the width is left open.
/// The menu itself is the system's.
struct MenuField<Content: View>: View {
    let title: String
    let value: String
    /// Shown when `value` doesn't fit.
    var short: String? = nil
    /// The names the field keeps room for.
    var reserved: [String] = []
    var height: CGFloat = 28
    var fontSize: CGFloat = 12
    /// Use `\.plate` inside a card, so the field stands out from its fill.
    var fill: KeyPath<PaperNestPalette, Color> = \.panel
    @ViewBuilder let content: () -> Content

    var body: some View {
        Menu(content: content) {
            HStack(spacing: 0) {
                ZStack(alignment: .leading) {
                    ForEach(reserved, id: \.self) { Text(verbatim: $0).hidden() }
                    if let short {
                        ViewThatFits(in: .horizontal) {
                            Text(verbatim: value).fixedSize()
                            Text(verbatim: short)
                        }
                    } else {
                        Text(verbatim: value)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.down").font(.system(size: 9.5, weight: .bold))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
        }
        .menuStyle(.button).menuIndicator(.hidden)
        .buttonStyle(MenuFieldStyle(height: height, fontSize: fontSize, fill: fill))
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}

extension MenuField {
    /// A single choice from a list. The menu marks the current one.
    init<Value: Hashable>(_ title: String, selection: Binding<Value>, choices: [(value: Value, name: String)],
                          height: CGFloat = 28, fontSize: CGFloat = 12,
                          fill: KeyPath<PaperNestPalette, Color> = \.panel)
        where Content == MenuFieldChoices<Value> {
        self.init(title: title, value: choices.first { $0.value == selection.wrappedValue }?.name ?? "",
                  reserved: choices.map(\.name), height: height, fontSize: fontSize, fill: fill) {
            MenuFieldChoices(selection: selection, choices: choices)
        }
    }
}

struct MenuFieldChoices<Value: Hashable>: View {
    @Binding var selection: Value
    let choices: [(value: Value, name: String)]

    var body: some View {
        ForEach(choices, id: \.value) { choice in
            Toggle(choice.name, isOn: Binding(get: { selection == choice.value }, set: { _ in selection = choice.value }))
        }
    }
}

private struct MenuFieldStyle: ButtonStyle {
    let height: CGFloat
    let fontSize: CGFloat
    let fill: KeyPath<PaperNestPalette, Color>
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7)
        configuration.label
            .font(.system(size: fontSize)).foregroundStyle(.primary)
            .padding(.leading, 13).padding(.trailing, 8)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .background {
                shape.fill(palette[keyPath: fill])
                    .shadow(color: .black.opacity(scheme == .dark ? 0.33 : 0.12), radius: 1, y: scheme == .dark ? 1 : 0.5)
            }
            .overlay { shape.strokeBorder(palette.edge).allowsHitTesting(false) }
            .contentShape(Rectangle())
            .brightness(configuration.isPressed ? 0.04 : 0)
            .opacity(enabled ? 1 : 0.49)
    }
}
#endif
