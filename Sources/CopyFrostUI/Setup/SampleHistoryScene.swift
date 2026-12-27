// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CopyFrostCore
import Foundation

/// One made-up copy. Its filters are written down here, strongest first, so no rule ever runs for a preview.
struct SampleRecord: Identifiable, Equatable, Sendable {
    let id: String
    let type: PrimaryType
    let name: String
    let source: String
    let minutes: Int
    let bytes: Int
    let filters: [String]
    var format = ""
    var text: String?
    var pinned = false

    static let movieBytes = 126_000_000

    static let all: [SampleRecord] = [
        .init(id: "note", type: .text, name: String(localized: "Review notes", comment: "Made-up sample record in Setup"), source: "Slack", minutes: 2, bytes: 156,
              filters: ["todo", "quotes", "notes", "text"], format: "RTF",
              text: """
              \(String(localized: "Hey team. Pushed the fix for the rate-limiter retry storm.", comment: "Made-up sample record in Setup"))

              \(String(localized: "The pull request is ready for review.", comment: "Made-up sample record in Setup"))
              https://example.org/review/42

              TODO: \(String(localized: "Send notes before EOD.", comment: "Made-up sample record in Setup"))
              """,
              pinned: true),
        .init(id: "photo", type: .image, name: String(localized: "Evening sail.jpg", comment: "Made-up sample record in Setup"), source: "Preview", minutes: 4, bytes: 89_000,
              filters: ["screenshot", "image"], format: "JPEG · 1440 × 900", pinned: true),
        .init(id: "json", type: .data, name: String(localized: "Service response", comment: "Made-up sample record in Setup"), source: "Xcode", minutes: 7, bytes: 82,
              filters: ["json", "data"], format: String(localized: "Text"),
              text: #"{"region":"west","timeout":30,"retry":{"limit":5,"delay":2},"enabled":true}"#),
        .init(id: "prompt", type: .text, name: String(localized: "Release prompt", comment: "Made-up sample record in Setup"), source: "Notes", minutes: 9, bytes: 142,
              filters: ["prompt", "markdown", "notes", "text"], format: "Markdown",
              text: """
              Prompt: \(String(localized: "Turn these field notes into a short release summary.", comment: "Made-up sample record in Setup"))

              ## \(String(localized: "Context", comment: "Made-up sample record in Setup"))
              - \(String(localized: "Fix the retry loop", comment: "Made-up sample record in Setup"))
              - \(String(localized: "Add a status indicator", comment: "Made-up sample record in Setup"))

              ## \(String(localized: "Format", comment: "Made-up sample record in Setup"))
              \(String(localized: "Three bullets.", comment: "Made-up sample record in Setup"))
              """),
        .init(id: "movie", type: .video, name: String(localized: "Harbor cut.mp4", comment: "Made-up sample record in Setup"), source: "Finder", minutes: 11, bytes: movieBytes,
              filters: ["recordings", "video", "media"], format: "MPEG-4 · 02:14 · 3840 × 2160"),
        .init(id: "swift", type: .code, name: "Selection.swift", source: "Xcode", minutes: 12, bytes: 117,
              filters: ["code"], format: String(localized: "Text"),
              text: "struct Clip {\n    let title: String\n    let pinned: Bool\n}\n\nlet favorites = clips.filter { $0.pinned }"),
        .init(id: "link", type: .link, name: String(localized: "Paper study", comment: "Made-up sample record in Setup"), source: "Safari", minutes: 16, bytes: 58,
              filters: ["link"], format: "URL", text: "https://example.org/paper%20study?utm_source=notes&v=4"),
        .init(id: "terminal", type: .text, name: String(localized: "Build output", comment: "Made-up sample record in Setup"), source: "Terminal", minutes: 18, bytes: 140,
              filters: ["trace", "terminal", "text"], format: String(localized: "Text"),
              text: "Build notes - Compiling the editor - Linking CopyFrost - Done.\nError: No selection\n  at readPreview (History.swift:42)"),
        .init(id: "sound", type: .music, name: String(localized: "Low Tide.wav", comment: "Made-up sample record in Setup"), source: "Music", minutes: 20, bytes: 1_500_000,
              filters: ["lossless", "audio", "media"], format: "WAV · 00:08 · " + String(localized: "Stereo")),
        .init(id: "pdf", type: .file, name: String(localized: "Coastlines.pdf", comment: "Made-up sample record in Setup"), source: "Preview", minutes: 22, bytes: 264_000,
              filters: ["pdf", "file", "documents"], format: "PDF · " + String(localized: "\(3) pages")),
        .init(id: "swatch", type: .color, name: String(localized: "Harbor blue", comment: "Made-up sample record in Setup"), source: "Figma", minutes: 24, bytes: 7,
              filters: ["hex", "color"], format: String(localized: "Text"), text: "#0A84FF"),
        .init(id: "private", type: .credential, name: String(localized: "Protected item"), source: "", minutes: 26, bytes: 0, filters: ["secret"]),
        .init(id: "deck", type: .file, name: String(localized: "Launch brief.key", comment: "Made-up sample record in Setup"), source: "Finder", minutes: 27, bytes: 18_000_000,
              filters: ["slides", "file", "documents"], format: "Keynote"),
        .init(id: "cue", type: .text, name: String(localized: "Interview.srt", comment: "Made-up sample record in Setup"), source: "Final Cut Pro", minutes: 30, bytes: 116,
              filters: ["subtitles", "transcript", "timestamps", "text"], format: String(localized: "Text"),
              text: """
              1
              00:00:02,400 --> 00:00:06,100
              \(String(localized: "Welcome to the harbor.", comment: "Made-up sample record in Setup"))

              2
              00:00:06,500 --> 00:00:08,100
              \(String(localized: "The light is fading.", comment: "Made-up sample record in Setup"))
              """),
        .init(id: "table", type: .data, name: "Bays.tsv", source: "Numbers", minutes: 32, bytes: 43,
              filters: ["tables", "sheets", "data", "documents"], format: String(localized: "Text"),
              text: "Place\tClips\nHarbor\t14\nShore\t8\nHarbor\t14"),
        .init(id: "contact", type: .personalInfo, name: String(localized: "Contact", comment: "Made-up sample record in Setup"), source: "Contacts", minutes: 34, bytes: 45,
              filters: ["personal"], format: String(localized: "Text"), text: "Casey Rivers\ncasey@example.org"),
        .init(id: "reply", type: .text, name: String(localized: "Draft answer", comment: "Made-up sample record in Setup"), source: "ChatGPT", minutes: 38, bytes: 118,
              filters: ["response", "fences", "markdown", "text"], format: "Markdown",
              text: """
              # \(String(localized: "Review checklist", comment: "Made-up sample record in Setup"))

              \(String(localized: "A small helper for **pinned** clips.", comment: "Made-up sample record in Setup"))

              ```swift
              let saved = clips.filter { $0.pinned }
              ```
              """)
    ]

    /// Joins the list only for the filter or transform that has no match above.
    static let extras: [SampleRecord] = [
        .init(id: "word", type: .file, name: String(localized: "Coastlines.docx", comment: "Made-up sample record in Setup"), source: "Finder", minutes: 1, bytes: 48_000,
              filters: ["word", "file", "documents"], format: "Word"),
        .init(id: "patch", type: .code, name: "Review.diff", source: "Xcode", minutes: 1, bytes: 27,
              filters: ["patch", "code"], format: String(localized: "Text"), text: "@@ -1 +1 @@\n- old\n+ new"),
        .init(id: "yaml", type: .data, name: "Export.yaml", source: "Xcode", minutes: 1, bytes: 27,
              filters: ["yaml", "data"], format: String(localized: "Text"), text: "project: Harbor\nformat: wav"),
        .init(id: "xml", type: .data, name: "Note.xml", source: "Xcode", minutes: 1, bytes: 19,
              filters: ["xml", "data"], format: String(localized: "Text"), text: "<clip>Harbor</clip>"),
        .init(id: "svg", type: .code, name: "Marker.svg", source: "Figma", minutes: 1, bytes: 57,
              filters: ["svg", "code"], format: String(localized: "Text"), text: #"<svg viewBox="0 0 16 16"><circle cx="8" cy="8" r="6"/></svg>"#),
        .init(id: "unb64", type: .text, name: String(localized: "Encoded text", comment: "Made-up sample record in Setup"), source: "Notes", minutes: 1, bytes: 8,
              filters: ["text"], format: String(localized: "Text"), text: "SGVsbG8=")
    ]

    /// Whether a built-in or custom transform has something to work on here.
    func fits(_ transform: String, custom: Bool = false) -> Bool {
        guard type != .credential else { return false }
        if custom { return text != nil && type != .personalInfo }
        switch transform {
        case "color", "cssToken": return filters.contains("color")
        case "pretty", "minify": return filters.contains("json")
        case "unb64": return id == "unb64"
        case "extract": return filters.contains("fences")
        case "linkmd": return type == .link
        case "cite": return type == .link || type == .file
        case "csv", "tablemd": return filters.contains("tables")
        case "dimensions", "imageMd": return type == .image
        case "fileName": return [.image, .music, .video, .file].contains(type)
        case "mediaInfo", "duration": return type == .music || type == .video
        case "frame": return type == .video
        case "timecode": return filters.contains("timestamps")
        case "srt": return filters.contains("subtitles")
        case "untimed", "cueList": return filters.contains("transcript")
        default: return text != nil
        }
    }
}

/// What the History sample shows for a draft. Plain values: nothing here reads History, a rule or a file.
struct SampleHistoryScene: Equatable {
    /// The part of the draft on show, with the shortcut the user pointed at.
    enum Subject: Equatable {
        case filters(String?)
        case transforms(String?)
        case layout
    }

    struct Chip: Equatable {
        let filter: CategoryFilter
        let count: Int
    }

    struct MenuItem: Identifiable, Equatable {
        let id: String
        let name: String
        let symbol: String
        let fits: Bool
        let highlighted: Bool
    }

    static let menuLimit = 10

    let layout: SetupLayout
    let masked: Bool
    let filterSet: String
    /// Empty while records are masked, as in History.
    let chips: [Chip]
    let filter: CategoryFilter
    let records: [SampleRecord]
    let selected: SampleRecord
    let moviePath: MoviePath
    let menuTitle: String
    /// `nil` outside the transforms step.
    let menu: [MenuItem]?
    let title: String
    /// Where one of the copies appears with the current pins.
    let matchNote: String

    /// How the draft keeps a large movie.
    enum MoviePath: Equatable { case copy, proxy, missing }

    private static let showcase: [String: (filter: String, record: String)] = [
        "code": ("code", "json"), "ai": ("prompt", "prompt"), "docs": ("documents", "pdf"), "writing": ("notes", "note"),
        "data": ("data", "table"), "design": ("image", "swatch"), "video": ("video", "movie"),
        "audio": ("audio", "sound"), "media": ("media", "movie")
    ]

    init(_ snapshot: SetupSnapshot, catalog: SetupCatalog, subject: Subject, activity: String) {
        let settings = snapshot.settings
        let layout = subject == .layout ? snapshot.layout : .side
        let masked = subject == .layout && settings.recordingMode == .manualMask && settings.maskRecords
        let focus = Self.showcase[activity]?.record ?? "note"
        var wanted = Self.showcase[activity]?.filter
        var action: SetupChoice?
        var pointed = false
        switch subject {
        case .filters(let id?):
            wanted = id
            pointed = true
        case .transforms(let id):
            action = snapshot.transforms.ids.contains(id ?? "") ? catalog.transforms.first { $0.id == id } : nil
            if activity == "design" { wanted = "color" }
            if activity == "code" { wanted = "json" }
        case .filters(nil): break
        case .layout: wanted = nil
        }

        let proxies = settings.proxyPolicy
        let path: MoviePath = subject == .filters("missing") ? .missing :
            proxies.largeFilesEnabled && proxies.thresholdBytes <= SampleRecord.movieBytes ? .proxy : .copy
        var records = SampleRecord.all
        for extra in SampleRecord.extras where extra.id == wanted || extra.id == action?.id { records.append(extra) }

        let pins = snapshot.filters.ids
        func matches(_ record: SampleRecord) -> [String] {
            guard record.type != .credential else { return record.filters }
            var ids = record.filters
            if record.id == "movie" {
                if path == .missing { ids.insert("missing", at: 0) }
                if path != .copy { ids.append("proxies") }
            }
            if record.pinned { ids.append("pinned") }
            ids.append("recent")
            return ids
        }
        func filters(of record: SampleRecord) -> [String] {
            let ids = matches(record)
            guard record.type != .credential, !settings.allowMultipleFilterMatches else { return ids }
            return ids.first(where: pins.contains).map { [$0] } ?? []
        }
        func hits(_ id: String) -> [SampleRecord] { records.filter { filters(of: $0).contains(id) } }

        // A rule of the user's own has no known matches here, so pointing at it stays on All.
        var chosen: String?
        if let wanted, pointed || pins.contains(wanted), !hits(wanted).isEmpty { chosen = wanted }
        if chosen == nil, wanted != nil, !pointed { chosen = pins.first { !hits($0).isEmpty } }
        var candidates = chosen.map(hits) ?? records
        var selected = candidates.first { $0.id == focus } ?? candidates.first ?? records[0]
        if subject == .layout { selected = records[0] }

        if case .transforms = subject {
            let tools = action.map { [$0] } ?? snapshot.transforms.ids.compactMap { id in catalog.transforms.first { $0.id == id } }
            func works(_ record: SampleRecord) -> Bool { tools.contains { record.fits($0.id, custom: $0.isCustom) } }
            if !works(selected), let better = candidates.first(where: works) ??
                records.first(where: { $0.id == focus && works($0) }) ?? records.first(where: works) {
                selected = better
                if let current = chosen, !filters(of: better).contains(current) {
                    chosen = pins.first { filters(of: better).contains($0) }
                }
            }
            if selected.type == .credential {
                selected = records[0]
                chosen = nil
            }
            candidates = chosen.map(hits) ?? records
        }

        func pinned(_ record: SampleRecord) -> Int { pins.filter(matches(record).contains).count }
        let busiest = records.filter { $0.type != .credential && $0.type != .personalInfo }.max { pinned($0) < pinned($1) }
        let example = pointed && chosen != nil && pinned(selected) > 0 ? selected : busiest.flatMap { pinned($0) > 1 ? $0 : nil }
        if let example {
            let found = filters(of: example)
            let all = String(localized: "filter.all", defaultValue: "All", comment: "The filter All, which shows every record")
            let names = [all] + pins.filter(found.contains).compactMap { id in catalog.filters.first { $0.id == id }?.name }
            let others = names.dropLast().joined(separator: ", "), last = names[names.count - 1]
            matchNote = String(localized: "\(example.name) appears in \(others) and \(last).")
        } else {
            matchNote = String(localized: "All shows each record once. Only filters with matches appear in History.")
        }

        self.layout = layout
        self.masked = masked
        self.records = candidates
        self.selected = selected
        moviePath = path
        filter = chosen.flatMap(CategoryFilter.init(rawValue:)) ?? .all
        filterSet = Self.setName(snapshot.filters, catalog: catalog).name
        // History adds the filter on show when it isn't pinned.
        var offered = pins
        if let chosen, !pins.contains(chosen) { offered.append(chosen) }
        let matching = offered.compactMap { id -> Chip? in
            let count = hits(id).count
            guard count > 0, let filter = CategoryFilter(rawValue: id) else { return nil }
            return Chip(filter: filter, count: count)
        }
        chips = masked ? [] : [Chip(filter: .all, count: records.count)] + matching

        if case .transforms = subject {
            let items = snapshot.transforms.ids.compactMap { id -> MenuItem? in
                guard let choice = catalog.transforms.first(where: { $0.id == id }) else { return nil }
                return MenuItem(id: id, name: choice.name, symbol: choice.symbol,
                                fits: selected.fits(id, custom: choice.isCustom), highlighted: id == action?.id)
            }
            let last = max(Self.menuLimit, (items.firstIndex(where: \.highlighted) ?? 0) + 1)
            menu = Array(items.prefix(last).suffix(Self.menuLimit))
        } else {
            menu = nil
        }
        let set = Self.setName(snapshot.transforms, catalog: catalog)
        menuTitle = set.isBasic ? String(localized: "\(set.name) transforms")
            : String(localized: "Pinned") + " · " + set.name

        let name = switch subject {
        case .filters: String(localized: "History")
        case .transforms: String(localized: "Transform menu")
        case .layout: layout.choice.name
        }
        title = masked ? name + " · " + String(localized: "Masked") : layout == .strip ? name : name + " · " + filter.label
    }

    /// Finish saves the lists of several activities as Custom.
    private static func setName(_ pins: SetupPins, catalog: SetupCatalog) -> (name: String, isBasic: Bool) {
        let group = pins.suggestedBy ?? []
        guard !pins.usesCustom, group.count < 2 else { return (String(localized: "Custom"), false) }
        let choice = group.first.flatMap { catalog.activity($0)?.choice } ?? catalog.basic.choice
        return (choice.name, choice.id == catalog.basic.choice.id)
    }

    /// The whole picture in words.
    var spoken: String {
        var parts = [String(localized: "Sample History"), title]
        if layout == .strip {
            return parts.joined(separator: ". ")
        }
        parts.append(itemCountLabel(records.count))
        if masked { return parts.joined(separator: ". ") }
        let what = selected.type == .credential ? String(localized: "Protected item")
            : String(localized: "\(selected.name) from \(selected.source)")
        parts.append(String(localized: "Selected: \(what)"))
        if let menu {
            let list = menu.map(\.name).joined(separator: ", ")
            parts.append(menu.isEmpty ? String(localized: "No pinned transforms") : String(localized: "Pinned: \(list)"))
        }
        return parts.joined(separator: ". ")
    }
}
#endif
