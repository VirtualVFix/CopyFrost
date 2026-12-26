// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
#if SWIFT_PACKAGE
import CopyFrostCore
#endif

indirect enum RecipeExpression {
    case variable(String), string(String), integer(Int), list([RecipeExpression])
    case call(String, [RecipeExpression]), binary(String, RecipeExpression, RecipeExpression)
}

struct RecipeStatement {
    enum Action {
        case assign(String, RecipeExpression), append(String, RecipeExpression), result(RecipeExpression)
        case loop(String, RecipeExpression, [RecipeStatement])
        case branch(RecipeExpression, [RecipeStatement], [RecipeStatement])
    }
    let line: Int
    let action: Action
}

private enum Lexeme: Equatable {
    case name(String), string(String), number(Int), symbol(String)
}

private struct RecipeLine {
    let line: Int
    let indent: Int
    var tokens: ArraySlice<Lexeme> = []
    private var nodes = 0

    init(_ raw: Substring, line: Int) throws {
        self.line = line
        var chars = raw[...]
        var offset = 0
        while let c = chars.first, c == " " || c == "\t" {
            offset += c == "\t" ? 4 : 1
            chars.removeFirst()
        }
        indent = offset
        while var c = chars.popFirst() {
            if c == "#" { break }
            if c.isWhitespace { continue }
            let literal = c == "r" && (chars.first == "\"" || chars.first == "'")
            if literal { c = chars.removeFirst() }
            if c == "\"" || c == "'" {
                var value = ""
                while let next = chars.first, next != c {
                    chars.removeFirst()
                    if next != "\\" { value.append(next); continue }
                    guard let escaped = chars.popFirst() else { throw issue("Incomplete escape.") }
                    if literal { value.append("\\"); value.append(escaped); continue }
                    switch escaped {
                    case "n": value += "\n"
                    case "t": value += "\t"
                    case "r": value += "\r"
                    case "\\", "\"", "'": value.append(escaped)
                    default: throw issue("Unsupported escape. Use a raw string for patterns.")
                    }
                }
                guard chars.popFirst() == c else { throw issue("Close the quoted string.") }
                tokens.append(.string(value))
            } else if c.isASCII && c.isLetter {
                var name = String(c)
                while let n = chars.first, n.isASCII && (n.isLetter || n.isNumber || n == "_") {
                    name.append(chars.removeFirst())
                }
                tokens.append(.name(name))
            } else if c.isASCII && c.isNumber {
                var digits = String(c)
                while let n = chars.first, n.isASCII && n.isNumber { digits.append(chars.removeFirst()) }
                guard let value = Int(digits), value <= 1_000_000 else { throw issue("Integer is too large.") }
                tokens.append(.number(value))
            } else if "=!<>+".contains(c) && chars.first == "=" {
                chars.removeFirst()
                tokens.append(.symbol(String(c) + "="))
            } else if "[]().,:=+<>".contains(c) { tokens.append(.symbol(String(c))) }
            else { throw issue("Unsupported symbol.") }
        }
    }

    func issue(_ reason: String) -> TransformFailure { TransformFailure(reason, line: line) }

    mutating func take(_ token: Lexeme) -> Bool {
        guard tokens.first == token else { return false }
        tokens.removeFirst()
        return true
    }

    mutating func require(_ symbol: String) throws {
        guard take(.symbol(symbol)) else { throw issue("Check punctuation.") }
    }

    mutating func name() throws -> String {
        guard case .name(let name)? = tokens.popFirst() else { throw issue("Expected a variable name.") }
        return name
    }

    func finish() throws {
        guard tokens.isEmpty else { throw issue("Unexpected text after the expression.") }
    }

    mutating func step() throws -> RecipeStatement.Action {
        let operation = try name()
        let counts = ["trim": 0, "uppercase": 0, "lowercase": 0, "replace": 2, "replaceAll": 2, "color": 1,
                      "prefix": 1, "suffix": 1, "removeBlankLines": 0]
        guard let count = counts[operation] else { throw issue("Choose a supported step.") }
        try require("(")
        var args: [RecipeExpression] = [.variable("text")]
        for i in 0..<count {
            if i > 0 { try require(",") }
            guard case .string(let value)? = tokens.popFirst() else { throw issue("Use quoted text arguments.") }
            args.append(.string(value))
        }
        try require(")")
        try finish()
        return .assign("text", .call("step." + operation, args))
    }

    private mutating func series(_ end: String, depth: Int) throws -> [RecipeExpression] {
        var items: [RecipeExpression] = []
        if take(.symbol(end)) { return items }
        repeat { items.append(try expression(depth: depth + 1)) } while take(.symbol(","))
        try require(end)
        return items
    }

