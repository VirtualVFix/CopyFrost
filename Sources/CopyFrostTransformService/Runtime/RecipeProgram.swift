// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
#if SWIFT_PACKAGE
import CopyFrostCore
#endif

/// Cooperative bounds for one run. Process-level limits belong to the separate worker.
final class RecipeBudget {
    private let deadline = ContinuousClock.now.advanced(by: .milliseconds(150))
    private var steps = 10_000
    private var work = 2_000_000
    private var iterations = 1_000

    func checkTime() throws {
        try Task.checkCancellation()
        guard ContinuousClock.now < deadline else { throw TransformFailure("Execution exceeded 150 ms.") }
    }

    func charge(_ units: Int = 1) throws {
        try checkTime()
        steps -= 1
        work -= units
        guard steps >= 0, work >= 0 else { throw TransformFailure("Execution limit reached. Simplify the transform.") }
    }

    func iterate() throws {
        iterations -= 1
        guard iterations >= 0 else { throw TransformFailure("Use at most 1,000 loop iterations in total.") }
        try charge()
    }
}

private enum RecipeValue: Equatable {
    case text(String), number(Int), flag(Bool), list([RecipeValue])

    func textValue() throws -> String {
        guard case .text(let s) = self else { throw TransformFailure("Expected text.") }
        return s
    }

    func items() throws -> [Self] {
        guard case .list(let values) = self else { throw TransformFailure("Expected a list.") }
        return values
    }

    var truth: Bool {
        switch self {
        case .text(let s): !s.isEmpty
        case .flag(let b): b
        case .number(let n): n != 0
        case .list(let values): !values.isEmpty
        }
    }

    var cost: Int {
        switch self {
        case .text(let s): s.utf8.count
        case .list(let values): values.reduce(0) { $0 + 1 + $1.cost }
        default: 1
        }
    }
}

struct RecipeProgram {
    private var locals: [String: RecipeValue] = [:]
    private let budget = RecipeBudget()

    static func run(_ source: String, mode: RecipeMode, input: String) throws -> String {
        try TransformLimits.check(input)
        var program = RecipeProgram()
        try program.budget.checkTime()
        var parser = try RecipeParser(source, mode: mode)
        let statements = try parser.parse(mode)
        program.locals[parser.argument] = .text(input)
        guard let output = try program.execute(statements) else {
            throw TransformFailure("Return a single text string.")
        }
        try program.budget.checkTime()
        return try TransformLimits.result(output)
    }

    private mutating func execute(_ statements: [RecipeStatement]) throws -> String? {
        for statement in statements {
            do {
                try budget.charge()
                switch statement.action {
                case .result(let expression):
                    return try TransformLimits.result(evaluate(expression).textValue())
                case .assign(let name, let expression):
                    let value = try evaluate(expression)
                    locals[name] = value
                case .append(let name, let expression):
                    guard let target = locals[name] else { throw TransformFailure("Unknown list.") }
                    var values = try target.items()
                    let value = try evaluate(expression)
                    if case .list = value { throw TransformFailure("Nested lists are unavailable.") }
                    guard values.count < 1000, target.cost + value.cost + 1 <= TransformLimits.bytes else {
                        throw TransformFailure("List size limit reached.")
                    }
                    values.append(value)
                    locals[name] = .list(values)
                case .branch(let test, let yes, let no):
                    let body = try evaluate(test).truth ? yes : no
                    if let result = try execute(body) { return result }
                case .loop(let name, let expression, let body):
                    for value in try evaluate(expression).items() {
                        try budget.iterate()
                        locals[name] = value
                        if let result = try execute(body) { return result }
                    }
                }
            } catch let failure as TransformFailure where failure.line == nil {
                throw TransformFailure(failure.reason, line: statement.line)
            }
        }
        return nil
    }

    private func evaluate(_ expression: RecipeExpression) throws -> RecipeValue {
        try budget.charge()
        let value: RecipeValue
        switch expression {
        case .variable(let name):
            guard let item = locals[name] else { throw TransformFailure("Unknown variable.") }
            value = item
        case .string(let s): value = .text(s)
        case .integer(let n): value = .number(n)
        case .list(let expressions):
            let items = try expressions.map(evaluate)
            for item in items {
                if case .list = item { throw TransformFailure("Nested lists are unavailable.") }
            }
            value = .list(items)
        case .binary(let op, let lhs, let rhs):
            let left = try evaluate(lhs), right = try evaluate(rhs)
            switch op {
            case "==": value = .flag(left == right)
            case "!=": value = .flag(left != right)
            case "+":
                if case .number(let a) = left, case .number(let b) = right {
                    guard a + b <= 1_000_000 else { throw TransformFailure("Integer is too large.") }
                    value = .number(a + b)
                } else {
                    value = .text(try left.textValue() + right.textValue())
                }
            default:
                guard case .number(let a) = left, case .number(let b) = right else {
                    throw TransformFailure("Compare whole numbers.")
                }
                switch op {
                case "<": value = .flag(a < b)
                case "<=": value = .flag(a <= b)
                case ">": value = .flag(a > b)
                default: value = .flag(a >= b)
                }
            }
        case .call(let name, let args): value = try call(name, args.map(evaluate))
        }
        if case .list(let items) = value, items.count > 1_000 { throw TransformFailure("List exceeds 1,000 values.") }
        let cost = value.cost
        guard cost <= TransformLimits.bytes else { throw TransformFailure("Value exceeds 64 KiB.") }
        try budget.charge(cost)
        return value
    }

