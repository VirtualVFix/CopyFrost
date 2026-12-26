// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG && COPYFROST_CODE_TOOLS
import CopyFrostCore
import Foundation

/// A sample test is a list of alternatives, each requiring all its comparisons.
/// Parse every branch before looking at the sample, including unreachable branches.
struct ActivityFilterPredicate {
    struct Failure: Error {
        let message: String
        init(_ message: String) { self.message = message }
    }

    private enum Comparison {
        case contains(String)
        case startsWith(String)
        case endsWith(String)
        case matches(HistoryTextMatch)
    }

    private struct Check {
        let comparison: Comparison
        let strip: Bool
        let lower: Bool
        let negate: Bool

        func accepts(_ sample: String) -> Bool {
            var value = strip ? sample.trimmingCharacters(in: .whitespacesAndNewlines) : sample
            if lower { value = value.lowercased() }
            let matched = switch comparison {
            case .contains(let needle): value.contains(needle)
            case .startsWith(let prefix): value.hasPrefix(prefix)
            case .endsWith(let suffix): value.hasSuffix(suffix)
            case .matches(let matcher): matcher.matches(value)
            }
            return matched != negate
        }
    }

    private let alternatives: [[Check]]

    init(_ source: String) throws(Failure) {
        guard source.utf8.count <= 4096, source.lazy.filter(\.isNewline).count < 100 else {
            throw Failure("Use up to 4 KiB and 100 lines.")
        }
        let lines = source.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let first = lines.first else { throw Failure("Enter a text comparison.") }
        var parser: Parser
        if first == "def matches(text):" {
            guard lines.count == 2 else { throw Failure("Use one return line after the function header.") }
            parser = Parser(rest: lines[1][...])
            guard parser.word() == "return" else { throw Failure("Start the second line with return.") }
        } else {
            guard lines.count == 1 else { throw Failure("Use a single expression or the two-line example format.") }
            parser = Parser(rest: first[...])
        }
        var groups: [[Check]] = []
        var group: [Check] = []
        var count = 0
        while true {
            guard count < 16 else { throw Failure("Use up to 16 comparisons.") }
            group.append(try parser.check())
            count += 1
            parser.spaces()
            if parser.rest.isEmpty { break }
            switch parser.word() {
            case "and": break
            case "or":
                groups.append(group)
                group = []
            default: throw Failure("Join comparisons with ‘and’ or ‘or’.")
            }
        }
        groups.append(group)
        alternatives = groups
    }

    func matches(_ sample: String) throws(Failure) -> Bool {
        guard sample.utf8.count <= 65_536 else { throw Failure("Shorten the sample. Text can use up to 64 KiB.") }
        return alternatives.contains { group in group.allSatisfy { $0.accepts(sample) } }
    }

    private struct Parser {
        var rest: Substring

        mutating func spaces() {
            while rest.first == " " || rest.first == "\t" { rest.removeFirst() }
        }

        mutating func word() -> Substring {
            spaces()
            let token = rest.prefix { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }
            rest = rest[token.endIndex...]
            return token
        }

        mutating func take(_ character: Character) -> Bool {
            spaces()
            guard rest.first == character else { return false }
            rest.removeFirst()
            return true
        }

        mutating func check() throws(Failure) -> Check {
            spaces()
            let negate = rest.first == "n"
            if negate, word() != "not" { throw Failure("Use ‘not’ before a comparison.") }
            spaces()
            var needle: String?
            if rest.first == "\"" {
                needle = try literal()
                guard word() == "in" else { throw Failure("Follow the quoted string with ‘in text’.") }
            }
            guard word() == "text" else { throw Failure("Compare text with a quoted string.") }
            var strip = false
            var lower = false
            while take(".") {
                let method = word()
                if method == "strip" || method == "lower" {
                    guard !(method == "strip" ? strip : lower) else {
                        throw Failure("Use strip() and lower() at most once each.")
                    }
                    guard take("("), take(")") else { throw Failure("Use empty parentheses for strip() and lower().") }
                    if method == "strip" { strip = true } else { lower = true }
                    continue
                }
                guard needle == nil else { throw Failure("After ‘in text’, only strip() and lower() are allowed.") }
                guard method == "startswith" || method == "endswith" || method == "matches" else {
                    throw Failure("Use startswith(), endswith() or matches() to compare text.")
                }
                guard take("(") else { throw Failure("Expected an opening parenthesis after \(method).") }
                spaces()
                guard rest.first == "\"" else { throw Failure("Expected a quoted string in \(method)().") }
                let value = try literal()
                guard take(")") else { throw Failure("Expected a closing parenthesis after the quoted string.") }
                let comparison: Comparison
                switch method {
                case "startswith": comparison = .startsWith(value)
                case "endswith": comparison = .endsWith(value)
                default:
                    guard let matcher = HistoryTextMatch(value) else { throw Failure("Use a pattern of up to 4 KiB.") }
                    comparison = .matches(matcher)
                }
                return Check(comparison: comparison, strip: strip, lower: lower, negate: negate)
            }
            guard let needle else { throw Failure("Add a comparison after text.") }
            return Check(comparison: .contains(needle), strip: strip, lower: lower, negate: negate)
        }

        mutating func literal() throws(Failure) -> String {
            rest.removeFirst() // The caller checked the opening quote.
            var value = ""
            while let character = rest.popFirst() {
                switch character {
                case "\"":
                    guard !value.isEmpty else { throw Failure("Use a nonempty quoted string.") }
                    return value
                case "\\":
                    guard let escaped = rest.popFirst() else { throw Failure("Finish the escape sequence.") }
                    switch escaped {
                    case "\"", "\\": value.append(escaped)
                    case "n": value.append("\n")
                    case "t": value.append("\t")
                    case "*", "?":
                        value.append("\\")
                        value.append(escaped)
                    default: throw Failure("Unsupported escape in the quoted string.")
                    }
                default: value.append(character)
                }
            }
            throw Failure("Close the quoted string.")
        }
    }
}
#endif
