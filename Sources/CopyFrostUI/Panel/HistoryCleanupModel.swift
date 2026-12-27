// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import SwiftUI
import os

struct CleanupFilters: Equatable {
    enum Period: String, CaseIterable {
        case all = "All time", older = "Older than", recent = "Within the last", range = "Date range"

        var title: String {
            switch self {
            case .all: String(localized: "All time")
            case .older: String(localized: "Older than")
            case .recent: String(localized: "Within the last")
            case .range: String(localized: "Date range")
            }
        }
    }

    enum Age: String, CaseIterable {
        case day = "1 day", week = "1 week", month = "1 month", custom = "Custom…"

        var title: String {
            switch self {
            case .day: String(localized: "1 day")
            case .week: String(localized: "1 week")
            case .month: String(localized: "1 month")
            case .custom: String(localized: "Custom…")
            }
        }
    }

    var period = Period.all
    var age = Age.week
    var amount = "2"
    var unit = HistoryCleanupScope.Unit.weeks
    var from: Date
    var through: Date
    var scope = HistoryCleanupScope()

    init(now: Date = Date()) {
        from = Calendar.current.date(byAdding: .month, value: -1, to: now) ?? now
        through = now
    }

    var criteria: HistoryCleanupScope {
        var result = scope
        switch period {
        case .all: result.period = .all
        case .range: result.period = .range(from: from, through: through)
        case .older, .recent:
            let n: Int
            let scale: HistoryCleanupScope.Unit
            switch age {
            case .day: (n, scale) = (1, .days)
            case .week: (n, scale) = (1, .weeks)
            case .month: (n, scale) = (1, .months)
            case .custom: (n, scale) = (Int(amount) ?? 0, unit)
            }
            result.period = period == .older ? .olderThan(n, scale) : .withinLast(n, scale)
        }
        return result
    }
}

extension HistoryCleanupScope.Unit {
    var title: String {
        switch self {
        case .days: String(localized: "Days")
        case .weeks: String(localized: "Weeks")
        case .months: String(localized: "Months")
        }
    }
}

/// The authentication prompt cannot retain a filename, query or excerpt.
public struct HistoryCleanupAuthorization: Sendable {
    public let selectedIDs: Set<UUID>
    public let pinnedCount: Int
    public let protectedCount: Int
    public let total: Int

    init(_ review: HistoryCleanupReview) {
        selectedIDs = Set(review.records.map(\.id))
        pinnedCount = review.pinnedCount
        protectedCount = review.protectedCount
        total = review.total
    }
}

/// Fifty rows at a time. The page is presentation only, a selection always covers every page.
struct RecordPage: Equatable {
    static let size = 50
    let count: Int
    let index: Int

    init(_ requested: Int, count: Int) {
        self.count = count
        index = min(max(0, requested), max(0, (count - 1) / Self.size))
    }

    var last: Int { max(0, (count - 1) / Self.size) }
    var isPaged: Bool { last > 0 }
    var range: Range<Int> { index * Self.size..<min(count, (index + 1) * Self.size) }
    var label: String { String(localized: "\(range.lowerBound + 1)–\(range.upperBound) of \(count)") }
}

/// The user's filters and checkmarks. Unchecked rows stay unchecked when their record changes, but a
/// checkmark on an ordinary record never carries over to the same record once it is protected.
struct CleanupDraft {
    var filters = CleanupFilters()
    private var checked: Set<UUID> = []
    private var unchecked: Set<UUID> = []
    private var checkedProtected: Set<UUID> = []
    private(set) var startsChecked = true

    func selects(_ record: HistoryCleanupRecord) -> Bool {
        if record.isProtected { return checkedProtected.contains(record.id) }
        return startsChecked ? !unchecked.contains(record.id) : checked.contains(record.id)
    }

    mutating func set(_ record: HistoryCleanupRecord, checked isChecked: Bool) {
        if isChecked {
            unchecked.remove(record.id)
            if record.isProtected { checkedProtected.insert(record.id) } else { checked.insert(record.id) }
        } else {
            unchecked.insert(record.id)
            checked.remove(record.id)
            checkedProtected.remove(record.id)
        }
    }

    mutating func clearSelection() {
        startsChecked = false
        checked = []
        unchecked = []
        checkedProtected = []
    }
}

enum CleanupDialog: Equatable {
    case review, protected, removing, receipt
}

@MainActor
final class HistoryCleanupModel: ObservableObject {
    struct Totals: Equatable {
        let all: Int
        let unpinned: Int
    }

    static let progressThreshold = 100

