// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import CopyNestCore

struct ContentTypography: Equatable, Sendable {
    private let face: ContentFont
    private let adjustment: CGFloat

    init(_ settings: AppSettings) {
        self.init(font: settings.contentFont, size: settings.contentFontSize)
    }

    init(font: ContentFont, size: Int) {
        face = font
        let range = AppSettings.contentFontSizeRange
        let bounded = min(range.upperBound, max(range.lowerBound, size))
        adjustment = CGFloat(bounded - AppSettings.default.contentFontSize)
    }

    private var design: Font.Design {
        switch face {
        case .system: .default
        case .rounded: .rounded
        case .serif: .serif
        case .monospaced: .monospaced
        }
    }

    func font(at originalSize: CGFloat, monospaced: Bool = false) -> Font {
        .system(size: originalSize + adjustment, design: monospaced ? .monospaced : design)
    }

    // Raw text has always used the system's fixed-pitch face by default.
    func sourceFont(isCode: Bool) -> Font {
        font(at: 12, monospaced: isCode || face == .system)
    }

    /// A draft reads in the content font. Only code and data are fixed pitch.
    func editorFont(isCode: Bool) -> NSFont {
        let size = 13 + adjustment
        if isCode || face == .monospaced {
            return .monospacedSystemFont(ofSize: size, weight: .regular)
        }
        let system = NSFont.systemFont(ofSize: size)
        if face == .system { return system }
        guard let descriptor = system.fontDescriptor.withDesign(face == .rounded ? .rounded : .serif) else {
            return system
        }
        return NSFont(descriptor: descriptor, size: size) ?? system
    }
}

extension EnvironmentValues {
    @Entry var contentTypography = ContentTypography(.default)
}

struct ContentFontControls: View {
    @Binding var settings: AppSettings

    var body: some View {
        SettingsGroup("Font and size", note: "Applies to History, the menu, Quick strip, previews and the editor. Code and data stay monospaced.", compact: true) {
            SettingsRow("Font") {
                Picker("Font", selection: $settings.contentFont) {
                    ForEach(ContentFont.allCases, id: \.self) { font in
                        Text(font.rawValue.capitalized).tag(font)
                    }
                }
                .labelsHidden()
                .frame(width: 150)
                .accessibilityLabel("Font")
                .accessibilityIdentifier("view.font")
            }
            SettingsRow("Size") {
                Picker("Size", selection: $settings.contentFontSize) {
                    ForEach(AppSettings.contentFontSizeRange, id: \.self) { size in
                        Text("\(size) pt").tag(size)
                    }
                }
                .labelsHidden()
                .frame(width: 150)
                .accessibilityLabel("Size")
                .accessibilityIdentifier("view.font.size")
            }
            HStack(spacing: 12) {
                sample.fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Reset font", action: reset)
                    .buttonStyle(ReviewButtonStyle(compact: true))
                    .fixedSize()
                    .accessibilityIdentifier("view.font.reset")
            }
        }
    }

    var sample: some View {
        Text("Sample text 123")
            .font(ContentTypography(settings).font(at: 13))
            .accessibilityIdentifier("view.font.sample")
    }

    func reset() {
        var next = settings
        next.contentFont = AppSettings.default.contentFont
        next.contentFontSize = AppSettings.default.contentFontSize
        settings = next
    }
}
#endif