    mutating func expression(depth: Int = 0, precedence: Int = 0) throws -> RecipeExpression {
        guard depth < 16, nodes < 64 else { throw issue("Simplify this expression.") }
        nodes += 1
        var value: RecipeExpression
        switch tokens.popFirst() {
        case .string(let text)?: value = .string(text)
        case .number(let n)?: value = .integer(n)
        case .symbol("[")?: value = .list(try series("]", depth: depth))
        case .symbol("(")?:
            value = try expression(depth: depth + 1)
            try require(")")
        case .name(let key)?:
            if take(.symbol("(")) {
                guard ["range", "len", "str", "match", "sub", "color"].contains(key) else {
                    throw issue("Unsupported function.")
                }
                value = .call(key, try series(")", depth: depth))
            } else { value = .variable(key) }
        default: throw issue("Check the expression.")
        }
        while take(.symbol(".")) {
            nodes += 1
            let method = try name()
            guard nodes < 64, ["strip", "lower", "upper", "split", "splitlines", "join", "replace",
                               "startswith", "endswith"].contains(method) else { throw issue("Unsupported method.") }
            try require("(")
            let args = try series(")", depth: depth)
            value = .call(method, [value] + args)
        }
        while case .symbol(let op)? = tokens.first {
            let priority = op == "+" ? 2 : (["==", "!=", "<", ">", "<=", ">="].contains(op) ? 1 : 0)
            if priority <= precedence { break }
            tokens.removeFirst()
            value = .binary(op, value, try expression(depth: depth + 1, precedence: priority))
        }
        return value
    }
}

struct RecipeParser {
    private var lines: ArraySlice<RecipeLine> = []
    private(set) var argument = "text"

    init(_ source: String, mode: RecipeMode) throws {
        guard source.utf8.count <= 4096 else { throw TransformFailure("Source exceeds 4 KiB.") }
        let limit = mode == .steps ? 16 : 100
        for (index, raw) in source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
            let line = try RecipeLine(raw, line: index + 1)
            if line.tokens.isEmpty { continue }
            guard lines.count < limit else { throw line.issue("Use at most \(limit) instructions.") }
            lines.append(line)
        }
        guard !lines.isEmpty else { throw TransformFailure("Add at least one operation.") }
    }

    mutating func parse(_ mode: RecipeMode) throws -> [RecipeStatement] {
        if mode == .steps {
            var steps: [RecipeStatement] = []
            while var line = lines.popFirst() {
                let action = try line.step()
                steps.append(RecipeStatement(line: line.line, action: action))
            }
            steps.append(RecipeStatement(line: steps.last?.line ?? 1, action: .result(.variable(argument))))
            return steps
        }
        var header = lines.removeFirst()
        guard header.indent == 0, header.take(.name("def")), header.take(.name("transform")) else {
            throw header.issue("Start with def transform(text):")
        }
        try header.require("(")
        argument = try header.name()
        try header.require(")")
        let body = try block(after: &header, depth: 1)
        if let extra = lines.first { throw extra.issue("Keep all statements inside transform.") }
        return body
    }

    private mutating func block(after parent: inout RecipeLine, depth: Int) throws -> [RecipeStatement] {
        try parent.require(":")
        try parent.finish()
        guard depth <= 8, let indent = lines.first?.indent, indent > parent.indent else {
            throw parent.issue("Indent the body and use at most eight nested blocks.")
        }
        var statements: [RecipeStatement] = []
        while var line = lines.first, line.indent >= indent {
            guard line.indent == indent else { throw line.issue("Align the indentation.") }
            lines.removeFirst()
            let first = try line.name()
            let action: RecipeStatement.Action
            switch first {
            case "if":
                action = try branch(&line, depth: depth)
            case "for":
                let name = try line.name()
                guard line.take(.name("in")) else { throw line.issue("Use for name in values.") }
                let values = try line.expression()
                let body = try block(after: &line, depth: depth + 1)
                action = .loop(name, values, body)
            case "return": action = .result(try line.expression())
            default:
                if line.take(.symbol(".")) {
                    guard line.take(.name("append")) else { throw line.issue("Only list append is allowed here.") }
                    try line.require("(")
                    action = .append(first, try line.expression())
                    try line.require(")")
                } else if line.take(.symbol("+=")) {
                    action = .assign(first, .binary("+", .variable(first), try line.expression()))
                } else {
                    try line.require("=")
                    action = .assign(first, try line.expression())
                }
            }
            try line.finish()
            statements.append(RecipeStatement(line: line.line, action: action))
        }
        return statements
    }

    private mutating func branch(_ line: inout RecipeLine, depth: Int) throws -> RecipeStatement.Action {
        let condition = try line.expression()
        let yes = try block(after: &line, depth: depth + 1)
        var no: [RecipeStatement] = []
        if var other = lines.first, other.indent == line.indent {
            if other.take(.name("else")) {
                lines.removeFirst()
                no = try block(after: &other, depth: depth + 1)
            } else if other.take(.name("elif")) {
                lines.removeFirst()
                let next = try branch(&other, depth: depth + 1)
                no = [RecipeStatement(line: other.line, action: next)]
            }
        }
        return .branch(condition, yes, no)
    }
}
