// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI

private struct SupportHeading: View {
    let symbol: String
    let tint: UInt32
    let title: String
    let detail: String
    var compact = false

    var body: some View {
        HStack(spacing: 14) {
            TransformTile(symbol: symbol, tint: Color(.sRGB, red: Double(tint >> 16 & 255) / 255,
                                                      green: Double(tint >> 8 & 255) / 255, blue: Double(tint & 255) / 255),
                          size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 17, weight: .semibold)).tracking(-0.3).frame(height: 21)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("support.heading")
                // The design's line is 17.75 pt high, the system's 15.
                Text(detail).font(.system(size: 12.5)).modifier(PaperNestForeground(role: \.dim))
                    .lineSpacing(2.75).padding(.vertical, 1.4)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("support.note")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20).padding(.vertical, compact ? 14 : 20)
    }
}

private struct SupportFooter<Buttons: View>: View {
    @ViewBuilder let buttons: Buttons

    var body: some View {
        VStack(spacing: 0) {
            PaperNestFill(role: \.edge).frame(height: 1)
            HStack(spacing: 9) { buttons }.padding(.horizontal, 18).frame(height: 53)
                .background { PaperNestFill(role: \.chrome).opacity(0.66) }
        }
    }
}

private extension ButtonStyle where Self == ReviewButtonStyle {
    static func support(primary: Bool = false) -> Self { .init(primary: primary, minWidth: primary ? 94 : 82) }
}

/// A Help entry whose page has no address yet.
struct ComingSoonView: View {
    let page: HelpPage
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            SupportHeading(symbol: page.symbol, tint: 0x387ED5, title: String(localized: "Link coming soon"), detail: page.detail)
            SupportFooter {
                Spacer()
                Button("Done", action: close)
                    .buttonStyle(.support(primary: true))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("support.done")
            }
        }
        .frame(width: 510)
        .fixedSize(horizontal: false, vertical: true)
        .modifier(PlateWindow(artwork: false))
        .background(ProtectedWindowAttachment())
    }
}

#endif
