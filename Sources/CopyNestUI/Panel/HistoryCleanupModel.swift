// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyNestCore
import SwiftUI
import os

struct CleanupFilters: Equatable {
    enum Period: String, CaseIterable {
        case all = "All time", older = "Older than", recent = "Within the last", range = "Date range"
    }

    enum Age: String, CaseIterable {
        case day = "1 day", week = "1 week", month = "1 month", custom = "Custom…"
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

@MainActor
final class HistoryCleanupModel: ObservableObject {
    @Published var filters = CleanupFilters() {
        didSet {
            guard filters != oldValue else { return }
            invalidatePreview()
            message = nil
        }
    }
    @Published private(set) var preview: HistoryCleanupPreview?
    @Published private(set) var selected: Set<UUID> = []
    @Published private(set) var review: HistoryCleanupReview?
    @Published private(set) var receipt: HistoryCleanupReceipt?
    @Published private(set) var message: String?
    @Published private(set) var restricted = false
    @Published private(set) var busy = false
    @Published var protectedConfirmed = false
    @Published private(set) var generation = UUID()

    private let store: ClipStore
    private let access: @Sendable () -> Bool
    private let authorize: @MainActor (HistoryCleanupAuthorization) async -> Bool
    private let onCommitted: @MainActor (HistoryCleanupReceipt) -> Void
    private let active = OSAllocatedUnfairLock(initialState: true)
    private var omitted: Set<UUID> = []
    private var displayedRevision: UInt64?
    private lazy var changes = HistoryRevision(queue: store.dbQueue) { [weak self] in
        Task { @MainActor [weak self] in self?.checkAccess() }
    }

    init(store: ClipStore, ifCurrent: @escaping @Sendable () -> Bool,
         authorize: @escaping @MainActor (HistoryCleanupAuthorization) async -> Bool,
         onCommitted: @escaping @MainActor (HistoryCleanupReceipt) -> Void) {
        self.store = store
        access = { [active] in active.withLock { $0 } && ifCurrent() }
        self.authorize = authorize
        self.onCommitted = onCommitted
    }

    private func invalidatePreview() {
        displayedRevision = nil
        preview = nil
        selected = []
        review = nil
        protectedConfirmed = false
        generation = UUID()
    }

    func close() {
        active.withLock { $0 = false }
        restricted = true
        filters = CleanupFilters()
        omitted = []
        invalidatePreview()
        receipt = nil
        message = nil
    }

    func checkAccess() {
        guard !restricted else { return }
        if !access() {
            close()
        } else if let displayedRevision,
                  displayedRevision != changes.current || preview?.nextExpiry.map({ $0 <= Date() }) == true {
            invalidatePreview()
            message = "History changed. Review the current selection again."
        }
    }

    func reset(allRecords: Bool) {
        guard !busy, review == nil, !restricted else { return }
        omitted = []
        var fresh = CleanupFilters()
        if allRecords { fresh.scope = .allRecords }
        filters = fresh
        invalidatePreview()
        message = nil
    }

    func load() async {
        guard !busy, !restricted, receipt == nil, review == nil else { return }
        let ticket = generation
        let expected = changes.current
        do {
            let result = try await store.cleanupPreview(scope: filters.criteria, ifCurrent: access)
            guard ticket == generation, !Task.isCancelled else { return }
            guard access() else { close(); return }
            guard expected == changes.current, result.nextExpiry.map({ $0 > Date() }) ?? true else {
                invalidatePreview()
                return
            }
            displayedRevision = expected
            preview = result
            selected = Set(result.records.map(\.id)).subtracting(omitted)
        } catch {
            guard ticket == generation, !Task.isCancelled else { return }
            guard access() else { close(); return }
            if error as? HistoryCleanupError == .invalidPeriod {
                message = filters.period == .range
                    ? "Choose a valid start and end date in order."
                    : "Enter a whole number from 1 to 5,000."
            } else {
                message = "Could not load History. Try again."
            }
        }
    }

    func select(_ id: UUID, checked: Bool) {
        guard let preview, !busy, review == nil, access(),
              preview.records.contains(where: { $0.id == id }) else { return }
        if checked {
            selected.insert(id)
            omitted.remove(id)
        } else {
            selected.remove(id)
            omitted.insert(id)
        }
    }

    func selectMatches(_ checked: Bool) {
        guard let preview, !busy, review == nil, access() else { return }
        let ids = Set(preview.records.map(\.id))
        if checked { omitted.subtract(ids) } else { omitted.formUnion(ids) }
        selected = checked ? ids : []
    }

    func beginReview() {
        checkAccess()
        guard let preview, !selected.isEmpty, review == nil, !busy else { return }
        do {
            review = try store.reviewCleanup(preview: preview, selectedIDs: selected, ifCurrent: access)
            protectedConfirmed = false
            message = nil
        } catch {
            if !access() { close() } else { message = "Review the current selection again." }
        }
    }

    func cancelReview() {
        guard !busy else { return }
        review = nil
        protectedConfirmed = false
    }

    var canCommit: Bool {
        guard let review, !busy, access() else { return false }
        return review.protectedCount == 0 || protectedConfirmed
    }

    func commit() async {
        checkAccess()
        guard canCommit, let request = review.map(HistoryCleanupAuthorization.init), !Task.isCancelled else { return }
        let ticket = generation
        busy = true
        defer {
            busy = false
            // The refresh triggered during a challenge may have run while still busy.
            if ticket != generation, !restricted, receipt == nil { generation = UUID() }
        }
        let approved = await authorize(request)
        checkAccess()
        guard access() else { close(); return }
        guard ticket == generation, !Task.isCancelled, let review else { return }
        guard approved else {
            protectedConfirmed = false
            message = "Deletion wasn’t authorized. Nothing was removed."
            return
        }
        do {
            let result = try await store.commitCleanup(confirming: review,
                                                       protectedConfirmed: protectedConfirmed, ifCurrent: access)
            // App state must be reconciled even if the sheet closed just after SQLite committed.
            onCommitted(result)
            guard access() else { close(); return }
            invalidatePreview()
            omitted = []
            filters = CleanupFilters()
            receipt = result
            message = nil
        } catch {
            guard access() else { close(); return }
            invalidatePreview()
            if case ClipStore.ClearFailure.historyChanged = error {
                message = "History changed. Review the current selection again."
            } else {
                message = "Cleanup could not finish. Nothing was removed."
            }
        }
    }
}
