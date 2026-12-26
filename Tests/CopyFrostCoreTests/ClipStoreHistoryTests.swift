// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
@testable import CopyFrostCore

final class ClipStoreHistoryTests: ClipStoreTestCase {
    private let base = Date(timeIntervalSince1970: 1_750_000_000)

    private func revision(_ id: UUID) async throws -> UUID {
        let row = try await query.deliveryRow(for: id, now: base)
        return try XCTUnwrap(row?.revision)
    }

    func testSeparatedPinsSurvivePromotionAndExpirationDoesNotFollowDisplayOrder() async throws {
        var ids: [UUID] = []
        for offset in 0..<11 {
            let id = try await insertTextItem("item \(offset)", capturedAt: base.addingTimeInterval(-Double(offset)),
                                              expiresAt: base.addingTimeInterval(60))
            ids.append(id)
        }
        for index in [1, 3, 10] { try await store.setPinned(true, id: ids[index], now: base) }
        let menu = try await query.recent(limit: 3, now: base)
        XCTAssertEqual(menu.map(\.id), [ids[1], ids[3], ids[10]])
        XCTAssertEqual(menu.map(\.quickNumber), [2, 4, nil])
        let target = ids[9]
        let version = try await revision(target)
        let used = try await store.recordSuccessfulPaste(id: target, revision: version, now: base.addingTimeInterval(30))
        XCTAssertTrue(used)
        let page = try await query.panelPage(now: base.addingTimeInterval(30))
        XCTAssertEqual(Array(page.rows.prefix(4).map(\.id)), [target, ids[1], ids[0], ids[3]])
        XCTAssertEqual(page.rows.first?.expiresAt, base.addingTimeInterval(99))
        XCTAssertEqual(page.rows.first?.capturedAt, base.addingTimeInterval(-9))
        XCTAssertEqual(page.rows[1].expiresAt, base.addingTimeInterval(60))
        let stale = try await store.recordSuccessfulPaste(id: target, revision: version, now: base.addingTimeInterval(40))
        XCTAssertFalse(stale)
        let surviving = try await query.panelPage(now: base.addingTimeInterval(100))
        XCTAssertEqual(surviving.rows.map(\.id), [ids[1], ids[3], ids[10]])
        XCTAssertEqual(surviving.rows.map(\.quickNumber), [2, 4, nil])
    }

    func testUnpinDoesNotReassignDigitsAfterAnInterveningCapture() async throws {
        let pinned = try await insertTextItem("alpha", capturedAt: base)
        let other = try await insertTextItem("beta", capturedAt: base.addingTimeInterval(1))
        try await store.setPinned(true, id: pinned, now: base)
        let latest = try await insertTextItem("gamma", capturedAt: base.addingTimeInterval(2))
        let page = try await query.panelPage(now: base)
        XCTAssertEqual(page.rows.map(\.id), [latest, pinned, other])
        let plan = try await store.planUnpin(id: pinned, maxItems: 5, now: base)
        let removed = try await store.unpin(confirming: XCTUnwrap(plan), now: base)
        XCTAssertTrue(removed.isEmpty)
        let menu = try await query.recent(now: base)
        XCTAssertEqual(menu.map(\.id), [latest, pinned, other])
        XCTAssertEqual(menu.map(\.quickNumber), [1, 2, 3])
    }

    func testCalendarMonthRenewalUsesTheSavedRuleAndPinnedRowsDoNotRenew() async throws {
        let id = try await insertTextItem("alpha", capturedAt: base)
        let month = TTLOption.months(1)
        try await store.setExpiry(month.expiration(from: base), id: id, now: base, retention: month)
        let first = try await revision(id)
        let instant = base.addingTimeInterval(24 * 86400)
        let changed = try await store.recordSuccessfulPaste(id: id, revision: first, now: instant)
        XCTAssertTrue(changed)
        try await store.setPinned(true, id: id, now: instant)
        let pin = try await revision(id)
        let skipped = try await store.recordSuccessfulPaste(id: id, revision: pin, now: instant.addingTimeInterval(10))
        XCTAssertFalse(skipped)
        let saved = try await query.deliveryRow(for: id, now: instant)
        XCTAssertEqual(saved?.expiresAt, month.expiration(from: instant))
    }

