// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
import CryptoKit
@testable import CopyFrostCore

final class HistoryOpeningTests: XCTestCase {
    func testMissingHistoryAllowsFreshCreationButExistingRowsRequireAKey() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        XCTAssertFalse(try HistoryOpening.requiresExistingKey(at: path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: path.path))
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: path.path, crypto: crypto)
        XCTAssertFalse(try HistoryOpening.requiresExistingKey(at: path))
        try store.dbQueue.write { db in
            try db.execute(sql: """
                INSERT INTO items (id, captured_at, last_seen_at, primary_type, source_device,
                                   pinned, redacted, byte_size, content_hash, labels_json, key_id, cloud_state)
                VALUES (?, 0, 0, 'text', 'thisMac', 0, 0, 1, ?, '[]', ?, 'local')
                """, arguments: [UUID().uuidString, Data([1]), crypto.keyID.uuidString])
        }
        XCTAssertTrue(try HistoryOpening.requiresExistingKey(at: path))
    }

    func testUnreadableStoreCannotBeMistakenForEmptyHistory() throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        let fixture = Data("invalid sqlite fixture".utf8)
        try fixture.write(to: path)
        XCTAssertThrowsError(try HistoryOpening.requiresExistingKey(at: path))
        XCTAssertEqual(try Data(contentsOf: path), fixture)
    }

    func testTheCheckWaitsForALockedHistory() throws {
        let path = try scratchFolder().appendingPathComponent("history.sqlite")
        let store = try ClipStore(databasePath: path.path, crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()))
        try store.dbQueue.write { try insertItems(1, in: $0) }
        try holdLock(on: path.path, .exclusive)

        var required: Bool?
        XCTAssertNoThrow(required = try HistoryOpening.requiresExistingKey(at: path))
        XCTAssertEqual(required, true)
    }

    private func scratchFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }

    private func insertItems(_ count: Int, in db: Database) throws {
        for _ in 0..<count {
            let id = UUID().uuidString
            try db.execute(sql: """
                INSERT INTO items (id, captured_at, last_seen_at, primary_type, source_device,
                                   pinned, redacted, byte_size, content_hash, labels_json, key_id, cloud_state)
                VALUES (?, 0, 0, 'text', 'thisMac', 0, 0, 1, ?, '[]', ?, 'local')
                """, arguments: [id, Data(id.utf8), UUID().uuidString])
        }
    }

    /// The files a crash in the middle of a write leaves: some pages are already new, and only the
    /// journal still holds the old ones. `before` is the file as it was before that write.
    private func interruptedWrite() throws -> (history: URL, journal: URL, before: Data) {
        let folder = try scratchFolder()
        let live = folder.appendingPathComponent("live.sqlite")
        let store = try ClipStore(databasePath: live.path, crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()))
        try store.dbQueue.write { try insertItems(40, in: $0) }
        try store.dbQueue.close()
        let before = try Data(contentsOf: live)

        let history = folder.appendingPathComponent("crashed.sqlite")
        let journal = URL(fileURLWithPath: history.path + "-journal")
        let writer = try DatabaseQueue(path: live.path)
        try writer.writeWithoutTransaction { db in
            // Makes SQLite move changed pages into the file before the commit. The system library
            // otherwise keeps up to 20,000 of them in memory.
            try db.execute(sql: "PRAGMA cache_size = 1")
            try db.execute(sql: "PRAGMA cache_spill = 1")
            try db.beginTransaction(.immediate)
            try db.execute(sql: "DELETE FROM items")
            try db.execute(sql: "CREATE TABLE filler (data BLOB)")
            for _ in 0..<100 { try db.execute(sql: "INSERT INTO filler VALUES (randomblob(4000))") }
            try FileManager.default.copyItem(at: live, to: history)
            try FileManager.default.copyItem(at: URL(fileURLWithPath: live.path + "-journal"), to: journal)
            try db.rollback()
        }
        XCTAssertNotEqual(try Data(contentsOf: history), before, "the interrupted write reached the file")
        return (history, journal, before)
    }

    private func assertReadOnlyOpenNeedsARollback(_ url: URL, line: UInt = #line) {
        var config = Configuration()
        config.readonly = true
        XCTAssertThrowsError(try DatabaseQueue(path: url.path, configuration: config).read { try $0.tableExists("items") },
                             line: line) { error in
            XCTAssertEqual((error as? DatabaseError)?.extendedResultCode, .SQLITE_READONLY_ROLLBACK, line: line)
        }
    }

    func testAnInterruptedWriteIsRolledBackAndHistoryStillNeedsItsKey() throws {
        let (history, journal, before) = try interruptedWrite()
        assertReadOnlyOpenNeedsARollback(history)

        XCTAssertTrue(try HistoryOpening.requiresExistingKey(at: history))
        XCTAssertEqual(try Data(contentsOf: history), before, "History is what it was before the interrupted write")
        XCTAssertFalse(FileManager.default.fileExists(atPath: journal.path))
    }

    func testAFailedRollbackIsNotAnEmptyHistoryAndCanBeRetried() throws {
        let (history, journal, before) = try interruptedWrite()
        let files = FileManager.default
        try files.setAttributes([.posixPermissions: 0o444], ofItemAtPath: history.path)
        for _ in 0..<2 {
            XCTAssertThrowsError(try HistoryOpening.requiresExistingKey(at: history)) { error in
                XCTAssertTrue(error is DatabaseError)
            }
            XCTAssertTrue(files.fileExists(atPath: journal.path), "a later attempt still needs the journal")
        }
        try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: history.path)
        XCTAssertTrue(try HistoryOpening.requiresExistingKey(at: history))
        XCTAssertEqual(try Data(contentsOf: history), before)
    }

    func testRecordsThatExistOnlyInAWriteAheadLogAreFound() throws {
        let folder = try scratchFolder()
        let live = folder.appendingPathComponent("live.sqlite")
        let store = try ClipStore(databasePath: live.path, crypto: CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID()))
        let crashed = folder.appendingPathComponent("crashed.sqlite")
        let withoutLog = folder.appendingPathComponent("without-log.sqlite")
        try store.dbQueue.writeWithoutTransaction { db in
            XCTAssertEqual(try String.fetchOne(db, sql: "PRAGMA journal_mode = WAL"), "wal")
            try db.execute(sql: "PRAGMA wal_autocheckpoint = 0")
            try insertItems(1, in: db)
            for copy in [crashed, withoutLog] { try FileManager.default.copyItem(at: live, to: copy) }
            try FileManager.default.copyItem(atPath: live.path + "-wal", toPath: crashed.path + "-wal")
        }
        XCTAssertTrue(try HistoryOpening.requiresExistingKey(at: crashed))
        XCTAssertThrowsError(try HistoryOpening.requiresExistingKey(at: withoutLog), "a lost log is not an empty history")
        let records = try DatabaseQueue(path: withoutLog.path).read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM items") }
        XCTAssertEqual(records, 0, "positive control: the record is only in the log")
    }

    func testNoCreationWhenHistoryExistsAndKeyIsAbsent() {
        for hasHardware in [false, true] {
            let client = FakeKeychainItemClient()
            let store = MasterKeyStoreFactory.make(client: client, probe: { hasHardware },
                                                   wrap: FakeKeyWrap(), requiresExistingKey: true)
            XCTAssertThrowsError(try store.loadOrCreateReporting()) { error in
                XCTAssertTrue(error is HistoryOpening.Failure)
            }
            XCTAssertTrue(client.ops(.add).isEmpty)
            XCTAssertTrue(client.ops(.delete).isEmpty)
        }
    }

    func testSteadyStateLeavesAnUnrelatedLegacyRecordUntouched() throws {
        let client = FakeKeychainItemClient()
        let coord = MasterKeyStoreFactory.rawCoordinates
        let live = KeyItemRecord(value: MasterKeyFixture.keyBytes, generic: MasterKeyFixture.keyIDGeneric)
        let different = KeyItemRecord(value: MasterKeyFixture.winnerKeyBytes, generic: MasterKeyFixture.winnerKeyIDGeneric)
        client.seed(live, coord, domain: .dataProtection)
        client.seed(different, coord, domain: .legacyFile)
        let engine = KeychainItemEngine(client: client, coordinates: coord)
        XCTAssertEqual(try engine.resolve()?.keyID, MasterKeyFixture.keyID)
        XCTAssertTrue(client.peek(coord, domain: .legacyFile) == different)
        XCTAssertTrue(client.ops(.delete).isEmpty)
    }

    func testWrappedKeyDoesNotDeleteUnrelatedSoftwareKey() throws {
        let client = FakeKeychainItemClient()
        let raw = MasterKeyStoreFactory.rawCoordinates
        let other = KeyItemRecord(value: MasterKeyFixture.winnerKeyBytes, generic: MasterKeyFixture.winnerKeyIDGeneric)
        client.seed(try MasterKeyFixture.wrappedRecord(), MasterKeyStoreFactory.wrappedCoordinates, domain: .dataProtection)
        client.seed(other, raw, domain: .legacyFile)
        let store = MasterKeyStoreFactory.make(client: client, probe: { true }, wrap: FakeKeyWrap(),
                                               requiresExistingKey: true)
        XCTAssertEqual(try store.loadOrCreateReporting().keyID, MasterKeyFixture.keyID)
        XCTAssertTrue(client.peek(raw, domain: .legacyFile) == other)
    }
    func testWrappedMigrationRequiresReadBackBeforeRawCleanup() {
        for missing in [true, false] {
            let client = FakeKeychainItemClient()
            let raw = MasterKeyStoreFactory.rawCoordinates
            let wrapped = MasterKeyStoreFactory.wrappedCoordinates
            let prior = KeyItemRecord(value: MasterKeyFixture.keyBytes, generic: MasterKeyFixture.keyIDGeneric)
            client.seed(prior, raw, domain: .legacyFile)
            let divergent = KeyItemRecord(value: MasterKeyFixture.winnerKeyBytes,
                                          generic: MasterKeyFixture.winnerKeyIDGeneric)
            client.scriptFetchReturns(missing ? nil : divergent, wrapped, domain: .dataProtection)
            let store = MasterKeyStoreFactory.make(client: client, probe: { true },
                                                   wrap: FakeKeyWrap(), requiresExistingKey: true)
            XCTAssertThrowsError(try store.loadOrCreateReporting())
            XCTAssertTrue(client.peek(raw, domain: .legacyFile) == prior)
            XCTAssertFalse(client.ops(.delete).contains { $0.service == raw.service })
        }
    }

}
