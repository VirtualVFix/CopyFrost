// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

extension ActivityText {
    private static func webLabel(_ value: String) throws -> String {
        guard Classifier.isWebLink(value), let url = URL(string: value, encodingInvalidCharacters: false),
              url.user == nil, url.password == nil, let host = url.host, !host.isEmpty else {
            throw TransformFailure("Use one HTTP or HTTPS link without credentials.")
        }
        let labels = host.split(separator: ".")
        if labels.count == 2, let first = labels.first { return String(first).capitalized }
        return host
    }

    private static func escapedLabel(_ label: String) -> String {
        label.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[")
            .replacingOccurrences(of: "]", with: "\\]")
    }

    static func markdownLink(_ input: String) throws -> String {
        let link = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = try webLabel(link)
        let target = link.replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29")
        return "[\(escapedLabel(label))](\(target))"
    }

    static func citation(_ input: String) throws -> String {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.contains("://") && !value.lowercased().hasPrefix("file://") {
            return try webLabel(value) + " — " + value
        }
        return try fileName(value) + " · Document"
    }

    // Treat paths as supplied text only. Never resolve a reference or inspect a file.
    static func fileName(_ input: String) throws -> String {
        let invalid = TransformFailure("Use a single file name or path.")
        var path = input.trimmingCharacters(in: .newlines)
        if path.contains("://") {
            guard !path.contains(where: \.isNewline),
                  let parts = URLComponents(string: path), let scheme = parts.scheme?.lowercased(),
                  ["http", "https", "file"].contains(scheme), parts.user == nil, parts.password == nil else {
                throw invalid
            }
            path = parts.path
        }
        guard path.rangeOfCharacter(from: .controlCharacters) == nil,
              !path.contains(where: \.isNewline), !path.hasSuffix("/"), !path.hasSuffix("\\"),
              let name = path.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last,
              name != ".", name != "..", !name.allSatisfy(\.isWhitespace) else { throw invalid }
        return String(name)
    }

    static func markdownImage(_ input: String) throws -> String {
        let name = try fileName(input)
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        guard let target = name.addingPercentEncoding(withAllowedCharacters: allowed) else {
            throw TransformFailure("Use an image file name.")
        }
        let stem: String
        if let dot = name.lastIndex(of: "."), dot != name.startIndex {
            stem = String(name[..<dot])
        } else {
            stem = name
        }
        return "![\(escapedLabel(stem))](\(target))"
    }
}
