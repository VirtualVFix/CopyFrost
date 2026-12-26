// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import Foundation

/// The activity log as JSON. A bug report attaches it too, so it doesn't depend on the Logs page.
enum ActivityExport {
    /// Only fixed metadata fields leave the app. Historical log messages may contain source
    /// or folder names, so they are excluded even when the user filters for one of them.
    static func data(from entries: [LogEntry], level: LogLevel?,
                     source: LogSource?, search: String) throws -> Data {
        let visible = filter(entries, level: level, source: source, search: search)
        let categories: Set<String> = ["capture", "paste", "security", "settings", "lifecycle",
                                       "maintenance", "folder-access", "notice", "history", "permissions"]
        let timestamp = ISO8601DateFormatter()
        let rows: [[String: String]] = visible.map { entry in
            var fields = [
                "time": timestamp.string(from: entry.timestamp),
                "level": entry.level.rawValue,
                "source": entry.source.rawValue,
                "category": categories.contains(entry.category) ? entry.category : "other"
            ]
            if let kind = entry.kind { fields["notice"] = kind.rawValue }
            if let action = entry.action { fields["action"] = action.logToken }
            return fields
        }
        return try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
    }

    /// Client-side over one load: the dataset is bounded (<= policy.maxEntries metadata rows), so
    /// three composable filters with zero async latency per keystroke beat a re-query storm and keep
    /// grouping stable. The level test only narrows UP; nothing below the build floor was ever
    /// written, so it can't surface a sub-floor row.
    static func filter(_ entries: [LogEntry], level: LogLevel?, source: LogSource?, search: String) -> [LogEntry] {
        entries.filter { e in
            (level == nil || e.level >= level!) &&
            (source == nil || e.source == source) &&
            (search.isEmpty
                || e.message.localizedCaseInsensitiveContains(search)
                || e.category.localizedCaseInsensitiveContains(search))
        }
    }
}
