// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import Foundation

struct ActivityFilterDraft {
    enum Example: String, CaseIterable {
        case action = "Action items"
        case json = "JSON from Xcode"
        case links = "Markdown links"
        case review = "Review tags"
        case wildcard = "Review notes"

        /// The shown name. A new filter takes it as its own.
        var title: String {
            switch self {
            case .action: String(localized: "Action items")
            case .json: String(localized: "JSON from Xcode")
            case .links: String(localized: "Markdown links")
            case .review: String(localized: "Review tags")
            case .wildcard: String(localized: "Review notes")
            }
        }

        var logic: ActivityFilterRule.Logic { self == .review ? .any : .all }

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
            switch self {
            case .action: return Self.note("TODO: Review captions on the harbor video.")
            case .json:
                var sample = Self.note(#"{"clip":"harbor","fps":30}"#)
                sample.typeID = "data"
                sample.app = "Xcode"
                sample.fileExtension = "json"
                return sample
            case .links: return Self.note("[Coastlines](https://example.org/coast)")
            case .review: return Self.note("[draft] Update the icon palette")
            case .wildcard:
                var sample = Self.note("Please review the changes.")
                sample.fileName = "Review notes.txt"
                return sample
            }
        }

        /// A sample this example does not match.
        var counter: ActivityFilterSample {
            switch self {
            case .action: Self.note("The captions are ready for review.")
            case .json: Self.note("One clip is ready.")
            case .links: Self.note("https://example.org/coast")
            case .review: Self.note("[done] Update the icon palette")
            case .wildcard: Self.note("A different note.")
            }
        }

        private static func note(_ text: String) -> ActivityFilterSample {
            var sample = ActivityFilterSample()
            sample.text = text
            sample.app = "Notes"
            sample.fileExtension = "txt"
            return sample
        }

        #if DEBUG && COPYFROST_CODE_TOOLS
        var source: String {
            let body = switch self {
            case .action: #"return "TODO" in text"#
            case .json: #"return text.strip().startswith("{")"#
            case .links: #"return "](https://" in text"#
            case .review: #"return "[review]" in text or "[draft]" in text"#
            case .wildcard: #"return "review" in text"#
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
    private var lastExample = Example.action
    /// The name the editor chose. It changes with the example until someone types another one.
    private var givenName: String?
    #if DEBUG && COPYFROST_CODE_TOOLS
    var code = false { didSet { invalidate() } }
    var source = Example.action.source { didSet { invalidate() } }
    #endif

    /// A new rule starts with the first example. Its name gets a number while another filter has it.
    init(rule: ActivityFilterRule?, existingNames: [String] = []) {
        if let rule {
            self.rule = rule
        } else {
            let title = Example.action.title
            var first = ActivityFilterRule(name: title, conditions: Example.action.conditions)
            var number = 2
            while !first.hasValidName(excluding: existingNames), number <= existingNames.count + 2 {
                first.name = "\(title) \(number)"
                number += 1
            }
            self.rule = first
            givenName = first.name
        }
    }

    /// The example whose rule the draft still holds unchanged.
    var example: Example? {
        Example.allCases.first { example in
            #if DEBUG && COPYFROST_CODE_TOOLS
            if code { return source == example.source }
            #endif
            return rule.conditions == example.conditions && rule.logic == example.logic
        }
    }

    /// The name follows the example until someone changes it. A saved filter keeps its own.
    mutating func apply(_ example: Example, editing: Bool = false) {
        sample = example.sample
        #if DEBUG && COPYFROST_CODE_TOOLS
        source = example.source
        if code {
            lastExample = example
            return
        }
        #endif
        rule.conditions = example.conditions
        rule.logic = example.logic
        if !editing, rule.name.isEmpty || rule.name == givenName {
            rule.name = example.title
            givenName = example.title
        }
        lastExample = example
    }

    /// The second sample of the example, and back. A custom rule goes through the samples of all of them.
    mutating func tryAnother() {
        let samples = (example.map { [$0] } ?? Example.allCases).flatMap { [$0.sample, $0.counter] }
        let next = samples.firstIndex(of: sample).map { $0 + 1 } ?? 0
        sample = samples[next % samples.count]
    }

    var usesFileName: Bool { rule.conditions.contains { $0.field == .fileName } }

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
            error = String(localized: "Shorten the sample. Text can use up to 64 KiB.")
            return
        }
        result = rule.test(sample)
        if result == nil { error = String(localized: "Complete 1 to 16 conditions. Each value can use up to 4 KiB.") }
    }

    #if DEBUG && COPYFROST_CODE_TOOLS
    /// Code that fails its test, or the code of the last example again.
    mutating func showCodeExample(_ example: EditorCodeTools.Example) {
        let header = "def matches(text):\n    return "
        switch example {
        case .type: source = header + "42"
        case .limit: source = header + Array(repeating: #""a" in text"#, count: 17).joined(separator: " or ")
        case .restore: source = lastExample.source
        }
        if example != .restore { run() }
    }
    #endif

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
