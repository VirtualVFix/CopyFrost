// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public struct ActivityFilterContext: Hashable, Sendable {
    public let selectedID: String?
    public let orderedIDs: [String]
    public let customRules: [ActivityFilterRule]
    public let allowsMultiple: Bool

    public init(selectedID: String?, orderedIDs: [String], customRules: [ActivityFilterRule] = [],
                allowsMultiple: Bool = true) {
        self.selectedID = selectedID == "all" ? nil : selectedID
        self.orderedIDs = orderedIDs
        self.customRules = customRules
        self.allowsMultiple = allowsMultiple
    }
}

/// One plan per page read. Selecting a temporary filter cannot change the winner.
struct ActivityFilterPlan {
    private let rules: [ActivityFilterRule.Compiled]
    private let priority: [String]
    private let detailed: Bool

    init(_ context: ActivityFilterContext?) {
        detailed = context != nil
        var seen = Set<String>()
        let compiled = (context?.customRules ?? []).compactMap { rule -> ActivityFilterRule.Compiled? in
            guard rule.hasValidName(excluding: []), let test = ActivityFilterRule.Compiled(rule),
                  seen.insert(rule.id).inserted else { return nil }
            return test
        }
        rules = compiled
        guard let context, !context.allowsMultiple else {
            priority = []
            return
        }
        var ranks = ActivityFilterCatalog.ranks
        for rule in compiled { ranks[rule.id] = 920 }
        // Swift's stable sort preserves list order for equal ranks.
        func ranked(_ ids: [String]) -> [String] {
            ids.filter { ranks[$0] != nil }.sorted { ranks[$0, default: 0] > ranks[$1, default: 0] }
        }
        let catalog = ActivityFilterCatalog.builtIns.map(\.id) + compiled.map(\.id)
        priority = ranked(context.orderedIDs) + ranked(catalog)
    }

    func assignments(for sample: ActivityFilterSample, recent: Bool, missing: Bool,
                     pdf: Bool = false, readable: Bool = true) -> Set<String> {
        if sample.typeID == "secret" { return ["secret"] }
        var hits = Set<String>()
        if sample.typeID != "other" { hits.insert(sample.typeID) }
        if sample.pinned { hits.insert("pinned") }
        if sample.proxy { hits.insert("proxies") }
        if recent { hits.insert("recent") }
        if missing { hits.insert("missing") }
        if sample.typeID == "video" || sample.typeID == "audio" { hits.insert("media") }
        if detailed, readable, sample.typeID != "personal" {
            Self.addFormats(sample, pdf: pdf, to: &hits)
            if sample.withinLimits {
                for rule in rules where rule.matches(sample) { hits.insert(rule.id) }
            }
        }
        if let winner = priority.first(where: { hits.contains($0) }) { return [winner] }
        return hits
    }

    private static func addFormats(_ sample: ActivityFilterSample, pdf: Bool, to hits: inout Set<String>) {
        let ext = sample.fileExtension.lowercased()
        let app = sample.app.lowercased()
        let name = sample.fileName.lowercased()
        if sample.typeID == "image", name.hasPrefix("screenshot") || name.hasPrefix("screen shot")
            || ["screenshot", "screenshot watcher", "cleanshot x", "shottr"].contains(app) {
            hits.insert("screenshot")
        }
        if sample.typeID == "video", name.hasPrefix("screen recording") || name.hasPrefix("screenrecording")
            || ["screenshot", "cleanshot x", "screen studio"].contains(app) {
            hits.insert("recordings")
        }
        if sample.typeID == "audio", ["wav", "aiff", "aif", "flac", "alac"].contains(ext) {
            hits.insert("lossless")
        }
        if pdf || ext == "pdf" { hits.formUnion(["pdf", "documents"]) }
        switch ext {
        case "doc", "docx", "odt", "rtf", "pages": hits.formUnion(["word", "documents"])
        case "key", "ppt", "pptx", "odp": hits.formUnion(["slides", "documents"])
        case "xls", "xlsx", "ods", "numbers": hits.formUnion(["sheets", "documents"])
        case "csv", "tsv": hits.formUnion(["tables", "sheets", "documents"])
        case "txt", "text": hits.insert("documents")
        case "md", "markdown": hits.formUnion(["markdown", "documents"])
        case "srt", "vtt": hits.insert("subtitles")
        case "yaml", "yml": hits.insert("yaml")
        case "xml": hits.insert("xml")
        case "svg": hits.insert("svg")
        case "diff", "patch": hits.insert("patch")
        default: break
        }
        guard !sample.text.isEmpty, sample.text.utf8.count <= Classifier.analysisByteLimit else { return }
        if ["notes", "messages", "slack", "notion", "bear", "obsidian", "telegram"].contains(app) {
            hits.insert("notes")
        }
        if ["terminal", "iterm", "iterm2", "warp", "ghostty", "wezterm", "alacritty"].contains(app) {
            hits.insert("terminal")
        }
        if ["chatgpt", "claude", "gemini", "copilot"].contains(app) { hits.insert("response") }
        addTextFormats(sample.text, to: &hits)
    }

