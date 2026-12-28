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
    static let protectedItem = String(localized: "Protected item")
    static let unreadableItem = String(localized: "Unreadable item")
    static let protectedRowNote = String(localized: "Protected")

    static func items(_ count: Int) -> String {
        count == 1 ? String(localized: "1 item") : String(localized: "\(count) items")
    }

    /// The order of History's filters. "Other" is added after Proxies, only when there is something to filter.
    static let chipTypes: [PrimaryType] = CategoryFilter.allCases.compactMap(\.primaryType)

    static func typeName(_ type: PrimaryType) -> String {
        CategoryFilter.allCases.first { $0.primaryType == type }?.label ?? String(localized: "Other")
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
        if record.unreadable { return String(localized: "Can’t read this item") }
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
        if known, let app = WatcherSource.shownName(record.app) { fields.append(app) }
        if let date = record.capturedAt { fields.append(exact ? moment(date) : day(date)) }
        if known && record.isProxy { fields.append(String(localized: "Proxy")) }
        if record.pinned { fields.append(String(localized: "Pinned")) }
        return fields.joined(separator: " · ")
    }

    static func help(_ record: HistoryCleanupRecord) -> String {
        record.capturedAt.map(moment) ?? title(record)
    }

    static func spoken(_ record: HistoryCleanupRecord) -> String {
        [title(record), detail(record, exact: true)].filter { !$0.isEmpty }.asList
    }

    static func reviewTitle(_ review: HistoryCleanupReview, unpinned: Bool) -> String {
        let n = review.records.count
        if unpinned {
            return n == 1 ? String(localized: "Remove 1 unpinned item?")
                : String(localized: "Remove \(n) unpinned items?")
        }
        if n == review.total, n > 1 { return String(localized: "Delete all \(n) items?") }
        return n == 1 ? String(localized: "Delete 1 item?") : String(localized: "Delete \(n) items?")
    }

    static func reviewNote(unpinned: Bool) -> String {
        unpinned ? String(localized: "This includes all unpinned records across all filters. Pinned records stay in History. Original files and the current clipboard stay unchanged.")
            : String(localized: "Only these History records will be removed. Original files and the current clipboard stay unchanged.")
    }

    static func warning(_ review: HistoryCleanupReview) -> String {
        review.pinnedCount > 0 || review.protectedCount > 0
            ? String(localized: "This selection includes pinned or protected items. This cannot be undone.")
            : String(localized: "This cannot be undone.")
    }

    static func protectedNote(_ count: Int) -> String {
        count == 1
            ? String(localized: "Your selection includes 1 protected record. Deleting the selection cannot be undone. Original files and the current clipboard stay unchanged.")
            : String(localized: "Your selection includes \(count) protected records. Deleting the selection cannot be undone. Original files and the current clipboard stay unchanged.")
    }

    static func facts(_ review: HistoryCleanupReview) -> [ReviewFact] {
        let dates = review.records.compactMap(\.capturedAt)
        let n = review.records.count, total = review.total.formatted()
        let selected = n == 1 ? String(localized: "1 item of \(total)")
            : String(localized: "\(n) items of \(total)")
        var facts = [
            ReviewFact(String(localized: "Selected"), selected),
            ReviewFact(String(localized: "Time"), period(review))
        ]
        if let first = dates.min(), let last = dates.max() {
            facts.append(ReviewFact(String(localized: "Captured"), days(from: first, through: last)))
        }
        facts.append(ReviewFact(String(localized: "Types"), CleanupBreakdown(review.records).label))
        if !review.scope.searchText.isEmpty {
            facts.append(ReviewFact(String(localized: "Search"), review.scope.searchText))
            facts.append(ReviewFact(String(localized: "cleanup.match", defaultValue: "Match",
                                                 comment: "Label for how the search text was used: as a wildcard, or as a part of a field"),
                                          review.scope.usesPatterns
                ? String(localized: "Wildcard in any field") : String(localized: "Contains in any field")))
        }
        facts.append(ReviewFact(String(localized: "Included"), [String(localized: "\(review.pinnedCount) pinned"),
                                                               String(localized: "\(review.protectedCount) protected"),
                                                               proxies(review.records)].joined(separator: " · ")))
        return facts
    }

    static func proxies(_ records: [HistoryCleanupRecord]) -> String {
        let count = records.count { $0.isProxy && !$0.isProtected && !$0.unreadable }
        return count == 1 ? String(localized: "1 proxy") : String(localized: "\(count) proxies")
    }

    static func period(_ review: HistoryCleanupReview) -> String {
        switch review.scope.period {
        case .all: return String(localized: "All time")
        case .range(let start, let end): return days(from: start, through: end)
        case .olderThan(let n, let unit): return olderThan(n, unit, asOf: moment(review.referenceDate))
        case .withinLast(let n, let unit): return withinLast(n, unit, asOf: moment(review.referenceDate))
        }
    }

    private static func olderThan(_ n: Int, _ unit: HistoryCleanupScope.Unit, asOf date: String) -> String {
        switch unit {
        case .days:
            n == 1 ? String(localized: "Older than 1 day as of \(date)")
                : String(localized: "Older than \(n) days as of \(date)")
        case .weeks:
            n == 1 ? String(localized: "Older than 1 week as of \(date)")
                : String(localized: "Older than \(n) weeks as of \(date)")
        case .months:
            n == 1 ? String(localized: "Older than 1 month as of \(date)")
                : String(localized: "Older than \(n) months as of \(date)")
        }
    }

    private static func withinLast(_ n: Int, _ unit: HistoryCleanupScope.Unit, asOf date: String) -> String {
        switch unit {
        case .days:
            n == 1 ? String(localized: "Within the last 1 day as of \(date)")
                : String(localized: "Within the last \(n) days as of \(date)")
        case .weeks:
            n == 1 ? String(localized: "Within the last 1 week as of \(date)")
                : String(localized: "Within the last \(n) weeks as of \(date)")
        case .months:
            n == 1 ? String(localized: "Within the last 1 month as of \(date)")
                : String(localized: "Within the last \(n) months as of \(date)")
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
        title = plan.limit == 1 ? String(localized: "Reduce History to 1 unpinned item?")
            : String(localized: "Reduce History to \(plan.limit) unpinned items?")
        let removal = plan.removalCount == 1
            ? String(localized: "Remove the 1 least recently seen unpinned item.")
            : String(localized: "Remove the \(plan.removalCount) least recently seen unpinned items.")
        let others = String(localized: "\(unpinnedKept) unpinned"), pins = String(localized: "\(pinned) pinned")
        let kept = String(localized: "Keep \(others) and \(pins).",
                          comment: "Each value is a number with a word, as in: Keep 5 unpinned and 3 pinned.")
        note = [removal, kept].asSentences
        let dates = plan.victims.map(\.capturedAt)
        var protectedValue = plan.protectedCount.formatted()
        if needsAuthentication { protectedValue += " · " + String(localized: "Verification required") }
        facts = [
            ReviewFact(String(localized: "History limit"), saved.formatted() + " → " + plan.limit.formatted()),
            ReviewFact(String(localized: "Captured"),
                       dates.isEmpty ? "" : CleanupText.days(from: dates.min()!, through: dates.max()!)),
            ReviewFact(String(localized: "Types"), CleanupBreakdown(types: plan.victims.map(\.type)).label),
            ReviewFact(String(localized: "Protected"), protectedValue)
        ]
        lines = plan.victims.map { victim in
            ReviewLine(id: victim.id, title: victim.type.map(CleanupText.typeName) ?? CleanupText.protectedItem,
                       detail: (victim.isProtected ? CleanupText.protectedRowNote + " · " : "")
                           + CleanupText.day(victim.capturedAt))
        }
    }

    var receipt: String {
        let remaining = unpinnedKept + pinned
        let set = String(localized: "History limit set to \(limit).")
        let gone = removed == 1 ? String(localized: "1 item removed.") : String(localized: "\(removed) items removed.")
        let left = remaining == 1 ? String(localized: "1 item remaining.")
            : String(localized: "\(remaining) items remaining.")
        return [set, gone, left].asSentences
    }
}
