// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
@testable import CopyNestCore

final class HistoryCleanupTests: ClipStoreTestCase {
    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    private func preview(_ scope: HistoryCleanupScope = .init()) async throws -> HistoryCleanupPreview {
        try await store.cleanupPreview(scope: scope, now: now, ifCurrent: { true })
    }

    private func allMatches(_ preview: HistoryCleanupPreview) throws -> HistoryCleanupReview {
        try store.reviewCleanup(preview: preview, selectedIDs: Set(preview.records.map(\.id)), ifCurrent: { true })
    }

    func testCalendarDayAcrossDSTAndInclusiveRangeDoNotUseFixedSeconds() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let noon = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12)))
        let cutoff = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 12)))
        XCTAssertEqual(noon.timeIntervalSince(cutoff), 23 * 3600)
        let older = try await insertTextItem("before", capturedAt: cutoff.addingTimeInterval(-1))
        let exact = try await insertTextItem("exact", capturedAt: cutoff)
        let start = try await insertTextItem("start", capturedAt: calendar.startOfDay(for: noon))
        let end = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 9)))
        let last = try await insertTextItem("last", capturedAt: end.addingTimeInterval(-1))
        try await insertTextItem("after", capturedAt: end)

        var scope = HistoryCleanupScope()
        scope.period = .withinLast(1, .days)
        let recent = try await store.cleanupPreview(scope: scope, now: noon, calendar: calendar, ifCurrent: { true })
        XCTAssertEqual(recent.records.map(\.id), [start, exact])
        scope.period = .olderThan(1, .days)
        let old = try await store.cleanupPreview(scope: scope, now: noon, calendar: calendar, ifCurrent: { true })
        XCTAssertEqual(old.records.map(\.id), [older])
        scope.period = .range(from: noon, through: noon)
        let range = try await store.cleanupPreview(scope: scope, now: noon, calendar: calendar, ifCurrent: { true })
        XCTAssertEqual(range.records.map(\.id), [last, start])
    }

    func testCustomMonthsClampToMonthEndAndInvalidPeriodsRefuseToPreview() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let anchor = try XCTUnwrap(calendar.date(from: DateComponents(year: 2024, month: 4, day: 30)))
        let leapDay = try XCTUnwrap(calendar.date(from: DateComponents(year: 2024, month: 2, day: 29)))
        try await insertTextItem("before", capturedAt: leapDay.addingTimeInterval(-1))
        let inside = try await insertTextItem("inside", capturedAt: leapDay)
        var scope = HistoryCleanupScope()
        scope.period = .withinLast(2, .months)
        let recent = try await store.cleanupPreview(scope: scope, now: anchor, calendar: calendar, ifCurrent: { true })
        XCTAssertEqual(recent.records.map(\.id), [inside])
        scope.period = .withinLast(5000, .weeks)
        let valid = try await store.cleanupPreview(scope: scope, now: anchor, calendar: calendar, ifCurrent: { true })
        XCTAssertEqual(valid.records.count, 2)
        let invalid: [HistoryCleanupScope.Period] = [
            .olderThan(0, .days), .withinLast(5001, .months), .olderThan(-1, .weeks),
            .range(from: anchor, through: leapDay)
        ]
        for period in invalid {
            scope.period = period
            do {
                _ = try await preview(scope)
                XCTFail("Invalid criteria must not expand to all time")
            } catch HistoryCleanupError.invalidPeriod {}
        }
    }

    func testTypesAreAlternativesAndAppTextAndFileAreConjunctive() async throws {
        let body = String(repeating: "x", count: 180) + " review sheet"
        let bytes = Data(body.utf8)
        let item = ClipItem(
            contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: .data, sourceAppName: "Notebook", capturedAt: now, byteSize: bytes.count,
            contentHash: Self.randomHash(), encryption: .init(keyID: crypto.keyID), fileName: "Report7.pdf"
        )
        try await store.insert(item)
        let text = try await insertTextItem(body, sourceAppName: "Notes")
        try await insertTextItem(body, primaryType: .code, sourceAppName: "Notes")
        try await insertTextItem(body, sourceAppName: "Other")
        try await insertTextItem("unrelated", sourceAppName: "Notes")
        var scope = HistoryCleanupScope()
        scope.types = [.data, .text]
        scope.app = "Note*"
        scope.text = "*review*"
        XCTAssertTrue(scope.usesPatterns)
        let both = try await preview(scope)
        XCTAssertEqual(Set(both.records.map(\.id)), [text, item.id])
        scope.file = "Report?.pdf"
        let file = try await preview(scope)
        XCTAssertEqual(file.records.map(\.id), [item.id])
        scope.file = "report"
        scope.app = "book"
        scope.text = "review"
        XCTAssertFalse(scope.usesPatterns)
        let literal = try await preview(scope)
        XCTAssertEqual(literal.records.map(\.id), [item.id])
        scope.text = "unrelated"
        let none = try await preview(scope)
        XCTAssertTrue(none.records.isEmpty)
        XCTAssertThrowsError(try allMatches(none))
    }

    func testPinsAndProtectedAreIndependentAndNoProtectedFieldCanBeQueried() async throws {
        let ordinary = try await insertTextItem("sample", sourceAppName: "Notes")
        let pin = try await insertTextItem("sample", sourceAppName: "Notes", pinned: true)
        let secret = try await insertTextItem("sample", primaryType: .credential, sourceAppName: "Notes")
        let personal = try await insertTextItem("sample", primaryType: .personalInfo, sourceAppName: "Notes")
        let tagged = try await insertTextItem("sample", labels: [.email], sourceAppName: "Notes")
        let masked = try await insertTextItem("sample", redacted: true, sourceAppName: "Notes", pinned: true)
        let labeled = try await insertTextItem("sample", labels: [.apiKey], sourceAppName: "Notes")
        let initial = try await preview()
        XCTAssertEqual(initial.total, 7)
        XCTAssertEqual(initial.records.map(\.id), [ordinary])
        XCTAssertThrowsError(try store.reviewCleanup(preview: initial, selectedIDs: [], ifCurrent: { true }))
        XCTAssertThrowsError(try store.reviewCleanup(preview: initial, selectedIDs: [ordinary, pin], ifCurrent: { true }))
        var scope = HistoryCleanupScope()
        scope.includePinned = true
        let pins = try await preview(scope)
        XCTAssertEqual(Set(pins.records.map(\.id)), [pin, ordinary])
        scope.includePinned = false
        scope.includeProtected = true
        let protected = try await preview(scope)
        XCTAssertEqual(Set(protected.records.map(\.id)), [ordinary, secret, personal, tagged, labeled])
        let all = try await preview(.allRecords)
        let hidden = all.records.filter(\.isProtected)
        XCTAssertEqual(Set(hidden.map(\.id)), [secret, personal, tagged, masked, labeled])
        XCTAssertTrue(hidden.allSatisfy { $0.app == nil && $0.file == nil && $0.excerpt == nil })
        for field in [\HistoryCleanupScope.text, \HistoryCleanupScope.app, \HistoryCleanupScope.file] {
            var query = HistoryCleanupScope.allRecords
            query[keyPath: field] = "*"
            let filtered = try await preview(query)
            XCTAssertFalse(filtered.records.contains(where: \.isProtected))
            XCTAssertEqual(filtered.records.count, field == \HistoryCleanupScope.file ? 0 : 2)
        }
    }

    func testProtectedConfirmationAndExactReceiptPreserveUncheckedRecords() async throws {
        let a = try await insertTextItem("ordinary")
        let b = try await insertTextItem("personal", primaryType: .personalInfo, pinned: true)
        let c = try await insertTextItem("excluded", primaryType: .credential)
        let matches = try await preview(.allRecords)
        let review = try store.reviewCleanup(preview: matches, selectedIDs: [a, b], ifCurrent: { true })
        XCTAssertEqual(review.total, 3)
        XCTAssertEqual(review.pinnedCount, 1)
        XCTAssertEqual(review.protectedCount, 1)
        XCTAssertEqual(review.typeCounts, [.text: 1, .personalInfo: 1])
        do {
            _ = try await store.commitCleanup(confirming: review, ifCurrent: { true })
            XCTFail("Including protected records does not authorize deletion")
        } catch HistoryCleanupError.protectedConfirmationRequired {}
        let before = try await query.count()
        XCTAssertEqual(before, 3)
        let result = try await store.commitCleanup(confirming: review, protectedConfirmed: true, ifCurrent: { true })
        XCTAssertEqual(Set(result.removedIDs), [a, b])
        XCTAssertEqual(result.remainingCount, 1)
        let remaining = try await query.recent(includePreviews: false)
        XCTAssertEqual(remaining.map(\.id), [c])
    }

    func testSameIDRevisionPinProtectionAndNewCaptureEachRequireAnotherReview() async throws {
        let first = try await insertTextItem("one", capturedAt: now)
        let second = try await insertTextItem("two", capturedAt: now)
        for mutation in 0...3 {
            let matches = try await preview(.allRecords)
            let review = try allMatches(matches)
            switch mutation {
            case 0:
                try await store.setExpiry(now.addingTimeInterval(60), id: first, now: now)
            case 1:
                try await store.setPinned(true, id: second, now: now)
            case 2:
                _ = try await store.reclassifyAsCredential(id: first, now: now)
            default:
                try await insertTextItem("third")
            }
            do {
                _ = try await store.commitCleanup(confirming: review, protectedConfirmed: true, now: now, ifCurrent: { true })
                XCTFail("A changed revision or membership must invalidate the review")
            } catch ClipStore.ClearFailure.historyChanged {}
            let remaining = try await query.count(now: now)
            XCTAssertEqual(remaining, mutation == 3 ? 3 : 2)
        }
    }

    func testChangedDisplayMetadataWithoutRevisionBumpInvalidatesReview() async throws {
        let id = try await insertTextItem("one", sourceAppName: "Notes")
        try await insertTextItem("two")
        let matches = try await preview()
        let review = try allMatches(matches)
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE items SET source_app_name = ? WHERE id = ?",
                           arguments: ["Other", id.uuidString])
        }
        do {
            _ = try await store.commitCleanup(confirming: review, ifCurrent: { true })
            XCTFail("The confirmed source changed")
        } catch ClipStore.ClearFailure.historyChanged {}
        let remaining = try await query.count()
        XCTAssertEqual(remaining, 2)
    }

    func testAccessRevokedByTheFirstDeleteRollsBackTheWholeReview() async throws {
        try await insertTextItem("one")
        try await insertTextItem("two")
        let matches = try await preview()
        let review = try allMatches(matches)
        let observer = HistoryRevision(queue: store.dbQueue)
        let before = observer.current
        do {
            _ = try await store.commitCleanup(confirming: review, ifCurrent: { observer.current == before })
            XCTFail("Revocation in the transaction must roll back both rows")
        } catch is CancellationError {}
        XCTAssertNotEqual(observer.current, before)
        let remaining = try await query.count()
        XCTAssertEqual(remaining, 2)
    }

    func testBrokenOrdinaryPayloadIsFlaggedAndCannotSatisfyATextPattern() async throws {
        let broken = try await insertTextItem("fixture")
        let intact = try await insertTextItem("fixture")
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE payloads SET tag = zeroblob(16) WHERE item_id = ?",
                           arguments: [broken.uuidString])
        }
        let result = try await preview()
        XCTAssertEqual(result.records.filter(\.unreadable).map(\.id), [broken])
        var scope = HistoryCleanupScope()
        scope.text = "*"
        let filtered = try await preview(scope)
        XCTAssertEqual(filtered.records.map(\.id), [intact])
    }

    func testExpiredSelectionAndRevokedAccessCannotCommit() async throws {
        let a = try await insertTextItem("one", capturedAt: now, expiresAt: now.addingTimeInterval(1))
        let b = try await insertTextItem("two", capturedAt: now)
        do {
            _ = try await store.cleanupPreview(scope: .allRecords, ifCurrent: { false })
            XCTFail("Denied access cannot preview History")
        } catch is CancellationError {}
        let matches = try await preview()
        XCTAssertThrowsError(try store.reviewCleanup(preview: matches, selectedIDs: [a], ifCurrent: { false }))
        let review = try allMatches(matches)
        do {
            _ = try await store.commitCleanup(confirming: review, now: now, ifCurrent: { false })
            XCTFail("Denied access cannot commit")
        } catch is CancellationError {}
        do {
            _ = try await store.commitCleanup(confirming: review, now: now.addingTimeInterval(2), ifCurrent: { true })
            XCTFail("Expiration must invalidate the entire selection")
        } catch ClipStore.ClearFailure.historyChanged {}
        let remaining = try await query.recent(includePreviews: false, now: now)
        XCTAssertEqual(Set(remaining.map(\.id)), [a, b])
    }

    func testProxyTypeUnionCountsOnceAndDeletingReferencesLeavesOriginalIntact() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        let original = Data("synthetic".utf8)
        try original.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let reference = try FileResolver().capture(url)
        let bytes = try reference.encoded()
        let proxy = ClipItem(
            contentRefs: [.init(uti: PasteboardUTI.fileReference, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: reference.primaryType, byteSize: bytes.count, contentHash: reference.fingerprint(using: crypto),
            encryption: .init(keyID: crypto.keyID)
        )
        try await store.insert(proxy)
        let sensitive = ClipItem(
            contentRefs: [.init(uti: PasteboardUTI.originalFile, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: .credential, byteSize: bytes.count, contentHash: reference.originalFingerprint(using: crypto),
            encryption: .init(keyID: crypto.keyID)
        )
        try await store.insert(sensitive)
        var sensitiveQuery = HistoryCleanupScope.allRecords
        sensitiveQuery.file = "*.txt"
        let named = try await preview(sensitiveQuery)
        XCTAssertEqual(named.records.map(\.id), [proxy.id])
        var scope = HistoryCleanupScope()
        scope.types = [reference.primaryType]
        scope.proxies = true
        scope.file = "*.txt"
        let matches = try await preview(scope)
        let review = try allMatches(matches)
        XCTAssertEqual(review.proxyCount, 1)
        XCTAssertEqual(review.records.map(\.id), [proxy.id])
        let receipt = try await store.commitCleanup(confirming: review, ifCurrent: { true })
        XCTAssertEqual(receipt.remainingCount, 1)
        let protected = try await preview(.allRecords)
        XCTAssertEqual(protected.records.map(\.id), [sensitive.id])
        XCTAssertTrue(protected.records.first?.file == nil)
        XCTAssertTrue(try Data(contentsOf: url) == original)
    }

    func testStorageFullRequiresAnActualSpaceErrorCode() {
        let full = DatabaseError(resultCode: .SQLITE_FULL, message: "fixture")
        XCTAssertTrue(HistoryStorageFailure.isFull(full))
        let disk = NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))
        XCTAssertTrue(HistoryStorageFailure.isFull(NSError(domain: "Fixture", code: 0, userInfo: [NSUnderlyingErrorKey: disk])))
        XCTAssertTrue(HistoryStorageFailure.isFull(CocoaError(.fileWriteOutOfSpace)))
        XCTAssertFalse(HistoryStorageFailure.isFull(DatabaseError(resultCode: .SQLITE_CONSTRAINT, message: "disk full")))
        XCTAssertFalse(HistoryStorageFailure.isFull(CocoaError(.fileWriteNoPermission)))
    }
}
