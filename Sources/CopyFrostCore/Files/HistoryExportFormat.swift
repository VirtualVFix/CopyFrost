// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum HistoryExportTextFormat: String, Codable, CaseIterable, Sendable {
    case matchContent, plainText, markdown
}

public enum HistoryExportError: Error, Equatable, Sendable {
    case cancelled, unavailable, originalUnavailable, unsupported, invalidName
    case sourceDestination, collision, destinationChanged, destinationUnavailable, insufficientSpace
}

public struct HistoryExportFormat: Hashable, Sendable {
    public enum Kind: Sendable, Hashable {
        case original, plainText, caption, markdown, formattedText, internetLocation
        case sourceText, css, png, jpeg, data
    }

    public let kind: Kind
    public let fileExtension: String
    let uti: String?

    static let videoFrame = Self(.png, "png")

    private init(_ kind: Kind, _ suffix: String, _ uti: String? = nil) {
        self.kind = kind
        fileExtension = suffix
        self.uti = uti
    }

    private static let textExtensions: Set<String> = [
        "md", "markdown", "json", "xml", "html", "css", "csv", "tsv", "yaml", "yml", "toml",
        "swift", "py", "js", "ts", "java", "kt", "c", "cpp", "h", "rb", "rs", "go", "sql", "srt", "vtt"
    ]

    private static func sourceExtension(_ request: PasteRequest, row: HistoryRow) -> String? {
        let suffix = ((row.fileName ?? "") as NSString).pathExtension.lowercased()
        if textExtensions.contains(suffix) { return suffix }
        guard let text = request.plainText else { return nil }
        let start = text.prefix(256).trimmingCharacters(in: .whitespacesAndNewlines)
        if row.primaryType == .text && (start.hasPrefix("# ") || start.hasPrefix("## ") || start.hasPrefix("```")) {
            return "md"
        }
        if start.hasPrefix("WEBVTT") { return "vtt" }
        if start.hasPrefix("1\n00:"), start.contains(" --> ") { return "srt" }
        if row.primaryType == .data {
            if start.hasPrefix("{") || start.hasPrefix("[") { return "json" }
            if start.hasPrefix("<?xml") { return "xml" }
        }
        if row.primaryType == .code {
            if start.hasPrefix("import SwiftUI") || start.hasPrefix("import Foundation") { return "swift" }
            if start.hasPrefix("def ") || start.hasPrefix("from typing import") { return "py" }
        }
        return nil
    }

    private static func safeExtension(_ suffix: String) -> String? {
        guard (1...16).contains(suffix.utf8.count),
              suffix.utf8.allSatisfy({ (48...57).contains($0) || (97...122).contains($0) }) else { return nil }
        return suffix
    }

