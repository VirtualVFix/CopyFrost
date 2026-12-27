// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyFrostCore

/// The Save to File window with a made-up record. It opens no panel and reads no folder.
struct SampleSaveWindow: View {
    static let canvas = CGSize(width: 490, height: 315)

    let format: SetupTextFormat
    let defaultFolder: Bool
    @Environment(\.paperNestPalette) private var palette

    static func fileName(_ format: SetupTextFormat) -> String {
        switch format {
        case .match: String(localized: "Review notes.rtf", comment: "Made-up sample record in Setup")
        case .plain: String(localized: "Review notes.txt", comment: "Made-up sample record in Setup")
        case .markdown: String(localized: "Review notes.md", comment: "Made-up sample record in Setup")
        }
    }

    private var formatName: String {
        switch format {
        case .match: String(localized: "Formatted text (.rtf)")
        case .plain: String(localized: "Plain text (.txt)")
        case .markdown: String(localized: "Markdown (.md)")
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SampleTitleBar(title: String(localized: "Save to File"), height: 32, inset: 10)
            VStack(spacing: 12) {
                SetupTileIcon(activity: "save", symbol: "doc", color: .accentColor, side: 44)
                    .accessibilityHidden(true)
                Text(Self.fileName(format)).font(.system(size: 17, weight: .semibold)).frame(height: 23)
                Text(defaultFolder ? String(localized: "Downloads") : String(localized: "Your chosen folder"))
                    .font(.system(size: 13)).foregroundStyle(palette.dim).frame(height: 18, alignment: .top)
                let shape = RoundedRectangle(cornerRadius: 11)
                VStack(spacing: 0) {
                    row(String(localized: "Format"), formatName, bold: true)
                    Divider()
                    row(String(localized: "Save As"), Self.fileName(format))
                }
                .padding(.horizontal, 16)
                .background(palette.panel, in: shape)
                .overlay { shape.strokeBorder(palette.edge) }
                Text("This copy leaves the History item unchanged.")
                    .font(.system(size: 13)).foregroundStyle(palette.dim).frame(height: 18)
            }
            .padding(23)
            .frame(maxHeight: .infinity)
        }
        .frame(width: Self.canvas.width, height: Self.canvas.height)
        .sampleWindow(artwork: false)
    }

    private func row(_ title: String, _ value: String, bold: Bool = false) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).fontWeight(bold ? .semibold : .regular)
        }
        .font(.system(size: 13)).frame(height: 42)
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

    private func panel(_ tone: AppearanceChoice, scheme: ColorScheme) -> some View {
        let dark = scheme == .dark
        let ground = dark
            ? [Color(.sRGB, red: 64/255, green: 67/255, blue: 76/255), Color(.sRGB, red: 31/255, green: 32/255, blue: 36/255)]
            : [Color.white, Color(.sRGB, red: 217/255, green: 231/255, blue: 252/255)]
        return Button(action: enlarge) {
            VStack(spacing: 10.5) {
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
