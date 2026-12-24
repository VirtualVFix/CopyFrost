// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyNestCore

/// The heading of Setup and of What's New: a picture, the title and a line about the page.
struct GuideHeading<Icon: View, Accessory: View, Extra: View>: View {
    let title: String
    let detail: String
    var titleSize: CGFloat = 23
    var detailSize: CGFloat = 13
    @ViewBuilder let icon: Icon
    /// At the right end of the title line.
    @ViewBuilder let accessory: Accessory
    @ViewBuilder let extra: Extra
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        HStack(spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(title).font(.system(size: titleSize, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    accessory
                }
                Text(detail).font(.system(size: detailSize))
                    .foregroundStyle(palette.dim).fixedSize(horizontal: false, vertical: true)
                extra
            }
        }
    }
}

/// The blue ground behind a sample, with the button in its corner. All of it opens the large view.
private struct SamplePreviewGround: ViewModifier {
    let label: String
    let identifier: String
    let enlarge: () -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette

    private func rgb(_ value: UInt32) -> Color {
        Color(.sRGB, red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255,
              blue: Double(value & 255) / 255)
    }

    private var ground: LinearGradient {
        let stops: [Gradient.Stop] = scheme == .dark
            ? [.init(color: rgb(0x272b35), location: 0), .init(color: rgb(0x3c4556), location: 0.44),
               .init(color: rgb(0x232832), location: 1)]
            : [.init(color: rgb(0xc6dcf8), location: 0), .init(color: rgb(0xe0ebfc), location: 0.38),
               .init(color: rgb(0xb4cef3), location: 1)]
        return LinearGradient(stops: stops, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        content
            .background { ground }
            .clipShape(shape)
            .overlay { shape.strokeBorder(rgb(0x0f2744).opacity(0.1)) }
            .overlay {
                Button(action: enlarge) {
                    Color.clear.overlay(alignment: .bottomTrailing) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(palette.dim)
                            .frame(width: 24, height: 24)
                            .background(scheme == .dark ? rgb(0x202026).opacity(0.87) : .white.opacity(0.82),
                                        in: RoundedRectangle(cornerRadius: 6))
                            .padding(7)
                    }.contentShape(shape)
                }
                .buttonStyle(.plain)
                .help("Enlarge preview")
                .accessibilityLabel(label)
                .accessibilityIdentifier(identifier)
            }
    }
}

extension View {
    func samplePreviewGround(label: String, identifier: String, enlarge: @escaping () -> Void) -> some View {
        modifier(SamplePreviewGround(label: label, identifier: identifier, enlarge: enlarge))
    }

    /// The strip with the buttons at the bottom of Setup and of What's New.
    func guideFooter() -> some View {
        padding(.horizontal, 24).padding(.vertical, 15)
            .background { PaperNestFill(role: \.chrome).opacity(0.66) }
            .overlay(alignment: .top) { PaperNestFill(role: \.edge).frame(height: 1) }
    }
}
#endif
