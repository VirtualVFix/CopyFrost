// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI

/// The sheet of the filter and transform editors. Its body scrolls once the screen has no room for all of it.
/// `name` starts every accessibility identifier, for example "filter.editor".
struct EditorSheet<Badge: View, Content: View, Footer: View>: View {
    static var width: CGFloat { 586 }

    let name: String
    let title: String
    let symbol: String
    let tint: Color
    /// Counts new results and openings of the limits. Each one scrolls to the end, where they are.
    let end: Int
    let onClose: () -> Void
    let onRun: () -> Void
    @ViewBuilder let badge: () -> Badge
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer
    @State private var document: CGFloat = 560
    @Environment(\.paperNestPalette) private var palette

    static func height(document: CGFloat, available: CGFloat) -> CGFloat {
        // The header, the footer and the lines that part them from the body.
        min(55 + ceil(document) + 52, max(320, available - 92))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(palette.edge).frame(height: 1)
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0, content: content)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18).padding(.vertical, 14)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { document = $0 }
                        .id("document")
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: end) { reader.scrollTo("document", anchor: .bottom) }
            }
            Rectangle().fill(palette.edge).frame(height: 1)
            HStack(spacing: 8, content: footer)
                .padding(.horizontal, 19).frame(height: 51)
                .background(palette.chrome.opacity(0.66))
        }
        .font(.system(size: 12))
        .frame(width: Self.width, height: Self.height(document: document,
                                                      available: NSScreen.main?.visibleFrame.height ?? 800))
        .background(palette.plate)
        .onKeyPress(.return, phases: .down) { press in
            guard press.modifiers.contains(.control) else { return .ignored }
            onRun()
            return .handled
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            TransformTile(symbol: symbol, tint: tint, size: 22)
            Text(title).font(.system(size: 14, weight: .semibold)).tracking(-0.24)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            badge()
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 9, weight: .medium))
                    .frame(width: 21, height: 21)
                    .foregroundStyle(palette.dim)
                    .background(palette.subtle, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close editor")
            .accessibilityIdentifier(name + ".close")
        }
        .padding(.horizontal, 17).frame(height: 54)
    }
}

/// Name on the left, the example to start with on the right.
struct EditorNameRow<Choices: View>: View {
    let name: String
    let placeholder: LocalizedStringKey
    @Binding var text: String
    let example: String
    /// Why this name cannot be saved.
    let issue: String?
    let issueID: String
    let examplesID: String
    @ViewBuilder let choices: () -> Choices
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 9) {
                    EditorLabel(String(localized: "Name"))
                    TextField(placeholder, text: $text)
                        .editorField(height: 28, size: 13, raised: true)
                        .accessibilityLabel("Name")
                        .accessibilityIdentifier(name + ".name")
                }
                VStack(alignment: .leading, spacing: 9) {
                    EditorLabel(String(localized: "Start with"))
                    MenuField(title: String(localized: "Start with"), value: example, height: 28, fontSize: 13, content: choices)
                        .accessibilityIdentifier(examplesID)
                }
                .frame(width: 244.5)
            }
            if let issue {
                Text(issue).font(.system(size: 11.5)).foregroundStyle(palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(issueID)
            }
        }
        .padding(.bottom, 14)
    }
}

/// The title of a field.
struct EditorLabel: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title).font(.system(size: 12, weight: .medium)).frame(height: 16)
    }
}

/// A blue text action inside the editor.
struct EditorLink: View {
    let title: String
    var symbol: String?
    var size: CGFloat = 11.5
    let id: String
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol).font(.system(size: 11, weight: .medium)) }
                Text(title)
            }
            .font(.system(size: size, weight: .medium))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(palette.link)
        .opacity(enabled ? 1 : 0.49)
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }
}

