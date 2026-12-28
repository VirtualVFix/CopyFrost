// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Only declarative conditions cross the settings boundary. Samples and code stay in the editor.
public struct ActivityFilterRule: Identifiable, Hashable, Codable, Sendable {
    public enum Logic: String, Hashable, Codable, Sendable { case all, any }
    public enum Field: String, CaseIterable, Hashable, Codable, Sendable {
        case text, startsWith, endsWith, type, app, fileName, fileExtension, pinned, proxy
    }

    public struct Condition: Hashable, Codable, Sendable {
        public var field: Field
        public var value: String

        /// Type uses a catalog ID. Pin and proxy values are "yes" or "no".
        public init(_ field: Field, _ value: String) {
            self.field = field
            self.value = value
        }
    }

    public let id: String
    public var name: String
    public var logic: Logic
    public var conditions: [Condition]

    public init(id: String = "user-" + UUID().uuidString, name: String, logic: Logic = .all, conditions: [Condition]) {
        self.id = id
        self.name = name
        self.logic = logic
        self.conditions = conditions
    }

    package static let types = ActivityFilterCatalog.builtIns.filter {
        ActivityFilterCatalog.basicIDs.contains($0.id) && !["proxies", "secret", "personal"].contains($0.id)
    }

    package func hasValidName(excluding names: [String]) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf8.count <= 256, trimmed.count <= 44,
              trimmed.rangeOfCharacter(from: .controlCharacters) == nil else { return false }
        let reserved = ["All", "Audio"] + ActivityFilterCatalog.builtIns.map(\.englishName)
        return !(reserved + names).contains {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(trimmed) == .orderedSame
        }
    }

    package func test(_ sample: ActivityFilterSample) -> Bool? {
        guard let compiled = Compiled(self), sample.withinLimits else { return nil }
        return compiled.matches(sample)
    }

    /// Validate restored preferences as well as editor drafts. An invalid condition
    /// invalidates the entire rule, even for an "any" group.
    struct Compiled: Sendable {
        let id: String
        private let logic: Logic
        private let checks: [@Sendable (ActivityFilterSample) -> Bool]

        init?(_ rule: ActivityFilterRule) {
            guard !rule.id.isEmpty, rule.id.utf8.count <= 128,
                  rule.id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-._".contains($0)) }),
                  rule.id != "all", ActivityFilterCatalog.ranks[rule.id] == nil,
                  (1...16).contains(rule.conditions.count) else { return nil }
            id = rule.id
            logic = rule.logic
            var tests: [@Sendable (ActivityFilterSample) -> Bool] = []
            for condition in rule.conditions {
                let value = condition.value
                guard value.utf8.count <= 4096, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return nil
                }
                switch condition.field {
                case .type:
                    guard ActivityFilterRule.types.contains(where: { $0.id == value }) else { return nil }
                    tests.append { $0.typeID == value }
                case .pinned, .proxy:
                    guard value == "yes" || value == "no" else { return nil }
                    tests.append { (condition.field == .pinned ? $0.pinned : $0.proxy) == (value == "yes") }
                default:
                    guard let matcher = HistoryTextMatch(value) else { return nil }
                    let pattern = HistoryTextMatch.isPattern(value)
                    tests.append { sample in
                        let field: String
                        switch condition.field {
                        case .app: return WatcherSource.searchNames(sample.app).contains { !$0.isEmpty && matcher.matches($0) }
                        case .fileName: field = sample.fileName
                        case .fileExtension: field = sample.fileExtension
                        default: field = sample.text
                        }
                        guard !field.isEmpty else { return false }
                        if !pattern && condition.field == .startsWith { return field.lowercased().hasPrefix(value.lowercased()) }
                        if !pattern && condition.field == .endsWith { return field.lowercased().hasSuffix(value.lowercased()) }
                        return matcher.matches(field)
                    }
                }
            }
            checks = tests
        }

        func matches(_ sample: ActivityFilterSample) -> Bool {
            guard sample.typeID != "secret", sample.typeID != "personal" else { return false }
            return logic == .all ? checks.allSatisfy { $0(sample) } : checks.contains { $0(sample) }
        }
    }
}

package struct ActivityFilterSample: Equatable, Sendable {
    package var typeID = "text"
    package var text = ""
    package var app = ""
    package var fileName = ""
    package var fileExtension = ""
    package var pinned = false
    package var proxy = false

    package init() {}

    package var withinLimits: Bool {
        text.utf8.count <= 65_536 && app.utf8.count <= 1024 && fileName.utf8.count <= 1024
            && fileExtension.utf8.count <= 128
    }
}
