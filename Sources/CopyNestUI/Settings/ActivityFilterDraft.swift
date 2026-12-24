// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyNestCore
import Foundation

struct ActivityFilterDraft {
    enum Example: String, CaseIterable {
        case action = "Action items"
        case json = "JSON from Xcode"
        case links = "Markdown links"
        case review = "Review tags"
        case wildcard = "Wildcard match"

        var conditions: [ActivityFilterRule.Condition] {
            switch self {
            case .action: [.init(.text, "TODO")]
            case .json: [.init(.type, "data"), .init(.app, "Xcode"), .init(.fileExtension, "json")]
            case .links: [.init(.text, "](https://")]
            case .review: [.init(.text, "[review]"), .init(.text, "[draft]")]
            case .wildcard: [.init(.text, "*review?*"), .init(.app, "Note*")]
            }
        }

        var sample: ActivityFilterSample {
            var sample = ActivityFilterSample()
            sample.app = "Notes"
            switch self {
            case .action: sample.text = "TODO: Review captions."
            case .json:
                sample.text = #"{"scene":1}"#
                sample.typeID = "data"
                sample.app = "Xcode"
                sample.fileName = "Scene.json"
                sample.fileExtension = "json"
            case .links: sample.text = "[Coastlines](https://example.org/coast)"
            case .review: sample.text = "[draft] Update the icon palette"
            case .wildcard: sample.text = "Please review the changes."
            }
            return sample
        }

        #if DEBUG && COPYFROST_CODE_TOOLS
        var source: String {
            let body = switch self {
            case .action: #"return "TODO" in text"#
            case .json: #"return text.strip().startswith("{")"#
            case .links: #"return "](https://" in text"#
            case .review: #"return "[review]" in text or "[draft]" in text"#
            case .wildcard: #"return text.matches("*review?*")"#
            }
            return "def matches(text):\n    " + body
        }
        #endif
    }

    var rule: ActivityFilterRule {
        didSet {
            if oldValue.conditions != rule.conditions || oldValue.logic != rule.logic { invalidate() }
        }
    }
    var sample = Example.action.sample { didSet { invalidate() } }
    private(set) var result: Bool?
    private(set) var error: String?
    #if DEBUG && COPYFROST_CODE_TOOLS
    var code = false { didSet { invalidate() } }
    var source = Example.action.source { didSet { invalidate() } }
    #endif

    init(rule: ActivityFilterRule?) {
        self.rule = rule ?? ActivityFilterRule(name: "", conditions: Example.action.conditions)
    }

    mutating func apply(_ example: Example) {
        sample = example.sample
        #if DEBUG && COPYFROST_CODE_TOOLS
        source = example.source
        if code { return }
        #endif
        rule.conditions = example.conditions
        rule.logic = example == .review ? .any : .all
        if rule.name.isEmpty { rule.name = example.rawValue }
    }

    private mutating func invalidate() {
        result = nil
        error = nil
    }

    mutating func run() {
        invalidate()
        #if DEBUG && COPYFROST_CODE_TOOLS
        if code {
            do throws(ActivityFilterPredicate.Failure) {
                let predicate = try ActivityFilterPredicate(source)
                result = try predicate.matches(sample.text)
            } catch {
                self.error = error.message
            }
            return
        }
        #endif
        guard sample.withinLimits else {
            error = "Shorten the sample. Text can use up to 64 KiB."
            return
        }
        result = rule.test(sample)
        if result == nil { error = "Complete 1 to 16 conditions. Each value can use up to 4 KiB." }
    }

    func validatedRule(excluding names: [String]) -> ActivityFilterRule? {
        #if DEBUG && COPYFROST_CODE_TOOLS
        guard !code else { return nil }
        #endif
        guard result != nil, rule.hasValidName(excluding: names) else { return nil }
        var saved = rule
        saved.name = saved.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return saved
    }
}
