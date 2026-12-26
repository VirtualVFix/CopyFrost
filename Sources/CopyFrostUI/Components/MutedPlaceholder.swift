// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI

/// Icons and placeholders sit one step below dim text.
struct MutedInk: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        if environment.colorSchemeContrast == .increased { return .primary }
        return environment.colorScheme == .dark
            ? Color(.sRGB, red: 145/255, green: 149/255, blue: 163/255)
            : Color(.sRGB, red: 121/255, green: 125/255, blue: 134/255)
    }
}

extension View {
    /// A plain text field draws its prompt paler than any style asked for, so the placeholder
    /// is drawn over the field. Give the field an empty title and its own accessibility label.
    func mutedPlaceholder(_ text: LocalizedStringKey, shown: Bool) -> some View {
        mutedPlaceholder(Text(text), shown: shown)
    }

    /// `insets` line the placeholder up with the first line of a multi-line field.
    func mutedPlaceholder(_ text: Text, shown: Bool, alignment: Alignment = .leading, insets: EdgeInsets = .init(),
                          lines: Int? = 1) -> some View {
        modifier(MutedPlaceholder(text: text, shown: shown, alignment: alignment, insets: insets, lines: lines))
    }
}

private struct MutedPlaceholder: ViewModifier {
    let text: Text
    let shown: Bool
    let alignment: Alignment
    let insets: EdgeInsets
    let lines: Int?
    @State private var composing = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: alignment) {
                if shown && !composing {
                    text.foregroundStyle(MutedInk()).lineLimit(lines).padding(insets)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .background { CompositionProbe(composing: $composing) }
    }
}

/// Japanese, Chinese and Korean input draws marked text in the editor before the bound text has any of it.
private struct CompositionProbe: NSViewRepresentable {
    @Binding var composing: Bool

    func makeNSView(context: Context) -> ProbeView { ProbeView() }
    func updateNSView(_ view: ProbeView, context: Context) { view.report = { composing = $0 } }

    final class ProbeView: NSView {
        var report: (Bool) -> Void = { _ in }
        private var composing = false

        override init(frame: NSRect) {
            super.init(frame: frame)
            for name in [NSTextView.didChangeSelectionNotification, NSText.didChangeNotification,
                         NSText.didEndEditingNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(edited), name: name, object: nil)
            }
        }

        @available(*, unavailable) required init?(coder: NSCoder) { nil }

        /// Every field of a window can share one editor, so its place tells whose text it holds.
        @objc private func edited(_ note: Notification) {
            guard let editor = note.object as? NSTextView else { return }
            update(from: editor)
            // The last notification of an abandoned composition comes before its marked text is gone.
            DispatchQueue.main.async { [weak self, weak editor] in
                if let editor { self?.update(from: editor) }
            }
        }

        private func update(from editor: NSTextView) {
            guard let window, editor.window === window else { return }
            let here = convert(bounds, to: nil).intersects(editor.convert(editor.visibleRect, to: nil))
            let marked = here && editor.hasMarkedText()
            guard marked != composing else { return }
            composing = marked
            report(marked)
        }
    }
}
#endif
