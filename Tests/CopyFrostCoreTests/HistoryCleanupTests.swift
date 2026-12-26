// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import GRDB
import os
@testable import CopyFrostCore

final class HistoryCleanupTests: ClipStoreTestCase {
    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    private func preview(_ scope: HistoryCleanupScope = .init()) async throws -> HistoryCleanupPreview {
        try await store.cleanupPreview(scope: scope, now: now, ifCurrent: { true })
    }

    private func allMatches(_ preview: HistoryCleanupPreview) throws -> HistoryCleanupReview {
        try store.reviewCleanup(preview: preview, selectedIDs: Set(preview.records.map(\.id)), ifCurrent: { true })
    }

    private func found(_ query: String, _ base: HistoryCleanupScope = .init()) async throws -> Set<UUID> {
        var scope = base
        scope.query = query
        let result = try await preview(scope)
        XCTAssertEqual(Set(result.records.map(\.id)).count, result.records.count, "a record appears once")
        return Set(result.records.map(\.id))
    }

    @discardableResult
    private func add(
        _ text: String, type: PrimaryType = .text, app: String? = nil, file: String? = nil,
        labels: Set<ClassifierLabel> = [], redacted: Bool = false, pinned: Bool = false,
        capturedAt: Date? = nil, expiresAt: Date? = nil
    ) async throws -> UUID {
        let bytes = Data(text.utf8)
        let item = ClipItem(
            contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: type, sourceAppName: app, capturedAt: capturedAt ?? now, expiresAt: expiresAt,
            pinned: pinned, redacted: redacted, byteSize: bytes.count, contentHash: Self.randomHash(),
            classifierLabels: labels, encryption: .init(keyID: crypto.keyID), fileName: file
        )
        try await store.insert(item)
        return item.id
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

    func testProtectedRecordsAreListedWithoutSourceAndNoQueryCanEverFindThem() async throws {
        let text = "hunter fixture", app = "VaultApp", file = "Vault-7.pem"
        let ordinary = try await add(text, app: app, file: file)
        let credential = try await add(text, type: .credential, app: app, file: file)
        let personal = try await add(text, type: .personalInfo, app: app, file: file)
        let redacted = try await add(text, app: app, file: file, redacted: true)
        let apiKey = try await add(text, app: app, file: file, labels: [.apiKey])
        let email = try await add(text, app: app, file: file, labels: [.email])
        let ssn = try await add(text, app: app, file: file, labels: [.ssn])
        let iban = try await add(text, app: app, file: file, labels: [.iban])
        let pinned = try await add(text, type: .credential, app: app, file: file, pinned: true)
        let manual = try await add(text, app: app, file: file)
        let reclassified = try await store.reclassifyAsCredential(id: manual, now: now)
        XCTAssertTrue(reclassified)
        let unpinnedProtected: Set<UUID> = [credential, personal, redacted, apiKey, email, ssn, iban, manual]

        let initial = try await preview()
        XCTAssertEqual(initial.total, 10)
        XCTAssertEqual(Set(initial.records.map(\.id)), unpinnedProtected.union([ordinary]))
        let all = try await preview(.allRecords)
        let hidden = all.records.filter(\.isProtected)
        XCTAssertEqual(Set(hidden.map(\.id)), unpinnedProtected.union([pinned]))
        for record in hidden {
            XCTAssertNil(record.app)
            XCTAssertNil(record.file)
            XCTAssertNil(record.excerpt)
            XCTAssertFalse(record.unreadable)
        }
        let control = try XCTUnwrap(all.records.first { $0.id == ordinary })
        XCTAssertEqual(control.app, app)
        XCTAssertEqual(control.file, file)
        XCTAssertEqual(control.excerpt, text)

        for query in ["*", "?*", text, "hunter", "hunter*", app, "vault", file, "*.pem", "Vault-?.pem"] {
            let ids = try await found(query, .allRecords)
            XCTAssertEqual(ids, [ordinary], "only the ordinary record may answer \(query)")
        }
    }

    func testDefaultScopeKeepsPinsOutAndUnpinnedTotalIgnoresEveryFilter() async throws {
        let first = try await add("alpha", app: "Notes")
        let second = try await add("beta", type: .code, app: "Notes")
        let secret = try await add("gamma", type: .credential)
        let pin = try await add("alpha", app: "Notes", pinned: true)
        let lockedPin = try await add("delta", redacted: true, pinned: true)
        try await add("alpha", expiresAt: now.addingTimeInterval(-1))

        let initial = try await preview()
        XCTAssertEqual(initial.total, 5)
        XCTAssertEqual(initial.unpinnedTotal, 3)
        XCTAssertEqual(Set(initial.records.map(\.id)), [first, second, secret])
        XCTAssertThrowsError(try store.reviewCleanup(preview: initial, selectedIDs: [], ifCurrent: { true }))
        XCTAssertThrowsError(try store.reviewCleanup(preview: initial, selectedIDs: [first, pin], ifCurrent: { true }))

        var scope = HistoryCleanupScope()
        scope.includePinned = true
        let pins = try await preview(scope)
        XCTAssertEqual(Set(pins.records.map(\.id)), [first, second, secret, pin, lockedPin])
        XCTAssertEqual(pins.unpinnedTotal, 3)

        scope = HistoryCleanupScope()
        scope.types = [.code]
        scope.query = "beta"
        let narrowed = try await preview(scope)
        XCTAssertEqual(narrowed.records.map(\.id), [second])
        XCTAssertEqual(narrowed.total, 5)
        XCTAssertEqual(narrowed.unpinnedTotal, 3)
    }

    func testAnyOneFieldMatchesARecordOnceAndTypesAndPeriodStillCombineWithAnd() async throws {
        let long = String(repeating: "x", count: 180) + " needle"
        let byText = try await add(long, app: "Notes")
        let byApp = try await add("one", app: "Needle Studio")
        let byFile = try await add("two", app: "Finder", file: "needle.txt")
        let byAll = try await add("needle", type: .code, app: "needle", file: "needle.png")
        let old = try await add("needle", capturedAt: now.addingTimeInterval(-40 * 86400))
        try await add("haystack", app: "Notes", file: "other.txt")

        for query in ["needle", "NEEDLE", "  needle \n", "*needle*"] {
            let ids = try await found(query)
            XCTAssertEqual(ids, [byText, byApp, byFile, byAll, old], query)
        }
        var scope = HistoryCleanupScope()
        scope.types = [.code, .data]
        let typed = try await found("needle", scope)
        XCTAssertEqual(typed, [byAll])
        scope = HistoryCleanupScope()
        scope.period = .withinLast(1, .weeks)
        let recent = try await found("needle", scope)
        XCTAssertEqual(recent, [byText, byApp, byFile, byAll])
        scope.period = .olderThan(1, .weeks)
        let older = try await found("needle", scope)
        XCTAssertEqual(older, [old])
        scope.types = [.code]
        scope.query = "needle"
        let none = try await preview(scope)
        XCTAssertTrue(none.records.isEmpty)
        XCTAssertThrowsError(try allMatches(none))
    }

    func testWildcardsMatchAWholeFieldAndEscapedSymbolsAreLiteral() async throws {
        let star = try await add("rate 5*")
        let digits = try await add("rate 55")
        let question = try await add("why?")
        let letter = try await add("whyx")
        let seven = try await add("one", file: "Report7.pdf")
        let many = try await add("two", file: "Report77.pdf")

        var scope = HistoryCleanupScope()
        scope.query = "rate"
        XCTAssertFalse(scope.usesPatterns)
        scope.query = "rate*"
        XCTAssertTrue(scope.usesPatterns)
        let cases: [(String, Set<UUID>)] = [
            ("rate", [star, digits]), ("rate*", [star, digits]), ("*rate", []), ("rate 5?", [star, digits]),
            (#"*5\*"#, [star]), ("why?", [question, letter]), (#"why\?"#, [question]),
            ("report?.pdf", [seven]), ("report*.pdf", [seven, many]), ("report?", [])
        ]
        for (query, expected) in cases {
            let ids = try await found(query)
            XCTAssertEqual(ids, expected, query)
        }
    }

    func testQueryIsClampedAndAWhitespaceQueryIsNoQuery() async throws {
        XCTAssertEqual(HistoryCleanupScope.queryLimit, 150)
        let limit = String(repeating: "a", count: 150)
        let full = try await add(limit)
        try await add(String(repeating: "a", count: 149))
        let secret = try await add("sample", type: .credential)

        var scope = HistoryCleanupScope()
        scope.query = limit + "zzz"
        XCTAssertEqual(scope.query, limit)
        scope.query.append("tail")
        XCTAssertEqual(scope.query, limit)
        let clamped = try await preview(scope)
        XCTAssertEqual(clamped.records.map(\.id), [full])

        for blank in ["", "   ", " \n\t "] {
            scope.query = blank
            XCTAssertEqual(scope.searchText, "")
            XCTAssertFalse(scope.usesPatterns)
            let result = try await preview(scope)
            XCTAssertEqual(result.records.count, 3)
            XCTAssertTrue(result.records.contains { $0.id == secret })
        }
    }

    func testFiveThousandRowsStayUsableAndARevokedPassStopsEarly() async throws {
        for index in 0..<5000 {
            try await add("synthetic row \(index)", type: index % 10 == 0 ? .credential : .text,
                          app: "App \(index % 7)", capturedAt: now.addingTimeInterval(-Double(index)))
        }
        let clock = ContinuousClock()
        var start = clock.now
        let everything = try await preview()
        let unfiltered = start.duration(to: clock.now)
        var scope = HistoryCleanupScope()
        scope.query = "*row 49??"
        start = clock.now
        let matched = try await preview(scope)
        let queried = start.duration(to: clock.now)
        print("Cleanup preview of 5,000 rows: unfiltered \(unfiltered), query \(queried)")
        XCTAssertEqual(everything.records.count, 5000)
        XCTAssertEqual(matched.records.count, 90)
        XCTAssertLessThan(unfiltered, .seconds(15))
        XCTAssertLessThan(queried, .seconds(15))

        let checks = OSAllocatedUnfairLock(initialState: 0)
        do {
            _ = try await store.cleanupPreview(scope: scope, now: now) {
                checks.withLock { count in
                    count += 1
                    return count <= 3
                }
            }
            XCTFail("A revoked pass must not return records")
        } catch is CancellationError {}
        XCTAssertLessThanOrEqual(checks.withLock { $0 }, 5)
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
        let filtered = try await found("*")
        XCTAssertEqual(filtered, [intact])
        let text = try await found("fixture")
        XCTAssertEqual(text, [intact])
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
        sensitiveQuery.query = "*.txt"
        let named = try await preview(sensitiveQuery)
        XCTAssertEqual(named.records.map(\.id), [proxy.id])
        var scope = HistoryCleanupScope()
        scope.types = [reference.primaryType]
        scope.proxies = true
        scope.query = "*.txt"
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