    var filters: CleanupFilters {
        get { draft.filters }
        set {
            guard newValue != draft.filters else { return }
            draft.filters = newValue
            page = 0
            invalidatePreview()
            message = nil
        }
    }
    @Published private(set) var draft: CleanupDraft
    @Published private(set) var preview: HistoryCleanupPreview?
    /// The whole History, kept while a filter change loads so the heading does not flicker.
    @Published private(set) var totals: Totals?
    /// Whether the list, before it was narrowed by type, held records of no known type.
    @Published private(set) var hasOtherRecords = false
    @Published private(set) var invalidPeriod = false
    @Published private(set) var selected: Set<UUID> = []
    /// Types of the checked rows, kept here so a redraw never walks the whole result.
    @Published private(set) var selection = CleanupBreakdown([])
    @Published private(set) var review: HistoryCleanupReview?
    @Published private(set) var reviewsUnpinned = false
    @Published private(set) var confirmingProtected = false
    @Published private(set) var receipt: HistoryCleanupReceipt?
    @Published private(set) var message: String?
    @Published private(set) var restricted = false
    @Published private(set) var busy = false
    @Published private(set) var removing = false
    @Published private(set) var generation = UUID()
    /// The deletion checks every revision itself, and its own change must not take down the dialog.
    private var committing = false
    @Published var page = 0

    private let store: ClipStore
    private let access: @Sendable () -> Bool
    private let authorize: @MainActor (HistoryCleanupAuthorization) async -> Bool
    private let onCommitted: @MainActor (HistoryCleanupReceipt) -> Void
    private let onRevoked: @MainActor (CleanupDraft) -> Void
    private let active = OSAllocatedUnfairLock(initialState: true)
    private let queries = ContentLifetime()
    private var displayedRevision: UInt64?
    private var reviewedRevision: UInt64?
    private lazy var changes = HistoryRevision(queue: store.dbQueue) { [weak self] in
        Task { @MainActor [weak self] in self?.checkAccess() }
    }

    init(store: ClipStore, draft: CleanupDraft = CleanupDraft(), ifCurrent: @escaping @Sendable () -> Bool,
         authorize: @escaping @MainActor (HistoryCleanupAuthorization) async -> Bool,
         onCommitted: @escaping @MainActor (HistoryCleanupReceipt) -> Void,
         onRevoked: @escaping @MainActor (CleanupDraft) -> Void = { _ in }) {
        self.store = store
        self.draft = draft
        access = { [active] in active.withLock { $0 } && ifCurrent() }
        self.authorize = authorize
        self.onCommitted = onCommitted
        self.onRevoked = onRevoked
    }

    var offersOther: Bool { hasOtherRecords || filters.scope.types.contains(.other) }

    var dialog: CleanupDialog? {
        if receipt != nil { return .receipt }
        guard review != nil else { return nil }
        if removing { return .removing }
        return confirmingProtected ? .protected : .review
    }

    private func invalidatePreview() {
        queries.invalidate()
        invalidPeriod = false
        displayedRevision = nil
        preview = nil
        selected = []
        selection = CleanupBreakdown([])
        discardReview()
        generation = UUID()
    }

    private func discardReview() {
        review = nil
        reviewedRevision = nil
        reviewsUnpinned = false
        confirmingProtected = false
    }

    func close() {
        active.withLock { $0 = false }
        restricted = true
        draft = CleanupDraft()
        invalidatePreview()
        totals = nil
        hasOtherRecords = false
        receipt = nil
        message = nil
        page = 0
    }

    private func revoke() {
        guard !restricted else { return }
        let last = draft
        close()
        onRevoked(last)
    }

    /// Another window or the menu changed something this preview may depend on.
    func refresh() {
        guard !restricted else { return }
        guard access() else { return revoke() }
        guard !committing else { return }
        let reviewing = review != nil
        invalidatePreview()
        if reviewing { message = Self.changedMessage }
    }

    private static let changedMessage = String(localized: "History changed. Review the current selection again.")

    func checkAccess() {
        guard !restricted else { return }
        guard access() else { return revoke() }
        let expired = (review?.nextExpiry ?? preview?.nextExpiry).map { $0 <= Date() } == true
        let expected = review == nil ? displayedRevision : reviewedRevision
        if expired || expected.map({ $0 != changes.current }) == true { refresh() }
    }

    func reset() {
        guard !busy, review == nil, !restricted else { return }
        draft = CleanupDraft()
        page = 0
        invalidatePreview()
        message = nil
    }

    func load() async {
        guard !busy, !restricted, review == nil else { return }
        let ticket = generation
        let expected = changes.current
        let wanted = queries.ticket()
        let access = self.access
        do {
            let result = try await store.cleanupPreview(scope: filters.criteria, ifCurrent: { access() && wanted() })
            guard ticket == generation, !Task.isCancelled else { return }
            guard access() else { return revoke() }
            guard expected == changes.current, result.nextExpiry.map({ $0 > Date() }) ?? true else {
                invalidatePreview()
                return
            }
            displayedRevision = expected
            preview = result
            totals = Totals(all: result.total, unpinned: result.unpinnedTotal)
            let narrowed = !result.scope.types.isEmpty || result.scope.proxies
            hasOtherRecords = result.records.contains { $0.type == .other && !$0.isDamaged } || (narrowed && hasOtherRecords)
            page = RecordPage(page, count: result.records.count).index
            updateSelection()
        } catch {
            guard ticket == generation, !Task.isCancelled else { return }
            guard access() else { return revoke() }
            if error as? HistoryCleanupError == .invalidPeriod {
                invalidPeriod = true
                message = filters.period == .range
                    ? String(localized: "Choose a valid start and end date in order.")
                    : String(localized: "Enter a whole number from 1 to 5,000.")
            } else {
                message = String(localized: "Could not load History. Try again.")
            }
        }
    }

