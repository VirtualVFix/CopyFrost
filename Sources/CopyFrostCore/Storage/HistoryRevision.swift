// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import GRDB
import Synchronization

/// Changes to eligibility must invalidate pending delivery even inside an actor suspension.
public final class HistoryRevision: TransactionObserver, Sendable {
    private let revision = Mutex<UInt64>(0)

    private let onCommit: (@Sendable () -> Void)?
    private let pendingChange = Mutex(false)

    public init(queue: DatabaseQueue, onCommit: (@Sendable () -> Void)? = nil) {
        self.onCommit = onCommit
        queue.add(transactionObserver: self)
    }

    public var current: UInt64 { revision.withLock { $0 } }

    public func observes(eventsOfKind eventKind: DatabaseEventKind) -> Bool {
        eventKind.tableName == "items" || eventKind.tableName == "payloads"
    }

    public func databaseDidChange(with event: DatabaseEvent) { databaseDidChange() }
    public func databaseDidChange() {
        revision.withLock { $0 &+= 1 }
        if onCommit != nil { pendingChange.withLock { $0 = true } }
    }

    public func databaseDidCommit(_ db: Database) {
        guard let onCommit else { return }
        let changed = pendingChange.withLock { pending in
            defer { pending = false }
            return pending
        }
        if changed { onCommit() }
    }

    public func databaseDidRollback(_ db: Database) {
        if onCommit != nil { pendingChange.withLock { $0 = false } }
    }
}
