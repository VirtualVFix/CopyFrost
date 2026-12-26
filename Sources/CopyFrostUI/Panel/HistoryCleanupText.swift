// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import Foundation

/// Counts by type. Protected and unreadable records are one group each, so the summary never says which kind they are.
struct CleanupBreakdown: Equatable {
    private(set) var counts: [PrimaryType: Int] = [:]
    private(set) var protectedCount = 0
    private(set) var unreadableCount = 0

    init(_ records: [HistoryCleanupRecord]) {
        self.init(types: records.filter { !$0.showsNoType }.map { $0.isProtected ? nil : $0.type })
        unreadableCount = records.count(where: \.showsNoType)
    }

    init(types: [PrimaryType?]) {
        for type in types {
            if let type { counts[type, default: 0] += 1 } else { protectedCount += 1 }
        }
    }

    var label: String {
        let gap = "\u{00A0}" // a line breaks only after a dot
        var parts = PrimaryType.allCases.compactMap { type in
            counts[type].map { CleanupText.typeName(type) + gap + $0.formatted() }
        }
        if protectedCount > 0 { parts.append(CleanupText.protectedItem + gap + protectedCount.formatted()) }
        if unreadableCount > 0 { parts.append(CleanupText.unreadableItem + gap + unreadableCount.formatted()) }
        return parts.joined(separator: gap + "· ")
    }
}

extension HistoryCleanupRecord {
    /// History shows only the date and pin of a record it cannot read.
    var showsNoType: Bool { unreadable && !isProtected }
}

enum CleanupText {
    static let protectedItem = "Protected item"
    static let unreadableItem = "Unreadable item"
    static let protectedRowNote = "Protected"

    static func items(_ count: Int) -> String {
        count == 1 ? "1 item" : count.formatted() + " items"
    }

    /// The order of History's filters. "Other" is added after Proxies, only when there is something to filter.
    static let chipTypes: [PrimaryType] = CategoryFilter.allCases.compactMap(\.primaryType)

    static func typeName(_ type: PrimaryType) -> String {
        CategoryFilter.allCases.first { $0.primaryType == type }?.label ?? "Other"
    }

    static func moment(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }

    static func day(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }

    static func days(from first: Date, through last: Date) -> String {
        let start = day(first), end = day(last)
        return start == end ? start : start + " – " + end
    }

    static func title(_ record: HistoryCleanupRecord) -> String {
        if record.isProtected { return protectedItem }
        if record.unreadable { return "Can’t read this item" }
        if let file = record.file, !file.isEmpty { return file }
        if let excerpt = record.excerpt, !excerpt.isEmpty { return excerpt }
        return typeName(record.type)
    }

    /// A row shows the day. Its help and accessibility texts keep the exact time.
    static func detail(_ record: HistoryCleanupRecord, exact: Bool = false) -> String {
        let known = !record.isProtected && !record.unreadable
        var fields: [String] = []
        if record.isProtected { fields.append(protectedRowNote) }
        if known { fields.append(typeName(record.type)) }
        if known, let app = record.app { fields.append(app) }
        if let date = record.capturedAt { fields.append(exact ? moment(date) : day(date)) }
        if known && record.isProxy { fields.append("Proxy") }
        if record.pinned { fields.append("Pinned") }
        return fields.joined(separator: " · ")
    }

    static func help(_ record: HistoryCleanupRecord) -> String {
        record.capturedAt.map(moment) ?? title(record)
    }

