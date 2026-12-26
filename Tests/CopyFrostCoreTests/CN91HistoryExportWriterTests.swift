// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import os
@testable import CopyFrostCore

final class CN91HistoryExportWriterTests: ClipStoreTestCase {
    private struct Fixture: Sendable {
        let original: URL
        let destination: URL
        let reference: FileReference
        let prior = Data([0x19, 0x20])
        let bytes = Data(repeating: 0x31, count: 2 * 1_048_576 + 17)
        static let modified = Date(timeIntervalSince1970: 1_700_000_000)

        init(in folder: URL) throws {
            original = folder.appendingPathComponent("Synthetic.zip")
            destination = folder.appendingPathComponent("Saved.zip")
            try bytes.write(to: original)
            try prior.write(to: destination)
            try FileManager.default.setAttributes([.modificationDate: Self.modified], ofItemAtPath: original.path)
            reference = try FileResolver().capture(original)
        }

        func editInPlace(_ replacement: Data) {
            do {
                let handle = try FileHandle(forWritingTo: original)
                try handle.write(contentsOf: replacement)
                try handle.close()
                try FileManager.default.setAttributes([.modificationDate: Self.modified], ofItemAtPath: original.path)
                XCTAssertEqual(FileResolver().availability(of: reference), .available)
            } catch {
                XCTFail("Could not edit the synthetic original")
            }
        }
    }

    private func export(
        _ fixture: Fixture, proxy: Bool,
        current: @escaping @Sendable () -> Bool = { true },
        collision: @escaping @MainActor @Sendable () -> HistoryExportCollision = { .replace },
        commit: @escaping @MainActor @Sendable (URL) -> Bool = { _ in true },
        progress: @escaping @MainActor @Sendable (Double) -> Void = { _ in }
    ) async throws {
        let reference = fixture.reference
        let bytes = try reference.encoded()
        let uti = proxy ? PasteboardUTI.fileReference : PasteboardUTI.originalFile
        let item = ClipItem(
            contentRefs: [ContentRef(uti: uti, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: reference.primaryType, byteSize: bytes.count,
            contentHash: proxy ? reference.fingerprint(using: crypto) : reference.originalFingerprint(using: crypto),
            encryption: EncryptionMetadata(keyID: crypto.keyID)
        )
        try await store.insert(item)
        let row = try await query.deliveryRow(for: item.id)
        let access = HistoryExportAccess(
            ifCurrent: current, isCurrent: { _, _ in true },
            authorizeReveal: { _, _ in XCTFail("Unexpected reveal"); return false },
            isRevealed: { _, _ in false }, willCommit: commit
        )
        let source = try await HistoryExportSource.prepare(row: XCTUnwrap(row), query: query, access: access)
        try await HistoryExportWriter.write(
            source, format: source.preferredFormat(.matchContent), to: fixture.destination,
            collision: collision, confirmUnprotected: { XCTFail("Unexpected confirmation"); return false },
            progress: progress
        )
    }

    func testReplacementCannotAdoptEditsMadeDuringDestinationConfirmation() async throws {
        for proxy in [false, true] {
            let fixture = try Fixture(in: makeSyntheticDirectory())
            let edited = Data(repeating: 0x5B, count: fixture.bytes.count)
            let confirmed = OSAllocatedUnfairLock(initialState: false)
            do {
                try await export(fixture, proxy: proxy, collision: {
                    fixture.editInPlace(edited)
                    confirmed.withLock { $0 = true }
                    return .replace
                })
                XCTFail("The confirmed destination cannot accept a newer source")
            } catch HistoryExportError.originalUnavailable {}
            XCTAssertTrue(confirmed.withLock { $0 })
            XCTAssertTrue(try Data(contentsOf: fixture.destination) == fixture.prior)
            XCTAssertTrue(try Data(contentsOf: fixture.original) == edited)
        }
    }

    func testSameLengthEditBetweenBlocksWithRestoredTimestampRejectsMixedCopy() async throws {
        for proxy in [false, true] {
            let fixture = try Fixture(in: makeSyntheticDirectory())
            let edited = Data(repeating: 0x42, count: fixture.bytes.count)
            let didEdit = OSAllocatedUnfairLock(initialState: false)
            do {
                try await export(fixture, proxy: proxy, progress: { fraction in
                    guard fraction > 0, fraction < 1, !didEdit.withLock({ $0 }) else { return }
                    // Change both an already staged block and the unread tail on the same inode.
                    fixture.editInPlace(edited)
                    didEdit.withLock { $0 = true }
                })
                XCTFail("The writer accepted a mixed copy")
            } catch HistoryExportError.originalUnavailable {}
            XCTAssertTrue(didEdit.withLock { $0 })
            XCTAssertTrue(try Data(contentsOf: fixture.original) == edited)
            XCTAssertTrue(try Data(contentsOf: fixture.destination) == fixture.prior)
        }
    }

    func testSameLengthEditAtCommitPreservesBothFiles() async throws {
        let fixture = try Fixture(in: makeSyntheticDirectory())
        var changed = fixture.bytes
        changed[1_048_577] ^= 1
        let edited = changed
        do {
            try await export(fixture, proxy: false, commit: { _ in
                fixture.editInPlace(edited)
                return true
            })
            XCTFail("The source changed after staging")
        } catch HistoryExportError.originalUnavailable {}
        XCTAssertTrue(try Data(contentsOf: fixture.original) == edited)
        XCTAssertTrue(try Data(contentsOf: fixture.destination) == fixture.prior)
    }

    func testRevocationAtFinalProgressPreventsCommit() async throws {
        let fixture = try Fixture(in: makeSyntheticDirectory())
        let valid = OSAllocatedUnfairLock(initialState: true)
        do {
            try await export(fixture, proxy: true, current: { valid.withLock { $0 } }, commit: { _ in
                XCTFail("Revoked export reached the destination check")
                return false
            }, progress: { fraction in
                if fraction == 1 { valid.withLock { $0 = false } }
            })
            XCTFail("The writer ignored cancellation")
        } catch HistoryExportError.cancelled {}
        XCTAssertFalse(valid.withLock { $0 })
        XCTAssertTrue(try Data(contentsOf: fixture.original) == fixture.bytes)
        XCTAssertTrue(try Data(contentsOf: fixture.destination) == fixture.prior)
    }

    func testStableMultiBlockOriginalAndProxyReplaceExactly() async throws {
        for proxy in [false, true] {
            let fixture = try Fixture(in: makeSyntheticDirectory())
            try await export(fixture, proxy: proxy)
            XCTAssertTrue(try Data(contentsOf: fixture.destination) == fixture.bytes)
            XCTAssertTrue(try Data(contentsOf: fixture.original) == fixture.bytes)
        }
    }
}
