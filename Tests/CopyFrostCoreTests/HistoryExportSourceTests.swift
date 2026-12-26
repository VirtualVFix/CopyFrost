// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class HistoryExportSourceTests: ClipStoreTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testMixedRecordHasSeparateImageAndCaptionUntilExpiry() async throws {
        let image = Data([0x89, 0x50, 0x4e, 0x47])
        let caption = Data("Synthetic caption\n".utf8)
        let item = ClipItem(
            contentRefs: [
                ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(caption), byteSize: caption.count),
                ContentRef(uti: PasteboardUTI.png, storage: .inline(image), byteSize: image.count)
            ],
            primaryType: .image, capturedAt: now, expiresAt: now.addingTimeInterval(30),
            byteSize: image.count + caption.count, contentHash: Self.randomHash(),
            encryption: EncryptionMetadata(keyID: crypto.keyID)
        )
        try await store.insert(item)
        let attached = try await store.attachOCRText(itemID: item.id, text: "Synthetic derivative", now: now)
        XCTAssertTrue(attached)
        let row = try await query.deliveryRow(for: item.id, now: now)
        let revision = try XCTUnwrap(row?.revision)
        let media = try await query.mediaPreview(for: item.id, revision: revision, now: now)
        guard case .inline(let uti, let bytes) = media else { return XCTFail("Missing inline image") }
        XCTAssertEqual(uti, PasteboardUTI.png)
        XCTAssertTrue(bytes == image)
        let text = try await query.attachedText(for: item.id, revision: revision, now: now)
        XCTAssertTrue(text.map { Data($0.utf8) } == caption)

        let later = now.addingTimeInterval(31)
        let expiredMedia = try await query.mediaPreview(for: item.id, revision: revision, now: later)
        let expiredText = try await query.attachedText(for: item.id, revision: revision, now: later)
        XCTAssertTrue(expiredMedia == nil && expiredText == nil)
    }

    func testProtectingTextInvalidatesTheOriginalSelectionAndMasksTheNewRevision() async throws {
        let id = try await insertTextItem("Synthetic text", capturedAt: now)
        let row = try await query.deliveryRow(for: id, now: now)
        let revision = try XCTUnwrap(row?.revision)
        let before = try await query.fullPreview(for: id, revision: revision, now: now)
        guard case .text = before?.body else { return XCTFail("Expected readable text") }
        let changed = try await store.reclassifyAsCredential(id: id, now: now, revision: revision)
        XCTAssertTrue(changed)
        let stale = try await query.fullPreview(for: id, revision: revision, now: now)
        XCTAssertTrue(stale == nil)
        let current = try await query.deliveryRow(for: id, now: now)
        let replacement = try XCTUnwrap(current?.revision)
        XCTAssertNotEqual(revision, replacement)
        XCTAssertTrue(current?.isProtected == true)
        let protected = try await query.fullPreview(for: id, revision: replacement, now: now)
        XCTAssertTrue(protected?.body == .masked)
    }

    func testProxyRejectsSameNameReplacementEvenWithAnOpenLease() async throws {
        let url = try makeSyntheticDirectory().appendingPathComponent("Synthetic.zip")
        let bytes = Data([1, 2, 3, 4])
        try bytes.write(to: url)
        let resolver = FileResolver()
        let reference = try resolver.capture(url)
        let encoded = try reference.encoded()
        let item = ClipItem(
            contentRefs: [ContentRef(uti: PasteboardUTI.fileReference, storage: .inline(encoded), byteSize: encoded.count)],
            primaryType: reference.primaryType, byteSize: encoded.count, contentHash: reference.fingerprint(using: crypto),
            encryption: EncryptionMetadata(keyID: crypto.keyID)
        )
        try await store.insert(item)
        let row = try await query.deliveryRow(for: item.id)
        let revision = try XCTUnwrap(row?.revision)
        let media = try await query.mediaPreview(for: item.id, revision: revision)
        guard case .proxy(let original) = media else { return XCTFail("Missing verified proxy") }
        let lease = try resolver.openPreview(original)
        defer { lease.close() }
        XCTAssertTrue(try lease.withVerifiedURL { try Data(contentsOf: $0) == bytes })

        try bytes.write(to: url, options: .atomic)
        XCTAssertTrue((try? lease.verifiedURL()) == nil)
        XCTAssertTrue((try? resolver.relink(original, to: url)) == nil)
        let stale = try await query.mediaPreview(for: item.id, revision: revision)
        XCTAssertTrue(stale == nil)
        let retained = try await query.deliveryRow(for: item.id)
        XCTAssertEqual(retained?.revision, revision)
    }
}