/// The heading of the rules, steps or code, with the switch for the limits at its end.
struct EditorSourceHeading: View {
    let name: String
    let title: String
    @Binding var limits: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text(title).font(.system(size: 12, weight: .semibold))
            Spacer(minLength: 0)
            EditorLink(title: limits ? String(localized: "Hide limits") : String(localized: "Limits & errors"),
                       id: name + ".limits") { limits.toggle() }
                .accessibilityValue(limits ? String(localized: "Expanded") : String(localized: "Collapsed"))
        }
        .frame(height: 24)
    }
}

/// The card with one row for each condition or step.
struct EditorRows<Content: View>: View {
    let count: Int
    @ViewBuilder let content: () -> Content
    @Environment(\.paperNestPalette) private var palette

    static func height(_ count: Int) -> CGFloat { min(max(73, CGFloat(count) * 38 + 9), 122) }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0, content: content)
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .id("rows")
            }
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: count) { old, new in
                if new > old { reader.scrollTo("rows", anchor: .bottom) }
            }
        }
        .frame(height: Self.height(count))
        .background(palette.panel, in: RoundedRectangle(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(palette.edge).allowsHitTesting(false) }
    }
}

/// One numbered row of the card.
struct EditorRow<Content: View>: View {
    let index: Int
    @ViewBuilder let content: () -> Content
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: String(index + 1)).font(.system(size: 11)).foregroundStyle(palette.dim)
                .frame(width: 16)
            content()
        }
        .frame(height: index == 0 ? 37 : 36)
        .padding(.top, index == 0 ? 0 : 2)
        .overlay(alignment: .top) {
            if index > 0 { Rectangle().fill(palette.subtle).frame(height: 1).padding(.top, 1) }
        }
    }
}

/// The small square buttons at the end of a row.
struct EditorRowButton: View {
    let symbol: String
    let title: String
    let id: String
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 9, weight: .medium))
                .foregroundStyle(palette.dim)
                .frame(width: 23, height: 23)
                .background(palette.subtle, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.49)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityIdentifier(id)
    }
}

/// The code or text box of an editor.
struct EditorSourceBox: View {
    @Binding var text: String
    let label: String
    let id: String
    let undo: UndoManager
    let onRun: () -> Void
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        RecipeTextView(text: $text, label: label, identifier: id, onRun: onRun, history: undo, highlightsSource: true)
            .padding(1).frame(height: 131)
            .editorSurface()
    }
}

/// What the code takes and returns, with the examples of a failing test. Debug only.
#if DEBUG && COPYFROST_CODE_TOOLS
struct EditorCodeTools: View {
    enum Example: String { case type, limit, restore }
    let name: String
    let note: String
    let action: (Example) -> Void
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        HStack(spacing: 12) {
            Text(note).font(.system(size: 11.5)).foregroundStyle(palette.dim)
            Spacer(minLength: 0)
            EditorLink(title: "Type error", id: name + ".typeError") { action(.type) }
            EditorLink(title: "Limit error", id: name + ".limitError") { action(.limit) }
            EditorLink(title: "Restore example", id: name + ".restore") { action(.restore) }
        }
        .frame(height: 16)
        .padding(.horizontal, 2).padding(.top, 7)
    }
}
#endif

