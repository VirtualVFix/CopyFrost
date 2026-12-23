// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import CopyNestCore

/// Xcode puts the catalog in the main app. The SwiftPM executable owns a separate
/// resource bundle, which may contain the uncompiled catalog when launched with swift run.
@MainActor
public enum CopyFrostArtwork {
    public static var bundle: Bundle = .main

    public static func image(named name: String) -> NSImage? {
        guard ["IceFoldLight", "IceFoldDark", "PaperFoxLight", "PaperFoxDark"].contains(name) else { return nil }
        if let image = bundle.image(forResource: NSImage.Name(name)) { return image }
        guard let catalog = bundle.url(forResource: "Assets", withExtension: "xcassets") else { return nil }
        let source = catalog.appendingPathComponent(name + ".imageset").appendingPathComponent(name + ".png")
        return NSImage(contentsOf: source)
    }

    static func decoration(_ name: String) -> Image {
        if let art = image(named: name) { return Image(nsImage: art) }
        return Image(decorative: name, bundle: bundle)
    }
}

public struct CopyFrostMark: View {
    private let appearance: CopyNestAppearance
    @Environment(\.colorScheme) private var scheme

    public init(appearance: CopyNestAppearance = .system) {
        self.appearance = appearance
    }

    func assetName(in scheme: ColorScheme) -> String {
        let dark = appearance == .dark || (appearance == .system && scheme == .dark)
        return dark ? "IceFoldDark" : "IceFoldLight"
    }

    public var body: some View {
        CopyFrostArtwork.decoration(assetName(in: scheme))
            .resizable()
            .scaledToFit()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct CopyFrostSurface: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette

    static let paperOpacity = 0.055

    static func paperAsset(in scheme: ColorScheme, palette: PaperNestPalette) -> String? {
        guard palette.usesMaterial else { return nil }
        return scheme == .dark ? "PaperFoxDark" : "PaperFoxLight"
    }

    var body: some View {
        ZStack {
            if let asset = Self.paperAsset(in: scheme, palette: palette) {
                WindowBlur()
                palette.glass
                palette.desktopShade
                GeometryReader { proxy in
                    CopyFrostArtwork.decoration(asset)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .trailing)
                        .clipped()
                        .opacity(Self.paperOpacity)
                }
            } else {
                palette.plate
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct WindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .popover
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
#endif
