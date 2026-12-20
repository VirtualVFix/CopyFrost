// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import CopyNestCore

@MainActor
enum TransformSourceHighlight {
    // Both methods use the same lexical forms. Consume unfinished quotes through
    // end of line so a # inside a string never starts a comment while typing.
    private static let tokens: [(pattern: String, color: NSColor)] = [
        (#"#[^\r\n]*"#, NSColor(PreviewText.Ink.comment)),
        (#"r?"(?:\\[^\r\n]|[^"\\\r\n])*+"?|r?'(?:\\[^\r\n]|[^'\\\r\n])*+'?"#, NSColor(PreviewText.Ink.string)),
        (#"\b(?:def|if|elif|else|for|in|return)\b"#, NSColor(PreviewText.Ink.keyword)),
        (#"\b[A-Za-z][A-Za-z0-9_]*+(?=[ \t]*\()"#, NSColor(PreviewText.Ink.call)),
        (#"\b[0-9]+\b"#, NSColor(PreviewText.Ink.number)),
        (#"[\[\]().,:=+!<>]+"#, NSColor(PreviewText.Ink.dim))
    ]
    private static let lexer = try? NSRegularExpression(
        pattern: tokens.map { "(\($0.pattern))" }.joined(separator: "|")
    )

    static func apply(to editor: NSTextView) {
        guard !editor.hasMarkedText(), let storage = editor.textStorage,
              storage.length > 0, let layout = editor.layoutManager else { return }
        let all = NSRange(location: 0, length: storage.length)
        // Temporary attributes leave text storage, selection and local undo alone.
        layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: all)
        guard all.length <= TransformLimits.sourceBytes, let lexer else { return }
        let source = storage.string
        guard source.utf8.count <= TransformLimits.sourceBytes else { return }
        for match in lexer.matches(in: source, range: all) {
            if let index = tokens.indices.first(where: { match.range(at: $0 + 1).location != NSNotFound }) {
                layout.addTemporaryAttribute(.foregroundColor, value: tokens[index].color,
                                             forCharacterRange: match.range)
            }
        }
    }
}
