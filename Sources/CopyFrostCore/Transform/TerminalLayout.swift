// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public enum TerminalWidth: Codable, Hashable, Sendable {
    case keepParagraphs
    case columns(Int)

    public var columnCount: Int? {
        if case .columns(let count) = self { return count }
        return nil
    }
}

extension TransformConfig {
    /// Capture checks admission, protection and plain-text eligibility before invoking this hook.
    public func restoredTerminalText(_ text: String, sourceBundleID: String?) -> String? {
        guard restoreTerminalOnCopy, sourceBundleID == "com.apple.Terminal",
              !disabledBuiltins.contains(BuiltinTransform.terminalLayout.id),
              let output = try? TerminalLayout.restore(text, width: options.terminalWidth, automatic: true),
              !output.isEmpty, !output.utf8.elementsEqual(text.utf8) else { return nil }
        return output
    }
}

enum TerminalLayout {
    private static let commands: Set<String> = [
        "alias", "awk", "bash", "brew", "cat", "cd", "chmod", "cp", "curl", "defaults", "docker",
        "echo", "env", "export", "find", "git", "go", "grep", "head", "kill", "less", "ls", "make",
        "mkdir", "mv", "node", "npm", "open", "perl", "pip", "printf", "ps", "pwd", "python",
        "python3", "rm", "rsync", "sed", "sh", "source", "ssh", "sudo", "swift", "tail", "tar",
        "touch", "uv", "wget", "which", "whereis", "xcodebuild", "zsh", "func", "let", "var", "const", "class", "struct",
        "import", "return", "def", "for", "while", "if", "SELECT", "INSERT", "UPDATE", "DELETE"
    ]

    private static func listMark(_ word: Substring) -> Bool {
        if ["-", "*", "•", "▪"].contains(String(word)) { return true }
        return (2...4).contains(word.count) && (word.last == "." || word.last == ")") &&
            word.dropLast().allSatisfy { $0.isASCII && $0.isNumber }
    }

    private static func boundary(after word: Substring) -> Bool {
        word.last.map { ".!?…:)".contains($0) } == true
    }

    /// Width alone cannot distinguish prose from an invocation of an unfamiliar command.
    private static func looksLikeProse(_ line: String) -> Bool {
        let words = line.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        var proseWords = 0
        var inlineList = false
        for (index, word) in words.enumerated() {
            if listMark(word), index > 0, index + 1 < words.count, boundary(after: words[index - 1]) {
                inlineList = true
            }
            if word.first?.isLetter == true && !word.contains("://") { proseWords += 1 }
        }
        // The text before the list also needs a prose marker. A list in an argument is insufficient.
        if inlineList && proseWords >= 2, let first = words.first,
           first.first?.isUppercase == true || listMark(first) { return true }
        guard proseWords >= 3, let first = words.first, let last = words.last,
              first.first?.isUppercase == true || listMark(first),
              !last.contains("://"), let end = last.last else { return false }
        return ".!?…".contains(end)
    }

    private static func structured(_ line: String, automatic: Bool) -> Bool {
        guard let first = line.first, let word = line.split(whereSeparator: \.isWhitespace).first else {
            return false
        }
        if first.isWhitespace || "$%>#❯+|{[<~/".contains(first) || line.hasPrefix("--") ||
            line.contains("\t") || line.contains("\u{60}") || line.contains(" --") || line.contains("&&") ||
            line.contains(where: { "{};|\\".contains($0) }) || word.contains("(") ||
            commands.contains(String(word)) { return true }
        for token in line.split(whereSeparator: \.isWhitespace) where token.contains("=") {
            if !token.contains("://") { return true }
        }
        if automatic {
            // A quoted argument can itself resemble a list. Never rewrite its arguments.
            if line.contains("\"") || line.contains("'") || line.contains("$") { return true }
            // Err towards leaving possible command lines and tabular data untouched.
            if line.contains(" -") && !line.contains(" - ") { return true }
            if word.contains("/") || line.contains("  ") || line.contains(" -> ") ||
                line.contains("$(") || line.contains(" > ") || line.contains(" < ") { return true }
        }
        return false
    }

    static func restore(_ input: String, width: TerminalWidth, automatic: Bool = false) throws -> String {
        try TransformLimits.check(input)
        let limit = width.columnCount ?? Int.max
        guard limit > 0 else { throw TransformFailure("Enter a positive whole number of columns.") }
        let plain = input.replacingOccurrences(of: #"\x1B\[[0-?]*[ -/]*[@-~]"#,
                                               with: "", options: .regularExpression)
        guard !plain.contains("\u{1B}"), !plain.contains("\0") else { return input }
        let lines = plain.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        // A prompt or source delimiter can govern subsequent lines, including unindented ones.
        guard !lines.contains(where: { structured($0, automatic: automatic) }) else { return input }
        if automatic && !lines.allSatisfy(looksLikeProse) { return input }

        var output = ""
        func emit(_ line: String) throws {
            if !output.isEmpty { output.append("\n") }
            output += line
            try TransformLimits.check(output)
        }
        for raw in lines {
            try Task.checkCancellation()
            let words = raw.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if words.isEmpty {
                if !output.isEmpty && !output.hasSuffix("\n") { try emit("") }
                continue
            }
            var line = "", indent = "", length = 0, hasWord = false
            for (index, word) in words.enumerated() {
                if index + 1 < words.count, listMark(word),
                   index == 0 || (hasWord && boundary(after: words[index - 1])) {
                    if hasWord { try emit(line) }
                    if !output.isEmpty && !output.hasSuffix("\n") { try emit("") }
                    line = String(word) + " "
                    length = line.count
                    indent = String(repeating: " ", count: length)
                    hasWord = false
                    continue
                }
                let count = word.count
                if hasWord && length + 1 + count > limit {
                    try emit(line)
                    line = indent
                    length = indent.count
                    hasWord = false
                }
                if hasWord { line += " "; length += 1 }
                line += word
                length += count
                hasWord = true
            }
            if hasWord { try emit(line) }
        }
        if output.hasSuffix("\n") { output.removeLast() }
        return output
    }
}
