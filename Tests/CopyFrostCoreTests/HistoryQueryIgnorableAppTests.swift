// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
@testable import CopyFrostCore

/// A protected row says that it has an app to ignore. Which one is read only for a confirmed answer.
final class HistoryQueryIgnorableAppTests: ClipStoreTestCase {
    private let now = Date(timeIntervalSince1970: 1_750_000_000)
    private let app = "com.example.vault"

    private func secret(app: String?, expiresAt: Date? = nil) async throws -> UUID {
        try await insertTextItem("synthetic \(UUID())", primaryType: .credential, sourceBundleID: app,
                                 sourceAppName: app.map { _ in "Example Vault" }, capturedAt: now, expiresAt: expiresAt)
    }

    private func revision(_ id: UUID) async throws -> UUID {
        let row = try await query.deliveryRow(for: id, now: now)
        return try XCTUnwrap(row?.revision)
    }

    func testProtectedRowSaysOnlyThatItHasAnAppToIgnore() async throws {
        let known = try await secret(app: app)
        let unknown = try await secret(app: nil)
        let watched = try await secret(app: ScreenshotWatcher.placeholderBundleID)
        for needle in ["", "example"] {
            let rows = try await query.panelPage(needle: needle, now: now).rows
            XCTAssertTrue(rows.contains { $0.id == known }, needle)
            for row in rows {
                XCTAssertTrue(row.isProtected)
                XCTAssertNil(row.sourceBundleID)
                XCTAssertNil(row.sourceAppName)
                XCTAssertNil(row.ignorableBundleID)
                XCTAssertEqual(row.hasIgnorableApp, row.id == known, needle)
            }
        }
        let all = try await query.panelPage(now: now).rows
        XCTAssertEqual(Set(all.map(\.id)), [known, unknown, watched])
    }

    func testCoveredReadsDoNotSayThatThereIsAnApp() async throws {
        let id = try await secret(app: app)
        let masked = try await query.panelPage(includePreviews: false, now: now).rows
        XCTAssertEqual(masked.map(\.hasIgnorableApp), [false])
        let metadata = try await query.deliveryRow(for: id, now: now)
        XCTAssertEqual(metadata?.hasIgnorableApp, false)
    }

    func testTheAppIsReadOnlyForTheLiveUnchangedRecord() async throws {
        let id = try await secret(app: app, expiresAt: now.addingTimeInterval(60))
        let current = try await revision(id)
        let live = try await query.ignorableBundleID(for: id, revision: current, now: now)
        XCTAssertEqual(live, app)
        let changed = try await query.ignorableBundleID(for: id, revision: UUID(), now: now)
        XCTAssertNil(changed)
        let expired = try await query.ignorableBundleID(for: id, revision: current, now: now.addingTimeInterval(61))
        XCTAssertNil(expired)
    }

    func testTheWatcherIsNeverAnAppToIgnore() async throws {
        let id = try await secret(app: ScreenshotWatcher.placeholderBundleID)
        let found = try await query.ignorableBundleID(for: id, revision: try await revision(id), now: now)
        XCTAssertNil(found)
    }

    func testADamagedRecordNamesNoApp() async throws {
        let id = try await secret(app: app)
        let current = try await revision(id)
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE items SET source_bundle_id = 'com.example.other' WHERE id = ?",
                           arguments: [id.uuidString])
        }
        do {
            _ = try await query.ignorableBundleID(for: id, revision: current, now: now)
            XCTFail("a changed identifier must not be ignored")
        } catch StoredPolicy.Failure.invalidMetadata {}
    }
}
