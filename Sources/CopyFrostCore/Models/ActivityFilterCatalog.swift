// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// All is fixed outside the editable list. Music and Audio share the same ID.
public enum ActivityFilterCatalog {
    public struct Definition: Identifiable, Hashable, Sendable {
        public let id: String
        public let name: String
        public let group: String
        public let description: String
        let rank: Int

        fileprivate init(_ id: String, _ name: String, _ group: String, _ description: String, _ rank: Int = 750) {
            self.id = id
            self.name = name
            self.group = group
            self.description = description
            self.rank = rank
        }
    }

    public static let builtIns: [Definition] = [
        .init("proxies", "Proxies", "Types", "References to originals on disk", 410),
        .init("text", "Text", "Types", "Text records", 520),
        .init("link", "Links", "Types", "Web links"),
        .init("image", "Images", "Types", "Image records"),
        .init("code", "Code", "Types", "Source code"),
        .init("data", "Data", "Types", "Structured data"),
        .init("secret", "Secrets", "Types", "Protected records with concealed content", 1000),
        .init("personal", "Personal", "Types", "Records classified as personal information", 950),
        .init("file", "Files", "Types", "File records", 520),
        .init("color", "Colors", "Types", "Color values"),
        .init("video", "Video", "Types", "Video clips"),
        .init("audio", "Music", "Types", "Audio clips, including music and recordings"),
        .init("pinned", "Pinned", "Status", "Records you pinned", 220),
        .init("recent", "Last hour", "Status", "Captured in the last 60 minutes", 100),
        .init("missing", "Missing originals", "Status", "Originals marked unavailable, deleted or in the Bin", 940),
        .init("media", "Media", "Media", "Video and audio clips", 450),
        .init("recordings", "Recordings", "Media", "Videos with screen recording names or capture sources", 860),
        .init("lossless", "Lossless audio", "Media", "WAV, AIFF, FLAC or ALAC files", 860),
        .init("subtitles", "Captions", "Media", "SubRip or WebVTT files and cues", 900),
        .init("transcript", "Transcripts", "Media", "Speaker labels or timed transcript blocks", 880),
        .init("timestamps", "Timecodes", "Media", "Time values in text or subtitle cues", 800),
        .init("screenshot", "Screenshots", "Media", "Images with screenshot names or capture sources", 860),
        .init("documents", "Documents", "Documents", "PDFs, office files and text documents", 450),
        .init("pdf", "PDFs", "Documents", "PDF data or files ending in .pdf", 900),
        .init("word", "Word processing", "Documents", "Word, OpenDocument text, RTF or Pages files", 900),
        .init("slides", "Presentations", "Documents", "Keynote, PowerPoint or OpenDocument slides", 900),
        .init("sheets", "Spreadsheets", "Documents", "Excel, Numbers, ODS or delimited tables", 885),
        .init("notes", "Notes", "Documents", "Writing from note or chat apps", 680),
        .init("quotes", "Quotes", "Documents", "Quoted text or block quotes", 800),
        .init("todo", "To-dos", "Documents", "TODO markers or unchecked boxes", 870),
        .init("markdown", "Markdown", "Documents", "Markdown files, headings, lists, emphasis or fences", 850),
        .init("prompt", "Prompts", "AI & code", "Prompt or Instructions headings", 890),
        .init("response", "AI replies", "AI & code", "Text from assistant apps or marked as a reply", 890),
        .init("fences", "Code blocks", "AI & code", "Fenced code snippets", 860),
        .init("terminal", "Terminal", "AI & code", "Text copied from a terminal app", 860),
        .init("trace", "Errors & traces", "AI & code", "Error messages or stack traces", 890),
        .init("patch", "Diffs", "AI & code", "Patch hunks or unified diffs", 900),
        .init("json", "JSON", "Data & design", "Valid JSON objects or arrays", 900),
        .init("tables", "Tables", "Data & design", "CSV or tab-separated rows", 900),
        .init("yaml", "YAML", "Data & design", "YAML files or configuration blocks", 900),
        .init("xml", "XML", "Data & design", "XML files, declarations or structured tags", 900),
        .init("svg", "SVG", "Data & design", "SVG files or markup", 910),
        .init("hex", "Hex colors", "Data & design", "Three, six or eight hexadecimal color digits", 900)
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
