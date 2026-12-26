// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG && COPYFROST_TELEMETRY
import CryptoKit
import XCTest
@testable import CopyFrostCore

@MainActor
final class CaptureDebugUsageTests: XCTestCase {
    private func isolatedUsage() throws -> DebugUsage {
        let suite = "CopyFrost-CaptureUsage-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        return DebugUsage(defaults: defaults)
    }

    private func board(_ text: String) -> InMemoryPasteboardSnapshot {
        InMemoryPasteboardSnapshot(changeCount: 1, payload: [PasteboardUTI.utf8PlainText: Data(text.utf8)])
    }

    func testCountsOneEligibleInsertAndBumpButRejectsManuallyProtectedTwin() async throws {
        let usage = try isolatedUsage()
        let box = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: box)
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: box)
        let coordinator = CaptureCoordinator(settings: .default, store: store, classifier: Classifier(), crypto: box)
        await coordinator.setDebugUsage(usage)
        let snapshot = board("ordinary sample")
        await coordinator.handle(snapshot: snapshot, sourceBundleID: nil, sourceAppName: nil)
        XCTAssertNil(usage.report(days: 1))
        usage.setEnabled(true)
        let ordinary = board("plain note")
        for _ in 0..<2 {
            await coordinator.handle(snapshot: ordinary, sourceBundleID: nil, sourceAppName: nil)
        }
        XCTAssertEqual(usage.report(days: 1)?.copies["text"], 2)
        let rows = try await query.recent()
        XCTAssertEqual(rows.count, 2)
        let row = try XCTUnwrap(rows.first { $0.preview == "plain note" })
        let changed = try await store.reclassifyAsCredential(id: row.id, revision: row.revision)
        XCTAssertTrue(changed)
        await coordinator.handle(snapshot: ordinary, sourceBundleID: nil, sourceAppName: nil)
        let live = try await query.deliveryRow(for: row.id)
        XCTAssertTrue(live?.isProtected == true)
        XCTAssertEqual(usage.report(days: 1)?.copies.values.reduce(0, +), 2)
        usage.setLocked(true)
        await coordinator.handle(snapshot: snapshot, sourceBundleID: nil, sourceAppName: nil)
        usage.setLocked(false)
        XCTAssertEqual(usage.report(days: 1)?.copies.values.reduce(0, +), 2)
    }

    func testNoCountsForRedactedLinksPIIOrCredentialCapturesAndRecopies() async throws {
        let usage = try isolatedUsage()
        usage.setEnabled(true)
        let box = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: box)
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: box)
        let coordinator = CaptureCoordinator(settings: .default, store: store, classifier: Classifier(), crypto: box)
        await coordinator.setDebugUsage(usage)
        for text in ["https://example.org/guides/Local-Notes-2026", "sample@example.invalid",
                     "ghp_" + String(repeating: "A", count: 40)] {
            let input = board(text)
            for _ in 0..<2 {
                await coordinator.handle(snapshot: input, sourceBundleID: nil, sourceAppName: nil)
            }
        }
        let rows = try await query.recent()
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows.filter(\.isProtected).count, 2)
        XCTAssertTrue(rows.contains { $0.primaryType == .personalInfo })
        XCTAssertFalse(try XCTUnwrap(usage.report(days: 1)).hasData)
    }

    func testConsentOrLockCycleInvalidatesAnOutstandingCount() throws {
        let usage = try isolatedUsage()
        usage.setEnabled(true)
        let beforeLock = try XCTUnwrap(DebugUsageTicket(usage))
        usage.setLocked(true)
        usage.setLocked(false)
        beforeLock.countCopy(.text)
        XCTAssertFalse(try XCTUnwrap(usage.report(days: 1)).hasData)
        let beforeDisable = try XCTUnwrap(DebugUsageTicket(usage))
        usage.setEnabled(false)
        usage.setEnabled(true)
        beforeDisable.countCopy(.text)
        XCTAssertFalse(try XCTUnwrap(usage.report(days: 1)).hasData)
        DebugUsageTicket(usage)?.countCopy(.text)
        XCTAssertEqual(usage.report(days: 1)?.copies["text"], 1)
    }
}
#endif
