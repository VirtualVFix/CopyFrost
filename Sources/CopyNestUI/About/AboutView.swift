// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

public struct AboutView: View {
    public let versionLine: String
    public let onWebsite: () -> Void
    public let onSource: () -> Void
    public let onLicense: () -> Void
    public let onWhatsNew: () -> Void
    public let onAcknowledgements: () -> Void
    public let onSetup: (() -> Void)?
    public let onSettings: (() -> Void)?
    public let iconAppearance: CopyNestAppearance

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.paperNestPalette) private var palette
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    public init(versionLine: String,
                onWebsite: @escaping () -> Void, onSource: @escaping () -> Void,
                onLicense: @escaping () -> Void, onWhatsNew: @escaping () -> Void,
                onAcknowledgements: @escaping () -> Void, onSetup: (() -> Void)? = nil,
                onSettings: (() -> Void)? = nil, iconAppearance: CopyNestAppearance = .system) {
        self.onSetup = onSetup
        self.onSettings = onSettings
        self.versionLine = versionLine
        self.onWebsite = onWebsite
        self.onSource = onSource
        self.onLicense = onLicense
        self.onWhatsNew = onWhatsNew
        self.onAcknowledgements = onAcknowledgements
        self.iconAppearance = iconAppearance
    }

    public var body: some View {
        VStack(spacing: 13) {
            CopyFrostMark(appearance: iconAppearance)
                .frame(width: 104, height: 104)
                .shadow(color: palette.usesMaterial ? Color(red: 0, green: 41/255, blue: 111/255).opacity(0.22) : .clear,
                        radius: 10, y: 9)
            VStack(spacing: 2) {
                Text(verbatim: AboutCopy.productName)
                    .font(.system(size: 25 * scale, weight: .bold))
                    .tracking(-0.9 * scale)
                    .frame(minHeight: 32)
                Text(verbatim: versionLine)
                    .foregroundStyle(detailColor)
                    .frame(minHeight: 17)
                    .accessibilityIdentifier("about.version")
            }
            Text(verbatim: AboutCopy.description)
                .font(.system(size: 13 * scale))
                .frame(minHeight: 19)
            securityLine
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
            HStack(spacing: 9) {
                Button("What’s New", action: onWhatsNew)
                    .accessibilityLabel("What's New")
                Text("·").foregroundStyle(Color.primary).accessibilityHidden(true)
                Button("Acknowledgements", action: onAcknowledgements)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
            .font(.system(size: 13 * scale, weight: .medium))
            .frame(minHeight: 19)
            if onSetup != nil || onSettings != nil {
                HStack(spacing: 8) {
                    if let onSetup {
                        Button(AboutCopy.setup, action: onSetup)
                            .accessibilityIdentifier("about.setup")
                    }
                    if let onSettings {
                        Button("Settings…", action: onSettings)
                            .accessibilityIdentifier("about.settings")
                    }
                }
                .buttonStyle(ReviewButtonStyle(width: 145))
            }
            Text(verbatim: AboutCopy.license)
                .foregroundStyle(detailColor)
                .frame(minHeight: 17)
                .accessibilityIdentifier("about.license")
        }
        .font(.system(size: 11.5 * scale))
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(width: 396)
        .background { CopyFrostSurface() }
        .background(ProtectedWindowAttachment())
        .fixedSize(horizontal: false, vertical: true)
    }

    private var detailColor: Color {
        if contrast == .increased { return .primary }
        return scheme == .dark
            ? Color(red: 189/255, green: 203/255, blue: 220/255)
            : Color(red: 73/255, green: 94/255, blue: 115/255)
    }

    private var securityLine: some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        let fill = scheme == .dark
            ? Color(red: 8/255, green: 21/255, blue: 41/255).opacity(0.5)
            : Color.white.opacity(0.62)
        return HStack(spacing: 10) {
            Image(systemName: "lock")
                .font(.system(size: 12))
                .foregroundStyle(Color.accentColor)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(verbatim: AboutCopy.protection)
                .font(.system(size: 12.5 * scale))
                .multilineTextAlignment(.leading)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .accessibilityIdentifier("about.protection")
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .frame(maxWidth: 308)
        .background(palette.usesMaterial ? fill : palette.plate, in: shape)
        .overlay {
            shape.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.45 : 0.14))
        }
    }
}
#endif
