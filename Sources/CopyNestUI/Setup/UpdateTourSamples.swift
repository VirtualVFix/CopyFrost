// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyNestCore

/// The Save to File window with a made-up record. It opens no panel and reads no folder.
struct SampleSaveWindow: View {
    static let canvas = CGSize(width: 410, height: 280)

    let format: SetupTextFormat
    let defaultFolder: Bool
    @Environment(\.paperNestPalette) private var palette

    static func fileName(_ format: SetupTextFormat) -> String {
        switch format {
        case .match: "Review notes.rtf"
        case .plain: "Review notes.txt"
        case .markdown: "Review notes.md"
        }
    }

    private var formatName: String {
        switch format {
        case .match: "Formatted text (.rtf)"
        case .plain: "Plain text (.txt)"
        case .markdown: "Markdown (.md)"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SampleTitleBar(title: "Save to File")
            VStack(spacing: 7) {
                SetupTileIcon(activity: "save", symbol: "doc", color: .accentColor, side: 37)
                    .accessibilityHidden(true)
                Text(Self.fileName(format)).font(.system(size: 15, weight: .semibold))
                Text(defaultFolder ? "Downloads" : "Your chosen folder")
                    .font(.system(size: 11)).foregroundStyle(palette.dim)
                let shape = RoundedRectangle(cornerRadius: 9)
                VStack(spacing: 0) {
                    row("Format", formatName, bold: true)
                    Divider()
                    row("Save As", Self.fileName(format))
                }
                .padding(.horizontal, 12)
                .background(palette.panel, in: shape)
                .overlay { shape.strokeBorder(palette.edge) }
                Text("This copy leaves the History item unchanged.")
                    .font(.system(size: 11)).foregroundStyle(palette.dim)
            }
            .padding(14)
            .frame(maxHeight: .infinity)
        }
        .frame(width: Self.canvas.width, height: Self.canvas.height)
        .sampleWindow()
    }

    private func row(_ title: String, _ value: String, bold: Bool = false) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).fontWeight(bold ? .semibold : .regular)
        }
        .font(.system(size: 11.5)).frame(height: 32)
    }
}

/// The icon in Light and in Dark side by side, with the chosen appearance outlined.
struct SampleAppearancePair: View {
    let chosen: ColorScheme
    let enlarge: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            panel(.light, scheme: .light)
            panel(.dark, scheme: .dark)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .aspectRatio(SetupPreviewFrame<EmptyView>.size.width / SetupPreviewFrame<EmptyView>.size.height,
                     contentMode: .fit)
        .frame(maxWidth: SetupPreviewFrame<EmptyView>.size.width)
    }

    private func panel(_ tone: CopyNestAppearance, scheme: ColorScheme) -> some View {
        let dark = scheme == .dark
        let ground = dark
            ? [Color(.sRGB, red: 64/255, green: 67/255, blue: 76/255), Color(.sRGB, red: 31/255, green: 32/255, blue: 36/255)]
            : [Color.white, Color(.sRGB, red: 217/255, green: 231/255, blue: 252/255)]
        return Button(action: enlarge) {
            VStack(spacing: 14) {
                CopyFrostMark(appearance: tone).aspectRatio(1, contentMode: .fit).frame(maxWidth: 172)
                    .accessibilityHidden(true)
                Text(tone.title).font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(dark ? Color.white : Color(.sRGB, red: 27/255, green: 42/255, blue: 74/255))
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RadialGradient(colors: ground, center: .top, startRadius: 0, endRadius: 300))
            .overlay {
                if chosen == scheme {
                    RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: 2).padding(3)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Enlarge \(tone.title) icon")
        .accessibilityAddTraits(chosen == scheme ? .isSelected : [])
    }
}
#endif
