// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public enum TextSyntax: String, Sendable, CaseIterable {
    case swift, python, html, json, yaml, xml

    public var primaryType: PrimaryType {
        switch self {
        case .swift, .python, .html: .code
        case .json, .yaml, .xml: .data
        }
    }

    /// Recognize complete, bounded values. Never hand markup to a renderer or resolve entities.
    public static func detect(_ text: String) -> Self? {
        guard text.utf8.count <= Classifier.analysisByteLimit else { return nil }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = value.first else { return nil }
        if first == "{" || first == "[" {
            return (try? JSONSerialization.jsonObject(with: Data(value.utf8))) == nil ? nil : .json
        }
        if first == "<" { return markup(value) }

        let lines = value.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        let source = lines.filter { !$0.isEmpty && !$0.hasPrefix("#") && !$0.hasPrefix("//") }
        guard let start = source.first else { return nil }
        if start.matches(#"^(?:async +)?def +[A-Za-z_]\w*\([^)]*\) *(?:-> *[^:]+)?:\s*"#)
            || start.matches(#"^from +[\w.]+ +import +\w+"#)
            || (start.matches(#"^import +[a-z_]\w*(?:\.\w+)*$"#) && source.count > 1
                && source.dropFirst().contains(where: { $0.contains("(") && $0.contains(")") })) {
            return .python
        }
        let declaration = source.first { !$0.hasPrefix("import ") && !$0.hasPrefix("@") }
        if let declaration, declaration.matches(#"^(?:(?:public|private|internal|final|static|mutating) +)*(?:func +\w+\s*\(|(?:struct|enum|actor|protocol|class|extension) +\w+[^{}]*\{|(?:let|var) +\w+ *(?:: *[^=]+)?= *\S)"#) {
            return .swift
        }

        // A single "label: value" is common prose. Require a document marker or multiple keys.
        var keys = 0
        for line in source where line != "---" && line != "..." {
            if line.matches(#"^(?:- +)?[A-Za-z_][\w.-]*:(?:\s|$)"#) { keys += 1 }
            else if !line.hasPrefix("- ") { return nil }
        }
        return keys >= 2 || (keys == 1 && start == "---") ? .yaml : nil
    }

    private static func markup(_ value: String) -> Self? {
        guard value.last == ">" else { return nil }
        let lower = value.lowercased()
        if lower.hasPrefix("<!doctype html>") && lower.contains("<html") { return .html }
        let declaredXML = value.hasPrefix("<?xml ")
        var body = value[...]
        if declaredXML {
            guard let end = value.range(of: "?>") else { return nil }
            body = value[end.upperBound...].drop(while: { $0.isWhitespace })
        }
        guard body.first == "<", let end = body.firstIndex(of: ">") else { return nil }
        let name = String(body.dropFirst().prefix { !$0.isWhitespace && $0 != ">" && $0 != "/" })
        guard name.matches(#"^[A-Za-z_][\w:.-]*$"#) else { return nil }
        let paired = body.hasSuffix("</\(name)>")
        let empty = body.index(after: end) == body.endIndex && body.hasSuffix("/>")
        guard paired || empty else { return nil }
        if !declaredXML && htmlTags.contains(name.lowercased()) { return .html }
        return .xml
    }

    private static let htmlTags: Set<String> = [
        "html", "head", "body", "main", "section", "article", "div", "span", "a", "p",
        "button", "form", "label", "ul", "ol", "li", "table", "h1", "h2", "h3", "pre",
        "code", "script", "style", "header", "footer", "nav", "strong", "img"
    ]
}

private extension String {
    func matches(_ pattern: String) -> Bool {
        range(of: pattern, options: .regularExpression) != nil
    }
}
