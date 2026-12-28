// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Japanese and Chinese put no space between two sentences, and end them with a sign of their own.
extension Sequence<String> {
    /// Complete sentences, one after the other.
    var asSentences: String {
        joined { String(localized: "text.sentences", defaultValue: "\($0) \($1)", comment: "Two complete sentences, one after the other") }
    }

    /// Parts without a full stop, for VoiceOver.
    var asSpokenParts: String {
        joined { String(localized: "text.parts", defaultValue: "\($0). \($1)", comment: "Two parts of a spoken text, with a pause between them") }
    }

    /// The entries of a list. Japanese and Chinese have their own comma.
    var asList: String {
        joined { String(localized: "text.list", defaultValue: "\($0), \($1)", comment: "Two entries of a list, such as Text, HTML") }
    }

    private func joined(_ pair: (String, String) -> String) -> String {
        var parts = makeIterator()
        guard var text = parts.next() else { return "" }
        while let next = parts.next() { text = pair(text, next) }
        return text
    }
}
