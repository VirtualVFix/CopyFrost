// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
#if SWIFT_PACKAGE
import CopyFrostCore
#endif

/// A pattern is a sequence of character tests. No host regex engine receives user patterns.
struct RecipePattern {
    private enum Atom {
        case literal(Unicode.Scalar), range(ClosedRange<Unicode.Scalar>), space, digit, word, dot

        func matches(_ c: Unicode.Scalar) -> Bool {
            switch self {
            case .literal(let value): value == c
            case .range(let bounds): bounds.contains(c)
            case .space: c.properties.isWhitespace
            case .digit: (48...57).contains(c.value)
            case .word: (97...122).contains(c.value) || (65...90).contains(c.value) ||
                (48...57).contains(c.value) || c == "_"
            case .dot: c != "\n"
            }
        }
    }

    private struct Token {
        var atoms: [Atom] = []
        var inverse = false
        var repeated = false
        var optional = false
    }

    private var tokens: [Token] = []
    private let anchored: Bool
    private var endOnly = false
    private let size: Int

    init(_ pattern: String) throws {
        size = pattern.utf8.count
        guard (1...160).contains(size) else { throw TransformFailure("Use a pattern of 1–160 UTF-8 bytes.") }
        var input = ArraySlice(pattern.unicodeScalars)
        let invalid = TransformFailure("Use literals, anchors, classes, dot and simple quantifiers only.")
        func take(_ scalar: Unicode.Scalar) -> Bool {
            guard input.first == scalar else { return false }
            input.removeFirst()
            return true
        }
        func atom() throws -> Atom {
            guard let c = input.popFirst() else { throw invalid }
            if c != "\\" { return .literal(c) }
            guard let escaped = input.popFirst() else { throw invalid }
            switch escaped {
            case "s": return .space
            case "d": return .digit
            case "w": return .word
            default:
                guard !CharacterSet.alphanumerics.contains(escaped) else { throw invalid }
                return .literal(escaped)
            }
        }
        anchored = take("^")
        while let c = input.first {
            if c == "$", input.count == 1 { endOnly = true; break }
            var token = Token()
            if take("[") {
                token.inverse = take("^")
                while !take("]") {
                    let start = try atom()
                    if input.first == "-", input.dropFirst().first != "]" {
                        input.removeFirst()
                        guard case .literal(let lo) = start, case .literal(let hi) = try atom(),
                              lo <= hi else { throw invalid }
                        token.atoms.append(.range(lo...hi))
                    } else { token.atoms.append(start) }
                }
                guard !token.atoms.isEmpty else { throw invalid }
            } else if take(".") { token.atoms = [.dot] }
            else {
                guard !"^$()|{}*+?]".unicodeScalars.contains(c) else { throw invalid }
                token.atoms = [try atom()]
            }
            if take("*") { token.repeated = true; token.optional = true }
            else if take("+") { token.repeated = true }
            else if take("?") { token.optional = true }
            tokens.append(token)
        }
        guard !tokens.isEmpty else { throw invalid }
    }

    /// Each suffix is computed once per position. Two rows bound memory independently of pattern size.
    private func endpoints(_ text: [Unicode.Scalar], budget: RecipeBudget) throws -> [Int] {
        try budget.charge((size + 1) * (text.count + 1))
        var next = Array(0...text.count)
        if endOnly { for i in text.indices { next[i] = -1 } }
        var row = next
        for token in tokens.reversed() {
            for i in stride(from: text.count, through: 0, by: -1) {
                if i % 1024 == 0 { try budget.checkTime() }
                var end = -1
                if i < text.count && token.atoms.contains(where: { $0.matches(text[i]) }) != token.inverse {
                    end = token.repeated && row[i + 1] >= 0 ? row[i + 1] : next[i + 1]
                }
                row[i] = end < 0 && token.optional ? next[i] : end
            }
            swap(&next, &row)
        }
        return next
    }

    func matches(_ text: String, budget: RecipeBudget) throws -> Bool {
        let ends = try endpoints(Array(text.unicodeScalars), budget: budget)
        return anchored ? ends[0] >= 0 : ends.contains { $0 >= 0 }
    }

    func replacing(in text: String, with replacement: String, budget: RecipeBudget) throws -> String {
        guard tokens.contains(where: { !$0.optional }) else {
            throw TransformFailure("A replacement must match at least one character.")
        }
        let scalars = Array(text.unicodeScalars)
        let ends = try endpoints(scalars, budget: budget)
        var output = "", i = 0
        while i < scalars.count {
            if i % 1024 == 0 { try budget.checkTime() }
            if (!anchored || i == 0) && ends[i] > i {
                guard output.utf8.count + replacement.utf8.count <= TransformLimits.bytes else {
                    throw TransformFailure("Result exceeds 64 KiB.")
                }
                output += replacement
                i = ends[i]
            } else {
                output.unicodeScalars.append(scalars[i])
                i += 1
            }
        }
        try TransformLimits.check(output)
        return output
    }
}
