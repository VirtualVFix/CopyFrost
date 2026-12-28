// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import GRDB

public enum HistoryCleanupError: Error, Equatable {
    case invalidPeriod, invalidSelection, protectedConfirmationRequired
}

public struct HistoryCleanupScope: Equatable, Sendable {
    public enum Unit: String, CaseIterable, Sendable {
        case days, weeks, months

        var component: Calendar.Component {
            switch self {
            case .days: .day
            case .weeks: .weekOfYear
            case .months: .month
            }
        }
    }

    public enum Period: Equatable, Sendable {
        case all
        case olderThan(Int, Unit)
        case withinLast(Int, Unit)
        case range(from: Date, through: Date)
    }

    public var period: Period = .all
    public var types: Set<PrimaryType> = []
    public var proxies = false
    public var includePinned = false
    /// Matches the app name, the text or the file name of an unprotected record. Any one of them is enough.
    public var query = "" {
        didSet {
            if query.count > Self.queryLimit { query = String(query.prefix(Self.queryLimit)) }
        }
    }

    public static let queryLimit = 150

    /// Every unpinned record, protected ones included.
    public init() {}

    public static var allRecords: Self {
        var scope = Self()
        scope.includePinned = true
        return scope
    }

    public var searchText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    public var usesPatterns: Bool { HistoryTextMatch.isPattern(searchText) }

    fileprivate func bounds(now: Date, calendar: Calendar) throws -> Bounds {
        guard now.timeIntervalSince1970.isFinite else { throw HistoryCleanupError.invalidPeriod }
        switch period {
        case .all:
            return .all
        case .olderThan(let n, let unit), .withinLast(let n, let unit):
            guard (1...5000).contains(n),
                  let start = calendar.date(byAdding: unit.component, value: -n, to: now),
                  start < now else { throw HistoryCleanupError.invalidPeriod }
            if case .olderThan = period { return .before(start) }
            return .recent(start...now)
        case .range(let from, let through):
            guard from.timeIntervalSince1970.isFinite, through.timeIntervalSince1970.isFinite,
                  let first = calendar.dateInterval(of: .day, for: from),
                  let last = calendar.dateInterval(of: .day, for: through),
                  first.start < last.end else { throw HistoryCleanupError.invalidPeriod }
            return .range(first.start..<last.end)
        }
    }

    fileprivate enum Bounds: Sendable {
        case all, before(Date), recent(ClosedRange<Date>), range(Range<Date>)

        func contains(_ date: Date) -> Bool {
            switch self {
            case .all: true
            case .before(let cutoff): date < cutoff
            case .recent(let interval): interval.contains(date)
            case .range(let interval): interval.contains(date)
            }
        }
    }
}

public struct HistoryCleanupRecord: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let revision: UUID
    /// Nil for a damaged record: its stored date is not signed.
    public let capturedAt: Date?
    public let type: PrimaryType
    public let pinned: Bool
    public let isProxy: Bool
    public let app: String?
    public let file: String?
    public let excerpt: String?
    public let unreadable: Bool
    public var isProtected: Bool { type == .credential || type == .personalInfo }
    public var isDamaged: Bool { capturedAt == nil }
}

public struct HistoryCleanupPreview: Sendable {
    public let scope: HistoryCleanupScope
    public let referenceDate: Date
    public let total: Int
    public let unpinnedTotal: Int
    public let records: [HistoryCleanupRecord]
    public let nextExpiry: Date?
    fileprivate let bounds: HistoryCleanupScope.Bounds
    fileprivate let membership: Data
}

public struct HistoryCleanupReview: Sendable {
    public let scope: HistoryCleanupScope
    public let referenceDate: Date
    public let total: Int
    public let records: [HistoryCleanupRecord]
    public let nextExpiry: Date?
    public let pinnedCount: Int
    public let protectedCount: Int
    public let proxyCount: Int
    public let typeCounts: [PrimaryType: Int]
    fileprivate let bounds: HistoryCleanupScope.Bounds
    fileprivate let membership: Data
}

public struct HistoryCleanupReceipt: Sendable {
    public let removedIDs: [UUID]
    public let remainingCount: Int
}

extension ClipStore {
    public func cleanupPreview(
        scope: HistoryCleanupScope, now: Date = Date(), calendar: Calendar = .current,
        ifCurrent: @escaping @Sendable () -> Bool
    ) async throws -> HistoryCleanupPreview {
        let bounds = try scope.bounds(now: now, calendar: calendar)
        guard ifCurrent(), !Task.isCancelled else { throw CancellationError() }
        return try await dbQueue.read { db in
            try self.cleanupSnapshot(db, scope: scope, bounds: bounds, now: now, ifCurrent: ifCurrent)
        }
    }

