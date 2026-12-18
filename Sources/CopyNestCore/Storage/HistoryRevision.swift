// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import GRDB
import Synchronization

/// Changes to eligibility must invalidate pending delivery even inside an actor suspension.
public final class HistoryRevision: TransactionObserver, Sendable {
    private let revision = Mutex<UInt64>(0)

    public init(queue: DatabaseQueue) {
        queue.add(transactionObserver: self)
    }

    public var current: UInt64 { revision.withLock { $0 } }

    public func observes(eventsOfKind eventKind: DatabaseEventKind) -> Bool {
        eventKind.tableName == "items" || eventKind.tableName == "payloads"
    }

    public func databaseDidChange(with event: DatabaseEvent) { databaseDidChange() }
    public func databaseDidChange() { revision.withLock { $0 &+= 1 } }
    public func databaseDidCommit(_ db: Database) {}
    public func databaseDidRollback(_ db: Database) {}
}
