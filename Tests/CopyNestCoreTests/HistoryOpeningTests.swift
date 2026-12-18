// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
import CryptoKit
@testable import CopyNestCore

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