    static func spoken(_ record: HistoryCleanupRecord) -> String {
        [title(record), detail(record, exact: true)].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    static func reviewTitle(_ review: HistoryCleanupReview, unpinned: Bool) -> String {
        let n = review.records.count
        if unpinned { return "Remove \(n.formatted()) unpinned \(n == 1 ? "item" : "items")?" }
        return n == review.total ? "Delete all \(items(n))?" : "Delete \(items(n))?"
    }

    static func reviewNote(unpinned: Bool) -> String {
        (unpinned ? "This includes all unpinned records across all filters. Pinned records stay in History."
            : "Only these History records will be removed.")
            + " Original files and the current clipboard stay unchanged."
    }

    static func warning(_ review: HistoryCleanupReview) -> String {
        (review.pinnedCount > 0 || review.protectedCount > 0
            ? "This selection includes pinned or protected items. " : "") + "This cannot be undone."
    }

    static func protectedNote(_ count: Int) -> String {
        "Your selection includes \(count.formatted()) protected \(count == 1 ? "record" : "records"). "
            + "Deleting the selection cannot be undone. Original files and the current clipboard stay unchanged."
    }

    static func facts(_ review: HistoryCleanupReview) -> [ReviewFact] {
        let dates = review.records.compactMap(\.capturedAt)
        var facts = [
            ReviewFact("Selected", items(review.records.count) + " of " + review.total.formatted()),
            ReviewFact("Time", period(review))
        ]
        if let first = dates.min(), let last = dates.max() {
            facts.append(ReviewFact("Captured", days(from: first, through: last)))
        }
        facts.append(ReviewFact("Types", CleanupBreakdown(review.records).label))
        if !review.scope.searchText.isEmpty {
            facts.append(ReviewFact("Search", review.scope.searchText))
            facts.append(ReviewFact("Match", review.scope.usesPatterns ? "Wildcard in any field" : "Contains in any field"))
        }
        facts.append(ReviewFact("Included", [review.pinnedCount.formatted() + " pinned",
                                             review.protectedCount.formatted() + " protected",
                                             proxies(review.records)].joined(separator: " · ")))
        return facts
    }

    static func proxies(_ records: [HistoryCleanupRecord]) -> String {
        let count = records.count { $0.isProxy && !$0.isProtected && !$0.unreadable }
        return count == 1 ? "1 proxy" : count.formatted() + " proxies"
    }

    static func period(_ review: HistoryCleanupReview) -> String {
        switch review.scope.period {
        case .all: return "All time"
        case .range(let start, let end): return days(from: start, through: end)
        case .olderThan(let n, let unit), .withinLast(let n, let unit):
            let name = n == 1 ? String(unit.rawValue.dropLast()) : unit.rawValue
            let date = moment(review.referenceDate)
            if case .olderThan = review.scope.period { return "Older than \(n.formatted()) \(name) as of \(date)" }
            return "Within the last \(n.formatted()) \(name) as of \(date)"
        }
    }
}

struct ReviewFact: Identifiable, Equatable {
    let label: String
    let value: String
    var id: String { label }

    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }
}

/// One line in a review list.
struct ReviewLine: Identifiable, Equatable {
    let id: UUID
    let title: String
    let detail: String
    var exact: String?
}

/// Everything the limit review shows. It is built from metadata, so it has no content to leak.
struct HistoryLimitSummary: Equatable {
    let saved: Int
    let limit: Int
    let removed: Int
    let unpinnedKept: Int
    let pinned: Int
    let title: String
    let note: String
    let facts: [ReviewFact]
    let lines: [ReviewLine]

    init(_ plan: ClipStore.CapacityPlan, saved: Int, needsAuthentication: Bool) {
        self.saved = saved
        limit = plan.limit
        removed = plan.removalCount
        unpinnedKept = plan.unpinnedCount - plan.removalCount
        pinned = plan.pinnedCount
        title = "Reduce History to \(plan.limit.formatted()) unpinned \(plan.limit == 1 ? "item" : "items")?"
        note = "Remove the \(removed.formatted()) least recently seen unpinned \(removed == 1 ? "item" : "items"). "
            + "Keep \(unpinnedKept.formatted()) unpinned and \(plan.pinnedCount.formatted()) pinned."
        let dates = plan.victims.map(\.capturedAt)
        facts = [
            ReviewFact("History limit", saved.formatted() + " → " + plan.limit.formatted()),
            ReviewFact("Captured", dates.isEmpty ? "" : CleanupText.days(from: dates.min()!, through: dates.max()!)),
            ReviewFact("Types", CleanupBreakdown(types: plan.victims.map(\.type)).label),
            ReviewFact("Protected", plan.protectedCount.formatted() + (needsAuthentication ? " · Verification required" : ""))
        ]
        lines = plan.victims.map { victim in
            ReviewLine(id: victim.id, title: victim.type.map(CleanupText.typeName) ?? CleanupText.protectedItem,
                       detail: (victim.isProtected ? CleanupText.protectedRowNote + " · " : "")
                           + CleanupText.day(victim.capturedAt))
        }
    }

    var receipt: String {
        "History limit set to \(limit.formatted()). \(CleanupText.items(removed)) removed. "
            + "\(CleanupText.items(unpinnedKept + pinned)) remaining."
    }
}
