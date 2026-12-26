// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import Foundation
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// The filtering and the JSON export of the activity log. Every build has them, because a bug
/// report attaches the export even where the Logs page is left out.
@MainActor
final class ActivityExportTests: XCTestCase {

    private let oversizeID = NoticeKind.oversizedImageSkipped.rawValue
    private let base = Date(timeIntervalSince1970: 1_700_000_000)

    private func appEntry(
        level: LogLevel = .info, category: String = "capture",
        message: String, at: TimeInterval = 0
    ) -> LogEntry {
        LogEntry(timestamp: base.addingTimeInterval(at), level: level, category: category,
                 source: .app, message: message)
    }

    private func noticeEntry(
        kind: NoticeKind, noticeID: String, action: NoticeAction? = nil,
        level: LogLevel = .info, message: String, at: TimeInterval = 0
    ) -> LogEntry {
        LogEntry(timestamp: base.addingTimeInterval(at), level: level, category: "notice",
                 source: .notice, kind: kind, action: action, noticeID: noticeID, message: message)
    }

    // MARK: - Export

    func testActivityExportRespectsFiltersAndDropsFreeTextAndIDs() throws {
        let sentinel = "Never include this example label"
        let notice = noticeEntry(kind: .watchedFolderAccessLost, noticeID: "private-name",
                                 action: .grantFolderAccess, level: .warning, message: sentinel)
        let other = appEntry(category: "not-an-enumerated-category", message: sentinel)
        let entries = [notice, other]
        let bytes = try ActivityExport.data(
            from: entries, level: .warning, source: .notice, search: "example"
        )
        let objects = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [[String: String]])
        XCTAssertEqual(objects.count, 1)
        XCTAssertEqual(objects.first?["source"], "notice")
        XCTAssertEqual(objects.first?["category"], "notice")
        let all = try ActivityExport.data(from: entries, level: nil, source: nil, search: "")
        let output = String(decoding: all, as: UTF8.self)
        for excluded in [sentinel, "private-name", "not-an-enumerated-category",
                         notice.id.uuidString, other.id.uuidString] {
            XCTAssertFalse(output.contains(excluded))
        }
        let empty = try ActivityExport.data(from: entries, level: nil, source: nil, search: "missing value")
        XCTAssertEqual(try JSONSerialization.jsonObject(with: empty) as? [[String: String]], [])
    }

    // MARK: - Filter by source

    func testFilterBySourceNoticeVsApp() {
        let mixed = [
            appEntry(message: "Copied 4 bytes from VS Code · text", at: 2),
            noticeEntry(kind: .oversizedImageSkipped, noticeID: oversizeID, message: "Image skipped: over 5 MB cap", at: 1),
            appEntry(message: "Purged 12 expired clips", at: 0),
        ]
        XCTAssertEqual(ActivityExport.filter(mixed, level: nil, source: .notice, search: "").map(\.source), [.notice])
        XCTAssertEqual(ActivityExport.filter(mixed, level: nil, source: .app, search: "").map(\.source), [.app, .app])
        XCTAssertEqual(ActivityExport.filter(mixed, level: nil, source: nil, search: "").count, 3)
    }

    // MARK: - Filter by level narrows upward only

    func testFilterByLevelNarrowsUpwardOnly() {
        let entries = [
            appEntry(level: .error, message: "e", at: 3),
            appEntry(level: .warning, message: "w", at: 2),
            appEntry(level: .info, message: "i", at: 1),
        ]
        let warnAndUp = ActivityExport.filter(entries, level: .warning, source: nil, search: "")
        XCTAssertEqual(Set(warnAndUp.map(\.message)), ["w", "e"], "info drops, warning/error stay")
        // The floor only narrows up: an .info filter keeps everything at/above .info. Nothing below
        // the build floor is ever present because feature-16 floors at the INSERT.
        XCTAssertEqual(ActivityExport.filter(entries, level: .info, source: nil, search: "").count, 3)
    }

    // MARK: - Search over message + category, case-insensitive

    func testSearchMatchesMessageAndCategoryCaseInsensitive() {
        let entries = [
            appEntry(category: "capture", message: "Copied 4 bytes from VS Code · text", at: 1),
            appEntry(category: "security", message: "Unlocked", at: 0),
        ]
        XCTAssertEqual(ActivityExport.filter(entries, level: nil, source: nil, search: "vs code").map(\.message),
                       ["Copied 4 bytes from VS Code · text"], "matches the message, case-insensitive")
        XCTAssertEqual(ActivityExport.filter(entries, level: nil, source: nil, search: "CAPTURE").count, 1,
                       "matches the category")
        XCTAssertTrue(ActivityExport.filter(entries, level: nil, source: nil, search: "zzzzz").isEmpty,
                      "no false positives")
    }

    // MARK: - METADATA ONLY (structural)

    // A LogEntry has no content field, by construction: the Logs page and the export can only ever
    // surface metadata. This pins the absence so a future content column can't quietly reach them.
    func testLogEntryCarriesNoContentField() {
        let entry = appEntry(message: "Copied 4 bytes from VS Code · text")
        let fields = Set(Mirror(reflecting: entry).children.compactMap(\.label))
        XCTAssertEqual(fields, ["id", "timestamp", "level", "category", "source", "kind", "action", "noticeID", "message", "rowid"])
        for banned in ["content", "payload", "plaintext", "preview"] {
            XCTAssertFalse(fields.contains(banned), "LogEntry must not carry a \(banned) field")
        }
    }
}
#endif
