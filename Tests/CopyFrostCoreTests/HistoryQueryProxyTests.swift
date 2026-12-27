// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
@testable import CopyFrostCore

final class HistoryQueryProxyTests: ClipStoreTestCase {
    private func proxy(_ file: URL, pinned: Bool = false) throws -> ClipItem {
        let reference = try FileResolver().capture(file)
        let bytes = try reference.encoded()
        return ClipItem(contentRefs: [
            ContentRef(uti: PasteboardUTI.fileReference, storage: .inline(bytes), byteSize: bytes.count)
        ], primaryType: reference.primaryType, pinned: pinned, byteSize: bytes.count,
           contentHash: reference.fingerprint(using: crypto), encryption: EncryptionMetadata(keyID: crypto.keyID),
           fileName: file.lastPathComponent)
    }

    private func fixture(_ ext: String = "txt") throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "." + ext)
        try Data("fixture".utf8).write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    /// A proxy and a Finder reference, each with the columns a row could show by mistake.
    private func fileRows() async throws -> [ClipItem] {
        var items = [try proxy(try fixture()), try ordinaryFile(try fixture())]
        for index in items.indices {
            items[index].sourceAppName = "Finder"
            items[index].sourceBundleID = "com.apple.finder"
            items[index].charCount = 40
            items[index].maskHead = "head"
            items[index].maskTail = "tail"
            try await store.insert(items[index])
        }
        return items
    }

    private func assertNothingShown(_ rows: [HistoryRow], file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(rows.isEmpty, file: file, line: line)
        for row in rows {
            XCTAssertNil(row.sourceAppName, file: file, line: line)
            XCTAssertNil(row.sourceBundleID, file: file, line: line)
            XCTAssertEqual(row.byteSize, 0, file: file, line: line)
            XCTAssertNil(row.charCount, file: file, line: line)
            XCTAssertTrue(row.maskHead == nil && row.maskTail == nil, file: file, line: line)
        }
    }

    func testOpenFileRowsCarryTheAppAndTheOriginalSize() async throws {
        let items = try await fileRows()
        for needle in ["", "finder", "*.txt"] {
            let rows = try await query.panelPage(needle: needle).rows
            XCTAssertEqual(rows.count, items.count, needle)
            for row in rows {
                XCTAssertEqual(row.sourceAppName, "Finder", needle)
                // The fixture holds seven bytes. The stored reference is far larger.
                XCTAssertEqual(row.byteSize, 7, needle)
                // "Never capture from" needs the identifier.
                XCTAssertEqual(row.sourceBundleID, "com.apple.finder", needle)
                XCTAssertNil(row.charCount)
                XCTAssertTrue(row.maskHead == nil && row.maskTail == nil)
            }
        }
    }

    func testCoveredFileRowsCarryNeitherAppNorSize() async throws {
        let items = try await fileRows()
        // Masked and locked surfaces read without previews.
        assertNothingShown(try await query.panelPage(includePreviews: false).rows)
        assertNothingShown(try await query.recent(includePreviews: false))
        for item in items {
            let metadata = try await query.deliveryRow(for: item.id)
            assertNothingShown([try XCTUnwrap(metadata)])
        }
        for item in items {
            let secured = try await store.reclassifyAsCredential(id: item.id)
            XCTAssertTrue(secured)
        }
        assertNothingShown(try await query.panelPage().rows)
        assertNothingShown(try await query.panelPage(needle: "finder").rows)
    }

    func testLegacyAndUnopenableReferencesShowNoSize() async throws {
        let items = try await fileRows()
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE payloads SET ciphertext = x'00' WHERE item_id = ?",
                           arguments: [items[0].id.uuidString])
            try db.execute(sql: "UPDATE payloads SET uti = ? WHERE item_id = ?",
                           arguments: [PasteboardUTI.fileURL, items[1].id.uuidString])
        }
        let rows = try await query.panelPage().rows
        XCTAssertEqual(rows.count, items.count)
        XCTAssertEqual(rows.first { $0.id == items[1].id }?.requiresRecopy, true)
        assertNothingShown(rows)
    }

    func testVisibleFileLabelsAreEphemeralAndProtectedProxyDoesNotCount() async throws {
        let url = try fixture()
        let item = try proxy(url)
        try await store.insert(item)
        let visible = try await query.panelPage(proxiesOnly: true, needle: url.lastPathComponent, contentIDs: [])
        let row = try XCTUnwrap(visible.rows.first)
        XCTAssertEqual(row.id, item.id)
        XCTAssertEqual(row.referenceName, url.lastPathComponent)
        XCTAssertNil(row.fileName)
        XCTAssertTrue(row.preview.isEmpty)
        let hidden = try await query.panelPage(includePreviews: false)
        XCTAssertNil(hidden.rows.first?.referenceName)
        let metadata = try await query.deliveryRow(for: item.id)
        XCTAssertNil(metadata?.referenceName)
        _ = try await store.reclassifyAsCredential(id: item.id)
        let protected = try await query.panelPage()
        XCTAssertTrue(protected.rows.first?.isProtected == true)
        XCTAssertNil(protected.rows.first?.referenceName)
        XCTAssertEqual(protected.proxyCount, 0)
        let filtered = try await query.panelPage(proxiesOnly: true)
        XCTAssertTrue(filtered.rows.isEmpty)
    }

    private func ordinaryFile(_ url: URL) throws -> ClipItem {
        let ref = try FileResolver().capture(url)
        let bytes = try ref.encoded()
        return ClipItem(contentRefs: [
            ContentRef(uti: PasteboardUTI.originalFile, storage: .inline(bytes), byteSize: bytes.count)
        ], primaryType: ref.primaryType, byteSize: bytes.count, contentHash: ref.originalFingerprint(using: crypto),
           encryption: EncryptionMetadata(keyID: crypto.keyID), fileName: url.lastPathComponent)
    }

    func testOrdinaryFileUsesSealedIdentityWithoutProxyOrPublicData() async throws {
        let url = try fixture()
        let item = try ordinaryFile(url)
        let ref = try FileResolver().capture(url)
        XCTAssertNotEqual(item.contentHash, ref.fingerprint(using: crypto))
        try await store.insert(item)
        let page = try await query.panelPage()
        let row = try XCTUnwrap(page.rows.first)
        let version = try XCTUnwrap(row.revision)
        XCTAssertTrue(row.hasFileURL && row.isAvailable && !row.isProxy)
        XCTAssertEqual(page.proxyCount, 0)
        XCTAssertTrue(row.preview.isEmpty && row.fileName == nil && !row.hasPlainText)
        let media = try await query.mediaPreview(for: item.id, revision: version)
        guard case .original(let original) = media else { return XCTFail("Missing ordinary file identity") }
        XCTAssertTrue(original.originalFingerprint(using: crypto) == item.contentHash)
        let request = try await query.pasteRequest(for: item.id, revision: version)
        XCTAssertTrue(request?.fileReference == original && request?.formats.isEmpty == true)
        let detail = try await query.fullPreview(for: item.id, revision: version)
        XCTAssertTrue(detail?.formats.isEmpty == true && detail?.fileName == nil)
        let attached = try await store.attachOCRText(itemID: item.id, text: "ignored")
        XCTAssertFalse(attached)
        let index = try await query.indexableEntry(for: item.id)
        XCTAssertTrue(index == nil)
        let recorded = try await store.dbQueue.read { db in
            try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM items JOIN payloads ON items.id = payloads.item_id WHERE id = ?
                AND file_name IS NULL AND blob_path IS NULL AND ciphertext IS NOT NULL AND uti = ?
                """, arguments: [item.id.uuidString, PasteboardUTI.originalFile])
        }
        XCTAssertEqual(recorded, 1)
        try Data("outside change".utf8).write(to: url, options: .atomic)
        let staleMedia = try await query.mediaPreview(for: item.id, revision: version)
        let staleRequest = try await query.pasteRequest(for: item.id, revision: version)
        let stalePlan = try await store.planProxySave(id: item.id, revision: version, selectedURL: url, ifCurrent: { true })
        XCTAssertTrue(staleMedia == nil && staleRequest == nil && stalePlan == nil)
    }

    func testFileStorageRejectsWrongDomainMixedAndStaleReferencesBeforeBumping() async throws {
        let url = try fixture()
        let item = try ordinaryFile(url)
        try await store.insert(item)
        let before = try await query.deliveryRow(for: item.id)
        var wrongDomain = item
        let original = try XCTUnwrap(item.contentRefs.first)
        wrongDomain.contentRefs = [ContentRef(uti: PasteboardUTI.fileReference, storage: original.storage,
                                              byteSize: original.byteSize)]
        var mixed = item
        mixed.contentRefs.append(ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(Data([65])), byteSize: 1))
        var bare = item
        let bytes = Data(url.absoluteString.utf8)
        bare.contentRefs = [ContentRef(uti: PasteboardUTI.fileURL, storage: .inline(bytes), byteSize: bytes.count)]
        for candidate in [wrongDomain, mixed, bare] {
            do {
                _ = try await store.insertOrBump(candidate, now: Date())
                XCTFail("No invalid file form may refresh a live record")
            } catch StoredPolicy.Failure.invalidMetadata {}
        }
        try Data("outside change".utf8).write(to: url, options: .atomic)
        do {
            _ = try await store.insertOrBump(item, now: Date())
            XCTFail("A superseded original must not be admitted")
        } catch StoredPolicy.Failure.invalidMetadata {}
        let after = try await query.deliveryRow(for: item.id)
        XCTAssertEqual(before?.revision, after?.revision)
    }

    func testOrdinaryRecopyRefreshesMovedIdentityWithoutCreatingAProxy() async throws {
        let url = try fixture()
        let item = try ordinaryFile(url)
        try await store.insert(item)
        let moved = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".txt")
        try FileManager.default.moveItem(at: url, to: moved)
        defer { try? FileManager.default.removeItem(at: moved) }
        let fresh = try ordinaryFile(moved)
        let outcome = try await store.insertOrBump(fresh, now: Date())
        XCTAssertEqual(outcome, .bumped)
        let rows = try await query.recent()
        XCTAssertEqual(rows.map(\.id), [item.id])
        XCTAssertTrue(rows.first?.hasFileURL == true && rows.first?.isProxy == false)
        let request = try await query.pasteRequest(for: item.id)
        let reference = try XCTUnwrap(request?.fileReference)
        let pointsToMoved = try FileResolver().withVerifiedURL(reference) {
            $0.resolvingSymlinksInPath() == moved.resolvingSymlinksInPath()
        }
        XCTAssertTrue(pointsToMoved)
    }

    func testOrdinaryFileConfirmedReplacementRetainsFormAndRejectsWrongIdentity() async throws {
        let url = try fixture("md")
        let item = try ordinaryFile(url)
        try await store.insert(item)
        let before = try await query.deliveryRow(for: item.id)
        let version = try XCTUnwrap(before?.revision)
        let candidate = try await store.planProxySave(id: item.id, revision: version, selectedURL: url, ifCurrent: { true })
        let plan = try XCTUnwrap(candidate)
        let other = try FileResolver().capture(fixture("md"))
        let refused = try await store.commitProxySave(confirming: plan, replacement: other, ifCurrent: { true })
        XCTAssertFalse(refused)
        try Data("confirmed edit".utf8).write(to: url, options: .atomic)
        let saved = try FileResolver().capture(url)
        let changed = try await store.commitProxySave(confirming: plan, replacement: saved, ifCurrent: { true })
        XCTAssertTrue(changed)
        let live = try await query.deliveryRow(for: item.id)
        XCTAssertTrue(live?.hasFileURL == true && live?.isProxy == false)
        let request = try await query.pasteRequest(for: item.id, revision: XCTUnwrap(live?.revision))
        XCTAssertTrue(request?.fileReference == saved)
        let old = try await query.pasteRequest(for: item.id, revision: version)
        XCTAssertTrue(old == nil)
        let denied = try await store.relinkProxy(id: item.id, revision: XCTUnwrap(live?.revision), reference: saved)
        XCTAssertFalse(denied)
        let secured = try await store.reclassifyAsCredential(id: item.id)
        XCTAssertTrue(secured)
        let hidden = try await query.deliveryRow(for: item.id)
        let blocked = try await query.mediaPreview(for: item.id, revision: XCTUnwrap(hidden?.revision))
        XCTAssertTrue(blocked == nil)
        let protected = try await query.pasteRequest(for: item.id, revision: XCTUnwrap(hidden?.revision))
        XCTAssertTrue(protected?.concealed == true && protected?.fileReference == saved)
    }

    func testConfirmedProxySaveRefreshesOnlyTheVerifiedReferenceAndFingerprint() async throws {
        for ext in ["txt", "md", "markdown"] {
            let url = try fixture(ext)
            var item = try proxy(url, pinned: true)
            item.expiresAt = Date(timeIntervalSince1970: 1_750_000_000)
            try await store.insert(item)
            let id = item.id
            let before = try await query.recent()
            let row = try XCTUnwrap(before.first { $0.id == id })
            let version = try XCTUnwrap(row.revision)
            let candidate = try await store.planProxySave(id: id, revision: version, selectedURL: url, ifCurrent: { true })
            let plan = try XCTUnwrap(candidate)
            let unchanged = try FileResolver().capture(url)
            let noChange = try await store.commitProxySave(confirming: plan, replacement: unchanged, ifCurrent: { true })
            XCTAssertTrue(noChange)
            let same = try await query.deliveryRow(for: id)
            XCTAssertEqual(same?.revision, version)

            try Data("updated fixture".utf8).write(to: url, options: .atomic)
            let replacement = try FileResolver().capture(url)
            let ordinaryRelink = try await store.relinkProxy(id: id, revision: version, reference: replacement)
            XCTAssertFalse(ordinaryRelink)
            let committed = try await store.commitProxySave(confirming: plan, replacement: replacement, ifCurrent: { true })
            XCTAssertTrue(committed)
            let after = try await query.recent()
            let saved = try XCTUnwrap(after.first { $0.id == id })
            XCTAssertNotEqual(saved.revision, version)
            XCTAssertEqual(saved.quickNumber, row.quickNumber)
            XCTAssertEqual(saved.expiresAt, item.expiresAt)
            XCTAssertTrue(saved.pinned && saved.preview.isEmpty && saved.fileName == nil)
            let reference = try await query.fileReference(for: id, revision: XCTUnwrap(saved.revision))
            XCTAssertTrue(reference == replacement)
            let expected = replacement.fingerprint(using: crypto)
            let matches = try await store.dbQueue.read { db in
                try Int.fetchOne(db, sql: """
                    SELECT COUNT(*) FROM items JOIN payloads ON id = item_id
                    WHERE id = ? AND content_hash = ? AND canonical_hash IS NULL AND file_name IS NULL
                    AND uti = ? AND blob_path IS NULL AND ciphertext IS NOT NULL
                    """, arguments: [id.uuidString, expected, PasteboardUTI.fileReference])
            }
            XCTAssertEqual(matches, 1)
            let replay = try await store.commitProxySave(confirming: plan, replacement: replacement, ifCurrent: { true })
            XCTAssertFalse(replay)
        }
    }

    func testConfirmedProxySaveRejectsOtherFileWrongTypeRevocationAndChangedRevision() async throws {
        let first = try fixture()
        let other = try fixture()
        let wrongType = try fixture("png")
        let unsupported = try fixture("pdf")
        let item = try proxy(first)
        let pdf = try proxy(unsupported)
        try await store.insert(item)
        try await store.insert(pdf)
        let row = try await query.deliveryRow(for: item.id)
        let version = try XCTUnwrap(row?.revision)
        let wrong = try await store.planProxySave(id: item.id, revision: version, selectedURL: other, ifCurrent: { true })
        XCTAssertTrue(wrong == nil)
        let pdfRow = try await query.deliveryRow(for: pdf.id)
        let unsupportedPlan = try await store.planProxySave(id: pdf.id, revision: XCTUnwrap(pdfRow?.revision),
                                                            selectedURL: unsupported, ifCurrent: { true })
        XCTAssertTrue(unsupportedPlan == nil)
        let candidate = try await store.planProxySave(id: item.id, revision: version, selectedURL: first, ifCurrent: { true })
        let plan = try XCTUnwrap(candidate)
        for url in [other, wrongType] {
            let replacement = try FileResolver().capture(url)
            let accepted = try await store.commitProxySave(confirming: plan, replacement: replacement, ifCurrent: { true })
            XCTAssertFalse(accepted)
        }
        try Data("changed".utf8).write(to: first, options: .atomic)
        let saved = try FileResolver().capture(first)
        do {
            _ = try await store.commitProxySave(confirming: plan, replacement: saved, ifCurrent: Self.validForChecks(2))
            XCTFail("Revoked access must roll back the sealed reference and fingerprint")
        } catch is CancellationError {}
        let afterRollback = try await query.deliveryRow(for: item.id)
        XCTAssertEqual(afterRollback?.revision, version)
        try await store.setPinned(true, id: item.id)
        let stale = try await store.commitProxySave(confirming: plan, replacement: saved, ifCurrent: { true })
        XCTAssertFalse(stale)
        let pinned = try await query.deliveryRow(for: item.id)
        let original = try await query.fileReference(for: item.id, revision: XCTUnwrap(pinned?.revision))
        XCTAssertTrue(original?.fingerprint(using: crypto) == item.contentHash)
    }

    func testConfirmedProxySaveRejectsConcealmentExpiryAndLostSelection() async throws {
        let instant = Date(timeIntervalSince1970: 1_750_000_000)
        let url = try fixture()
        var item = try proxy(url)
        item.expiresAt = instant.addingTimeInterval(30)
        try await store.insert(item)
        let before = try await query.deliveryRow(for: item.id, now: instant)
        let version = try XCTUnwrap(before?.revision)
        let denied = try await store.planProxySave(id: item.id, revision: version, selectedURL: url,
                                                   now: { instant }, ifCurrent: { false })
        XCTAssertTrue(denied == nil)
        let candidate = try await store.planProxySave(id: item.id, revision: version, selectedURL: url,
                                                      now: { instant }, ifCurrent: { true })
        let plan = try XCTUnwrap(candidate)
        try Data("changed".utf8).write(to: url, options: .atomic)
        let saved = try FileResolver().capture(url)
        let expired = try await store.commitProxySave(confirming: plan, replacement: saved,
                                                       now: { instant.addingTimeInterval(31) }, ifCurrent: { true })
        XCTAssertFalse(expired)
        _ = try await store.reclassifyAsCredential(id: item.id, now: instant, revision: version)
        let secured = try await store.commitProxySave(confirming: plan, replacement: saved,
                                                      now: { instant }, ifCurrent: { true })
        XCTAssertFalse(secured)
        let live = try await query.deliveryRow(for: item.id, now: instant)
        XCTAssertEqual(live?.isProtected, true)
    }

    func testConfirmedProxySaveRejectsCollisionAndSupersededSaveResult() async throws {
        let url = try fixture("md")
        let item = try proxy(url)
        try await store.insert(item)
        let row = try await query.deliveryRow(for: item.id)
        let version = try XCTUnwrap(row?.revision)
        let candidate = try await store.planProxySave(id: item.id, revision: version, selectedURL: url, ifCurrent: { true })
        let plan = try XCTUnwrap(candidate)
        try Data("first edit".utf8).write(to: url, options: .atomic)
        let saved = try FileResolver().capture(url)
        let collision = try proxy(url)
        try await store.insert(collision)
        let duplicate = try await store.commitProxySave(confirming: plan, replacement: saved, ifCurrent: { true })
        XCTAssertFalse(duplicate)
        try await store.delete(id: collision.id)
        try Data("outside edit".utf8).write(to: url, options: .atomic)
        let superseded = try await store.commitProxySave(confirming: plan, replacement: saved, ifCurrent: { true })
        XCTAssertFalse(superseded)
        let live = try await query.deliveryRow(for: item.id)
        XCTAssertEqual(live?.revision, version)
    }

    func testProxyCountsAlongsideTypeAndNeverExportsInternalFormat() async throws {
        let file = try fixture()
        let item = try proxy(file)
        try await store.insert(item)
        _ = try await insertTextItem("ordinary")
        let page = try await query.panelPage(proxiesOnly: true)
        XCTAssertEqual(page.total, 2)
        XCTAssertEqual(page.proxyCount, 1)
        XCTAssertEqual(page.counts[.file], 1)
        XCTAssertEqual(page.rows.map(\.id), [item.id])
        let row = try XCTUnwrap(page.rows.first)
        XCTAssertTrue(row.isProxy)
        XCTAssertEqual(row.fileAvailability, .available)
        XCTAssertTrue(row.fileName == nil && row.preview.isEmpty)
        let stored = try await store.dbQueue.read { db in
            try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM items JOIN payloads ON items.id = payloads.item_id WHERE id = ?
                AND file_name IS NULL AND blob_path IS NULL AND ciphertext IS NOT NULL AND uti = ?
                """, arguments: [item.id.uuidString, PasteboardUTI.fileReference])
        }
        XCTAssertEqual(stored, 1)
        let index = try await query.indexableEntry(for: item.id)
        XCTAssertTrue(index == nil)
        let ocr = try await store.attachOCRText(itemID: item.id, text: "ignored")
        XCTAssertFalse(ocr)
        let detail = try await query.fullPreview(for: item.id)
        XCTAssertTrue(detail?.formats.isEmpty == true)
        let request = try await query.pasteRequest(for: item.id)
        XCTAssertTrue(request?.fileReference != nil && request?.formats.isEmpty == true)
        let revision = try XCTUnwrap(row.revision)
        let unavailable = try await store.setFileAvailability(.unavailable, id: item.id, revision: revision)
        XCTAssertTrue(unavailable)
        let blocked = try await query.pasteRequest(for: item.id)
        XCTAssertTrue(blocked == nil)
        let stale = try await query.fileReference(for: item.id, revision: revision)
        XCTAssertTrue(stale == nil)
        let state = try await query.panelPage(proxiesOnly: true)
        XCTAssertNil(state.rows.first?.quickNumber)
        let current = try XCTUnwrap(state.rows.first?.revision)
        let replacement = try FileResolver().capture(fixture())
        let wrong = try await store.relinkProxy(id: item.id, revision: current, reference: replacement)
        XCTAssertFalse(wrong)
        let restored = try await store.relinkProxy(id: item.id, revision: current, reference: FileResolver().capture(file))
        XCTAssertTrue(restored)
        let ready = try await query.pasteRequest(for: item.id)
        XCTAssertTrue(ready?.fileReference != nil)
    }

    func testNewBinEventOnlyRemovesUnpinnedReferenceAndNeverTouchesOriginal() async throws {
        var policy = AppSettings.default.proxyPolicy
        policy.removeOnBin = true
        for pinned in [true, false] {
            let url = try fixture()
            let item = try proxy(url, pinned: pinned)
            try await store.insert(item)
            let row = try await query.deliveryRow(for: item.id)
            let changed = try await store.applyFileEvent(.inBin, id: item.id, revision: XCTUnwrap(row?.revision), policy: policy)
            XCTAssertTrue(changed)
            let after = try await query.deliveryRow(for: item.id)
            XCTAssertEqual(after != nil, pinned)
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        }
    }

    func testReconciliationSkipsProtectedAndExpiredReferences() async throws {
        let now = Date()
        let live = try proxy(fixture())
        var expired = try proxy(fixture())
        expired.expiresAt = now.addingTimeInterval(-1)
        let secret = try proxy(fixture())
        for item in [live, expired, secret] { try await store.insert(item) }
        _ = try await store.reclassifyAsCredential(id: secret.id, now: now)
        let rows = try await query.proxyRows(now: now)
        XCTAssertEqual(rows.map(\.id), [live.id])
        XCTAssertTrue(rows.allSatisfy { $0.preview.isEmpty && $0.fileName == nil && $0.sourceAppName == nil })
        let secretRow = try await query.deliveryRow(for: secret.id, now: now)
        let media = try await query.mediaPreview(for: secret.id, revision: XCTUnwrap(secretRow?.revision), now: now)
        XCTAssertTrue(media == nil)
    }

    func testMaskedMenuWithholdsNamesAndReadsOnlyChosenRevisionOnReveal() async throws {
        let id = try await insertTextItem("sample", sourceBundleID: "test.fixture", sourceAppName: "Example", charCount: 6)
        let page = try await query.recent(includePreviews: false)
        let masked = try XCTUnwrap(page.first)
        XCTAssertTrue(masked.preview.isEmpty && masked.sourceBundleID == nil && masked.sourceAppName == nil)
        XCTAssertNil(masked.charCount)
        XCTAssertEqual(masked.byteSize, 0)
        XCTAssertEqual(masked.quickNumber, 1)
        let revision = try XCTUnwrap(masked.revision)
        let shown = try await query.previewRow(for: id, revision: revision)
        XCTAssertTrue(shown?.preview == "sample")
        XCTAssertEqual(shown?.quickNumber, masked.quickNumber)
        try await store.setPinned(true, id: id)
        let stale = try await query.previewRow(for: id, revision: revision)
        XCTAssertTrue(stale == nil)
        let staleRequest = try await query.pasteRequest(for: id, revision: revision)
        let staleDetail = try await query.fullPreview(for: id, revision: revision)
        let staleReveal = try await query.revealContentBypassingMask(for: id, revision: revision)
        XCTAssertTrue(staleRequest == nil && staleDetail == nil && staleReveal == nil)
    }
}
