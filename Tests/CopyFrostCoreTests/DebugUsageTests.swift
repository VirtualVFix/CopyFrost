// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG && COPYFROST_TELEMETRY
import XCTest
@testable import CopyFrostCore

@MainActor
final class DebugUsageTests: XCTestCase {
    func testOffHasNoDataAndOptOutClearsEverything() async throws {
        let suite = "CopyFrost-DebugUsageTests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let usage = DebugUsage(defaults: defaults)
        XCTAssertFalse(usage.enabled)
        usage.countCopy(.text)
        usage.count(.edit)
        XCTAssertNil(usage.report(days: 7))
        XCTAssertTrue(defaults.persistentDomain(forName: suite)?.isEmpty ?? true)
        usage.setEnabled(true)
        XCTAssertEqual(usage.report(days: 7)?.copies["text"], 0)
        usage.countCopy(.text)
        usage.countCopy(.credential)
        usage.countCopy(.personalInfo)
        usage.countCopy(.image, protected: true)
        usage.count(.pin, category: .personalInfo)
        usage.count(.transform, protected: true)
        usage.count(.paste)
        let report = try XCTUnwrap(usage.report(days: 7))
        XCTAssertEqual(report.copies.values.reduce(0, +), 1)
        XCTAssertEqual(report.features.values.reduce(0, +), 1)
        let data = try JSONEncoder().encode(report)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(json.keys), ["period_days", "copies_by_type", "feature_uses"])
        XCTAssertEqual(report.copies.count, 9)
        XCTAssertEqual(report.features.count, 15)
        usage.setLocked(true)
        XCTAssertNil(usage.report(days: 7))
        usage.countCopy(.video)
        usage.setLocked(false)
        XCTAssertEqual(usage.report(days: 7)?.copies["video"], 0)
        XCTAssertNil(usage.report(days: 42))
        usage.setEnabled(false)
        XCTAssertNil(usage.report(days: 7))
        XCTAssertTrue(defaults.persistentDomain(forName: suite)?.isEmpty ?? true)
        let fresh = DebugUsage(defaults: defaults)
        XCTAssertFalse(fresh.enabled)
    }

    func testPermissionChangesAndClearingRejectAnOldReportEvenWhenTotalsMatch() async throws {
        let suite = "CopyFrost-Reports-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let usage = DebugUsage(defaults: defaults)
        usage.setEnabled(true)
        usage.count(.edit)
        let report = try XCTUnwrap(usage.report(days: 1))
        let initial = usage.permissionRevision
        XCTAssertTrue(usage.allowsSharing(report, revision: initial))
        usage.setLocked(true)
        XCTAssertFalse(usage.allowsSharing(report, revision: initial))
        usage.setLocked(false)
        XCTAssertFalse(usage.allowsSharing(report, revision: initial))
        let unlocked = usage.permissionRevision
        usage.clear()
        usage.count(.edit)
        XCTAssertFalse(usage.allowsSharing(report, revision: unlocked))
        let updated = usage.permissionRevision
        XCTAssertTrue(usage.allowsSharing(report, revision: updated))
        usage.setEnabled(false)
        usage.setEnabled(true)
        usage.count(.edit)
        XCTAssertFalse(usage.allowsSharing(report, revision: updated))
    }

    func testElapsedTimePrunesPersistentDailyCountersWithoutNewActivity() async throws {
        let suite = "CopyFrost-Pruning-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let usage = DebugUsage(defaults: defaults)
        usage.setEnabled(true)
        let now = Date()
        usage.countCopy(.link, now: now)
        let future = now.addingTimeInterval(92 * 86_400)
        usage.refresh(now: future)
        XCTAssertFalse(usage.report(days: 90, now: future)?.hasData ?? true)
        XCTAssertFalse(DebugUsage(defaults: defaults).report(days: 90)?.hasData ?? true)
    }

    func testTimeWindowsAndClear() async throws {
        let suite = "CopyFrost-DebugUsageTests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let usage = DebugUsage(defaults: defaults)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let today = calendar.startOfDay(for: Date())
        usage.setEnabled(true)
        for daysAgo in [91, 90, 89, 8, 6, 0] {
            usage.countCopy(.file, now: today.addingTimeInterval(-Double(daysAgo) * 86_400), calendar: calendar)
        }
        let reloaded = DebugUsage(defaults: defaults)
        XCTAssertEqual(reloaded.report(days: 1, now: today, calendar: calendar)?.copies["file"], 1)
        XCTAssertEqual(reloaded.report(days: 7, now: today, calendar: calendar)?.copies["file"], 2)
        XCTAssertEqual(reloaded.report(days: 30, now: today, calendar: calendar)?.copies["file"], 3)
        XCTAssertEqual(reloaded.report(days: 90, now: today, calendar: calendar)?.copies["file"], 4)
        reloaded.clear()
        XCTAssertTrue(reloaded.enabled)
        XCTAssertFalse(reloaded.report(days: 7)?.hasData ?? true)
    }
}
#endif
