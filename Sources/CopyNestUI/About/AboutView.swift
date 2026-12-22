// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

/// The custom About window (ux #14): the app's identity card, tuned to the security story.
/// Renders the pure AboutCopy outputs; the buttons call closures the app wires to NSWorkspace /
/// showWhatsNew / showAcknowledgements.
public struct AboutView: View {
    public let versionLine: String          // AboutCopy.versionLine(short:build:) from the app
    public let onWebsite: () -> Void
    public let onSource: () -> Void
    public let onLicense: () -> Void
    public let onWhatsNew: () -> Void
    public let onAcknowledgements: () -> Void
    public let onSetup: (() -> Void)?
    public let onSettings: (() -> Void)?

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    public init(versionLine: String,
                onWebsite: @escaping () -> Void, onSource: @escaping () -> Void,
                onLicense: @escaping () -> Void, onWhatsNew: @escaping () -> Void,
                onAcknowledgements: @escaping () -> Void, onSetup: (() -> Void)? = nil,
                onSettings: (() -> Void)? = nil) {
        self.onSetup = onSetup
        self.onSettings = onSettings
        self.versionLine = versionLine
        self.onWebsite = onWebsite; self.onSource = onSource
        self.onLicense = onLicense; self.onWhatsNew = onWhatsNew
        self.onAcknowledgements = onAcknowledgements
    }

    public var body: some View {
        VStack(spacing: 9) {
            appIcon
                .frame(width: 84, height: 84)
                .shadow(color: Color(red: 0, green: 123/255, blue: 1).opacity(0.17), radius: 14, y: 11)
                .accessibilityHidden(true)
            Text("CopyNest")
                .font(.system(size: 22 * scale, weight: .bold))
                .tracking(-0.8 * scale)
                .frame(height: 25 * scale)
                .padding(.top, 9)
            Text(versionLine)
                .foregroundStyle(detailColor)
                .frame(minHeight: 17)
            Text("A private clipboard history for your Mac.")
                .font(.system(size: 12.5 * scale))
                .frame(minHeight: 17)
                .padding(.vertical, 4)
            Text(AboutCopy.acronymAttributed())
                .foregroundStyle(detailColor)
                .frame(minHeight: 17)
            securityLine
                .padding(.top, 10)
                .padding(.bottom, 9)
            HStack(spacing: 8) {
                Button("Website", action: onWebsite)
                Button(action: onSource) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                            .font(.system(size: 11, weight: .medium))
                            .accessibilityHidden(true)
                        Text("Source")
                    }
                }
                Button("License", action: onLicense)
            }
            .buttonStyle(ReviewButtonStyle(width: 94))
            if onSetup != nil || onSettings != nil {
                HStack(spacing: 8) {
                    if let onSetup {
                        Button("Set Up CopyNest…", action: onSetup)
                            .accessibilityIdentifier("about.setup")
                    }
                    if let onSettings {
                        Button("Settings…", action: onSettings)
                            .accessibilityIdentifier("about.settings")
                    }
                }
                .buttonStyle(ReviewButtonStyle(width: 145))
            }
            HStack(spacing: 9) {
                Button("What’s New", action: onWhatsNew)
                    .accessibilityLabel("What's New")
                Text("·").foregroundStyle(Color.primary).accessibilityHidden(true)
                Button("Acknowledgements", action: onAcknowledgements)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
            .font(.system(size: 13 * scale, weight: .medium))
            .frame(minHeight: 18)
            Text("© 2026 CopyNest · GNU GPL v3 or later")
                .foregroundStyle(detailColor)
                .frame(minHeight: 17)
                .accessibilityIdentifier("about.license")
        }
        .font(.system(size: 11.5 * scale))
        .multilineTextAlignment(.center)
        .padding(.top, 26)
        .padding([.horizontal, .bottom], 27)
        .frame(width: 380)
        .background(plate)
        .background(ProtectedWindowAttachment())
        .fixedSize(horizontal: false, vertical: true)
    }

    private var plate: Color {
        if contrast == .increased { return Color(nsColor: .windowBackgroundColor) }
        return scheme == .dark
            ? Color(red: 34/255, green: 34/255, blue: 40/255)
            : Color(red: 244/255, green: 244/255, blue: 247/255)
    }

    private var detailColor: Color {
        if contrast == .increased { return .primary }
        return scheme == .dark
            ? Color(red: 173/255, green: 176/255, blue: 188/255)
            : Color(red: 83/255, green: 91/255, blue: 105/255)
    }

    private var securityLine: some View {
        let shape = RoundedRectangle(cornerRadius: 9)
        let ink = scheme == .dark ? Color.white : Color(red: 34/255, green: 41/255, blue: 65/255)
        return HStack(spacing: 10) {
            Image(systemName: "lock")
                .font(.system(size: 12))
                .foregroundStyle(scheme == .dark
                    ? Color(red: 81/255, green: 216/255, blue: 132/255)
                    : Color(red: 25/255, green: 129/255, blue: 63/255))
                .frame(width: 16)
                .accessibilityHidden(true)
            Text("History payloads are encrypted on this Mac. Keys are managed by Keychain.")
                .foregroundStyle(detailColor)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, minHeight: 34)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .background(ink.opacity(0.055), in: shape)
        .overlay {
            shape.strokeBorder(ink.opacity(contrast == .increased ? 0.45 : scheme == .dark ? 0.105 : 0.13))
        }
    }

    @ViewBuilder
    private var appIcon: some View {
        if let nsImage = NSImage(named: scheme == .dark ? "PaperNestDark" : "PaperNestLight") ?? NSApp?.applicationIconImage {
            Image(nsImage: nsImage).resizable().scaledToFit()
        } else {
            Image(systemName: "doc.on.clipboard.fill")
                .resizable().scaledToFit().foregroundStyle(.tint)
        }
    }
}
#endif
