// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

public struct PaperNestPalette: Equatable, Sendable {
    public let plate: Color
    public let chrome: Color
    public let preview: Color
    public let glass: Color
    public let selection: Color
    let link: Color
    /// Main text.
    let text: Color
    /// Secondary text, icons and counts.
    let dim: Color
    /// A light fill for chips, cards and boxes on top of the window.
    let subtle: Color
    /// The one point outline of those shapes.
    let edge: Color
    /// A list or a small button that stands out from its box.
    let panel: Color
    /// The fill of a place to type, sunk below the window in Dark.
    let field: Color
    /// Text of an action that deletes or resets.
    let danger: Color
    /// The pin of a pinned filter or transform. History rows keep their own darker amber.
    let pin: Color
    /// An opaque fill for popovers, so the window behind does not show through.
    let popover: Color
    let desktopShade: Color
    let usesMaterial: Bool

    init(_ preference: CopyNestAppearance, system: ColorScheme,
         contrast: ColorSchemeContrast = .standard, reduceTransparency: Bool = false) {
        usesMaterial = !reduceTransparency && contrast != .increased
        desktopShade = usesMaterial && preference == .dark && system == .light
            ? Self.rgb(0x06080b, alpha: 110/255) : .clear
        let strong = contrast == .increased
        let tint: Color
        if preference == .dark {
            plate = Self.rgb(0x222228)
            chrome = Self.rgb(0x2d2d33)
            preview = Self.rgb(0x0a0a0e, alpha: 0.18)
            tint = Self.rgb(0x202026, alpha: 0.78)
            selection = Self.rgb(0x0a84ff, alpha: 0.208)
            text = strong ? .primary : Self.rgb(0xffffff, alpha: 0.92)
            dim = strong ? .primary : Self.rgb(0xadb0bc)
            subtle = Self.rgb(0xffffff, alpha: 0.055)
            edge = Self.rgb(0xffffff, alpha: strong ? 0.6 : 0.105)
            panel = Self.rgb(0x2e2e34)
            popover = panel
        } else if preference == .system && system == .dark {
            plate = Self.rgb(0x28292e)
            chrome = Self.rgb(0x353538)
            preview = Self.rgb(0x35363b, alpha: 0.30)
            tint = Self.rgb(0x292a31, alpha: 0.97)
            selection = Self.rgb(0x29486c)
            text = strong ? .primary : Self.rgb(0xffffff, alpha: 0.92)
            dim = strong ? .primary : Self.rgb(0xb1b1bb)
            subtle = Self.rgb(0xf1f3ff, alpha: 18/255)
            edge = Self.rgb(0xf0f0ff, alpha: strong ? 0.6 : 36/255)
            panel = Self.rgb(0x35363b)
            popover = Self.rgb(0x33343b)
        } else {
            plate = Self.rgb(0xf5f5f8)
            chrome = Self.rgb(0xf0f0f2)
            preview = Self.rgb(0xffffff, alpha: 0.30)
            tint = Self.rgb(0xf8f9fd, alpha: 0.954)
            selection = Self.rgb(0xd6e7fc)
            text = strong ? .primary : Self.rgb(0x202127)
            dim = strong ? .primary : Self.rgb(0x676b73)
            subtle = Self.rgb(0x22283d, alpha: 13/255)
            edge = Self.rgb(0x191b26, alpha: strong ? 0.6 : 31/255)
            panel = Self.rgb(0xffffff)
            popover = Self.rgb(0xf8f9fc)
        }
        glass = usesMaterial ? tint : plate
        let dark = preference == .dark || preference == .system && system == .dark
        danger = Self.rgb(dark ? 0xff7770 : 0xbc252a)
        pin = Self.rgb(dark ? 0xffb13a : strong ? 0xad5800 : 0xdc8103)
        field = dark ? Self.rgb(0, alpha: 0.24) : Self.rgb(0xffffff)
        link = StripColors.link(preference, preference == .light ? .light : system)
    }

    private static func rgb(_ value: UInt32, alpha: Double = 1) -> Color {
        Color(.sRGB, red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255,
              blue: Double(value & 255) / 255, opacity: alpha)
    }
}

extension EnvironmentValues {
    @Entry fileprivate var paperNestOverride: PaperNestPalette? = nil

    public var paperNestPalette: PaperNestPalette {
        paperNestOverride ?? PaperNestPalette(.system, system: colorScheme, contrast: colorSchemeContrast,
                                              reduceTransparency: accessibilityReduceTransparency)
    }
}

private struct PaperNestAppearance: ViewModifier {
    let appearance: CopyNestAppearance
    @Environment(\.colorScheme) private var system
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let palette = PaperNestPalette(appearance, system: system, contrast: contrast,
                                       reduceTransparency: reduceTransparency)
        let scheme: ColorScheme = switch appearance {
        case .system: system
        case .light: .light
        case .dark: .dark
        }
        content.environment(\.paperNestOverride, palette)
            .environment(\.colorScheme, scheme)
    }
}

public extension View {
    /// Resolve the material before overriding the scheme. Both dark paths use dark native controls.
    func paperNestAppearance(_ appearance: CopyNestAppearance) -> some View {
        modifier(PaperNestAppearance(appearance: appearance))
    }
}

extension View {
    /// An opaque popover fill. It reaches past the content, so the arrow takes it too.
    func popoverFill() -> some View {
        background { PaperNestFill(role: \.popover).padding(-80) }
    }
}

/// Read the palette inside the root's modifier, including on the first presentation.
struct PaperNestFill: View {
    @Environment(\.paperNestPalette) private var palette
    let role: KeyPath<PaperNestPalette, Color>

    var body: some View {
        palette[keyPath: role].allowsHitTesting(false).accessibilityHidden(true)
    }
}
#endif
