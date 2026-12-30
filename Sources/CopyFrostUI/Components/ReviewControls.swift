// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI

/// The gallery's action and small-control metrics are shared by History, Settings and review sheets.
struct ReviewButtonStyle: ButtonStyle {
    struct Metrics {
        let height: CGFloat
        let fontSize: CGFloat
        let padding: CGFloat
        let radius: CGFloat
    }

    let primary: Bool
    let metrics: Metrics
    let rowHeight: CGFloat?
    let width: CGFloat?
    let minWidth: CGFloat?
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.paperNestPalette) private var palette

    init(primary: Bool = false, compact: Bool = false, rowHeight: CGFloat? = nil, width: CGFloat? = nil,
         minWidth: CGFloat? = nil) {
        self.rowHeight = rowHeight
        self.width = width
        self.minWidth = minWidth
        self.primary = primary
        metrics = compact ? Metrics(height: 23, fontSize: 11.5, padding: 8, radius: 5)
            : Metrics(height: 28, fontSize: 12.5, padding: 11, radius: 6)
    }

    init(_ metrics: Metrics, primary: Bool = false, minWidth: CGFloat? = nil) {
        self.metrics = metrics
        self.primary = primary
        self.minWidth = minWidth
        rowHeight = nil
        width = nil
    }

    /// For a label that fills the whole button and brings its own padding.
    static func filled(minWidth: CGFloat) -> ReviewButtonStyle {
        ReviewButtonStyle(Metrics(height: 28, fontSize: 12.5, padding: 0, radius: 6), minWidth: minWidth)
    }

    /// The small button of an alert card.
    static func notice(primary: Bool = false) -> ReviewButtonStyle {
        ReviewButtonStyle(Metrics(height: 25, fontSize: 11.5, padding: 10, radius: 5), primary: primary)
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
        let shape = RoundedRectangle(cornerRadius: metrics.radius, style: .continuous)
        let height = rowHeight ?? metrics.height
        let label = configuration.label
            .font(.system(size: metrics.fontSize, weight: .medium))
            .foregroundStyle(primary ? Color.white : palette.text)
            .lineLimit(1)
        return Group {
            if let width {
                DesignWidth(width, padding: metrics.padding) { label }.frame(height: height)
            } else {
                label.padding(.horizontal, metrics.padding)
            }
        }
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

/// Holds the width that the design gives a control, and lets it grow with a translation that needs more.
struct DesignWidth: Layout {
    let width: CGFloat
    let padding: CGFloat
    /// The room that the label keeps on each side before the control grows.
    let margin: CGFloat

    init(_ width: CGFloat, padding: CGFloat = 11, margin: CGFloat? = nil) {
        self.width = width
        self.padding = padding
        self.margin = margin ?? padding - 3
    }

    func fitting(_ label: CGFloat) -> CGFloat {
        label + 2 * margin <= width ? width : ceil(label) + 2 * padding
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let label = subviews.map { $0.sizeThatFits(.unspecified) }.max { $0.width < $1.width } ?? .zero
        // A row without room for the whole label cuts it, as it does with any other button.
        return CGSize(width: min(fitting(label.width), max(width, proposal.width ?? .infinity)), height: label.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for label in subviews {
            label.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                        proposal: ProposedViewSize(width: max(0, bounds.width - 6), height: bounds.height))
        }
    }
}

/// Two parts at the ends of a line, or one under the other when a translation is too long for that.
/// `ViewThatFits` would hold two copies of each control, and the focused one could go away while the line wraps.
struct SplitRow: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 9

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let parts = filled(subviews)
        let line = lineWidth(parts)
        let width = proposal.width.map { $0.isFinite ? $0 : line } ?? line
        let heights = parts.map(\.height)
        let wrapped = heights.reduce(0, +) + lineSpacing * CGFloat(max(0, parts.count - 1))
        return CGSize(width: width, height: line > width ? wrapped : heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let first = subviews.first, let last = subviews.last else { return }
        let whole = ProposedViewSize(width: bounds.width, height: nil)
        let wraps = lineWidth(filled(subviews)) > bounds.width
        first.place(at: CGPoint(x: bounds.minX, y: wraps ? bounds.minY : bounds.midY),
                    anchor: wraps ? .topLeading : .leading, proposal: wraps ? whole : .unspecified)
        guard subviews.count > 1 else { return }
        last.place(at: CGPoint(x: bounds.maxX, y: wraps ? bounds.maxY : bounds.midY),
                   anchor: wraps ? .bottomTrailing : .trailing, proposal: wraps ? whole : .unspecified)
    }

    /// An empty part takes no gap and no line.
    private func filled(_ subviews: Subviews) -> [CGSize] {
        subviews.map { $0.sizeThatFits(.unspecified) }.filter { $0.width > 0 }
    }

    private func lineWidth(_ parts: [CGSize]) -> CGFloat {
        parts.map(\.width).reduce(0, +) + spacing * CGFloat(max(0, parts.count - 1))
    }
}

/// A flat secondary tool. The hit target includes the padding even when the icon is small.
struct ReviewIconStyle: ButtonStyle {
    let size: CGFloat
    let height: CGFloat
    /// False for a button that is only held back while its own popover is open.
    let dims: Bool
    @Environment(\.isEnabled) private var enabled

    init(size: CGFloat = 26, height: CGFloat? = nil, dims: Bool = true) {
        self.size = size
        self.height = height ?? size
        self.dims = dims
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size < 23 ? 12 : 14, weight: .regular))
            .frame(width: size, height: height)
            .contentShape(Rectangle())
            .modifier(ReviewFeedback(pressed: configuration.isPressed, icon: true))
            .opacity(enabled || !dims ? 1 : 0.33)
    }
}

private struct ReviewFeedback: ViewModifier {
    let pressed: Bool
    let icon: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.paperNestPalette) private var palette

    func body(content: Content) -> some View {
        let active = enabled && hovering
        return content
            .foregroundStyle(active || pressed ? palette.text : palette.dim)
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