    static func choices(for request: PasteRequest, row: HistoryRow) -> [Self] {
        let privateName = row.isProtected || row.primaryType == .personalInfo
        if let reference = request.fileReference {
            let suffix = ((reference.capturedName ?? "") as NSString).pathExtension.lowercased()
            let safe = safeExtension(suffix)
            let known = safe.flatMap { UTType(filenameExtension: $0) }?.isDeclared == true
            let ext = privateName && !known ? "dat" : (safe ?? "dat")
            return [Self(.original, ext)]
        }

        let types = Set(request.formats.map(\.uti))
        let plain = PasteboardUTI.utf8PlainText
        let rich = PasteboardUTI.rtf
        let hasText = types.contains(plain) && request.plainText != nil
        let images = PasteboardUTI.payloadTypes.filter { types.contains($0) && PasteboardUTI.isImage($0) }
        var result: [Self] = []
        for uti in PasteboardUTI.payloadTypes where types.contains(uti) && PasteboardUTI.isBinaryPayload(uti) {
            let ext = PasteboardUTI.fileExtension(forUTI: uti) ?? "dat"
            result.append(Self(ext == "dat" ? .data : .original, ext, uti))
        }
        if let image = images.first {
            if !types.contains(PasteboardUTI.png) { result.append(Self(.png, "png", image)) }
            if !types.contains("public.jpeg") { result.append(Self(.jpeg, "jpg", image)) }
        }
        if !privateName, row.primaryType == .link || types.contains(PasteboardUTI.url),
           let link = request.formats.first(where: { $0.uti == PasteboardUTI.url }) ??
                request.formats.first(where: { $0.uti == plain }),
           webLocation(link.data) != nil {
            result.append(Self(.internetLocation, "webloc", link.uti))
        }
        if types.contains(rich) && !privateName { result.append(Self(.formattedText, "rtf", rich)) }
        if hasText {
            let suffix = privateName || !images.isEmpty ? nil : sourceExtension(request, row: row)
            if let suffix {
                result.append(Self(["md", "markdown"].contains(suffix) ? .markdown : .sourceText, suffix, plain))
            }
            result.append(Self(images.isEmpty ? .plainText : .caption, "txt", plain))
            if !privateName && images.isEmpty {
                if row.primaryType == .color && suffix != "css" { result.append(Self(.css, "css", plain)) }
                if row.primaryType == .text && !result.contains(where: { $0.kind == .markdown }) {
                    result.append(Self(.markdown, "md", plain))
                }
            }
        }
        if types.contains(rich) && privateName { result.append(Self(.formattedText, "rtf", rich)) }
        if types.contains(PasteboardUTI.url) && !hasText {
            result.append(Self(.plainText, "txt", PasteboardUTI.url))
        }
        if types.contains(PasteboardUTI.html) { result.append(Self(.original, "html", PasteboardUTI.html)) }
        if result.isEmpty, let type = PasteboardUTI.payloadTypes.first(where: {
            types.contains($0) && $0 != PasteboardUTI.fileURL
        }) {
            result.append(Self(.data, "dat", type))
        }
        return result
    }

    private static func webLocation(_ bytes: Data) -> String? {
        guard let value = String(data: bytes, encoding: .utf8),
              let url = URL(string: value, encodingInvalidCharacters: false),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil,
              url.user == nil, url.password == nil else { return nil }
        return value
    }

    func output(_ request: PasteRequest) throws -> Data {
        guard let uti, PasteboardUTI.isSupportedPayload(uti), uti != PasteboardUTI.fileURL,
              let data = request.formats.first(where: { $0.uti == uti })?.data, !data.isEmpty
        else { throw HistoryExportError.unsupported }
        switch kind {
        case .internetLocation:
            guard let url = Self.webLocation(data) else { throw HistoryExportError.unsupported }
            return try PropertyListSerialization.data(fromPropertyList: ["URL": url], format: .xml, options: 0)
        case .png, .jpeg:
            guard let input = CGImageSourceCreateWithData(data as CFData, nil),
                  let info = CGImageSourceCopyPropertiesAtIndex(input, 0, nil) as? [CFString: Any],
                  let width = info[kCGImagePropertyPixelWidth] as? Int,
                  let height = info[kCGImagePropertyPixelHeight] as? Int,
                  width > 0, height > 0, width <= 32_000_000 / height,
                  let image = CGImageSourceCreateThumbnailAtIndex(input, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: max(width, height)
                  ] as CFDictionary)
            else { throw HistoryExportError.unsupported }
            let bytes = NSMutableData()
            let type = kind == .png ? UTType.png : UTType.jpeg
            guard let output = CGImageDestinationCreateWithData(bytes, type.identifier as CFString, 1, nil)
            else { throw HistoryExportError.unsupported }
            CGImageDestinationAddImage(output, image, nil)
            guard CGImageDestinationFinalize(output) else { throw HistoryExportError.unsupported }
            return bytes as Data
        default:
            return data
        }
    }

    public func filename(base: String) throws -> String {
        var name = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let suffix = "." + fileExtension
        while name.lowercased().hasSuffix(suffix.lowercased()) { name.removeLast(suffix.count) }
        guard !name.isEmpty, !name.hasPrefix("."), !name.hasSuffix("."),
              name.rangeOfCharacter(from: .controlCharacters.union(CharacterSet(charactersIn: "/:"))) == nil,
              name.utf8.count + suffix.utf8.count <= 255 else { throw HistoryExportError.invalidName }
        return name + suffix
    }
}
