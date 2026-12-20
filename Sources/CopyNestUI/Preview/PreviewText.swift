// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import AppKit
import SwiftUI
import CopyNestCore

extension TextSyntax {
    var name: String {
        switch self {
        case .swift: "Swift"
        case .python: "Python"
        case .html, .xml, .json, .yaml: rawValue.uppercased()
        }
    }
}

/// Styling operates on ranges of the original text. Neither markup nor links are loaded by a renderer.
enum PreviewText {
    static func language(_ text: String) -> TextSyntax? {
        guard text.utf8.count <= 64 * 1024 else { return nil }
        return TextSyntax.detect(text)
    }

    static func swatch(_ value: String) -> Color? {
        guard value.utf8.count < 512, let hex = try? TransformColorFormat.hex.convert(value),
              let bits = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        let rgba = hex.count == 7 ? (bits << 8) | 255 : bits
        func component(_ shift: Int) -> Double { Double((rgba >> shift) & 255) / 255 }
        return Color(.sRGB, red: component(24), green: component(16), blue: component(8), opacity: component(0))
    }

    static func markdown(_ text: String) -> Bool {
        let start = String(text.prefix(8192))
        return start.range(of: #"(?m)^(?:#{1,6}\s+|[-*+]\s+|\d+\.\s+|>\s+|```)|\*\*[^*\r\n]+\*\*|__[^_\r\n]+__|`[^`\r\n]+`|\[[^\]\r\n]+\]\([^)]+\)"#,
                           options: .regularExpression) != nil
    }

