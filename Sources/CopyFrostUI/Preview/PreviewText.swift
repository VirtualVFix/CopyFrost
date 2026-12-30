// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import AppKit
import SwiftUI
import CopyFrostCore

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
        return start.range(of: #"(?m)^[ \t]*(?:#{1,6}[ \t]+|[-*+][ \t]+|[0-9]{1,9}\.[ \t]+|>[ \t]+|```)"#,
                           options: .regularExpression) != nil || MarkdownInline.matches(start)
    }

    static func styled(_ source: String, syntax: TextSyntax?, search: String = "",
                       link: Color = .accentColor) -> AttributedString {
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
        if syntax == nil {
            for range in addressRanges(in: source) {
                guard let target = Range(range, in: result) else { continue }
                result[target].foregroundColor = link
                result[target].underlineStyle = Text.LineStyle(pattern: .solid)
            }
        }
        highlight(search, in: source, result: &result)
        return result
    }

    /// A search match keeps the text's weight, so it does not move while the user types.
    static func mark(_ range: Range<AttributedString.Index>, in result: inout AttributedString) {
        result[range].backgroundColor = Color(.sRGB, red: 246/255, green: 191/255, blue: 70/255, opacity: 0.28)
        result[range].underlineStyle = Text.LineStyle(pattern: .solid,
            color: Color(.sRGB, red: 233/255, green: 170/255, blue: 28/255))
    }

    fileprivate static func highlight(_ search: String, in source: String, result: inout AttributedString) {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        var rest = source.startIndex..<source.endIndex
        var matches = 0
        while matches < 1024, let match = source.range(of: query, options: [.literal, .caseInsensitive], range: rest),
              !match.isEmpty, let indices = Range(match, in: result) {
            mark(indices, in: &result)
            rest = match.upperBound..<source.endIndex
            matches += 1
        }
    }

    private static let address = try? NSRegularExpression(pattern: #"(?i)\bhttps?://[^\s<>"\[\]()]*[^\s<>"\[\]().,;:!?'’]"#)

    private static func addressRanges(in source: String) -> [Range<String.Index>] {
        guard source.utf8.count <= 128 * 1024, source.contains("://"), let address else { return [] }
        let matches = address.matches(in: source, range: NSRange(source.startIndex..., in: source))
        return matches.prefix(128).compactMap { Range($0.range, in: source) }
    }

    /// Validate the complete current field before opening. URL normalization can change the spelling.
    static func containsEmbeddedLink(_ candidate: String, in source: String) -> Bool {
        embeddedLinkRanges(in: source).contains { source[$0].utf8.elementsEqual(candidate.utf8) }
    }

    fileprivate static func embeddedLinkRanges(in source: String) -> [Range<String.Index>] {
        let ranges = addressRanges(in: source)
        guard !ranges.isEmpty, !markdown(source), language(source) == nil,
              source.range(of: #"<(?:[!?/]|[a-zA-Z][a-zA-Z0-9-]*(?:\s|/?>))"#, options: .regularExpression) == nil
        else { return [] }
        return ranges.filter { range in
            let raw = String(source[range])
            guard !raw.contains("\\"), let url = URL(string: raw),
                  let scheme = url.scheme?.lowercased(), url.host?.isEmpty == false else { return false }
            return scheme == "http" || scheme == "https"
        }
    }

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
    /// The design's editor switch is a little narrower than the reader's.
    var segmentWidth: CGFloat = 58
    var onActivate: (() -> Void)? = nil

    var body: some View {
        ModeSegments(title: title, first: String(localized: "Raw"), second: String(localized: "Preview"),
                     segmentWidth: segmentWidth,
                     secondSelected: $preview, onActivate: onActivate)
    }
}

/// Keep arrow handling local to this picker. A Settings scroll view otherwise
/// consumes left/right before a SwiftUI key handler can change the selection.
private struct ModeKeyboardTarget: NSViewRepresentable {
    @MainActor final class Focus {
        let id = UUID()
        weak var field: Field?

        func resign() {
            guard let field, let window = field.window, window.firstResponder === field else { return }
            window.makeFirstResponder(nil)
        }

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
        var onActivate: (() -> Void)?
        override var acceptsFirstResponder: Bool { enabled }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func becomeFirstResponder() -> Bool {
            guard super.becomeFirstResponder() else { return false }
            if onActivate != nil {
                highlight?.wrappedValue = PreviewControlFocus.isTabFocus(in: window)
            } else if NSApp.currentEvent?.type == .keyDown {
                highlight?.wrappedValue = true
            }
            return true
        }

        override func resignFirstResponder() -> Bool {
            guard super.resignFirstResponder() else { return false }
            if highlight?.wrappedValue == true { highlight?.wrappedValue = false }
            return true
        }

        override func keyDown(with event: NSEvent) {
            guard enabled, event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty else {
                super.keyDown(with: event)
                return
            }
            if [123, 124].contains(event.keyCode) {
                highlight?.wrappedValue = true
                onArrow?(event.keyCode == 124)
            } else if let onActivate, highlight?.wrappedValue == true, [36, 49, 76].contains(event.keyCode) {
                if !event.isARepeat { onActivate() }
            } else {
                super.keyDown(with: event)
            }
        }
    }

    let focus: Focus
    let enabled: Bool
    @Binding var highlighted: Bool
    let onActivate: (() -> Void)?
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
        field.onActivate = onActivate
    }

    static func dismantleNSView(_ field: Field, coordinator: ()) {
        field.highlight = nil
        field.onArrow = nil
        field.onActivate = nil
    }
}