    private func updateSelection() {
        let records = preview?.records.filter(draft.selects) ?? []
        selected = Set(records.map(\.id))
        selection = CleanupBreakdown(records)
    }

    func select(_ id: UUID, checked: Bool) {
        guard !busy, review == nil, access(),
              let record = preview?.records.first(where: { $0.id == id }) else { return }
        draft.set(record, checked: checked)
        updateSelection()
    }

    /// Changes the current matches only, on every page.
    func selectMatches(_ checked: Bool) {
        guard let preview, !busy, review == nil, access() else { return }
        var next = draft
        for record in preview.records { next.set(record, checked: checked) }
        draft = next
        updateSelection()
    }

    func beginReview() {
        checkAccess()
        guard let preview, !selected.isEmpty, review == nil, !busy else { return }
        present(preview, selecting: selected, revision: displayedRevision, unpinned: false)
    }

    /// Reviews every unpinned record. The filters and checkmarks behind the dialog stay as they are.
    func beginUnpinnedReview() async {
        checkAccess()
        guard !busy, review == nil, receipt == nil, !restricted else { return }
        let ticket = generation
        let expected = changes.current
        let access = self.access
        busy = true
        defer {
            busy = false
            // A change during the read could not reload while busy.
            if ticket != generation, !restricted { generation = UUID() }
        }
        do {
            let everything = try await store.cleanupPreview(scope: HistoryCleanupScope(), ifCurrent: access)
            guard ticket == generation, !Task.isCancelled else { return }
            guard access() else { return revoke() }
            // Whether a damaged record is pinned is unknown, so this review leaves it out.
            let unpinned = Set(everything.records.filter { !$0.isDamaged }.map(\.id))
            guard expected == changes.current, !unpinned.isEmpty else { return refresh() }
            present(everything, selecting: unpinned, revision: expected, unpinned: true)
        } catch {
            guard ticket == generation, !Task.isCancelled else { return }
            if access() { message = String(localized: "Could not load History. Try again.") } else { revoke() }
        }
    }

    private func present(_ source: HistoryCleanupPreview, selecting ids: Set<UUID>, revision: UInt64?, unpinned: Bool) {
        do {
            review = try store.reviewCleanup(preview: source, selectedIDs: ids, ifCurrent: access)
            reviewedRevision = revision
            reviewsUnpinned = unpinned
            confirmingProtected = false
            message = nil
        } catch {
            if access() { message = String(localized: "Review the current selection again.") } else { revoke() }
        }
    }

    func cancelReview() {
        guard !busy else { return }
        discardReview()
        message = nil
        // An unpinned review can open before the list behind it has loaded, and it holds that load back.
        if preview == nil { generation = UUID() }
    }

    func reviewProtected() {
        checkAccess()
        guard let review, review.protectedCount > 0, !busy else { return }
        message = nil
        confirmingProtected = true
    }

    var canCommit: Bool {
        guard let review, !busy, access() else { return false }
        return review.protectedCount == 0 || confirmingProtected
    }

    func commit() async {
        checkAccess()
        guard canCommit, let request = review.map(HistoryCleanupAuthorization.init), !Task.isCancelled else { return }
        let ticket = generation
        busy = true
        defer {
            busy = false
            removing = false
            committing = false
            // The refresh triggered during a challenge may have run while still busy.
            if ticket != generation, !restricted { generation = UUID() }
        }
        let approved = await authorize(request)
        checkAccess()
        guard ticket == generation, !restricted, !Task.isCancelled, let review else { return }
        guard approved else {
            confirmingProtected = false
            message = String(localized: "Deletion wasn’t authorized. Nothing was removed.")
            return
        }
        committing = true
        removing = review.records.count >= Self.progressThreshold
        do {
            let result = try await store.commitCleanup(confirming: review,
                                                       protectedConfirmed: confirmingProtected, ifCurrent: access)
            // App state must be reconciled even if the pane closed just after SQLite committed.
            onCommitted(result)
            guard access() else { return revoke() }
            draft.clearSelection()
            page = 0
            invalidatePreview()
            receipt = result
            message = nil
        } catch {
            guard access() else { return revoke() }
            invalidatePreview()
            if case ClipStore.ClearFailure.historyChanged = error {
                message = Self.changedMessage
            } else {
                message = String(localized: "Cleanup could not finish. Nothing was removed.")
            }
        }
    }

    /// Back to the filters, with nothing checked.
    func finish() {
        receipt = nil
    }
}