    static func styled(_ source: String, syntax: TextSyntax?, search: String = "") -> AttributedString {
        var result = AttributedString(source)
        guard source.utf8.count <= 128 * 1024 else { return result }
        if let syntax {
            let matches = lexer(for: syntax)?.matches(in: source, range: NSRange(source.startIndex..., in: source)) ?? []
            for match in matches.prefix(4096) {
                guard let range = Range(match.range, in: source),
                      let target = Range(range, in: result) else { continue }
                let token = source[range]
                let color: Color
                if token.hasPrefix("//") || token.hasPrefix("#") || token.hasPrefix("<!--") {
                    color = Ink.comment
                    result[target].inlinePresentationIntent = .emphasized
                } else if token.first == "\"" || token.first == "'" {
                    let tail = source[range.upperBound...].prefix(24).drop(while: \.isWhitespace)
                    color = tail.first == ":" ? Ink.key : Ink.string
                } else if token.first?.isNumber == true || token.first == "-" && token.count > 1 {
                    color = Ink.number
                } else if ["true", "false", "null", "nil", "True", "False", "None"].contains(String(token)) {
                    color = Ink.literal
                } else if syntax == .yaml || ((syntax == .html || syntax == .xml) && token.first?.isLetter == true) {
                    color = Ink.key
                } else if token.first?.isUppercase == true {
                    color = Ink.literal
                } else if token.first?.isLetter == true && source[range.upperBound...].first == "(" {
                    color = Ink.call
                } else if token.first?.isLetter == true || token.hasPrefix("<") || token.hasSuffix(">") {
                    color = Ink.keyword
                } else {
                    color = .secondary
                }
                result[target].foregroundColor = color
            }
        }
        if syntax == nil && source.contains("://") {
            // Color literal web addresses without making them actionable or loading a destination.
            let span = NSRange(source.startIndex..., in: source)
            for match in (address?.matches(in: source, range: span) ?? []).prefix(128) {
                guard let range = Range(match.range, in: source),
                      let target = Range(range, in: result) else { continue }
                result[target].foregroundColor = Color.accentColor
            }
        }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return result }
        var rest = source.startIndex..<source.endIndex
        var matches = 0
        while matches < 1024, let match = source.range(of: query, options: [.literal, .caseInsensitive], range: rest),
              !match.isEmpty, let indices = Range(match, in: result) {
            result[indices].backgroundColor = Color.yellow.opacity(0.35)
            result[indices].inlinePresentationIntent = .stronglyEmphasized
            rest = match.upperBound..<source.endIndex
            matches += 1
        }
        return result
    }

    private static let address = try? NSRegularExpression(pattern: #"(?i)\bhttps?://[^\s<>"\[\]()]*[^\s<>"\[\]().,;:!?'’]"#)

    enum Ink {
        static let key = color(0x1257ae, 0x82c3ff)
        static let keyword = color(0x9b1d65, 0xf79dcf)
        static let string = color(0x17603e, 0xa4deb7)
        static let literal = color(0x6934ad, 0xd3afff)
        static let call = color(0x00616e, 0x84d5db)
        static let number = color(0x994105, 0xffbc7b)
        static let comment = color(0x596475, 0x989faf)
        static let dim = color(0x535b69, 0xadb0bc)

        static func color(_ light: Int, _ dark: Int) -> Color {
            Color(nsColor: NSColor(name: nil) { appearance in
                let rgb = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
                return NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                               blue: CGFloat(rgb & 255) / 255, alpha: 1)
            })
        }
    }

    private static let literal = #""(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|-?\b\d+(?:\.\d+)?\b"#
    private static let code = literal + #"|\b[A-Z]\w*|\b\w+(?=\()|[{}\[\]():.,=]"#
    private static let swift = try? NSRegularExpression(
        pattern: #"//[^\n]*|\b(?:let|var|func|static|public|private|import|return|if|else|guard|case|switch|struct|class|protocol|enum|extension|actor|async|await|throw|throws|try|true|false|nil|for|in)\b|"# + code)
    private static let python = try? NSRegularExpression(
        pattern: #"#[^\n]*|\b(?:async|await|def|from|import|class|if|else|elif|for|in|None|while|return|lambda|and|or|not|True|False|with|as|try|except|raise)\b|"# + code)
    private static let markup = try? NSRegularExpression(
        pattern: #"<!--[^\n]*?-->|</?\??[a-zA-Z_][\w:.-]*|/?>|\b[\w:-]+(?=\s*=)|"# + literal)
    private static let json = try? NSRegularExpression(pattern: #"\b(?:true|false|null)\b|[\[\]{}:,]|"# + literal)
    private static let yaml = try? NSRegularExpression(
        pattern: #"(?m)^[ \t]*[-\w.]+(?=:)|#[^\n]*|\b(?:true|false|null)\b|"# + literal)

    private static func lexer(for syntax: TextSyntax) -> NSRegularExpression? {
        switch syntax {
        case .swift: swift
        case .python: python
        case .html, .xml: markup
        case .json: json
        case .yaml: yaml
        }
    }
}

struct PreviewModePicker: View {
    let title: String
    @Binding var preview: Bool

    var body: some View {
        ModeSegments(title: title, first: "Raw", second: "Preview", firstWidth: 40, secondSelected: $preview)
    }
}

/// Keep arrow handling local to this picker. A Settings scroll view otherwise
/// consumes left/right before a SwiftUI key handler can change the selection.
private struct ModeKeyboardTarget: NSViewRepresentable {
    @MainActor final class Focus {
        weak var field: Field?

        func selectByPointer() {
            guard let field, let window = field.window else { return }
            window.makeFirstResponder(field)
            field.highlight?.wrappedValue = false
        }
    }

    final class Field: NSView {
        var enabled = true
        var highlight: Binding<Bool>?
        var onArrow: ((Bool) -> Void)?
        override var acceptsFirstResponder: Bool { enabled }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func becomeFirstResponder() -> Bool {
            guard super.becomeFirstResponder() else { return false }
            if NSApp.currentEvent?.type == .keyDown { highlight?.wrappedValue = true }
            return true
        }

        override func resignFirstResponder() -> Bool {
            guard super.resignFirstResponder() else { return false }
            if highlight?.wrappedValue == true { highlight?.wrappedValue = false }
            return true
        }

        override func keyDown(with event: NSEvent) {
            guard enabled, [123, 124].contains(event.keyCode),
                  event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty else {
                super.keyDown(with: event)
                return
            }
            highlight?.wrappedValue = true
            onArrow?(event.keyCode == 124)
        }
    }

    let focus: Focus
    let enabled: Bool
    @Binding var highlighted: Bool
    let select: (Bool) -> Void

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.setAccessibilityElement(false)
        field.focusRingType = .none
        focus.field = field
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        field.enabled = enabled
        field.highlight = $highlighted
        field.onArrow = select
    }

    static func dismantleNSView(_ field: Field, coordinator: ()) {
        field.highlight = nil
        field.onArrow = nil
    }
}

struct ModeSegments: View {
    let title: String
    let first: String
    let second: String
    let firstWidth: CGFloat
    @Binding var secondSelected: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var enabled
    @Environment(\.layoutDirection) private var direction
    @State private var keyboardFocus = false
    @State private var focus = ModeKeyboardTarget.Focus()

    var body: some View {
        HStack(spacing: 2) {
            segment(first, value: false, width: firstWidth)
            segment(second, value: true, width: 100 - firstWidth)
        }
        .padding(3)
        .previewField(radius: 7)
        .fixedSize()
        .background {
            ModeKeyboardTarget(focus: focus, enabled: enabled, highlighted: $keyboardFocus) { right in
                select(right == (direction == .leftToRight))
            }
        }
        .overlay {
            if keyboardFocus {
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .accessibilityValue(secondSelected ? second : first)
    }

    private func select(_ value: Bool) {
        guard enabled else { return }
        if secondSelected != value { secondSelected = value }
    }

    private func segment(_ label: String, value: Bool, width: CGFloat) -> some View {
        let selected = secondSelected == value
        let shape = RoundedRectangle(cornerRadius: 5)
        return Button {
            focus.selectByPointer()
            select(value)
        } label: {
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(selected ? Color.primary : Color.secondary)
                .lineLimit(1)
                .frame(width: width, height: 20)
                .background {
                    if selected {
                        shape.fill(scheme == .dark ? Color.white.opacity(0.14) : Color.white)
                            .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
                            .overlay(shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.5 : 0.1)))
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct MarkdownModeBar: View {
    @Binding var preview: Bool

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                Text("Markdown").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.secondary)
                    .accessibilityIdentifier("preview.markdown.label")
                Spacer(minLength: 0)
                PreviewModePicker(title: "Markdown", preview: $preview)
                    .accessibilityIdentifier("preview.markdown.mode")
            }
            Divider()
        }
    }
}

extension View {
    func previewField(radius: CGFloat = 8) -> some View {
        modifier(PreviewField(radius: radius))
    }
}

private struct PreviewField: ViewModifier {
    let radius: CGFloat
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        let tint = scheme == .dark ? Color.black.opacity(0.24) : Color.white.opacity(0.68)
        content.background(reduceTransparency ? Color(nsColor: .textBackgroundColor) : tint, in: shape)
            .overlay {
                shape.strokeBorder(.secondary.opacity(contrast == .increased ? 0.55 : 0.2)).allowsHitTesting(false)
            }
    }
}

struct PreviewTextView: View {
    @Environment(\.contentTypography) private var typography
    let source: String
    let syntax: TextSyntax?
    let markdown: Bool
    var search = ""
    var sensitive = false
    var block = false
    var link = false
    var selectable = true
    var inEditor = false
    var isCode = false

    var body: some View {
        ScrollView {
            Group {
                if sensitive {
                    Text(verbatim: source).font(typography.font(at: 13, monospaced: isCode))
                        .accessibilityHidden(true)
                } else if markdown && source.utf8.count <= 128 * 1024 {
                    MarkdownBody(text: source, search: search, typography: typography)
                } else if block || isCode || syntax != nil || markdown {
                    let code = original.font(typography.sourceFont(isCode: isCode || syntax != nil)).lineSpacing(4.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if inEditor { code }
                    else { code.padding(13).previewField().accessibilityIdentifier("preview.source") }
                } else {
                    original.font(typography.font(at: 13.5)).lineSpacing(5)
                        .foregroundStyle(link ? Color.accentColor : Color.primary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private var original: some View {
        let text = Text(PreviewText.styled(source, syntax: syntax, search: search))
        if selectable { text.textSelection(.enabled) }
        else { text.textSelection(.disabled) }
    }
}

struct MarkdownBlock: Equatable {
    enum Style: Equatable { case heading(Int), bullet, quote, prose, code(TextSyntax?) }
    let style: Style
    let text: String

    static func parse(_ text: String) -> [Self] {
        var result: [Self] = []
        var code = [String]()
        var fenced = false
        var language: TextSyntax?
        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init) {
            let clean = line.trimmingCharacters(in: .whitespaces)
            if clean.hasPrefix("```") {
                if fenced {
                    result.append(Self(style: .code(language), text: code.joined(separator: "\n")))
                    code.removeAll()
                } else {
                    language = TextSyntax(rawValue: clean.dropFirst(3).trimmingCharacters(in: .whitespaces).lowercased())
                }
                fenced.toggle()
                continue
            }
            if fenced { code.append(line); continue }
            let level = clean.prefix(while: { $0 == "#" }).count
            if (1...6).contains(level), clean.dropFirst(level).first == " " {
                result.append(Self(style: .heading(level), text: String(clean.dropFirst(level + 1))))
            } else if clean.hasPrefix(">") {
                result.append(Self(style: .quote, text: String(clean.dropFirst()).trimmingCharacters(in: .whitespaces)))
            } else if ["- ", "* ", "+ "].contains(String(clean.prefix(2))) {
                let content = clean.dropFirst(2)
                let prefix = content.prefix(4).lowercased()
                let task = prefix == "[ ] " || prefix == "[x] "
                let label = prefix == "[ ] " ? "☐ " : prefix == "[x] " ? "☑ " : "• "
                result.append(Self(style: .bullet, text: label + String(content.dropFirst(task ? 4 : 0))))
            } else if !clean.isEmpty {
                result.append(Self(style: .prose, text: line))
            }
        }
        if fenced { result.append(Self(style: .code(language), text: code.joined(separator: "\n"))) }
        return result
    }
}

private struct MarkdownBody: View {
    let text: String
    let search: String
    let typography: ContentTypography

    var body: some View {
        let blocks = MarkdownBlock.parse(text)
        LazyVStack(alignment: .leading, spacing: 5) {
            ForEach(blocks.indices, id: \.self) { index in
                block(blocks[index])
            }
        }
        .font(typography.font(at: 13)).lineSpacing(4)
    }

    @ViewBuilder private func block(_ block: MarkdownBlock) -> some View {
        switch block.style {
        case .heading(let level):
            inline(block.text)
                .font(typography.font(at: level == 1 ? 20 : level == 2 ? 15 : 13).weight(.semibold))
                .padding(.top, level == 1 ? 0 : 8).padding(.bottom, 4)
        case .quote:
            inline(block.text).foregroundStyle(.secondary)
                .padding(.vertical, 4).padding(.leading, 12)
                .overlay(alignment: .leading) { Rectangle().fill(.secondary.opacity(0.4)).frame(width: 3) }
                .padding(.top, 6)
        case .code(let language):
            Text(PreviewText.styled(block.text, syntax: language, search: search))
                .font(typography.sourceFont(isCode: true))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(9).previewField(radius: 4)
        case .bullet:
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: String(block.text.prefix(1))).foregroundStyle(Color.accentColor).frame(minWidth: 14)
                inline(String(block.text.dropFirst(2)))
            }
            .accessibilityElement(children: .combine)
        case .prose: inline(block.text)
        }
    }

    private func inline(_ line: String) -> Text {
        var value = AttributedString()
        var rest = line[...]
        var budget = 100
        while budget > 0, let range = rest.range(of: #"\*\*[^*]+\*\*|__[^_]+__|`[^`]+`|\*[^*]+\*"#, options: .regularExpression) {
            value.append(AttributedString(String(rest[..<range.lowerBound])))
            let token = rest[range]
            let n = token.hasPrefix("**") || token.hasPrefix("__") ? 2 : 1
            var piece = AttributedString(String(token.dropFirst(n).dropLast(n)))
            if n == 2 { piece.inlinePresentationIntent = .stronglyEmphasized }
            else if token.first == "*" { piece.inlinePresentationIntent = .emphasized }
            else {
                piece.inlinePresentationIntent = .code
                piece.font = typography.sourceFont(isCode: true)
                piece.backgroundColor = Color.secondary.opacity(0.12)
            }
            value.append(piece)
            rest = rest[range.upperBound...]
            budget -= 1
        }
        value.append(AttributedString(String(rest)))
        return Text(value)
    }
}
#endif
