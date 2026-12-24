// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI

/// The gallery's action and small-control metrics are shared by History, Settings and review sheets.
struct ReviewButtonStyle: ButtonStyle {
    let primary: Bool
    let compact: Bool
    let rowHeight: CGFloat?
    let width: CGFloat?
    let minWidth: CGFloat?
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(primary: Bool = false, compact: Bool = false, rowHeight: CGFloat? = nil, width: CGFloat? = nil,
         minWidth: CGFloat? = nil) {
        self.rowHeight = rowHeight
        self.width = width
        self.minWidth = minWidth
        self.primary = primary
        self.compact = compact
    }

    static func primaryColors(_ scheme: ColorScheme) -> [Color] {
        scheme == .dark
            ? [Color(red: 0.16, green: 0.61, blue: 1), Color(red: 0, green: 0.48, blue: 0.95)]
            : [Color(red: 0.075, green: 0.53, blue: 0.94), Color(red: 0, green: 0.43, blue: 0.855)]
    }

    private func colors(for role: ButtonRole?) -> [Color] {
        if primary && role == .destructive {
            return [Color(red: 0.91, green: 0.29, blue: 0.25), Color(red: 0.82, green: 0.19, blue: 0.16)]
        }
        if primary { return Self.primaryColors(scheme) }
        return scheme == .dark
            ? [.white.opacity(0.155), .white.opacity(0.095)]
            : [.white, Color(red: 0.973, green: 0.973, blue: 0.985)]
    }

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: compact ? 5 : 6, style: .continuous)
        let height = rowHeight ?? (compact ? 23 : 28)
        return configuration.label
            .font(.system(size: compact ? 11.5 : 12.5, weight: .medium))
            .foregroundStyle(primary ? Color.white : Color.primary)
            .lineLimit(1)
            .padding(.horizontal, width == nil ? (compact ? 8 : 11) : 0)
            .frame(width: width, height: width == nil ? nil : height)
            .frame(minWidth: minWidth, minHeight: height)
            .background {
                shape.fill(LinearGradient(colors: colors(for: configuration.role), startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(scheme == .dark ? 0.23 : 0.12), radius: 1, y: 1)
            }
            .overlay {
                shape.strokeBorder((primary || scheme == .dark ? Color.white : Color.black)
                    .opacity(contrast == .increased ? 0.44 : primary ? 0.23 : 0.10), lineWidth: 0.75)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .modifier(ReviewFeedback(pressed: configuration.isPressed, icon: false))
            .opacity(enabled ? 1 : 0.49)
    }
}

/// A flat secondary tool. The hit target includes the padding even when the icon is small.
struct ReviewIconStyle: ButtonStyle {
    let size: CGFloat
    let height: CGFloat
    @Environment(\.isEnabled) private var enabled

    init(size: CGFloat = 26, height: CGFloat? = nil) {
        self.size = size
        self.height = height ?? size
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size < 23 ? 12 : 14, weight: .regular))
            .frame(width: size, height: height)
            .contentShape(Rectangle())
            .modifier(ReviewFeedback(pressed: configuration.isPressed, icon: true))
            .opacity(enabled ? 1 : 0.33)
    }
}

private struct ReviewFeedback: ViewModifier {
    let pressed: Bool
    let icon: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    func body(content: Content) -> some View {
        let active = enabled && hovering
        return content
            .foregroundStyle(active || pressed ? Color.primary : Color.secondary)
            .background {
                if icon && (active || pressed) {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(.primary.opacity(pressed ? 0.15 : 0.08))
                        .allowsHitTesting(false)
                }
            }
            .brightness(icon ? 0 : pressed ? -0.07 : active ? 0.035 : 0)
            .onHover { hovering = $0 }
    }
}
#endif
