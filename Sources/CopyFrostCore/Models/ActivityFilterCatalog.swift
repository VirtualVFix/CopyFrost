// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// All is fixed outside the editable list. Music and Audio share the same ID.
public enum ActivityFilterCatalog {
    public struct Definition: Identifiable, Hashable, Sendable {
        public let id: String
        public let name: String
        /// Saved custom filters are checked against this, whatever the app's language is.
        package let englishName: String
        public let group: String
        public let description: String
        let rank: Int

        fileprivate init(_ id: String, _ name: LocalizedStringResource, _ group: String,
                         _ description: LocalizedStringResource, _ rank: Int = 750, english: String? = nil) {
            self.id = id
            self.name = String(localized: name)
            englishName = english ?? name.key
            self.group = group
            self.description = String(localized: description)
            self.rank = rank
        }
    }

    private static let types = String(localized: "Types")
    private static let status = String(localized: "Status")
    private static let media = String(localized: "Media")
    private static let documents = String(localized: "Documents")
    private static let aiAndCode = String(localized: "AI & code")
    private static let dataAndDesign = String(localized: "Data & design")

    public static let builtIns: [Definition] = [
        .init("proxies", LocalizedStringResource("Proxies"), types,
              LocalizedStringResource("References to originals on disk"), 410),
        .init("text", LocalizedStringResource("Text"), types,
              LocalizedStringResource("Text records"), 520),
        .init("link", LocalizedStringResource("Links"), types,
              LocalizedStringResource("Web links")),
        .init("image", LocalizedStringResource("Images"), types,
              LocalizedStringResource("Image records")),
        .init("code", LocalizedStringResource("Code"), types,
              LocalizedStringResource("Source code")),
        .init("data", LocalizedStringResource("Data"), types,
              LocalizedStringResource("Structured data")),
        .init("secret", LocalizedStringResource("Secrets"), types,
              LocalizedStringResource("Protected records with concealed content"), 1000),
        .init("personal", LocalizedStringResource("Personal"), types,
              LocalizedStringResource("Records classified as personal information"), 950),
        .init("file", LocalizedStringResource("Files"), types,
              LocalizedStringResource("File records"), 520),
        .init("color", LocalizedStringResource("Colors"), types,
              LocalizedStringResource("Color values")),
        .init("video", LocalizedStringResource("Video"), types,
              LocalizedStringResource("Video clips")),
        .init("audio", LocalizedStringResource("Music"), types,
              LocalizedStringResource("Audio clips, including music and recordings")),
        .init("pinned", LocalizedStringResource("filterName.pinned", defaultValue: "Pinned", comment: "Name of a filter: the records that are pinned"), status,
              LocalizedStringResource("Records you pinned"), 220, english: "Pinned"),
        .init("recent", LocalizedStringResource("Last hour"), status,
              LocalizedStringResource("Captured in the last 60 minutes"), 100),
        .init("missing", LocalizedStringResource("Missing originals"), status,
              LocalizedStringResource("Originals marked unavailable, deleted or in the Bin"), 940),
        .init("media", LocalizedStringResource("Media"), media,
              LocalizedStringResource("Video and audio clips"), 450),
        .init("recordings", LocalizedStringResource("Recordings"), media,
              LocalizedStringResource("Videos with screen recording names or capture sources"), 860),
        .init("lossless", LocalizedStringResource("Lossless audio"), media,
              LocalizedStringResource("WAV, AIFF, FLAC or ALAC files"), 860),
        .init("subtitles", LocalizedStringResource("Captions"), media,
              LocalizedStringResource("SubRip or WebVTT files and cues"), 900),
        .init("transcript", LocalizedStringResource("Transcripts"), media,
              LocalizedStringResource("Speaker labels or timed transcript blocks"), 880),
        .init("timestamps", LocalizedStringResource("Timecodes"), media,
              LocalizedStringResource("Time values in text or subtitle cues"), 800),
        .init("screenshot", LocalizedStringResource("Screenshots"), media,
              LocalizedStringResource("Images with screenshot names or capture sources"), 860),
        .init("documents", LocalizedStringResource("Documents"), documents,
              LocalizedStringResource("PDFs, office files and text documents"), 450),
        .init("pdf", LocalizedStringResource("PDFs"), documents,
              LocalizedStringResource("PDF data or files ending in .pdf"), 900),
        .init("word", LocalizedStringResource("Word processing"), documents,
              LocalizedStringResource("Word, OpenDocument text, RTF or Pages files"), 900),
        .init("slides", LocalizedStringResource("Presentations"), documents,
              LocalizedStringResource("Keynote, PowerPoint or OpenDocument slides"), 900),
        .init("sheets", LocalizedStringResource("Spreadsheets"), documents,
              LocalizedStringResource("Excel, Numbers, ODS or delimited tables"), 885),
        .init("notes", LocalizedStringResource("Notes"), documents,
              LocalizedStringResource("Writing from note or chat apps"), 680),
        .init("quotes", LocalizedStringResource("Quotes"), documents,
              LocalizedStringResource("Quoted text or block quotes"), 800),
        .init("todo", LocalizedStringResource("To-dos"), documents,
              LocalizedStringResource("TODO markers or unchecked boxes"), 870),
        .init("markdown", LocalizedStringResource("Markdown"), documents,
              LocalizedStringResource("Markdown files, headings, lists, emphasis or fences"), 850),
        .init("prompt", LocalizedStringResource("Prompts"), aiAndCode,
              LocalizedStringResource("Prompt or Instructions headings"), 890),
        .init("response", LocalizedStringResource("AI replies"), aiAndCode,
              LocalizedStringResource("Text from assistant apps or marked as a reply"), 890),
        .init("fences", LocalizedStringResource("Code blocks"), aiAndCode,
              LocalizedStringResource("Fenced code snippets"), 860),
        .init("terminal", LocalizedStringResource("Terminal"), aiAndCode,
              LocalizedStringResource("Text copied from a terminal app"), 860),
        .init("trace", LocalizedStringResource("Errors & traces"), aiAndCode,
              LocalizedStringResource("Error messages or stack traces"), 890),
        .init("patch", LocalizedStringResource("Diffs"), aiAndCode,
              LocalizedStringResource("Patch hunks or unified diffs"), 900),
        .init("json", LocalizedStringResource("JSON"), dataAndDesign,
              LocalizedStringResource("Valid JSON objects or arrays"), 900),
        .init("tables", LocalizedStringResource("Tables"), dataAndDesign,
              LocalizedStringResource("CSV or tab-separated rows"), 900),
        .init("yaml", LocalizedStringResource("YAML"), dataAndDesign,
              LocalizedStringResource("YAML files or configuration blocks"), 900),
        .init("xml", LocalizedStringResource("XML"), dataAndDesign,
              LocalizedStringResource("XML files, declarations or structured tags"), 900),
        .init("svg", LocalizedStringResource("SVG"), dataAndDesign,
              LocalizedStringResource("SVG files or markup"), 910),
        .init("hex", LocalizedStringResource("Hex colors"), dataAndDesign,
              LocalizedStringResource("Three, six or eight hexadecimal color digits"), 900)
    ]

    public static let basicIDs = [
        "proxies", "text", "link", "image", "code", "data", "secret", "personal", "file", "color", "video", "audio"
    ]
    static let ranks = Dictionary(uniqueKeysWithValues: builtIns.map { ($0.id, $0.rank) })

    static func typeID(_ type: PrimaryType) -> String? {
        switch type {
        case .music: "audio"
        case .credential: "secret"
        case .personalInfo: "personal"
        case .other: nil
        default: type.rawValue
        }
    }
}
