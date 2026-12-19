// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Stable identifier for a transform, used by rules, the menu, and the "last transform"
/// memory. Built-ins use a "builtin.*" namespace; a user script uses its UUID string.
public struct TransformID: Hashable, Codable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
}

public enum JSONIndent: String, CaseIterable, Codable, Sendable {
    case twoSpaces = "2 spaces", fourSpaces = "4 spaces", tab = "Tab"

    var unit: String {
        switch self {
        case .twoSpaces: "  "
        case .fourSpaces: "    "
        case .tab: "\t"
        }
    }
}

public struct TransformOptions: Codable, Hashable, Sendable {
    public var terminalWidth: TerminalWidth = .columns(80)
    public var colorFormat: TransformColorFormat = .rgb
    public var collapseWhitespace = true
    public var jsonIndent: JSONIndent = .twoSpaces
    public init() {}
}

public enum BuiltinTransform: String, CaseIterable, Sendable {
    case terminalLayout, colorFormat
    case trimWhitespace, stripRichText, straightQuotes
    case jsonPretty, jsonMinify
    case base64Encode, base64Decode, urlDecode

    public var id: TransformID { TransformID("builtin.\(rawValue)") }

    public var title: String {
        switch self {
        case .terminalLayout: return "Restore terminal layout"
        case .colorFormat:    return "Color format…"
        case .trimWhitespace: return "Trim & collapse whitespace"
        case .stripRichText:  return "Strip rich text (plain text)"
        case .straightQuotes: return "Smart \u{2192} straight quotes"
        case .jsonPretty:     return "JSON pretty-print"
        case .jsonMinify:     return "JSON minify"
        case .base64Encode:   return "Base64 encode"
        case .base64Decode:   return "Base64 decode"
        case .urlDecode:      return "URL decode"
        }
    }

    public func apply(_ input: String, options: TransformOptions = .init()) throws -> String {
        try TransformLimits.check(input)
        switch self {
        case .terminalLayout: return try TerminalLayout.restore(input, width: options.terminalWidth)
        case .colorFormat: return try options.colorFormat.convert(input)
        case .trimWhitespace: return Self.trim(input, collapse: options.collapseWhitespace)
        case .stripRichText:  return input            // the plain-text-only write drops rich formats
        case .straightQuotes: return Self.straighten(input)
        case .jsonPretty:     return try Self.reformatJSON(input, indent: options.jsonIndent)
        case .jsonMinify:     return try Self.reformatJSON(input, indent: nil)
        case .base64Encode:
            guard input.utf8.count <= TransformLimits.bytes / 4 * 3 else {
                throw TransformFailure("Result exceeds 64 KiB.")
            }
            return Data(input.utf8).base64EncodedString()
        case .base64Decode:   return try Self.base64Decode(input)
        case .urlDecode:      return try Self.urlDecode(input)
        }
    }

    static func trim(_ input: String, collapse: Bool) -> String {
        input.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n").map { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard collapse else { return trimmed }
                return trimmed.split { $0 == " " || $0 == "\t" }.joined(separator: " ")
            }.joined(separator: "\n")
    }

    static func straighten(_ input: String) -> String {
        var s = input
        for (curly, straight) in [("\u{201C}", "\""), ("\u{201D}", "\""),
                                  ("\u{2018}", "'"), ("\u{2019}", "'")] {
            s = s.replacingOccurrences(of: curly, with: straight)
        }
        return s
    }

    enum TransformError: Error { case badInput }   // a malformed decoder/JSON input

    static func reformatJSON(_ input: String, indent: JSONIndent?) throws -> String {
        guard let obj = try? JSONSerialization.jsonObject(with: Data(input.utf8), options: [.fragmentsAllowed]),
              let data = try? JSONSerialization.data(withJSONObject: obj,
                  options: [.sortedKeys, .fragmentsAllowed, .withoutEscapingSlashes])
        else { throw TransformError.badInput }
        let compact = String(decoding: data, as: UTF8.self)
        try TransformLimits.check(compact)
        guard let indent else { return compact }

        // Pretty-print only structural punctuation outside strings, bounding indentation as we go.
        var out = "", depth = 0, quoted = false, escape = false
        var previous: Unicode.Scalar?
        func newline() throws {
            guard out.utf8.count + 1 + depth * indent.unit.utf8.count <= TransformLimits.bytes else {
                throw TransformFailure("Result exceeds 64 KiB.")
            }
            out += "\n" + String(repeating: indent.unit, count: depth)
        }
        for scalar in compact.unicodeScalars {
            if quoted {
                if escape { escape = false }
                else if scalar == "\\" { escape = true }
                else if scalar == "\"" { quoted = false }
                out.unicodeScalars.append(scalar)
            } else {
                if scalar == "]" || scalar == "}" {
                    depth -= 1
                    if previous != "[" && previous != "{" { try newline() }
                } else if previous == "[" || previous == "{" || previous == "," { try newline() }
                out.unicodeScalars.append(scalar)
                if scalar == "\"" { quoted = true }
                if scalar == "[" || scalar == "{" { depth += 1 }
                if scalar == ":" { out += " " }
            }
            previous = scalar
        }
        return try TransformLimits.result(out)
    }

    static func base64Decode(_ input: String) throws -> String {
        guard let data = Data(base64Encoded: input.trimmingCharacters(in: .whitespacesAndNewlines)),
              let string = String(data: data, encoding: .utf8)
        else { throw TransformError.badInput }
        return string
    }

    static func urlDecode(_ input: String) throws -> String {
        guard let decoded = input.removingPercentEncoding else { throw TransformError.badInput }
        return decoded
    }
}

/// Decode legacy documents without ever treating JavaScript as a recipe.
public struct UserScript: Identifiable, Hashable, Codable, Sendable {
    public let id: UUID
    public var name: String
    public var source: String
    public var enabled: Bool

    public init(id: UUID = UUID(), name: String, source: String, enabled: Bool = false) {
        self.id = id
        self.name = name
        self.source = source
        self.enabled = enabled
    }

    public var transformID: TransformID { TransformID(id.uuidString) }
}

public enum Transform: Hashable, Sendable {
    case builtin(BuiltinTransform)
    case userScript(UserScript)
    case recipe(TransformRecipe)

    public var id: TransformID {
        switch self {
        case .builtin(let b): return b.id
        case .userScript(let s): return s.transformID
        case .recipe(let recipe): return recipe.transformID
        }
    }

    public var displayTitle: String {
        switch self {
        case .builtin(let b): return b.title
        case .userScript(let s): return s.name
        case .recipe(let recipe): return recipe.name
        }
    }
}
