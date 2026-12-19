// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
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
                    color = .secondary
                } else if token.first == "\"" || token.first == "'" {
                    color = .orange
                } else if token.first?.isNumber == true || token.first == "-" {
                    color = .blue
                } else {
                    color = .purple
                }
                result[target].foregroundColor = color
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

    private static let literal = #""(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|-?\b\d+(?:\.\d+)?\b"#
    private static let swift = try? NSRegularExpression(
        pattern: #"//[^\n]*|\b(?:let|var|func|static|public|private|import|return|if|else|guard|case|switch|struct|class|protocol|enum|extension|actor|async|await|throw|throws|try|true|false|nil|for|in)\b|"# + literal)
    private static let python = try? NSRegularExpression(
        pattern: #"#[^\n]*|\b(?:async|await|def|from|import|class|if|else|elif|for|in|None|while|return|lambda|and|or|not|True|False|with|as|try|except|raise)\b|"# + literal)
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

struct PreviewTextView: View {
    let source: String
    let syntax: TextSyntax?
    let markdown: Bool
    var search = ""
    var sensitive = false

    var body: some View {
        ScrollView {
            Group {
                if markdown && !sensitive && source.utf8.count <= 128 * 1024 {
                    MarkdownBody(text: source, search: search)
                } else if sensitive {
                    Text(verbatim: source).accessibilityHidden(true)
                } else {
                    Text(PreviewText.styled(source, syntax: syntax, search: search))
                        .font(.system(.body, design: syntax == nil ? .default : .monospaced))
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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

    var body: some View {
        let blocks = MarkdownBlock.parse(text)
        LazyVStack(alignment: .leading, spacing: 7) {
            ForEach(blocks.indices, id: \.self) { index in
                block(blocks[index])
            }
        }
    }

    @ViewBuilder private func block(_ block: MarkdownBlock) -> some View {
        switch block.style {
        case .heading(let level):
            inline(block.text).font(level == 1 ? .title2.bold() : .headline)
        case .quote:
            HStack {
                Rectangle().fill(.secondary).frame(width: 2)
                inline(block.text).italic().foregroundStyle(.secondary)
            }
        case .code(let language):
            Text(PreviewText.styled(block.text, syntax: language, search: search))
                .font(.system(.callout, design: .monospaced))
                .padding(8).background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
        case .bullet, .prose: inline(block.text)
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
            else { piece.inlinePresentationIntent = .code }
            value.append(piece)
            rest = rest[range.upperBound...]
            budget -= 1
        }
        value.append(AttributedString(String(rest)))
        return Text(value)
    }
}
#endif
