// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Match a single field that the caller has already authorized for search.
public struct HistoryTextMatch: Sendable {
    private enum Token: Equatable, Sendable {
        case literal(Character), one, star

        func accepts(_ character: Character) -> Bool {
            self == .one || self == .literal(character)
        }
    }

    private let tokens: [Token]
    private let infixes: [Infix]
    private let literal: String?

    /// An escaped wildcard still needs the pattern parser and whole-field anchors.
    public static func isPattern(_ query: String) -> Bool {
        query.contains("*") || query.contains("?")
    }

    /// Plain queries find substrings. Patterns over 4 KiB fail closed.
    public static func matches(_ value: String, query: String) -> Bool {
        HistoryTextMatch(query)?.matches(value) == true
    }

    package init?(_ query: String) {
        guard Self.isPattern(query) else {
            literal = query.lowercased()
            tokens = []
            infixes = []
            return
        }
        guard query.utf8.count <= 4096 else { return nil }
        literal = nil
        var parsed: [Token] = []
        var escaped = false
        for character in query.lowercased() {
            if escaped {
                if character != "*" && character != "?" && character != "\\" {
                    parsed.append(.literal("\\"))
                }
                parsed.append(.literal(character))
                escaped = false
            } else {
                switch character {
                case "\\": escaped = true
                case "*": if parsed.last != .star { parsed.append(.star) }
                case "?": parsed.append(.one)
                default: parsed.append(.literal(character))
                }
            }
        }
        if escaped { parsed.append(.literal("\\")) }
        tokens = parsed
        if let first = parsed.firstIndex(of: .star), let last = parsed.lastIndex(of: .star), first < last {
            infixes = parsed[(first + 1)..<last].split(separator: .star).map(Infix.init)
        } else {
            infixes = []
        }
    }

    /// A required substring that survives the index's whitespace collapse.
    var indexTerm: String? {
        var longest = "", run = ""
        var length = 2
        for token in tokens {
            if case .literal(let character) = token, !character.isWhitespace, character != "\0" {
                run.append(character)
            } else {
                if run.count > length {
                    longest = run
                    length = run.count
                }
                run = ""
            }
        }
        if run.count > length { return run }
        return longest.isEmpty ? nil : longest
    }

    package func matches(_ value: String) -> Bool {
        if let literal {
            return literal.isEmpty || value.lowercased().contains(literal)
        }
        let text = value.lowercased()
        var end = text.endIndex
        var stop = tokens.count
        // Consume the anchored suffix once, even for long, repetitive fields.
        while stop > 0, tokens[stop - 1] != .star {
            guard end > text.startIndex else { return false }
            text.formIndex(before: &end)
            stop -= 1
            guard tokens[stop].accepts(text[end]) else { return false }
        }
        if stop == 0 { return end == text.startIndex }

        var cursor = text.startIndex
        for token in tokens.prefix(while: { $0 != .star }) {
            guard cursor < end, token.accepts(text[cursor]) else { return false }
            text.formIndex(after: &cursor)
        }
        for segment in infixes {
            guard segment.consume(in: text, from: &cursor, until: end) else { return false }
        }
        return true
    }

    /// Between stars the earliest match leaves the most room for later segments.
    /// Shift-And tracks all partial matches in one forward pass without backtracking.
    private struct Infix: Sendable {
        private var literals: [Character: [UInt64]] = [:]
        private var wildcards: [UInt64]
        private let finalBit: UInt64

        init(_ tokens: ArraySlice<Token>) {
            let zeros = [UInt64](repeating: 0, count: (tokens.count + 63) / 64)
            wildcards = zeros
            finalBit = 1 << ((tokens.count - 1) % 64)
            for (index, token) in tokens.enumerated() {
                let bit: UInt64 = 1 << (index % 64)
                if case .literal(let character) = token {
                    literals[character, default: zeros][index / 64] |= bit
                } else {
                    wildcards[index / 64] |= bit
                }
            }
        }

        func consume(in text: String, from cursor: inout String.Index, until end: String.Index) -> Bool {
            var active = [UInt64](repeating: 0, count: wildcards.count)
            while cursor < end {
                let positions = literals[text[cursor]]
                text.formIndex(after: &cursor)
                var carry: UInt64 = 1
                for word in active.indices {
                    let old = active[word]
                    active[word] = ((old << 1) | carry) & (wildcards[word] | (positions?[word] ?? 0))
                    carry = old >> 63
                }
                if active[active.count - 1] & finalBit != 0 { return true }
            }
            return false
        }
    }
}