struct ModeSegments: View {
    let title: String
    let first: String
    let second: String
    var segmentWidth: CGFloat = 55
    @Binding var secondSelected: Bool
    var onActivate: (() -> Void)? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var enabled
    @Environment(\.layoutDirection) private var direction
    @Environment(\.paperNestPalette) private var palette
    @State private var keyboardFocus = false
    @State private var focus = ModeKeyboardTarget.Focus()

    var body: some View {
        EqualSegments(minimum: segmentWidth) {
            segment(first, value: false)
            segment(second, value: true)
        }
        .padding(2)
        .background(palette.subtle, in: RoundedRectangle(cornerRadius: 7))
        .overlay {
            if contrast == .increased {
                RoundedRectangle(cornerRadius: 7).strokeBorder(palette.edge).allowsHitTesting(false)
            }
        }
        .fixedSize()
        .background {
            ModeKeyboardTarget(focus: focus, enabled: enabled, highlighted: $keyboardFocus,
                               onActivate: onActivate) { right in
                select(right == (direction == .leftToRight))
            }
        }
        .preference(key: StripKeyboardFocus.self, value: previewFocus)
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

    private var previewFocus: StripKeyboardFocus? {
        guard keyboardFocus, enabled, onActivate != nil else { return nil }
        return StripKeyboardFocus(id: focus.id, isPreview: true) { focus.resign() }
    }

    private func select(_ value: Bool) {
        guard enabled else { return }
        if secondSelected != value { secondSelected = value }
    }

    private func segment(_ label: String, value: Bool) -> some View {
        let selected = secondSelected == value
        let shape = RoundedRectangle(cornerRadius: 6)
        return Button {
            focus.selectByPointer()
            select(value)
        } label: {
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(selected ? Color.primary : palette.dim)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: 23)
                .background {
                    if selected {
                        shape.fill(scheme == .dark ? Color.white.opacity(0.14) : Color.white)
                            .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
                            .overlay { if contrast == .increased { shape.strokeBorder(.primary.opacity(0.5)) } }
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Segments of one width: the design's, or that of the longest label when a translation needs more.
private struct EqualSegments: Layout {
    let minimum: CGFloat

    private func width(_ subviews: Subviews) -> CGFloat {
        DesignWidth(minimum, padding: 9, margin: 3).fitting(subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: width(subviews) * CGFloat(subviews.count),
               height: subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = width(subviews)
        for (index, segment) in subviews.enumerated() {
            segment.place(at: CGPoint(x: bounds.minX + CGFloat(index) * width, y: bounds.minY),
                          proposal: ProposedViewSize(width: width, height: bounds.height))
        }
    }
}

struct MarkdownModeBar: View {
    @Binding var preview: Bool

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                Text("Markdown").font(.system(size: 11.5, weight: .medium)).foregroundStyle(DimInk())
                    .accessibilityIdentifier("preview.markdown.label")
                Spacer(minLength: 0)
                PreviewModePicker(title: "Markdown", preview: $preview, onActivate: { preview.toggle() })
                    .accessibilityIdentifier("preview.markdown.mode")
            }
            HistoryRule()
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

/// A scroll view whose source block, a quiet fill with a one point edge, stays whole: it ends with
/// its text, or with the space it has, and then the text scrolls inside it.
private struct SourceBlockScroll<Content: View>: View {
    let block: Bool
    @ViewBuilder let content: Content
    @Environment(\.paperNestPalette) private var palette
    @State private var height: CGFloat = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        ScrollView {
            content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .background { if block { sized(shape.fill(palette.subtle)) } }
        .overlay { if block { sized(shape.strokeBorder(palette.edge)).allowsHitTesting(false) } }
    }

    private func sized(_ layer: some View) -> some View {
        GeometryReader { space in layer.frame(height: min(height, space.size.height)) }
    }
}

struct PreviewTextView: View {
    static let readingSize: CGFloat = 14

    @Environment(\.contentTypography) private var typography
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme
    let source: String
    let syntax: TextSyntax?
    let markdown: Bool
    var search = ""
    var sensitive = false
    var block = false
    var openLink: (() -> Void)?
    var openEmbeddedLink: ((String) -> Void)? = nil
    var selectable = true
    var inEditor = false
    var isCode = false

    var embeddedLinks: PreviewEmbeddedLinks? {
        guard let openEmbeddedLink, openLink == nil, selectable, !sensitive, !markdown, !block,
              !inEditor, !isCode, syntax == nil else { return nil }
        return PreviewEmbeddedLinks(source: source, search: search, open: openEmbeddedLink)
    }

    private var linkWell: Color {
        scheme == .dark ? palette.subtle : Color(.sRGB, red: 233/255, green: 233/255, blue: 238/255)
    }

    private var rendersMarkdown: Bool { markdown && source.utf8.count <= 128 * 1024 }

    private var isSourceBlock: Bool {
        !sensitive && openLink == nil && !rendersMarkdown && !inEditor
            && (block || isCode || syntax != nil || markdown)
    }

    var body: some View {
        SourceBlockScroll(block: isSourceBlock) {
            Group {
                if sensitive {
                    Text(verbatim: source).font(typography.font(at: 13, monospaced: isCode))
                        .accessibilityHidden(true)
                } else if let openLink {
                    previewButton(action: openLink) {
                        Text(PreviewText.styled(source, syntax: nil, search: search, link: palette.link))
                            .font(typography.font(at: Self.readingSize)).lineSpacing(5)
                            .foregroundStyle(palette.link).underline()
                            .multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.plain)
                    .help("Open link")
                    .accessibilityAddTraits(.isLink)
                    .accessibilityIdentifier("preview.link")
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(linkWell, in: RoundedRectangle(cornerRadius: 8))
                } else if rendersMarkdown {
                    MarkdownBody(text: source, search: search, typography: typography)
                } else if block || isCode || syntax != nil || markdown {
                    let code = original.font(typography.sourceFont(isCode: isCode || syntax != nil)).lineSpacing(4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if inEditor { code }
                    else { code.padding(.horizontal, 12).padding(.vertical, 14).accessibilityIdentifier("preview.source") }
                } else if let embeddedLinks {
                    embeddedLinks.font(typography.font(at: Self.readingSize)).lineSpacing(5).padding(.vertical, 3)
                } else {
                    original.font(typography.font(at: Self.readingSize)).lineSpacing(5).padding(.vertical, 3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private var original: some View {
        let text = Text(PreviewText.styled(source, syntax: syntax, search: search, link: palette.link))
        if selectable { text.textSelection(.enabled) }
        else { text.textSelection(.disabled) }
    }
}

/// Keep one selectable Text. Only the glyphs tagged here can invoke the row's review action.
struct PreviewEmbeddedLinks: View {
    private struct Address: TextAttribute {
        let index: Int
    }

    private struct Match {
        let raw: String
        let range: Range<AttributedString.Index>
    }

    let content: AttributedString
    private let matches: [Match]
    private let open: (String) -> Void
    @Environment(\.paperNestPalette) private var palette

    init?(source: String, search: String, open: @escaping (String) -> Void) {
        let ranges = PreviewText.embeddedLinkRanges(in: source)
        guard !ranges.isEmpty else { return nil }
        let value = PreviewText.styled(source, syntax: nil, search: search)
        var matches: [Match] = []
        for range in ranges {
            guard let styledRange = Range(range, in: value) else { return nil }
            matches.append(Match(raw: String(source[range]), range: styledRange))
        }
        content = value
        self.matches = matches
        self.open = open
    }

    func activate(_ index: Int) {
        guard matches.indices.contains(index) else { return }
        open(matches[index].raw)
    }

    private var field: Text {
        var text = Text(verbatim: "")
        var cursor = content.startIndex
        for (index, match) in matches.enumerated() {
            let range = match.range
            let prefix = Text(AttributedString(content[cursor..<range.lowerBound]))
            var address = AttributedString(content[range])
            address.foregroundColor = palette.link
            let link = Text(address).customAttribute(Address(index: index))
            text = Text("\(text)\(prefix)\(link)")
            cursor = range.upperBound
        }
        let suffix = Text(AttributedString(content[cursor..<content.endIndex]))
        return Text("\(text)\(suffix)")
    }

    var body: some View {
        field.textSelection(.enabled)
            .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                GeometryReader { geometry in
                    let targets = fragments(in: layouts, geometry: geometry)
                    ForEach(targets.indices, id: \.self) { index in
                        let fragment = targets[index]
                        let rect = fragment.rect
                        previewButton(focusable: fragment.first) { activate(fragment.address) } label: {
                            Color.clear.frame(width: rect.width, height: rect.height)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Open link")
                        .accessibilityLabel(Text(verbatim: matches[fragment.address].raw))
                        .accessibilityAddTraits(.isLink)
                        .accessibilityIdentifier(fragment.address == 0 ? "preview.link" : "preview.link.\(fragment.address)")
                        .accessibilityHidden(!fragment.first)
                        .position(x: rect.midX, y: rect.midY)
                    }
                }
            }
    }

    private struct Fragment {
        let address: Int
        let first: Bool
        var rect: CGRect
    }

    private func fragments(in layouts: Text.LayoutKey.Value, geometry: GeometryProxy) -> [Fragment] {
        var result: [Fragment] = []
        var seen = Set<Int>()
        for anchored in layouts {
            let origin = geometry[anchored.origin]
            for line in anchored.layout {
                let start = result.count
                for run in line {
                    guard let tag = run[Address.self], matches.indices.contains(tag.index) else { continue }
                    let rect = run.typographicBounds.rect.offsetBy(dx: origin.x, dy: origin.y)
                    guard !rect.isEmpty else { continue }
                    // Search highlighting can split a single line of a URL into several runs.
                    if result.count > start, let last = result.indices.last, result[last].address == tag.index {
                        result[last].rect = result[last].rect.union(rect)
                    } else {
                        result.append(Fragment(address: tag.index, first: seen.insert(tag.index).inserted, rect: rect))
                    }
                }
            }
        }
        return result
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
            if (1...6).contains(level), clean.dropFirst(level).first?.isWhitespace == true {
                let heading = clean.dropFirst(level).drop(while: \.isWhitespace)
                result.append(Self(style: .heading(level), text: String(heading)))
            } else if clean.hasPrefix(">") {
                result.append(Self(style: .quote, text: String(clean.dropFirst()).trimmingCharacters(in: .whitespaces)))
            } else if let marker = listMarker(clean) {
                let content = clean.dropFirst(marker.count).drop(while: \.isWhitespace)
                let prefix = content.prefix(4).lowercased()
                let task = prefix == "[ ] " || prefix == "[x] "
                let ordinary = marker.last == "." ? marker : "•"
                let label = prefix == "[ ] " ? "☐" : prefix == "[x] " ? "☑" : ordinary
                result.append(Self(style: .bullet, text: label + " " + String(content.dropFirst(task ? 4 : 0))))
            } else if !clean.isEmpty {
                result.append(Self(style: .prose, text: line))
            }
        }
        if fenced { result.append(Self(style: .code(language), text: code.joined(separator: "\n"))) }
        return result
    }

    private static func listMarker(_ line: String) -> String? {
        let token = line.prefix(11).prefix { !$0.isWhitespace }
        guard line.dropFirst(token.count).first?.isWhitespace == true else { return nil }
        if token == "-" || token == "+" || token == "*" { return String(token) }
        guard (2...10).contains(token.count), token.last == ".",
              token.dropLast().allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return String(token)
    }
}

private struct MarkdownBody: View {
    let text: String
    let search: String
    let typography: ContentTypography
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        let blocks = MarkdownBlock.parse(text)
        LazyVStack(alignment: .leading, spacing: 5) {
            ForEach(blocks.indices, id: \.self) { index in
                block(blocks[index])
            }
        }
        .font(typography.font(at: 14)).lineSpacing(4)
        .textRenderer(InlineCodeBoxes(fill: palette.subtle))
    }

    @ViewBuilder private func block(_ block: MarkdownBlock) -> some View {
        switch block.style {
        case .heading(let level):
            inline(block.text)
                .font(typography.font(at: level == 1 ? 20 : level == 2 ? 16 : 14).weight(.semibold))
                .padding(.top, level == 1 ? 0 : 8).padding(.bottom, 4)
        case .quote:
            inline(block.text).foregroundStyle(palette.dim)
                .padding(.vertical, 5).padding(.leading, 14)
                .overlay(alignment: .leading) { Rectangle().fill(palette.link).frame(width: 3) }
                .padding(.top, 2.5)
        case .code(let language):
            Text(PreviewText.styled(block.text, syntax: language, search: search))
                .font(typography.sourceFont(isCode: true))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(9).previewField(radius: 4)
        case .bullet:
            let marker = block.text.prefix { !$0.isWhitespace }
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text(verbatim: String(marker)).foregroundStyle(palette.link).frame(minWidth: 12, alignment: .leading)
                inline(String(block.text.dropFirst(marker.count + 1)))
            }
            .padding(.leading, 4)
            // With the stack's spacing, list lines are 22 high and 9 apart.
            .frame(minHeight: 22).padding(.vertical, 2)
            .accessibilityElement(children: .combine)
        case .prose: inline(block.text)
        }
    }

    private func inline(_ line: String) -> Text {
        let value = MarkdownInline.render(line, search: search, typography: typography, link: palette.link)
        return value.runs.reduce(Text(verbatim: "")) { text, run in
            var piece = Text(AttributedString(value[run.range]))
            if run.inlinePresentationIntent == .code { piece = piece.customAttribute(InlineCode()) }
            return Text("\(text)\(piece)")
        }
    }
}

private struct InlineCode: TextAttribute {}

/// Draws a rounded, padded box behind inline code. An attributed background has neither.
private struct InlineCodeBoxes: TextRenderer {
    let fill: Color

    var displayPadding: EdgeInsets { EdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 4) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            var box = CGRect.null
            func close() {
                guard !box.isNull else { return }
                context.fill(Path(roundedRect: box.insetBy(dx: -4, dy: -1.5), cornerRadius: 4), with: .color(fill))
                box = .null
            }
            for run in line {
                if run[InlineCode.self] == nil { close() } else { box = box.union(run.typographicBounds.rect) }
            }
            close()
            context.draw(line)
        }
    }
}

enum MarkdownInline {
    // Keep destinations and image data out of Text, including its accessibility representation.
    private static let token = try? NSRegularExpression(pattern:
        #"(?:!?\[([^\[\]\r\n]*)\]\((?:[^()\r\n]|\([^()\r\n]*\))*\)|`[^`\r\n]+`|\*\*[^*\r\n]+\*\*|__[^_\r\n]+__|\*(?!\s)[^*\r\n]+(?<!\s)\*|(?<!\w)_(?!\s)[^_\r\n]+(?<!\s)_(?!\w))"#)

    static func matches(_ text: String) -> Bool {
        token?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    static func render(_ line: String, search: String, typography: ContentTypography,
                       link: Color = .accentColor) -> AttributedString {
        var value = AttributedString()
        var cursor = line.startIndex
        let matches = token?.matches(in: line, range: NSRange(line.startIndex..., in: line)) ?? []
        for match in matches.prefix(100) {
            guard let range = Range(match.range, in: line) else { continue }
            value.append(AttributedString(String(line[cursor..<range.lowerBound])))
            let span = line[range]
            var piece: AttributedString
            if let label = Range(match.range(at: 1), in: line) {
                let prefix = span.first == "!" ? String(localized: "Image") + " · " : ""
                piece = AttributedString(prefix + String(line[label]))
                piece.foregroundColor = link
                piece.underlineStyle = Text.LineStyle(pattern: .solid)
            } else {
                let strong = span.hasPrefix("**") || span.hasPrefix("__")
                let count = strong ? 2 : 1
                piece = AttributedString(String(span.dropFirst(count).dropLast(count)))
                if span.first == "`" {
                    piece.inlinePresentationIntent = .code
                    piece.font = typography.sourceFont(isCode: true)
                } else {
                    piece.inlinePresentationIntent = strong ? .stronglyEmphasized : .emphasized
                }
            }
            value.append(piece)
            cursor = range.upperBound
        }
        value.append(AttributedString(String(line[cursor...])))
        if !search.isEmpty {
            PreviewText.highlight(search, in: String(value.characters), result: &value)
        }
        return value
    }
}
#endif
