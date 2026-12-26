// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

enum ActivityText {
    static func lines(_ input: String) -> [String] {
        input.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
    }

    static func removingColors(_ input: String) throws -> String {
        let plain = input.replacingOccurrences(of: #"(?:\x1B\[|\x{9B})[0-9;:]*m"#, with: "",
                                               options: .regularExpression)
        guard !plain.contains("\u{1B}"), !plain.contains("\u{9B}") else {
            throw TransformFailure("This text contains unsupported terminal controls.")
        }
        return plain
    }

    static func prompt(_ input: String) -> String {
        var parts = lines(input)
        if input.hasPrefix("Prompt:") {
            parts[0] = parts[0].dropFirst(7).trimmingCharacters(in: .whitespaces)
        }
        if parts.first != "## Instructions" { parts.insert("## Instructions", at: 0) }
        return parts.map { $0 == "## Format" ? "## Expected output" : $0 }.joined(separator: "\n")
    }

    static func fence(_ input: String) -> String {
        // A delimiter in the snippet must not end the enclosing block.
        let hasTildes = input.contains("~~~")
        let marker: String
        if hasTildes && !input.contains("```") {
            marker = "```"
        } else {
            let longest = lines(input).map { $0.drop(while: \.isWhitespace).prefix(while: { $0 == "~" }).count }.max() ?? 0
            marker = String(repeating: "~", count: max(3, longest + 1))
        }
        return marker + "\n" + input + "\n" + marker
    }

    static func extract(_ input: String) throws -> String {
        var delimiter: (symbol: Character, length: Int)?
        var body: [String] = []
        var blocks: [String] = []
        for line in lines(input) {
            let indent = line.prefix(while: { $0 == " " }).count
            let content = line.dropFirst(indent)
            if let current = delimiter {
                let run = content.prefix(while: { $0 == current.symbol }).count
                if indent <= 3, run >= current.length, content.dropFirst(run).allSatisfy(\.isWhitespace) {
                    if !body.isEmpty { blocks.append(body.joined(separator: "\n")) }
                    body.removeAll(keepingCapacity: true)
                    delimiter = nil
                } else {
                    body.append(line)
                }
            } else if indent <= 3, let symbol = content.first, symbol == "~" || symbol == "`" {
                let run = content.prefix(while: { $0 == symbol }).count
                if run >= 3, symbol == "~" || !content.dropFirst(run).contains(symbol) {
                    delimiter = (symbol, run)
                }
            }
        }
        guard delimiter == nil, !blocks.isEmpty else {
            throw TransformFailure("Use text with complete fenced code blocks.")
        }
        return blocks.joined(separator: "\n\n")
    }

    static func plainMarkdown(_ input: String) -> String {
        var text = input.replacingOccurrences(of: #"(?m)^ {0,3}#{1,6}[ \t]+"#, with: "", options: .regularExpression)
        for pattern in [#"\*\*([^*\r\n]+)\*\*"#, #"(?<!\w)__([^_\r\n]+)__(?!\w)"#,
                        #"(?<!\w)\*([^\s*][^*\r\n]*)\*(?!\w)"#, #"(?<!\w)_([^\s_][^_\r\n]*)_(?!\w)"#] {
            text = text.replacingOccurrences(of: pattern, with: "$1", options: .regularExpression)
        }
        return text
    }

    static func joinWrappedLines(_ input: String) -> String {
        var output = ""
        var previousWasText = false
        for (index, line) in lines(input).enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if index > 0 { output += previousWasText && !trimmed.isEmpty ? " " : "\n" }
            output += trimmed
            previousWasText = !trimmed.isEmpty
        }
        return output
    }

    static func repairWords(_ input: String) -> String {
        input.replacingOccurrences(of: #"(?<=\p{L})-(?:\r\n|\r|\n)[ \t]*(?=\p{L})"#,
                                   with: "", options: .regularExpression)
    }

    static func bullets(_ input: String) -> String {
        lines(input).compactMap { line -> String? in
            var item = line.trimmingCharacters(in: .whitespaces)
            if item.hasPrefix("- ") || item.hasPrefix("* ") || item.hasPrefix("• ") {
                item = item.dropFirst(2).trimmingCharacters(in: .whitespaces)
            }
            return item.isEmpty ? nil : "• " + item
        }.joined(separator: "\n")
    }

    static func orderedLines(_ input: String, sort: Bool) -> String {
        var rows = lines(input)
        let terminated = input.last?.isNewline == true
        if terminated { rows.removeLast() }
        if sort {
            rows.sort()
        } else {
            var seen = Set<Data>()
            rows = rows.filter { seen.insert(Data($0.utf8)).inserted }
        }
        return rows.joined(separator: "\n") + (terminated ? "\n" : "")
    }

    static func table(_ input: String, markdown: Bool) throws -> String {
        var rows = lines(input)
        if rows.last == "" { rows.removeLast() }
        var columns = 0
        var output = ""
        for (index, row) in rows.enumerated() {
            let cells = row.components(separatedBy: "\t")
            if index == 0 { columns = cells.count }
            guard columns >= 2, cells.count == columns else {
                throw TransformFailure("Use tab-separated rows with the same number of columns.")
            }
            if index > 0 { output += "\n" }
            if markdown {
                let escaped = cells.map {
                    $0.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "|", with: "\\|")
                }
                output += "| " + escaped.joined(separator: " | ") + " |"
                if index == 0 { output += "\n|" + String(repeating: " --- |", count: columns) }
            } else {
                output += cells.map { cell in
                    guard cell.contains(",") || cell.contains("\"") else { return cell }
                    return "\"" + cell.replacingOccurrences(of: "\"", with: "\"\"") + "\""
                }.joined(separator: ",")
            }
            try TransformLimits.check(output)
        }
        return output
    }
}
