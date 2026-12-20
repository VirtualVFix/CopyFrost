// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later


#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

/// Reuse the same panel, keycap and category treatment across the menu, History and the strip.
struct HistorySurface: View {
    var strip = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var colors: [Color] {
        if strip {
            return scheme == .dark
                ? [Color(red: 0.14, green: 0.13, blue: 0.17), Color(red: 0.11, green: 0.12, blue: 0.15)]
                : [Color(red: 0.93, green: 0.93, blue: 0.97), Color(red: 0.90, green: 0.94, blue: 0.96)]
        }
        return scheme == .dark
            ? [Color(red: 0.14, green: 0.14, blue: 0.18), Color(red: 0.105, green: 0.115, blue: 0.14)]
            : [Color(red: 0.94, green: 0.95, blue: 0.98), Color(red: 0.98, green: 0.98, blue: 0.99)]
    }

    var body: some View {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            .opacity(reduceTransparency ? 1 : 0.93)
            .background(.regularMaterial)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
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

    var body: some View {
        HStack(spacing: 5) {
            Text(verbatim: binding)
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .padding(.horizontal, 4)
                .frame(minHeight: 17)
                .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(.secondary.opacity(0.28)) }
            if let action { Text(verbatim: action).font(.system(size: 11)) }
        }
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(.secondary)
    }
}
#endif