    private func call(_ name: String, _ args: [RecipeValue]) throws -> RecipeValue {
        let invalid = TransformFailure("Check the operation and its arguments.")
        switch (name, args.count) {
        case ("strip", 1), ("step.trim", 1):
            return .text(try args[0].textValue().trimmingCharacters(in: .whitespacesAndNewlines))
        case ("upper", 1), ("step.uppercase", 1): return .text(try args[0].textValue().uppercased())
        case ("lower", 1), ("step.lowercase", 1): return .text(try args[0].textValue().lowercased())
        case ("startswith", 2): return .flag(try args[0].textValue().hasPrefix(args[1].textValue()))
        case ("endswith", 2): return .flag(try args[0].textValue().hasSuffix(args[1].textValue()))
        case ("splitlines", 1):
            let lines = try args[0].textValue().split(maxSplits: 1_000, omittingEmptySubsequences: false,
                                                      whereSeparator: \.isNewline)
            return .list(lines.map { .text(String($0)) })
        case ("split", 2):
            let separator = try args[1].textValue()
            guard !separator.isEmpty else { throw invalid }
            let text = try args[0].textValue()
            var rest = text[...]
            var items: [RecipeValue] = []
            while let range = rest.range(of: separator, options: .literal) {
                try budget.checkTime()
                guard items.count < 999 else { throw TransformFailure("List exceeds 1,000 values.") }
                items.append(.text(String(rest[..<range.lowerBound])))
                rest = rest[range.upperBound...]
            }
            items.append(.text(String(rest)))
            return .list(items)
        case ("join", 2):
            let separator = try args[0].textValue(), items = try args[1].items().map { try $0.textValue() }
            guard separator.utf8.count * max(0, items.count - 1) + args[1].cost - items.count <= TransformLimits.bytes
            else { throw TransformFailure("Joined result exceeds 64 KiB.") }
            return .text(items.joined(separator: separator))
        case ("step.replace", 3), ("step.replaceAll", 3), ("replace", 3):
            let text = try args[0].textValue(), find = try args[1].textValue(), replacement = try args[2].textValue()
            guard !find.isEmpty else { throw TransformFailure("Enter nonempty text to replace.") }
            var result = "", rest = text[...]
            while let range = rest.range(of: find, options: .literal) {
                guard result.utf8.count + rest[..<range.lowerBound].utf8.count + replacement.utf8.count
                        <= TransformLimits.bytes else { throw TransformFailure("Result exceeds 64 KiB.") }
                result += rest[..<range.lowerBound]
                result += replacement
                rest = rest[range.upperBound...]
                if name == "step.replace" { break }
                try budget.checkTime()
            }
            result += rest
            return .text(result)
        case ("step.prefix", 2), ("step.suffix", 2):
            let text = try args[0].textValue(), addition = try args[1].textValue()
            guard !addition.isEmpty else { throw TransformFailure("Enter the text to add.") }
            return .text(name == "step.prefix" ? addition + text : text + addition)
        case ("step.removeBlankLines", 1):
            // Each line keeps its own line break. The last one loses it, as nothing follows.
            var kept = "", rest = try args[0].textValue()[...]
            while !rest.isEmpty {
                let end = rest.firstIndex(where: \.isNewline).map(rest.index(after:)) ?? rest.endIndex
                if !rest[..<end].allSatisfy(\.isWhitespace) { kept += rest[..<end] }
                rest = rest[end...]
                try budget.checkTime()
            }
            if kept.last?.isNewline == true { kept.removeLast() }
            return .text(kept)
        case ("range", 1), ("range", 2):
            guard case .number(let end) = args[args.count - 1] else { throw invalid }
            var start = 0
            if args.count == 2 {
                guard case .number(let from) = args[0] else { throw invalid }
                start = from
            }
            guard end - start <= 1000 else { throw TransformFailure("Use at most 1,000 iterations.") }
            return .list((start..<max(start, end)).map(RecipeValue.number))
        case ("len", 1):
            if case .list(let items) = args[0] { return .number(items.count) }
            return .number(try args[0].textValue().count)
        case ("str", 1):
            guard case .number(let number) = args[0] else { throw invalid }
            return .text(String(number))
        case ("match", 2):
            return .flag(try RecipePattern(args[0].textValue()).matches(args[1].textValue(), budget: budget))
        case ("sub", 3):
            let pattern = try RecipePattern(args[0].textValue())
            return .text(try pattern.replacing(in: args[2].textValue(), with: args[1].textValue(), budget: budget))
        case ("color", 2), ("step.color", 2):
            let format = try args[name == "color" ? 0 : 1].textValue()
            guard let color = TransformColorFormat(rawValue: format) else { throw invalid }
            return .text(try color.convert(args[name == "color" ? 1 : 0].textValue()))
        default: throw invalid
        }
    }
}
