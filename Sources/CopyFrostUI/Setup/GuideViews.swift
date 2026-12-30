// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import CopyFrostCore

/// The sizes Setup and What's New share, taken from the design without its title bar.
enum GuideWindow {
    static let setup = NSSize(width: 894, height: 652)
    static let news = NSSize(width: 894, height: 570)
    static let footer: CGFloat = 55
    /// Both columns start and end this far from the window edge.
    static let inset: CGFloat = 27

    /// A small screen takes the height from the scrolling choices and the sample.
    @MainActor static func fitted(_ size: NSSize, screen: NSSize? = NSScreen.main?.visibleFrame.size) -> NSSize {
        guard let screen else { return size }
        let titleBar = NSWindow.frameRect(forContentRect: .zero, styleMask: [.titled, .closable]).height
        return NSSize(width: min(size.width, screen.width - 40), height: min(size.height, screen.height - titleBar))
    }
}

/// The heading of Setup and of What's New: a picture, the title and a line about the page.
struct GuideHeading<Icon: View, Accessory: View, Extra: View>: View {
    let title: String
    let detail: String
    var titleSize: CGFloat = 23
    var tracking: CGFloat = -0.85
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
                    Text(title).font(.system(size: titleSize, weight: .bold)).tracking(tracking)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    accessory
                }
                Text(detail).font(.system(size: detailSize))
                    .foregroundStyle(palette.dim).fixedSize(horizontal: false, vertical: true)
                extra
            }.padding(.bottom, 2)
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
                        GuideGlyph("viewfinder").foregroundStyle(palette.dim)
                            .frame(width: 20, height: 20)
                            .background(scheme == .dark ? rgb(0x202026).opacity(0.87) : .white.opacity(0.82),
                                        in: RoundedRectangle(cornerRadius: 6))
                            // Close to the corner, clear of the sample window's last line.
                            .padding(3)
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
    func guideFooter(inset: CGFloat) -> some View {
        padding(.horizontal, inset).frame(height: GuideWindow.footer)
            .background { PaperNestFill(role: \.chrome).opacity(0.66) }
            .overlay(alignment: .top) { PaperNestFill(role: \.edge).frame(height: 1) }
    }
}
#endif
