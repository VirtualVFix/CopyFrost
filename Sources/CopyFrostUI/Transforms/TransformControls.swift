// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import CopyFrostCore

enum TransformSurface {
    case plate, group, field
}

private struct Surface: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    let kind: TransformSurface
    let radius: CGFloat

    private var fill: Color {
        switch kind {
        case .plate:
            scheme == .dark ? Color(red: 0.133, green: 0.133, blue: 0.157)
                            : Color(red: 0.957, green: 0.957, blue: 0.969)
        case .group:
            scheme == .dark ? .white.opacity(0.055) : Color(red: 0.086, green: 0.125, blue: 0.224).opacity(0.05)
        case .field:
            scheme == .dark ? .black.opacity(0.24) : .white.opacity(0.68)
        }
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        content.background(fill, in: shape)
            .overlay {
                if radius > 0 {
                    shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.5 : 0.12))
                        .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    func transformSurface(_ kind: TransformSurface, radius: CGFloat = 0) -> some View {
        modifier(Surface(kind: kind, radius: radius))
    }
}

struct TransformTile: View {
    let symbol: String
    var tint: Color = .purple
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.56, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(tint.gradient, in: RoundedRectangle(cornerRadius: size * 0.23))
            .accessibilityHidden(true)
    }
}

struct TransformSwatch: View {
    let source: String

    var body: some View {
        if let color = PreviewText.swatch(source) {
            RoundedRectangle(cornerRadius: 4)
                .fill(color)
                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(.primary.opacity(0.2)) }
                .frame(width: 14, height: 14)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Original color")
                .accessibilityIdentifier("transform.swatch")
        }
    }
}

/// The gallery glyphs share a 24-unit view box, including their optical margins.
enum TransformIcon: View, Equatable {
    case terminal, text, document, code, keyboard, link, palette, picture, external
    case symbol(String)

    /// Library entries whose system symbol differs from the gallery's outline glyph.
    init?(librarySymbol: String) {
        switch librarySymbol {
        case "textformat": self = .text
        case "photo": self = .picture
        case "arrow.up.forward.square": self = .external
        default: return nil
        }
    }

    init(_ builtin: BuiltinTransform) {
        switch builtin {
        case .terminalLayout, .ansi: self = .terminal
        case .trimWhitespace, .straightQuotes, .cleanmd, .hyphens, .quote: self = .text
        case .stripRichText, .context, .cite, .fileName: self = .document
        case .jsonPretty, .jsonMinify, .fence, .extract: self = .code
        case .base64Encode, .base64Decode: self = .keyboard
        case .urlDecode, .linkmd: self = .link
        case .colorFormat, .cssToken: self = .palette
        case .prompt: self = .symbol("sparkle")
        case .unwrap, .bullets, .dedupe, .sort: self = .symbol("list.bullet")
        case .csv, .tablemd: self = .symbol("tablecells")
        case .imageMd: self = .symbol("photo")
        case .duration: self = .symbol("clock")
        case .timecode: self = .symbol("timer")
        case .srt: self = .symbol("video")
        case .untimed, .cueList: self = .symbol("music.note")
        }
    }

    var body: some View { sized(16) }