    public func reviewCleanup(
        preview: HistoryCleanupPreview, selectedIDs: Set<UUID>, ifCurrent: @Sendable () -> Bool
    ) throws -> HistoryCleanupReview {
        guard ifCurrent(), !Task.isCancelled else { throw CancellationError() }
        let selected = preview.records.filter { selectedIDs.contains($0.id) }
        guard !selected.isEmpty, selected.count == selectedIDs.count else {
            throw HistoryCleanupError.invalidSelection
        }
        return HistoryCleanupReview(
            scope: preview.scope, referenceDate: preview.referenceDate, total: preview.total, records: selected,
            nextExpiry: preview.nextExpiry, pinnedCount: selected.count(where: \.pinned), protectedCount: selected.count(where: \.isProtected),
            proxyCount: selected.count(where: \.isProxy),
            typeCounts: Dictionary(grouping: selected, by: \.type).mapValues(\.count),
            bounds: preview.bounds, membership: preview.membership
        )
    }

    public func commitCleanup(
        confirming review: HistoryCleanupReview, protectedConfirmed: Bool = false,
        now: Date? = nil, ifCurrent: @escaping @Sendable () -> Bool
    ) async throws -> HistoryCleanupReceipt {
        guard !review.records.isEmpty else { throw HistoryCleanupError.invalidSelection }
        guard review.protectedCount == 0 || protectedConfirmed else {
            throw HistoryCleanupError.protectedConfirmationRequired
        }
        return try await writeIfCurrent(ifCurrent) { db in
            let versions = Dictionary(uniqueKeysWithValues: review.records.map { ($0.id, $0.revision) })
            let current = try self.cleanupSnapshot(
                db, scope: review.scope, bounds: review.bounds, now: now ?? Date(),
                restrictingTo: versions, ifCurrent: ifCurrent
            )
            guard current.membership == review.membership, current.records == review.records,
                  current.total == review.total else { throw ClearFailure.historyChanged }
            var removed = try self.deleteItems(ids: review.records.filter { !$0.isDamaged }.map { $0.id.uuidString }, in: db)
            for record in review.records where record.isDamaged {
                guard try self.removeDamaged(record.id, in: db) else { throw ClearFailure.historyChanged }
                removed.append(record.id)
            }
            if let expiry = current.nextExpiry, expiry < (now ?? Date()) {
                throw ClearFailure.historyChanged
            }
            return HistoryCleanupReceipt(removedIDs: removed, remainingCount: current.total - removed.count)
        }
    }