/// Everything from "Test sample" to the privacy line. Both editors test the same way.
struct EditorTest<Fields: View, Result: View>: View {
    let name: String
    @Binding var sample: String
    /// Spoken with the Result label, because the box shows the state by color and text only.
    var status: String?
    var running = false
    let onAnother: () -> Void
    let onRun: () -> Void
    /// More of the sample than its text, above the input.
    @ViewBuilder let fields: () -> Fields
    @ViewBuilder let result: () -> Result
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("Test sample").font(.system(size: 12, weight: .semibold))
                EditorLink(title: String(localized: "Try another"), id: name + ".another", action: onAnother)
                Spacer(minLength: 0)
                Button(action: onRun) {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill").font(.system(size: 10)).frame(width: 14)
                        Text("Run test")
                    }
                }
                .buttonStyle(ReviewButtonStyle(compact: true, rowHeight: 25, minWidth: 86))
                .keyboardShortcut(.return, modifiers: .command)
                .help("Run test (⌘↩)")
                .accessibilityLabel("Run test")
                .accessibilityIdentifier(name + ".run")
                .disabled(running)
            }
            .frame(height: 25).padding(.bottom, 8)
            fields()
            EditorLabel(String(localized: "Input")).padding(.bottom, 6)
            RecipeTextView(text: $sample, label: String(localized: "Sample text"), identifier: name + ".sample", onRun: onRun)
                .padding(1).frame(height: 86).editorSurface()
            EditorLabel(String(localized: "Result")).padding(.top, 10).padding(.bottom, 6)
                .accessibilityLabel([String(localized: "Result"), status].compactMap { $0 }.joined(separator: " · "))
                .accessibilityIdentifier(name + ".status")
            ScrollView {
                result().font(.system(size: 12))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10).padding(.vertical, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: 86).editorSurface()
            .accessibilityIdentifier(name + ".output")
            HStack(spacing: 7) {
                Image(systemName: "checkmark.shield").font(.system(size: 13)).frame(width: 16, height: 16)
                    .accessibilityHidden(true)
                Text("Only the test sample is used. Protected records are excluded.")
                    .font(.system(size: 11.5))
                    .accessibilityIdentifier(name + ".guidance")
            }
            .foregroundStyle(palette.dim)
            .frame(height: 16).padding(.top, 20)
        }
    }
}

/// A finished or missing result: an icon, a short bold word and a sentence.
struct EditorOutcome: View {
    enum Kind { case pass, neutral, failure }
    let kind: Kind
    var word: String?
    let text: String
    let id: String
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette

    /// The system green is too pale for text on the light plate.
    static func passed(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0x51 / 255, green: 0xd8 / 255, blue: 0x84 / 255)
                        : Color(red: 0x08 / 255, green: 0x78 / 255, blue: 0x45 / 255)
    }

    var body: some View {
        let color = switch kind {
        case .pass: Self.passed(scheme)
        case .neutral: palette.dim
        case .failure: palette.danger
        }
        let symbol = switch kind {
        case .pass: "checkmark.circle.fill"
        case .neutral: "info.circle"
        case .failure: "exclamationmark.triangle"
        }
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: symbol).font(.system(size: 12)).frame(width: 16).accessibilityHidden(true)
            if let word {
                Text(word).fontWeight(.medium).accessibilityIdentifier(id)
                Text(text)
            } else {
                Text(text).accessibilityIdentifier(id)
            }
        }
        .foregroundStyle(color)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The text before the first test.
struct EditorHint: View {
    let text: String
    let id: String
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        Text(text).font(.system(size: 11.5)).foregroundStyle(palette.dim).accessibilityIdentifier(id)
            .padding(.top, 1.5)
    }
}

/// The card under "Limits & errors".
struct EditorLimits<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Local limits").fontWeight(.semibold)
            Group(content: content).foregroundStyle(palette.dim).lineSpacing(2)
        }
        .font(.system(size: 12))
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 13).padding(.vertical, 11)
        .background(palette.panel, in: RoundedRectangle(cornerRadius: 11))
        .overlay { RoundedRectangle(cornerRadius: 11).strokeBorder(palette.edge).allowsHitTesting(false) }
        .padding(.top, 8)
    }
}

private struct EditorSurface: ViewModifier {
    let raised: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette

    func body(content: Content) -> some View {
        content.background(raised || scheme == .dark ? palette.field : palette.plate,
                           in: RoundedRectangle(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(palette.edge).allowsHitTesting(false) }
    }
}

extension View {
    /// In Light only the name field is white. The other boxes have the color of the sheet.
    func editorSurface(raised: Bool = false) -> some View { modifier(EditorSurface(raised: raised)) }

    /// A one-line text field in the look of the editors.
    func editorField(height: CGFloat, size: CGFloat = 12, raised: Bool = false) -> some View {
        textFieldStyle(.plain).font(.system(size: size))
            .padding(.horizontal, 9).frame(height: height).editorSurface(raised: raised)
    }
}
#endif