    func sized(_ side: CGFloat) -> some View {
        Group {
            if case .symbol(let name) = self {
                Image(systemName: name).font(.system(size: side * 0.75))
            } else {
                glyph.applying(CGAffineTransform(scaleX: side / 24, y: side / 24)).fill()
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }

    private var glyph: Path {
        var path = Path()
        func line(_ points: (CGFloat, CGFloat)...) {
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        }
        func stroke(_ width: CGFloat) -> Path {
            path.strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        switch self {
        case .symbol: return path
        case .external:
            line((12, 5), (5, 5))
            path.addQuadCurve(to: CGPoint(x: 3, y: 7), control: CGPoint(x: 3, y: 5))
            path.addLine(to: CGPoint(x: 3, y: 19))
            path.addQuadCurve(to: CGPoint(x: 5, y: 21), control: CGPoint(x: 3, y: 21))
            path.addLine(to: CGPoint(x: 17, y: 21))
            path.addQuadCurve(to: CGPoint(x: 19, y: 19), control: CGPoint(x: 19, y: 21))
            path.addLine(to: CGPoint(x: 19, y: 12))
            line((14, 3), (21, 3), (21, 10))
            line((21, 3), (10, 14))
            return stroke(1.7)
        case .terminal:
            path.addRoundedRect(in: CGRect(x: 2.5, y: 4, width: 19, height: 16),
                                cornerSize: CGSize(width: 3, height: 3))
            line((6, 9), (9, 12), (6, 15))
            line((12, 15), (17, 15))
            return stroke(1.7)
        case .text:
            line((5, 5), (5, 6), (19, 6), (19, 5))
            line((12, 6), (12, 19))
            line((9, 19), (15, 19))
            return stroke(1.7)
        case .document:
            line((6.5, 3), (13, 3), (17, 7), (17, 19.5))
            path.addQuadCurve(to: CGPoint(x: 15.5, y: 21), control: CGPoint(x: 17, y: 21))
            path.addLine(to: CGPoint(x: 6.5, y: 21))
            path.addQuadCurve(to: CGPoint(x: 5, y: 19.5), control: CGPoint(x: 5, y: 21))
            path.addLine(to: CGPoint(x: 5, y: 4.5))
            path.addQuadCurve(to: CGPoint(x: 6.5, y: 3), control: CGPoint(x: 5, y: 3))
            line((13, 3), (13, 7), (17, 7))
            return stroke(1.6)
        case .code:
            line((8, 8), (4, 12), (8, 16))
            line((16, 8), (20, 12), (16, 16))
            line((14, 6), (10, 18))
            return stroke(1.7)
        case .keyboard:
            path.addRoundedRect(in: CGRect(x: 3, y: 6.5, width: 18, height: 11),
                                cornerSize: CGSize(width: 2, height: 2))
            var keyboard = stroke(1.5)
            path = Path()
            for x: CGFloat in [6.5, 9.5, 12.5, 15.5] { line((x, 10), (x + 0.01, 10)) }
            line((8, 13.5), (16, 13.5))
            keyboard.addPath(stroke(1.6))
            return keyboard
        case .link:
            line((9.5, 14.5), (14.5, 9.5))
            line((11, 7.5), (12.6, 6))
            path.addCurve(to: CGPoint(x: 18, y: 11), control1: CGPoint(x: 16, y: 2.5),
                          control2: CGPoint(x: 21.5, y: 7.5))
            path.addLine(to: CGPoint(x: 16.4, y: 12.5))
            line((13, 16.5), (11.4, 18))
            path.addCurve(to: CGPoint(x: 6, y: 13), control1: CGPoint(x: 8, y: 21.5),
                          control2: CGPoint(x: 2.5, y: 16.5))
            path.addLine(to: CGPoint(x: 7.6, y: 11.5))
            return stroke(1.8)
        case .picture:
            path.addRoundedRect(in: CGRect(x: 3, y: 4.5, width: 18, height: 15),
                                cornerSize: CGSize(width: 3, height: 3))
            path.addEllipse(in: CGRect(x: 7, y: 8, width: 3, height: 3))
            line((4, 17.5), (9, 13), (12.5, 16), (16, 12.5), (20.5, 16.5))
            return stroke(1.6)
        case .palette:
            path.move(to: CGPoint(x: 12, y: 3))
            path.addArc(center: CGPoint(x: 12, y: 12), radius: 9, startAngle: .degrees(-90),
                        endAngle: .degrees(-270), clockwise: true)
            path.addCurve(to: CGPoint(x: 13.5, y: 19), control1: CGPoint(x: 13.2, y: 21),
                          control2: CGPoint(x: 13.8, y: 20))
            path.addCurve(to: CGPoint(x: 15.5, y: 16.6), control1: CGPoint(x: 13.1, y: 17.6),
                          control2: CGPoint(x: 14.1, y: 16.6))
            path.addLine(to: CGPoint(x: 18, y: 16.6))
            path.addQuadCurve(to: CGPoint(x: 21, y: 13.6), control: CGPoint(x: 21, y: 16.6))
            path.addCurve(to: CGPoint(x: 12, y: 3), control1: CGPoint(x: 21.5, y: 7.5),
                          control2: CGPoint(x: 17.5, y: 3))
            var palette = stroke(1.6)
            for (x, y) in [(7.5, 11.0), (10.0, 7.5), (14.5, 7.5)] {
                palette.addEllipse(in: CGRect(x: x - 1.2, y: y - 1.2, width: 2.4, height: 2.4))
            }
            return palette
        }
    }
}

struct TransformRow<Control: View>: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let title: String
    var note: String? = nil
    var icon: TransformIcon? = nil
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                if let icon {
                    HStack(spacing: 9) {
                        icon.foregroundStyle(contrast == .increased ? Color.primary : PreviewText.Ink.dim)
                        Text(title)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(.isStaticText)
                } else {
                    Text(title)
                }
                if let note {
                    Text(note).font(.system(size: 11.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control()
        }
        .font(.system(size: 12.5))
        .padding(.horizontal, 12).padding(.vertical, 10)
    }
}

struct TerminalWidthPicker: View {
    @Binding var width: TerminalWidth
    var forReview = false
    @State private var custom = ""
    @State private var editing = false

    private var valid: Int? {
        guard custom.allSatisfy({ $0.isASCII && $0.isNumber }),
              let n = Int(custom), n > 0 else { return nil }
        return n
    }

    private func columns(_ count: Int) -> String {
        count == 1 ? String(localized: "1 column") : String(localized: "\(count) columns")
    }

    private var current: String { width.columnCount.map(columns) ?? String(localized: "Keep paragraphs") }

    @ViewBuilder private var choices: some View {
        Button("Keep paragraphs") { width = .keepParagraphs }
        ForEach([72, 80, 100, 120], id: \.self) { n in
            Button(columns(n)) { width = .columns(n) }
        }
        Button("Custom…") {
            custom = String(width.columnCount ?? 80)
            editing = true
        }
    }

    var body: some View {
        // Settings rows draw their popups lower than the review window does.
        MenuField(title: String(localized: "Line width"), value: current, height: forReview ? 28 : 25,
                  fill: forReview ? \.panel : \.chrome) { choices }
        .frame(width: forReview ? 129 : 131)
        .accessibilityLabel("Line width")
        .accessibilityValue(current)
        .accessibilityIdentifier("transform.width")
        .sheet(isPresented: $editing) { customWidth }
    }

    private var customWidth: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                TransformTile(symbol: "terminal", size: 35)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Custom line width").font(.system(size: 16, weight: .bold))
                    Text(forReview ? String(localized: "For this result only") : String(localized: "Default for Terminal copies"))
                        .foregroundStyle(.secondary)
                }
            }
            HStack {
                Text("Columns").fontWeight(.medium)
                Spacer()
                TextField("Columns", text: $custom)
                    .frame(width: 105)
                    .accessibilityIdentifier("transform.width.columns")
            }
            widthSample
            Text("Words and URLs stay intact even if they exceed the selected width.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { editing = false }
                    .buttonStyle(ReviewButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(forReview ? String(localized: "Use width") : String(localized: "Save width")) {
                    guard let valid else { return }
                    width = .columns(valid)
                    editing = false
                }
                .buttonStyle(ReviewButtonStyle(primary: true))
                .disabled(valid == nil)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("transform.width.apply")
            }
        }
        .font(.system(size: 12))
        .padding(20).frame(width: 360)
        .transformSurface(.plate)
    }

    private func sampleOutput(columns: Int) -> String? {
        let sample = String(localized: "Reviewed the menu, keyboard shortcuts and history preview. The default width stays in place until you save a new one.",
                            comment: "Made-up sample text. Keep line breaks, tabs and markers.")
        var options = TransformOptions()
        options.terminalWidth = .columns(columns)
        return try? BuiltinTransform.terminalLayout.apply(sample, options: options)
    }

    @ViewBuilder private var widthSample: some View {
        if let valid, let preview = sampleOutput(columns: valid) {
            Text("Sample · \(lineCountLabel(preview)) at \(columns(valid))").foregroundStyle(.secondary)
            TransformPreviewText(text: preview, maxHeight: 138, terminal: true)
                .accessibilityIdentifier("transform.width.sample")
        } else {
            Text("Enter a positive whole number of columns.").foregroundStyle(.red)
                .accessibilityIdentifier("transform.width.error")
        }
    }
}

func lineCountLabel(_ text: String) -> String {
    let count = text.utf8.count(where: { $0 == 10 }) + 1
    return count == 1 ? String(localized: "1 line") : String(localized: "\(count) lines")
}

struct ColorFormatPicker: View {
    @Binding var format: TransformColorFormat
    var title = String(localized: "Output format")
    var height: CGFloat = 28
    var fill: KeyPath<PaperNestPalette, Color> = \.panel

    var body: some View {
        MenuField(title, selection: $format, choices: TransformColorFormat.allCases.map { ($0, $0.rawValue) },
                  height: height, fill: fill)
        .fixedSize()
        .accessibilityLabel(Text(title))
        .accessibilityIdentifier("transform.format")
    }
}
