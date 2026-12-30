// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import Foundation

/// One line of a Steps recipe as a row of the editor. The line stays as it was written until someone edits the row.
struct TransformStep: Identifiable, Equatable {
    enum Kind: String, CaseIterable {
        case trim, uppercase, lowercase, replaceAll, replace, prefix, suffix, removeBlankLines, color

        var title: String {
            switch self {
            case .trim: String(localized: "Trim spaces")
            case .uppercase: String(localized: "Uppercase")
            case .lowercase: String(localized: "Lowercase")
            case .replaceAll: String(localized: "Replace")
            case .replace: String(localized: "Replace first")
            case .prefix: String(localized: "Add prefix")
            case .suffix: String(localized: "Add suffix")
            case .removeBlankLines: String(localized: "Remove blank lines")
            case .color: String(localized: "Convert color")
            }
        }

        fileprivate var arguments: Int {
            switch self {
            case .replaceAll, .replace: 2
            case .prefix, .suffix, .color: 1
            case .trim, .uppercase, .lowercase, .removeBlankLines: 0
            }
        }
    }

    let id = UUID()
    var kind: Kind {
        didSet {
            guard kind != oldValue else { return }
            line = nil
            if kind == .color { value = TransformColorFormat.hex.rawValue }
            else if oldValue == .color { value = "" }
        }
    }
    /// The text to find or add, or the color format.
    var value = "" { didSet { if value != oldValue { line = nil } } }
    var replacement = "" { didSet { if replacement != oldValue { line = nil } } }
    private var line: String?

    init(_ kind: Kind = .trim, _ value: String = "", _ replacement: String = "") {
        self.kind = kind
        self.value = value
        self.replacement = replacement
    }

    var source: String {
        if let line { return line }
        let values = [value, replacement].prefix(kind.arguments).map(Self.quoted)
        return kind.rawValue + "(" + values.joined(separator: ", ") + ")"
    }

    static func source(of steps: [Self]) -> String { steps.map(\.source).joined(separator: "\n") }

    /// Nil when rows could not show the whole recipe: a comment, a line break or tab inside a value,
    /// or an operation this build does not know. The recipe is then edited as text.
    static func rows(from source: String) -> [Self]? {
        var rows: [Self] = []
        for raw in source.split(whereSeparator: \.isNewline) where !raw.allSatisfy(\.isWhitespace) {
            guard let step = Self(line: raw) else { return nil }
            rows.append(step)
        }
        return rows.isEmpty ? nil : rows
    }

    private init?(line raw: Substring) {
        var rest = raw
        func spaces() { rest = rest.drop(while: \.isWhitespace) }
        func take(_ character: Character) -> Bool {
            spaces()
            guard rest.first == character else { return false }
            rest.removeFirst()
            return true
        }
        spaces()
        let name = rest.prefix { $0.isASCII && $0.isLetter }
        rest = rest[name.endIndex...]
        guard let kind = Kind(rawValue: String(name)), take("(") else { return nil }
        var values: [String] = []
        for index in 0..<kind.arguments {
            if index > 0, !take(",") { return nil }
            spaces()
            guard let value = Self.literal(&rest) else { return nil }
            values.append(value)
        }
        guard take(")") else { return nil }
        spaces()
        guard rest.isEmpty else { return nil }
        if kind == .color, TransformColorFormat(rawValue: values[0]) == nil { return nil }
        self.init(kind, values.first ?? "", values.count > 1 ? values[1] : "")
        line = String(raw)
    }

    private static func literal(_ rest: inout Substring) -> String? {
        let raw = rest.first == "r"
        if raw { rest.removeFirst() }
        guard let quote = rest.popFirst(), quote == "\"" || quote == "'" else { return nil }
        var value = ""
        while let next = rest.popFirst() {
            if next == quote { return value }
            // A one-line field cannot show a tab, so such a recipe stays text.
            if next == "\t" { return nil }
            guard next == "\\" else { value.append(next); continue }
            guard let escaped = rest.popFirst() else { return nil }
            if raw { value += "\\" + String(escaped) }
            else if "\\\"'".contains(escaped) { value.append(escaped) }
            else { return nil }
        }
        return nil
    }

    private static func quoted(_ text: String) -> String {
        var result = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\\", "\"": result += "\\" + String(scalar)
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result + "\""
    }
}