    private static func addTextFormats(_ text: String, to hits: inout Set<String>) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = value.first else { return }
        if first == "{" || first == "[" || first == "<" || value.contains(":") {
            switch TextSyntax.detect(value) {
            case .json: hits.insert("json")
            case .yaml: hits.insert("yaml")
            case .xml: hits.insert("xml")
            default: break
            }
        }
        if first == "#", [4, 7, 9].contains(value.utf8.count), value.dropFirst().allSatisfy(\.isHexDigit) {
            hits.insert("hex")
        }
        let lower = value.lowercased()
        if lower.hasPrefix("<svg") || (lower.hasPrefix("<?xml") && lower.contains("<svg")) { hits.insert("svg") }
        if lower.hasPrefix("webvtt") { hits.insert("subtitles") }
        if lower.contains("**") || lower.contains("](") { hits.insert("markdown") }
        if lower.contains("todo:") || lower.contains("[ ]") { hits.insert("todo") }
        if lower.contains("error:") || lower.contains("traceback (") || lower.contains("stack trace") {
            hits.insert("trace")
        }
        if lower.contains("diff --git ") || (lower.contains("--- ") && lower.contains("+++ ")) {
            hits.insert("patch")
        }
        if lower.contains(":"), lower.range(of: #"\b[0-9]{1,2}:[0-5][0-9](?::[0-5][0-9])?\b"#, options: .regularExpression) != nil {
            hits.insert("timestamps")
            if lower.contains("-->") { hits.formUnion(["subtitles", "transcript"]) }
        }
        let lines = lower.split(whereSeparator: \.isNewline)
        if lines.count >= 2 {
            for delimiter in ",\t" {
                let columns = lines[0].split(separator: delimiter, omittingEmptySubsequences: false).count
                if columns > 1, lines.dropFirst().allSatisfy({
                    $0.split(separator: delimiter, omittingEmptySubsequences: false).count == columns
                }) {
                    hits.formUnion(["tables", "sheets", "documents"])
                    break
                }
            }
        }
        for line in lines {
            if line.hasPrefix("```") || line.hasPrefix("~~~") { hits.formUnion(["fences", "markdown"]) }
            if line.hasPrefix("# ") || line.hasPrefix("##") || line.hasPrefix("- ") || line.hasPrefix("* ") {
                hits.insert("markdown")
            }
            if line.hasPrefix("> ") || (line.hasPrefix("\"") && line.hasSuffix("\""))
                || (line.hasPrefix("“") && line.hasSuffix("”")) { hits.insert("quotes") }
            if line.hasPrefix("@@ ") { hits.insert("patch") }
            if line.hasPrefix("speaker "), line.contains(":") { hits.insert("transcript") }
            if line.hasPrefix("todo ") || line == "todo" { hits.insert("todo") }
            let heading = line.drop(while: { $0 == "#" || $0.isWhitespace })
            if heading.hasPrefix("prompt:") || heading.hasPrefix("instructions:") || heading == "prompt"
                || heading == "instructions" { hits.insert("prompt") }
            if heading.hasPrefix("ai reply:") || heading.hasPrefix("assistant:") { hits.insert("response") }
        }
    }
}
