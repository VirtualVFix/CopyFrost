// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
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

    public var title: String {
        switch self {
        case .twoSpaces: String(localized: "2 spaces")
        case .fourSpaces: String(localized: "4 spaces")
        case .tab: String(localized: "indent.tab", defaultValue: "Tab", comment: "JSON indentation with a tab character")
        }
    }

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
    case fence, ansi, prompt, context, extract, cleanmd
    case unwrap, hyphens, bullets, quote, linkmd, cite
    case dedupe, sort, csv, tablemd, cssToken, imageMd, fileName
    case duration, timecode, srt, untimed, cueList

    public static let basic: [BuiltinTransform] = [
        .terminalLayout, .colorFormat, .trimWhitespace, .stripRichText, .straightQuotes,
        .jsonPretty, .jsonMinify, .base64Encode, .base64Decode, .urlDecode
    ]

    public var id: TransformID { TransformID("builtin.\(rawValue)") }

    public var title: String { String(localized: titleResource) }

    /// A saved transform's name must not repeat this either, whatever the app's language is.
    package var englishTitle: String { titleResource.key }

    private var titleResource: LocalizedStringResource {
        switch self {
        case .terminalLayout: return LocalizedStringResource("Restore terminal layout")
        case .colorFormat:    return LocalizedStringResource("Color format…")
        case .trimWhitespace: return LocalizedStringResource("Trim & collapse whitespace")
        case .stripRichText:  return LocalizedStringResource("Strip rich text (plain text)")
        case .straightQuotes: return LocalizedStringResource("Smart → straight quotes")
        case .jsonPretty:     return LocalizedStringResource("JSON pretty-print")
        case .jsonMinify:     return LocalizedStringResource("JSON minify")
        case .base64Encode:   return LocalizedStringResource("Base64 encode")
        case .base64Decode:   return LocalizedStringResource("Base64 decode")
        case .urlDecode:      return LocalizedStringResource("URL decode")
        case .fence:          return LocalizedStringResource("Wrap as a code block")
        case .ansi:           return LocalizedStringResource("Remove terminal colors")
        case .prompt:         return LocalizedStringResource("Prepare a prompt")
        case .context:        return LocalizedStringResource("Wrap as context")
        case .extract:        return LocalizedStringResource("Extract code blocks")
        case .cleanmd:        return LocalizedStringResource("Markdown to plain text")
        case .unwrap:         return LocalizedStringResource("Join wrapped lines")
        case .hyphens:        return LocalizedStringResource("Repair split words")
        case .bullets:        return LocalizedStringResource("Make a bullet list")
        case .quote:          return LocalizedStringResource("Quote as Markdown")
        case .linkmd:         return LocalizedStringResource("Link as Markdown")
        case .cite:           return LocalizedStringResource("Format citation")
        case .dedupe:         return LocalizedStringResource("Remove duplicate lines")
        case .sort:           return LocalizedStringResource("Sort lines")
        case .csv:            return LocalizedStringResource("Table to CSV")
        case .tablemd:        return LocalizedStringResource("Table to Markdown")
        case .cssToken:       return LocalizedStringResource("Make CSS variable")
        case .imageMd:        return LocalizedStringResource("Image as Markdown")
        case .fileName:       return LocalizedStringResource("File name only")
        case .duration:       return LocalizedStringResource("Duration as timecode")
        case .timecode:       return LocalizedStringResource("Timecode to seconds")
        case .srt:            return LocalizedStringResource("SRT to WebVTT")
        case .untimed:        return LocalizedStringResource("Remove timestamps")
        case .cueList:        return LocalizedStringResource("Create cue list")
        }
    }

    public func apply(_ input: String, options: TransformOptions = .init()) throws -> String {
        try TransformLimits.check(input)
        let output: String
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
        case .fence:          output = ActivityText.fence(input)
        case .ansi:           output = try ActivityText.removingColors(input)
        case .prompt:         output = ActivityText.prompt(input)
        case .context:        output = "<context>\n\(input)\n</context>"
        case .extract:        output = try ActivityText.extract(input)
        case .cleanmd:        output = ActivityText.plainMarkdown(input)
        case .unwrap:         output = ActivityText.joinWrappedLines(input)
        case .hyphens:        output = ActivityText.repairWords(input)
        case .bullets:        output = ActivityText.bullets(input)
        case .quote:          output = ActivityText.lines(input).map { "> " + $0 }.joined(separator: "\n")
        case .linkmd:         output = try ActivityText.markdownLink(input)
        case .cite:           output = try ActivityText.citation(input)
        case .dedupe:         output = ActivityText.orderedLines(input, sort: false)
        case .sort:           output = ActivityText.orderedLines(input, sort: true)
        case .csv:            output = try ActivityText.table(input, markdown: false)
        case .tablemd:        output = try ActivityText.table(input, markdown: true)
        case .cssToken:       output = "--color: \(try TransformColorFormat.hex.convert(input));"
        case .imageMd:        output = try ActivityText.markdownImage(input)
        case .fileName:       output = try ActivityText.fileName(input)
        case .duration:       output = try ActivityTime.duration(input)
        case .timecode:       output = try ActivityTime.seconds(input)
        case .srt:            output = try ActivityCaptions.convert(input, to: .webVTT)
        case .untimed:        output = try ActivityCaptions.convert(input, to: .transcript)
        case .cueList:        output = try ActivityCaptions.convert(input, to: .cueList)
        }
        return try TransformLimits.result(output)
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