    /// The membership digest covers every live signed revision, including unchecked rows.
    /// At commit only frozen IDs can reach matching or payload reads.
    private func cleanupSnapshot(
        _ db: Database, scope: HistoryCleanupScope, bounds: HistoryCleanupScope.Bounds, now: Date,
        restrictingTo selected: [UUID: UUID]? = nil, ifCurrent: @Sendable () -> Bool
    ) throws -> HistoryCleanupPreview {
        var records: [HistoryCleanupRecord] = []
        var membership = Data("CopyFrost.cleanup.v1".utf8)
        var total = 0
        var unpinnedTotal = 0
        let query = HistoryCleanupQuery(scope.searchText)
        var nextExpiry: Date?
        var damaged: [DecryptFailureEvent] = []
        let damagedImages = unreadableImages.ids
        let cursor = try Row.fetchCursor(db, sql: "SELECT * FROM items ORDER BY captured_at DESC, id")
        while let row = try cursor.next() {
            guard ifCurrent(), !Task.isCancelled else { throw CancellationError() }
            guard try StoredPolicy.verified(row, crypto: crypto, damaged: &damaged) else { continue }
            let deadline: Double? = row["expires_at"]
            guard (row["pinned"] as Bool) || deadline.map({ $0 >= now.timeIntervalSince1970 }) != false else { continue }
            guard let id = UUID(uuidString: row["id"]), id.uuidString == (row["id"] as String),
                  let version: String = row["revision"], let revision = UUID(uuidString: version) else {
                throw StoredPolicy.Failure.invalidMetadata
            }
            total += 1
            membership.append(row["policy_mac"] as Data)
            let pinned: Bool = row["pinned"]
            if !pinned { unpinnedTotal += 1 }
            if !pinned, let deadline {
                let expiry = Date(timeIntervalSince1970: deadline)
                nextExpiry = min(nextExpiry ?? expiry, expiry)
            }
            if let selected {
                guard let expected = selected[id] else { continue }
                guard revision == expected else { throw ClearFailure.historyChanged }
            }
            let capturedAt = Date(timeIntervalSince1970: row["captured_at"])
            guard bounds.contains(capturedAt), !pinned || scope.includePinned else { continue }
            let type = try Self.cleanupType(row)
            let proxy = (row["file_availability"] as String?) != nil
            guard (scope.types.isEmpty && !scope.proxies) || scope.types.contains(type)
                    || (scope.proxies && proxy) else { continue }
            var app: String?
            var file: String?
            var excerpt: String?
            var unreadable = false
            if type == .credential || type == .personalInfo {
                // A search result would confirm a guess about the content or the source.
                guard query == nil else { continue }
            } else {
                app = row["source_app_name"]
                let kind = try StoredFile.kind(db, row: row)
                let damagedImage = type == .image && kind == nil && damagedImages.contains(id)
                if let kind {
                    file = try HistoryQuery.reference(db, row: row, crypto: crypto, kind: kind)?.capturedName
                    unreadable = file == nil
                } else if !damagedImage {
                    file = row["file_name"]
                }
                let text = kind == nil ? HistoryQuery.decryptPreviewText(db: db, itemID: id, crypto: crypto) : nil
                if let query, ![file, text].contains(where: query.matches),
                   !WatcherSource.searchNames(app).contains(where: { query.matches($0) }) { continue }
                if damagedImage {
                    unreadable = true
                } else if let text {
                    excerpt = HistoryQuery.collapseToSingleLine(String(text.prefix(140)))
                } else if kind == nil {
                    unreadable = try Bool.fetchOne(db, sql: """
                        SELECT EXISTS(SELECT 1 FROM payloads WHERE item_id = ? AND uti = ?)
                        """, arguments: [id.uuidString, PasteboardUTI.utf8PlainText]) ?? false
                }
            }
            records.append(HistoryCleanupRecord(
                id: id, revision: revision, capturedAt: capturedAt, type: type, pinned: pinned,
                isProxy: proxy, app: app, file: file, excerpt: excerpt, unreadable: unreadable
            ))
        }
        for id in damaged.map(\.itemID).sorted(by: { $0.uuidString < $1.uuidString }) {
            total += 1
            membership.append(Data("damaged".utf8) + Data(id.uuidString.utf8))
            // Nothing is known that a filter could match.
            guard selected == nil || selected?[id] == id, scope.period == .all, scope.types.isEmpty,
                  !scope.proxies, query == nil else { continue }
            records.append(HistoryCleanupRecord(
                id: id, revision: id, capturedAt: nil, type: .other, pinned: false,
                isProxy: false, app: nil, file: nil, excerpt: nil, unreadable: true
            ))
        }
        guard ifCurrent(), !Task.isCancelled else { throw CancellationError() }
        return HistoryCleanupPreview(scope: scope, referenceDate: now, total: total, unpinnedTotal: unpinnedTotal,
                                     records: records, nextExpiry: nextExpiry, bounds: bounds, membership: crypto.mac(membership))
    }

    static func cleanupType(_ row: Row) throws -> PrimaryType {
        let json: String = row["labels_json"]
        guard let type = PrimaryType(rawValue: row["primary_type"]),
              let labels = try? JSONDecoder().decode(Set<ClassifierLabel>.self, from: Data(json.utf8)) else {
            throw StoredPolicy.Failure.invalidMetadata
        }
        if (row["secret_origin"] as String?) != nil ||
            HistoryQuery.shouldMaskPreview(primaryType: type, redacted: row["redacted"], labels: labels) {
            return .credential
        }
        if labels.contains(where: { $0.isPII || $0 == .ssn || $0 == .iban }) { return .personalInfo }
        return type
    }
}

/// One parsed search for a whole pass. An unusable pattern matches nothing instead of everything.
private struct HistoryCleanupQuery {
    private let match: HistoryTextMatch?

    init?(_ text: String) {
        guard !text.isEmpty else { return nil }
        match = HistoryTextMatch(text)
    }

    func matches(_ value: String?) -> Bool {
        guard let value, !value.isEmpty else { return false }
        return match?.matches(value) == true
    }
}

public enum HistoryStorageFailure {
    /// Match error codes only. A database error description can contain bound data.
    public static func isFull(_ error: any Error) -> Bool {
        var current: (any Error)? = error
        for _ in 0..<8 {
            guard let cause = current else { break }
            if let database = cause as? DatabaseError { return database.resultCode == .SQLITE_FULL }
            let ns = cause as NSError
            if ns.domain == NSPOSIXErrorDomain && ns.code == Int(ENOSPC) { return true }
            if ns.domain == NSCocoaErrorDomain && ns.code == CocoaError.fileWriteOutOfSpace.rawValue { return true }
            current = ns.userInfo[NSUnderlyingErrorKey] as? any Error
        }
        return false
    }
}
