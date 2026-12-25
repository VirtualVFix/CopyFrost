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
                PaperFoxLayer(asset: asset)
            } else {
                palette.plate
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The opaque ground of Settings and Setup. The desktop never shows through, so the boxes on it keep
/// their contrast.
struct WindowPlate: View {
    /// Text on folded paper reads worse, so the forms stay plain.
    var artwork = true
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        ZStack {
            palette.plate
            if artwork, let asset = CopyFrostSurface.paperAsset(in: scheme, palette: palette) {
                PaperFoxLayer(asset: asset)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Gives a titled window the title bar color of the design. A transparent bar shows the window's own color.
/// Use it as a background of the window's root view, inside `paperNestAppearance`.
struct WindowTitleBar: View {
    @Environment(\.paperNestPalette) private var palette

    private struct Fill: NSViewRepresentable {
        let color: Color

        final class Attachment: NSView {
            var color: NSColor? { didSet { apply() } }

            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow()
                apply()
            }

            private func apply() {
                guard let window, let color else { return }
                window.titlebarAppearsTransparent = true
                window.titlebarSeparatorStyle = .none
                window.backgroundColor = color
            }
        }

        func makeNSView(context: Context) -> Attachment { Attachment() }
        func updateNSView(_ view: Attachment, context: Context) {
            view.color = NSColor(color)
        }
    }

    var body: some View { Fill(color: palette.chrome).accessibilityHidden(true) }
}

extension View {
    /// The title bar in the plate's color. AppKit draws no separator under a transparent bar,
    /// so the content draws the design's line.
    func plateTitleBar() -> some View {
        overlay(alignment: .top) { PaperNestFill(role: \.edge).frame(height: 1) }
            .background { WindowTitleBar() }
    }
}

/// The ground of a plain titled window: the chosen appearance, the opaque plate and the matching title bar.
struct PlateWindow: ViewModifier {
    var artwork = true

    func body(content: Content) -> some View {
        content
            .background { WindowPlate(artwork: artwork) }
            .plateTitleBar()
            .paperNestAppearance(CopyFrostAppearance.shared.selected ?? .system)
    }
}

/// Text in a palette color. It reads the palette where it is drawn, below the window's appearance.
struct PaperNestForeground: ViewModifier {
    let role: KeyPath<PaperNestPalette, Color>
    @Environment(\.paperNestPalette) private var palette

    func body(content: Content) -> some View { content.foregroundStyle(palette[keyPath: role]) }
}

private struct PaperFoxLayer: View {
    let asset: String

    var body: some View {
        GeometryReader { proxy in
            CopyFrostArtwork.decoration(asset)
                .resizable()
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .trailing)
                .clipped()
                .opacity(CopyFrostSurface.paperOpacity)
        }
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
