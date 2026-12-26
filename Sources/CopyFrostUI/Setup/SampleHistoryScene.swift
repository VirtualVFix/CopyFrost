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
        .init(id: "note", type: .text, name: "Review notes", source: "Slack", minutes: 2, bytes: 156,
              filters: ["todo", "quotes", "notes", "text"], format: "RTF",
              text: "Hey team. Pushed the fix for the rate-limiter retry storm.\n\nThe pull request is ready for review.\nhttps://example.org/review/42\n\nTODO: Send notes before EOD.", pinned: true),
        .init(id: "photo", type: .image, name: "Evening sail.jpg", source: "Preview", minutes: 4, bytes: 89_000,
              filters: ["screenshot", "image"], format: "JPEG · 1440 × 900", pinned: true),
        .init(id: "json", type: .data, name: "Service response", source: "Xcode", minutes: 7, bytes: 82,
              filters: ["json", "data"], format: "Text",
              text: #"{"region":"west","timeout":30,"retry":{"limit":5,"delay":2},"enabled":true}"#),
        .init(id: "prompt", type: .text, name: "Release prompt", source: "Notes", minutes: 9, bytes: 142,
              filters: ["prompt", "markdown", "notes", "text"], format: "Markdown",
              text: "Prompt: Turn these field notes into a short release summary.\n\n## Context\n- Fix the retry loop\n- Add a status indicator\n\n## Format\nThree bullets."),
        .init(id: "movie", type: .video, name: "Harbor cut.mp4", source: "Finder", minutes: 11, bytes: movieBytes,
              filters: ["recordings", "video", "media"], format: "MPEG-4 · 02:14 · 3840 × 2160"),
        .init(id: "swift", type: .code, name: "Selection.swift", source: "Xcode", minutes: 12, bytes: 117,
              filters: ["code"], format: "Text",
              text: "struct Clip {\n    let title: String\n    let pinned: Bool\n}\n\nlet favorites = clips.filter { $0.pinned }"),
        .init(id: "link", type: .link, name: "Paper study", source: "Safari", minutes: 16, bytes: 58,
              filters: ["link"], format: "URL", text: "https://example.org/paper%20study?utm_source=notes&v=4"),
        .init(id: "terminal", type: .text, name: "Build output", source: "Terminal", minutes: 18, bytes: 140,
              filters: ["trace", "terminal", "text"], format: "Text",
              text: "Build notes - Compiling the editor - Linking CopyFrost - Done.\nError: No selection\n  at readPreview (History.swift:42)"),
        .init(id: "sound", type: .music, name: "Low Tide.wav", source: "Music", minutes: 20, bytes: 1_500_000,
              filters: ["lossless", "audio", "media"], format: "WAV · 00:08 · Stereo"),
        .init(id: "pdf", type: .file, name: "Coastlines.pdf", source: "Preview", minutes: 22, bytes: 264_000,
              filters: ["pdf", "file", "documents"], format: "PDF · 3 pages"),
        .init(id: "swatch", type: .color, name: "Harbor blue", source: "Figma", minutes: 24, bytes: 7,
              filters: ["hex", "color"], format: "Text", text: "#0A84FF"),
        .init(id: "private", type: .credential, name: "Protected item", source: "", minutes: 26, bytes: 0, filters: ["secret"]),
        .init(id: "deck", type: .file, name: "Launch brief.key", source: "Finder", minutes: 27, bytes: 18_000_000,
              filters: ["slides", "file", "documents"], format: "Keynote"),
        .init(id: "cue", type: .text, name: "Interview.srt", source: "Final Cut Pro", minutes: 30, bytes: 116,
              filters: ["subtitles", "transcript", "timestamps", "text"], format: "Text",
              text: "1\n00:00:02,400 --> 00:00:06,100\nWelcome to the harbor.\n\n2\n00:00:06,500 --> 00:00:08,100\nThe light is fading."),
        .init(id: "table", type: .data, name: "Bays.tsv", source: "Numbers", minutes: 32, bytes: 43,
              filters: ["tables", "sheets", "data", "documents"], format: "Text",
              text: "Place\tClips\nHarbor\t14\nShore\t8\nHarbor\t14"),
        .init(id: "contact", type: .personalInfo, name: "Contact", source: "Contacts", minutes: 34, bytes: 45,
              filters: ["personal"], format: "Text", text: "Casey Rivers\ncasey@example.org"),
        .init(id: "reply", type: .text, name: "Draft answer", source: "ChatGPT", minutes: 38, bytes: 118,
              filters: ["response", "fences", "markdown", "text"], format: "Markdown",
              text: "# Review checklist\n\nA small helper for **pinned** clips.\n\n```swift\nlet saved = clips.filter { $0.pinned }\n```")
    ]

    /// Joins the list only for the filter or transform that has no match above.
    static let extras: [SampleRecord] = [
        .init(id: "word", type: .file, name: "Coastlines.docx", source: "Finder", minutes: 1, bytes: 48_000,
              filters: ["word", "file", "documents"], format: "Word"),
        .init(id: "patch", type: .code, name: "Review.diff", source: "Xcode", minutes: 1, bytes: 27,
              filters: ["patch", "code"], format: "Text", text: "@@ -1 +1 @@\n- old\n+ new"),
        .init(id: "yaml", type: .data, name: "Export.yaml", source: "Xcode", minutes: 1, bytes: 27,
              filters: ["yaml", "data"], format: "Text", text: "project: Harbor\nformat: wav"),
        .init(id: "xml", type: .data, name: "Note.xml", source: "Xcode", minutes: 1, bytes: 19,
              filters: ["xml", "data"], format: "Text", text: "<clip>Harbor</clip>"),
        .init(id: "svg", type: .code, name: "Marker.svg", source: "Figma", minutes: 1, bytes: 57,
              filters: ["svg", "code"], format: "Text", text: #"<svg viewBox="0 0 16 16"><circle cx="8" cy="8" r="6"/></svg>"#),
        .init(id: "unb64", type: .text, name: "Encoded text", source: "Notes", minutes: 1, bytes: 8,
              filters: ["text"], format: "Text", text: "SGVsbG8=")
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
            let names = ["All"] + pins.filter(found.contains).compactMap { id in catalog.filters.first { $0.id == id }?.name }
            matchNote = example.name + " appears in " + names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1] + "."
        } else {
            matchNote = "All shows each record once. Only filters with matches appear in History."
        }

        self.layout = layout
        self.masked = masked
        self.records = candidates
        self.selected = selected
        moviePath = path
        filter = chosen.flatMap(CategoryFilter.init(rawValue:)) ?? .all
        filterSet = Self.setName(snapshot.filters, catalog: catalog)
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
        menuTitle = set == catalog.basic.choice.name ? set + " transforms" : "Pinned · " + set

        let name = switch subject {
        case .filters: "History"
        case .transforms: "Transform menu"
        case .layout: layout.choice.name
        }
        title = masked ? name + " · Masked" : layout == .strip ? name : name + " · " + filter.label
    }

    /// Finish saves the lists of several activities as Custom.
    private static func setName(_ pins: SetupPins, catalog: SetupCatalog) -> String {
        let group = pins.suggestedBy ?? []
        guard !pins.usesCustom, group.count < 2 else { return "Custom" }
        return group.first.flatMap { catalog.activity($0)?.choice.name } ?? catalog.basic.choice.name
    }

    /// The whole picture in words.
    var spoken: String {
        var parts = ["Sample History", title]
        if layout == .strip {
            return parts.joined(separator: ". ")
        }
        parts.append(itemCountLabel(records.count))
        if masked { return parts.joined(separator: ". ") }
        parts.append("Selected: " + (selected.type == .credential ? "Protected item" : selected.name + " from " + selected.source))
        if let menu {
            parts.append(menu.isEmpty ? "No pinned transforms" : "Pinned: " + menu.map(\.name).joined(separator: ", "))
        }
        return parts.joined(separator: ". ")
    }
}
#endif
