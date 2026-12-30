// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

public struct AboutView: View {
    public let versionLine: String
    public let onWebsite: () -> Void
    public let onSource: () -> Void
    public let onLicense: () -> Void
    public let onWhatsNew: () -> Void
    public let onAcknowledgements: () -> Void
    public let onPrivacy: () -> Void
    public let onSetup: (() -> Void)?
    public let onSettings: (() -> Void)?
    public let iconAppearance: AppearanceChoice

    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    public init(versionLine: String,
                onWebsite: @escaping () -> Void, onSource: @escaping () -> Void,
                onLicense: @escaping () -> Void, onWhatsNew: @escaping () -> Void,
                onAcknowledgements: @escaping () -> Void, onPrivacy: @escaping () -> Void,
                onSetup: (() -> Void)? = nil,
                onSettings: (() -> Void)? = nil, iconAppearance: AppearanceChoice = .system) {
        self.onSetup = onSetup
        self.onSettings = onSettings
        self.versionLine = versionLine
        self.onWebsite = onWebsite
        self.onSource = onSource
        self.onLicense = onLicense
        self.onWhatsNew = onWhatsNew
        self.onAcknowledgements = onAcknowledgements
        self.onPrivacy = onPrivacy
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
                    .modifier(PaperNestForeground(role: \.dim))
                    .frame(minHeight: 17)
                    .accessibilityIdentifier("about.version")
            }
            Text(verbatim: AboutCopy.description)
                .font(.system(size: 13 * scale))
                .frame(minHeight: 19)
            AboutTrustLine()
            AboutButtonRow(buttons: [.website, .source, .license], action: open)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 9) {
                    releaseLinks
                    linkDot
                    privacyLink
                }
                VStack(spacing: 7) {
                    HStack(spacing: 9) { releaseLinks }
                    privacyLink
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(AboutTrustLine.link(scheme))
            .font(.system(size: 13 * scale, weight: .medium))
            .frame(minHeight: 19)
            if onSetup != nil || onSettings != nil {
                AboutButtonRow(buttons: (onSetup == nil ? [] : [.setup]) + (onSettings == nil ? [] : [.settings]),
                               action: open)
            }
            Text(verbatim: AboutCopy.license)
                .modifier(PaperNestForeground(role: \.dim))
                .frame(minHeight: 17)
                .accessibilityIdentifier("about.license")
        }
        .font(.system(size: 11.5 * scale))
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(width: AboutButtonRow.room + 48)
        .modifier(PlateWindow())
        .background(ProtectedWindowAttachment())
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var releaseLinks: some View {
        Button("What’s New", action: onWhatsNew)
            .accessibilityLabel("What’s New")
        linkDot
        Button("Acknowledgements", action: onAcknowledgements)
    }

    private var privacyLink: some View {
        Button("Privacy Policy", action: onPrivacy)
            .accessibilityIdentifier("about.privacy")
    }

    private var linkDot: some View {
        Text("·").modifier(PaperNestForeground(role: \.dim)).accessibilityHidden(true)
    }

    private func open(_ button: AboutButton) {
        switch button {
        case .website: onWebsite()
        case .source: onSource()
        case .license: onLicense()
        case .setup: onSetup?()
        case .settings: onSettings?()
        }
    }
}

/// The raw value is the accessibility identifier. "about.license" belongs to the line at the bottom.
enum AboutButton: String {
    case website = "about.website", source = "about.source", license = "about.open-license"
    case setup = "about.setup", settings = "about.settings"

    var title: String {
        switch self {
        case .website: String(localized: "Website")
        case .source: String(localized: "about.source", defaultValue: "Source",
                             comment: "About button that opens the source code in the browser")
        case .license: String(localized: "License")
        case .setup: AboutCopy.setup
        case .settings: String(localized: "Settings…")
        }
    }

    /// The design's width for the English label.
    var width: CGFloat {
        switch self {
        case .website, .source, .license: 94
        case .setup: 168
        case .settings: 122
        }
    }

    var symbol: Image? {
        switch self {
        case .website, .license: nil
        case .source: Image(systemName: "chevron.left.forwardslash.chevron.right")
        case .setup: Image(systemName: "sparkle")
        case .settings: Image(systemName: "gearshape")
        }
    }
}

struct AboutButtonRow: View {
    /// The room between the margins of the window.
    static let room: CGFloat = 348

    let buttons: [AboutButton]
    var title: (AboutButton) -> String = \.title
    let action: (AboutButton) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(buttons, id: \.self) { button in
                Button { action(button) } label: {
                    HStack(spacing: 6) {
                        button.symbol?
                            .font(button == .source ? .system(size: 11, weight: .medium) : .system(size: 14))
                            .accessibilityHidden(true)
                        Text(verbatim: title(button))
                    }
                }
                .buttonStyle(ReviewButtonStyle(width: button.width))
                .accessibilityIdentifier(button.rawValue)
            }
        }
        // Without its full width, the row offers every button the same share and cuts the longest one short.
        .fixedSize()
    }
}

private struct AboutTrustLine: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    /// The design's link blue on About. It also draws the lock.
    static func link(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(.sRGB, red: 139/255, green: 206/255, blue: 1)
            : Color(.sRGB, red: 16/255, green: 93/255, blue: 167/255)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        let fill = scheme == .dark
            ? Color(.sRGB, red: 10/255, green: 10/255, blue: 14/255, opacity: 0.18)
            : Color.white.opacity(0.42)
        return HStack(spacing: 10) {
            Image(systemName: "lock")
                .font(.system(size: 15.5, weight: .medium))
                .foregroundStyle(Self.link(scheme))
                .frame(width: 18)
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
        .overlay { shape.strokeBorder(palette.edge) }
    }
}
#endif
