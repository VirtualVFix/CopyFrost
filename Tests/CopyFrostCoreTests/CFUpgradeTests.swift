// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CryptoKit
import Foundation
import GRDB
import XCTest
import CopyFrostCore

final class CFUpgradeTests: XCTestCase {
    private struct LegacyItem: Sendable {
        let id = UUID()
        let bytes: Data
        let pinned: Bool
    }

    // Seed the old schema and payload binding independently of the current ClipStore writer.
    private static func seedV1(_ items: [LegacyItem], at url: URL, crypto: CryptoBox) throws {
        let queue = try DatabaseQueue(path: url.path)
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.execute(sql: """
                CREATE TABLE items (
                    id TEXT PRIMARY KEY, captured_at DOUBLE NOT NULL, last_seen_at DOUBLE NOT NULL,
                    expires_at DOUBLE, primary_type TEXT NOT NULL, source_bundle_id TEXT, source_app_name TEXT,
                    source_device TEXT NOT NULL, pinned BOOLEAN NOT NULL DEFAULT 0, redacted BOOLEAN NOT NULL DEFAULT 0,
                    byte_size INTEGER NOT NULL, content_hash BLOB NOT NULL UNIQUE, labels_json TEXT NOT NULL,
                    key_id TEXT NOT NULL, cloud_state TEXT NOT NULL
                );
                CREATE TABLE payloads (
                    item_id TEXT NOT NULL REFERENCES items(id) ON DELETE CASCADE,
                    uti TEXT NOT NULL, byte_size INTEGER NOT NULL, ciphertext BLOB, blob_path TEXT, nonce BLOB, tag BLOB,
                    CHECK ((ciphertext IS NOT NULL AND nonce IS NOT NULL AND tag IS NOT NULL) OR blob_path IS NOT NULL),
                    PRIMARY KEY (item_id, uti)
                );
                CREATE INDEX items_captured_at_idx ON items(captured_at);
                CREATE INDEX items_pinned_idx ON items(pinned);
                """)
            let uti = "public.utf8-plain-text"
            for item in items {
                let id = item.id.uuidString
                let sealed = try crypto.seal(item.bytes, aad: Data((id + uti).utf8))
                let deadline: Double? = item.pinned ? 2 : nil
                try db.execute(sql: """
                    INSERT INTO items (id, captured_at, last_seen_at, expires_at, primary_type, source_device,
                                       pinned, byte_size, content_hash, labels_json, key_id, cloud_state)
                    VALUES (?, 1, 1, ?, 'text', 'thisMac', ?, ?, ?, '[]', ?, 'local')
                    """, arguments: [id, deadline, item.pinned, item.bytes.count,
                                     crypto.mac(item.bytes), crypto.keyID.uuidString])
                try db.execute(sql: """
                    INSERT INTO payloads (item_id, uti, byte_size, ciphertext, nonce, tag) VALUES (?, ?, ?, ?, ?, ?)
                    """, arguments: [id, uti, item.bytes.count, sealed.ciphertext, sealed.nonce, sealed.tag])
            }
        }
        try migrator.migrate(queue)
    }

    @MainActor
    func testCopyFrostUpgradeKeepsSettingsAndEncryptedHistoryIncludingPinPastDeadline() async throws {
        let suite = "test.copyfrost.upgrade.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let legacy = #"""
            {"setupState":"skipped","maxItems":75,"captureAnimationEnabled":false,
             "captureAnimationCategories":["link"],"requireTouchIDOnOpen":true,"iconAppearance":"dark"}
            """#
        defaults.set(Data(legacy.utf8), forKey: "ai.copyfrost.settings.v1")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        let directory = root.appendingPathComponent("CopyFrost", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = directory.appendingPathComponent("clipboard.sqlite")
        let items = [
            LegacyItem(bytes: Data("Synthetic pinned note".utf8), pinned: true),
            LegacyItem(bytes: Data("Synthetic ordinary note".utf8), pinned: false)
        ]
        let key = SymmetricKey(size: .bits256)
        let keyID = UUID()
        try Self.seedV1(items, at: url, crypto: CryptoBox(key: key, keyID: keyID))

        let preferences = SettingsStore(defaults: defaults)
        XCTAssertTrue(preferences.hasSavedSettings)
        let loaded = preferences.loadReporting()
        XCTAssertTrue(loaded.report.isEmpty)
        XCTAssertEqual(loaded.settings.menuIconPreset, .fox)
        XCTAssertEqual(loaded.settings.setupState, .skipped)
        XCTAssertEqual(loaded.settings.maxItems, 75)
        XCTAssertFalse(loaded.settings.captureAnimationEnabled)
        XCTAssertEqual(loaded.settings.captureAnimationCategories, [.link])
        XCTAssertTrue(loaded.settings.requireTouchIDOnOpen)
        XCTAssertEqual(loaded.settings.iconAppearance, .dark)

        var edited = loaded.settings
        edited.menuIconPreset = .paws
        for firstOpen in [true, false] {
            XCTAssertTrue(try HistoryOpening.requiresExistingKey(at: url))
            let crypto = CryptoBox(key: key, keyID: keyID)
            let store = try ClipStore(databasePath: url.path, crypto: crypto)
            if firstOpen {
                XCTAssertTrue(store.appliedMigrationsThisLaunch.contains("v9"))
                preferences.save(edited)
            } else {
                XCTAssertTrue(store.appliedMigrationsThisLaunch.isEmpty)
                XCTAssertTrue(SettingsStore(defaults: defaults).load() == edited)
            }
            let history = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
            let now = Date(timeIntervalSince1970: 10)
            let rows = try await history.recent(includePreviews: false, now: now)
            XCTAssertEqual(rows.map(\.id), items.map(\.id))
            XCTAssertEqual(rows.map(\.pinned), [true, false])
            XCTAssertEqual(rows.first?.expiresAt, Date(timeIntervalSince1970: 2))
            XCTAssertEqual(rows.first?.quickNumber, 1)
            for item in items {
                let request = try await history.pasteRequest(for: item.id, now: now)
                XCTAssertTrue(request?.formats.first?.data == item.bytes)
            }
        }
    }
}