    func testEditedLifetimeReplacesOriginalRenewalAndNeverExpiresWhenCleared() async throws {
        let id = try await insertTextItem("alpha", capturedAt: base, expiresAt: base.addingTimeInterval(240))
        try await store.setExpiry(base.addingTimeInterval(60), id: id, now: base)
        let version = try await revision(id)
        let used = try await store.recordSuccessfulPaste(id: id, revision: version, now: base.addingTimeInterval(15))
        XCTAssertTrue(used)
        let renewed = try await query.deliveryRow(for: id, now: base)
        XCTAssertEqual(renewed?.expiresAt, base.addingTimeInterval(75))
        try await store.setExpiry(nil, id: id, now: base.addingTimeInterval(16))
        let latest = try await revision(id)
        let usedAgain = try await store.recordSuccessfulPaste(id: id, revision: latest, now: base.addingTimeInterval(20))
        XCTAssertTrue(usedAgain)
        let permanent = try await query.deliveryRow(for: id, now: base.addingTimeInterval(3600))
        XCTAssertEqual(permanent?.id, id)
        XCTAssertNil(permanent?.expiresAt)
    }

    func testFilteredMovePersistsAndRejectsAnObsoleteProjection() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let box = try XCTUnwrap(crypto)
        store = try ClipStore(databasePath: url.path, crypto: box)
        let a = try await insertTextItem("alpha", capturedAt: base)
        let b = try await insertTextItem("beta", primaryType: .code, capturedAt: base.addingTimeInterval(-1))
        let c = try await insertTextItem("gamma", capturedAt: base.addingTimeInterval(-2))
        try await store.setPinned(true, id: b, now: base)
        let moved = try await store.move(id: c, to: a, visibleIDs: [a, c], now: base)
        XCTAssertTrue(moved)
        let stale = try await store.move(id: c, to: a, visibleIDs: [a, c], now: base)
        XCTAssertFalse(stale)
        let reopened = try ClipStore(databasePath: url.path, crypto: box)
        let reader = HistoryQuery(dbQueue: reopened.dbQueue, crypto: box)
        let page = try await reader.panelPage(now: base)
        XCTAssertEqual(page.rows.map(\.id), [c, b, a])
        let filtered = try await reader.panelPage(limit: 1, offset: 1, filter: .text, now: base)
        XCTAssertEqual(filtered.rows.first?.quickNumber, 3)
        let menu = try await reader.recent(limit: 3, now: base)
        XCTAssertEqual(menu.map(\.id), [b, c, a])
        let crossed = try await reopened.move(id: b, to: a, visibleIDs: [b, c, a], menu: true, now: base)
        XCTAssertFalse(crossed)
        let unchanged = try await reader.recent(now: base)
        XCTAssertEqual(unchanged, menu)
        XCTAssertEqual(unchanged.map(\.quickNumber), [2, 1, 3])
        try await reopened.setPinned(false, id: b, now: base)
        let override = try await reader.manualMenuOrder()
        XCTAssertFalse(override)
    }

    func testConfirmedDeleteRejectsStaleRevisionAndAcceptsCurrentOne() async throws {
        let id = try await insertTextItem("alpha")
        let old = try await revision(id)
        try await store.setPinned(true, id: id)
        let stale = try await store.delete(id: id, expectedRevision: old)
        XCTAssertFalse(stale)
        let current = try await revision(id)
        let deleted = try await store.delete(id: id, expectedRevision: current)
        XCTAssertTrue(deleted)
    }

    func testCapacityPreviewIsNonDestructiveAndRejectsChangedRows() async throws {
        let pin = try await insertTextItem("alpha", capturedAt: base.addingTimeInterval(-2), pinned: true)
        let victim = try await insertTextItem("beta", primaryType: .credential, capturedAt: base.addingTimeInterval(-1))
        let survivor = try await insertTextItem("gamma", capturedAt: base)
        let plan = try await store.planCapacity(maxItems: 1)
        XCTAssertEqual(plan.removalCount, 1)
        XCTAssertTrue(plan.includesProtected)
        let before = try await query.recent(now: base)
        XCTAssertEqual(before.map(\.id), [pin, survivor, victim])
        try await store.setExpiry(base.addingTimeInterval(30), id: victim, now: base)
        do {
            _ = try await store.enforceCapacity(confirming: plan)
            XCTFail("Protection or deadline changes invalidate the confirmed snapshot")
        } catch ClipStore.ClearFailure.historyChanged {}
        let fresh = try await store.planCapacity(maxItems: 1)
        do {
            _ = try await store.enforceCapacity(confirming: fresh, ifCurrent: Self.validForChecks(2))
            XCTFail("Revocation must roll back removal")
        } catch is CancellationError {}
        let removed = try await store.enforceCapacity(confirming: fresh)
        XCTAssertEqual(removed, [victim])
        let after = try await query.recent(now: base)
        XCTAssertEqual(after.map(\.id), [pin, survivor])
    }

    func testCapacityCountsSplitPinnedAndUnpinned() async throws {
        let empty = try await store.capacityCounts()
        XCTAssertEqual(empty, .init(unpinned: 0, pinned: 0))
        _ = try await insertTextItem("alpha", capturedAt: base, pinned: true)
        _ = try await insertTextItem("beta", primaryType: .credential, capturedAt: base)
        _ = try await insertTextItem("gamma", capturedAt: base, expiresAt: base.addingTimeInterval(-1))
        let counts = try await store.capacityCounts()
        // Capacity counts every stored row, so an expired one that is not purged yet counts too.
        XCTAssertEqual(counts, .init(unpinned: 2, pinned: 1))
    }

    func testUnpinAtCapacityRequiresTheSameVictimAndRevision() async throws {
        let pin = try await insertTextItem("alpha", primaryType: .credential, capturedAt: base, pinned: true)
        let current = try await insertTextItem("beta", capturedAt: base.addingTimeInterval(1))
        let planned = try await store.planUnpin(id: pin, maxItems: 1, now: base)
        let plan = try XCTUnwrap(planned)
        XCTAssertTrue(plan.includesProtected)
        XCTAssertTrue(plan.removesFormerPin)
        let before = try await query.recent(now: base)
        XCTAssertEqual(before.map(\.id), [pin, current])
        try await store.setExpiry(base.addingTimeInterval(30), id: pin, now: base)
        do {
            _ = try await store.unpin(confirming: plan, now: base)
            XCTFail("An obsolete confirmation must not authorize deletion")
        } catch ClipStore.ClearFailure.historyChanged {}
        let refreshed = try await store.planUnpin(id: pin, maxItems: 1, now: base)
        let removed = try await store.unpin(confirming: XCTUnwrap(refreshed), now: base)
        XCTAssertEqual(removed, [pin])
        let after = try await query.recent(now: base)
        XCTAssertEqual(after.map(\.id), [current])
    }

    func testCorrectionPreservesDeadlinePinAndRejectsAutomaticOrForgedOrigin() async throws {
        let expiry = base.addingTimeInterval(100)
        let id = try await insertTextItem("alpha", primaryType: .code, expiresAt: expiry, pinned: true)
        let before = try await revision(id)
        _ = try await store.reclassifyAsCredential(id: id, now: base)
        let secured = try await query.deliveryRow(for: id, now: base)
        XCTAssertEqual(secured?.secretOrigin, .manual)
        let stale = try await store.moveOutOfSecrets(id: id, revision: before, now: base)
        XCTAssertFalse(stale)
        let approved = try await store.moveOutOfSecrets(id: id, revision: XCTUnwrap(secured?.revision), now: base)
        XCTAssertTrue(approved)
        let corrected = try await query.recent(now: base)
        XCTAssertEqual(corrected.first?.primaryType, .code)
        XCTAssertEqual(corrected.first?.expiresAt, expiry)
        XCTAssertEqual(corrected.first?.pinned, true)
        let detected = try await insertTextItem("beta", primaryType: .credential)
        let version = try await revision(detected)
        let downgraded = try await store.moveOutOfSecrets(id: detected, revision: version, now: base)
        XCTAssertFalse(downgraded)
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE items SET secret_origin = 'manual', prior_type = 'text' WHERE id = ?",
                           arguments: [detected.uuidString])
        }
        do {
            _ = try await store.moveOutOfSecrets(id: detected, revision: version, now: base)
            XCTFail("Forged origin must fail metadata verification")
        } catch StoredPolicy.Failure.invalidMetadata {}
    }

    func testExplicitCorrectionRequiresFreshAuthenticationAndPreservesLifetime() async throws {
        let deadline = base.addingTimeInterval(60)
        let id = try await insertTextItem("alpha", redacted: true, labels: [.apiKey, .email],
                                          capturedAt: base, expiresAt: deadline, pinned: true)
        let version = try await revision(id)
        let candidate = try await store.planSecretCorrection(id: id, revision: version, now: base)
        let plan = try XCTUnwrap(candidate)
        XCTAssertEqual(plan.origin, .automatic)
        XCTAssertNil(plan.original)
        XCTAssertEqual(plan.destinations, [.text, .code, .data, .personalInfo])
        let denied = try await store.correctSecret(confirming: plan, destination: .text,
                                                   authenticate: { false }, ifCurrent: { true })
        XCTAssertFalse(denied)
        let invalid = try await store.correctSecret(confirming: plan, destination: .video, authenticate: {
            XCTFail("An incompatible choice must not prompt")
            return true
        }, ifCurrent: { true })
        XCTAssertFalse(invalid)
        let hidden = try await query.indexableEntry(for: id, now: base)
        XCTAssertTrue(hidden == nil)
        let before = try await query.pasteRequest(for: id, now: base)
        XCTAssertEqual(before?.concealed, true)
        let changed = try await store.correctSecret(confirming: plan, destination: .personalInfo,
                                                    authenticate: { true }, ifCurrent: { true })
        XCTAssertTrue(changed)
        let after = try await query.deliveryRow(for: id, now: base)
        XCTAssertEqual(after?.primaryType, .personalInfo)
        XCTAssertEqual(after?.isProtected, false)
        XCTAssertNil(after?.secretOrigin)
        XCTAssertEqual(after?.labels, [.email])
        XCTAssertEqual(after?.pinned, true)
        XCTAssertEqual(after?.expiresAt, deadline)
        let entry = try await query.indexableEntry(for: id, now: base)
        XCTAssertEqual(entry?.id, id)
        let replay = try await store.correctSecret(confirming: plan, destination: .text, authenticate: {
            XCTFail("A stale plan must not prompt")
            return true
        }, ifCurrent: { true })
        XCTAssertFalse(replay)
    }

    func testExplicitCorrectionRevalidatesOriginalAndDisplayedHintsAgainstSealedValue() async throws {
        let instant = base
        let id = try await insertTextItem("alpha", primaryType: .code)
        _ = try await store.reclassifyAsCredential(id: id, now: base)
        let version = try await revision(id)
        let candidate = try await store.planSecretCorrection(id: id, revision: version,
                                                             revealedText: "https://example.invalid", now: base)
        let plan = try XCTUnwrap(candidate)
        XCTAssertEqual(plan.original, .code)
        XCTAssertEqual(plan.destinations.first, .code)
        XCTAssertTrue(plan.destinations.contains(.link))
        let invalid = try await store.correctSecret(confirming: plan, destination: .link,
                                                    authenticate: { true }, now: { instant }, ifCurrent: { true })
        XCTAssertFalse(invalid)
        let unchanged = try await revision(id)
        XCTAssertEqual(unchanged, version)
        let confirmed = try await store.correctSecret(confirming: plan, destination: .data,
                                                      authenticate: { true }, now: { instant }, ifCurrent: { true })
        XCTAssertTrue(confirmed)
        let row = try await query.deliveryRow(for: id, now: base)
        XCTAssertEqual(row?.primaryType, .data)
    }

    func testExplicitCorrectionRejectsExpiryOrMutationDuringAuthenticationAndRevocationAtCommit() async throws {
        let db = try XCTUnwrap(store)
        let instant = base
        let id = try await insertTextItem("alpha", primaryType: .credential, expiresAt: instant.addingTimeInterval(60))
        let version = try await revision(id)
        let candidate = try await db.planSecretCorrection(id: id, revision: version, now: instant)
        let plan = try XCTUnwrap(candidate)
        let expired = try await db.correctSecret(confirming: plan, destination: .text, authenticate: {
            XCTFail("An expired correction plan must not prompt")
            return true
        }, now: { instant.addingTimeInterval(61) }, ifCurrent: { true })
        XCTAssertFalse(expired)
        do {
            _ = try await db.correctSecret(confirming: plan, destination: .text, authenticate: { true },
                                           now: { instant }, ifCurrent: Self.validForChecks(5))
            XCTFail("Revocation at commit must roll back a correction")
        } catch is CancellationError {}
        let afterRollback = try await revision(id)
        XCTAssertEqual(afterRollback, version)
        let stale = try await db.correctSecret(confirming: plan, destination: .text, authenticate: {
            (try? await db.setPinned(true, id: id, now: instant)) == true
        }, now: { instant }, ifCurrent: { true })
        XCTAssertFalse(stale)
        let row = try await query.deliveryRow(for: id, now: instant)
        XCTAssertEqual(row?.pinned, true)
        XCTAssertEqual(row?.isProtected, true)
    }

    func testExplicitCorrectionRejectsDamagedPayloadBeforeChangingProtection() async throws {
        let id = try await insertTextItem("alpha", primaryType: .credential)
        let version = try await revision(id)
        let candidate = try await store.planSecretCorrection(id: id, revision: version)
        let plan = try XCTUnwrap(candidate)
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE payloads SET ciphertext = zeroblob(5) WHERE item_id = ?", arguments: [id.uuidString])
        }
        let changed = try await store.correctSecret(confirming: plan, destination: .text,
                                                    authenticate: { true }, ifCurrent: { true })
        XCTAssertFalse(changed)
        let row = try await query.deliveryRow(for: id)
        XCTAssertEqual(row?.isProtected, true)
        XCTAssertEqual(row?.revision, version)
    }

    func testReplacementKeepsMediaAndRejectsStaleDraftOrRevokedSession() async throws {
        let text = Data("before".utf8)
        let image = Data([0, 1, 2, 3])
        let item = ClipItem(contentRefs: [
            ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(text), byteSize: text.count),
            ContentRef(uti: PasteboardUTI.png, storage: .inline(image), byteSize: image.count)
        ], primaryType: .image, capturedAt: base, expiresAt: base.addingTimeInterval(30), pinned: true,
           byteSize: text.count + image.count, contentHash: Self.randomHash(), encryption: EncryptionMetadata(keyID: crypto.keyID))
        try await store.insert(item)
        let version = try await revision(item.id)
        do {
            _ = try await store.replaceText(id: item.id, revision: version, text: "revoked",
                                            now: base, ifCurrent: Self.validForChecks(2))
            XCTFail("Revocation must roll back an in-flight edit")
        } catch is CancellationError {}
        let saved = try await store.replaceText(id: item.id, revision: version, text: "after", now: base)
        XCTAssertTrue(saved)
        let stale = try await store.replaceText(id: item.id, revision: version, text: "obsolete", now: base)
        XCTAssertFalse(stale)
        let request = try await query.pasteRequest(for: item.id, now: base)
        XCTAssertTrue(request?.plainText == "after")
        XCTAssertTrue(request?.formats.contains { $0.uti == PasteboardUTI.png && $0.data == image } == true)
        let row = try await query.deliveryRow(for: item.id, now: base)
        XCTAssertEqual(row?.expiresAt, item.expiresAt)
        XCTAssertEqual(row?.pinned, true)
        let media = try await query.mediaPreview(for: item.id, revision: XCTUnwrap(row?.revision), now: base)
        guard case .inline(let uti, let bytes) = media else { return XCTFail("Missing retained media") }
        XCTAssertEqual(uti, PasteboardUTI.png)
        XCTAssertTrue(bytes == image)
        let attached = try await query.attachedText(for: item.id, revision: XCTUnwrap(row?.revision), now: base)
        XCTAssertTrue(attached == "after")
        let old = try await query.attachedText(for: item.id, revision: version, now: base)
        XCTAssertTrue(old == nil)
        _ = try await store.reclassifyAsCredential(id: item.id, now: base)
        let secured = try await revision(item.id)
        let covered = try await query.attachedText(for: item.id, revision: secured, now: base)
        XCTAssertTrue(covered == nil)
    }

    func testCorruptSiblingBlocksPartialDeliveryAndReplacement() async throws {
        let bytes = Data("alpha".utf8)
        let item = ClipItem(contentRefs: [PasteboardUTI.utf8PlainText, PasteboardUTI.png].map {
            ContentRef(uti: $0, storage: .inline(bytes), byteSize: bytes.count)
        }, primaryType: .image, byteSize: bytes.count * 2, contentHash: Self.randomHash(),
           encryption: EncryptionMetadata(keyID: crypto.keyID))
        try await store.insert(item)
        let version = try await revision(item.id)
        let control = try await query.pasteRequest(for: item.id)
        XCTAssertEqual(control?.formats.count, 2)
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE payloads SET ciphertext = zeroblob(5) WHERE item_id = ? AND uti = ?",
                           arguments: [item.id.uuidString, PasteboardUTI.png])
        }
        let blocked = try await query.pasteRequest(for: item.id)
        XCTAssertTrue(blocked == nil)
        let changed = try await store.replaceText(id: item.id, revision: version, text: "beta")
        XCTAssertFalse(changed)
        let unchanged = try await revision(item.id)
        XCTAssertEqual(unchanged, version)
    }

    func testReplacementClassifiesBeforeIndexAndNeverStripsExistingProtection() async throws {
        let id = try await insertTextItem("alpha")
        let version = try await revision(id)
        let protected = try await store.replaceText(id: id, revision: version,
                                                    text: String(repeating: "a", count: Classifier.analysisByteLimit + 1), now: base)
        XCTAssertTrue(protected)
        let index = try await query.indexableEntry(for: id, now: base)
        XCTAssertTrue(index == nil)
        let changed = try await query.deliveryRow(for: id, now: base)
        XCTAssertEqual(changed?.primaryType, .credential)
        XCTAssertEqual(changed?.expiresAt, base.addingTimeInterval(600))
        let latest = try await revision(id)
        let saved = try await store.replaceText(id: id, revision: latest, text: "ordinary", now: base)
        XCTAssertTrue(saved)
        let request = try await query.pasteRequest(for: id, now: base)
        XCTAssertEqual(request?.concealed, true)
    }
}
