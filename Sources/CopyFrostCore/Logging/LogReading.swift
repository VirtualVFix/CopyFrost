// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public enum LogStoreError: Error, Equatable, Sendable {
    case read, clear
}

public protocol LogReading: Sendable {
    func readRecent(limit: Int, source: LogSource?, minLevel: LogLevel?) async throws -> [LogEntry]
    func clearAll() async throws
    func recent(limit: Int, source: LogSource?, minLevel: LogLevel?) async -> [LogEntry]
    func clear() async
    func export() async -> Data
}

// Keep existing nonthrowing readers source-compatible. LogStore supplies both throwing operations.
public extension LogReading {
    func readRecent(limit: Int, source: LogSource?, minLevel: LogLevel?) async throws -> [LogEntry] {
        await recent(limit: limit, source: source, minLevel: minLevel)
    }

    func clearAll() async throws { await clear() }
}

extension LogStore: LogReading {}
