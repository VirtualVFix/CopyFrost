// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CryptoKit
@testable import CopyFrostCore
@testable import CopyFrostUI

final class HistoryCleanupTextTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_750_000_000)
    private let forbidden = ["Secret", "Personal", "VaultApp", "Vault-7", "hunter"]

    private struct Fixture {
        let store: ClipStore
        let crypto: CryptoBox

        @discardableResult
        func add(_ text: String, type: PrimaryType = .text, app: String? = nil, file: String? = nil,
                 pinned: Bool = false, capturedAt: Date) async throws -> UUID {
            let bytes = Data(text.utf8)
            let item = ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: type, sourceAppName: app, capturedAt: capturedAt, pinned: pinned, byteSize: bytes.count,
                contentHash: Data((0..<32).map { _ in UInt8.random(in: .min ... .max) }),
                encryption: .init(keyID: crypto.keyID), fileName: file
            )
            try await store.insert(item)
            return item.id
        }
    }

    private func fixture() throws -> Fixture {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        return Fixture(store: try ClipStore(databasePath: ":memory:", crypto: crypto), crypto: crypto)
    }

    private func review(_ box: Fixture, scope: HistoryCleanupScope = .allRecords,
                        only: Set<UUID>? = nil) async throws -> HistoryCleanupReview {
        let preview = try await box.store.cleanupPreview(scope: scope, now: base, ifCurrent: { true })
        return try box.store.reviewCleanup(preview: preview,
                                           selectedIDs: only ?? Set(preview.records.map(\.id)), ifCurrent: { true })
    }

    private func assertNothingRevealed(_ strings: [String], file: StaticString = #filePath, line: UInt = #line) {
        for string in strings {
            for word in forbidden {
                XCTAssertFalse(string.localizedCaseInsensitiveContains(word),
                               "\(word) appears in a protected label", file: file, line: line)
            }
        }
    }

    func testAProtectedRecordIsNamedGenericallyEvenIfItCarriesSourceFields() {
        for type in [PrimaryType.credential, .personalInfo] {
            let record = HistoryCleanupRecord(
                id: UUID(), revision: UUID(), capturedAt: base, type: type, pinned: true, isProxy: true,
                app: "VaultApp", file: "Vault-7.pem", excerpt: "hunter fixture", unreadable: true
            )
            XCTAssertEqual(CleanupText.title(record), "Protected item")
            XCTAssertEqual(CleanupText.detail(record), "Protected · \(CleanupText.day(base)) · Pinned")
            XCTAssertEqual(CleanupText.detail(record, exact: true),
                           "Protected · \(CleanupText.moment(base)) · Pinned")
            let breakdown = CleanupBreakdown([record, record])
            XCTAssertEqual(breakdown.label, "Protected item\u{00A0}2")
            XCTAssertEqual(breakdown.protectedCount, 2)
            XCTAssertTrue(breakdown.counts.isEmpty)
            assertNothingRevealed([CleanupText.title(record), CleanupText.detail(record),
                                   CleanupText.detail(record, exact: true), breakdown.label])
        }
    }

    func testAnOrdinaryRecordShowsItsOwnFields() {
        func record(file: String?, excerpt: String?, unreadable: Bool = false) -> HistoryCleanupRecord {
            HistoryCleanupRecord(id: UUID(), revision: UUID(), capturedAt: base, type: .code, pinned: false,
                                 isProxy: true, app: "Notes", file: file, excerpt: excerpt, unreadable: unreadable)
        }
        XCTAssertEqual(CleanupText.title(record(file: "a.swift", excerpt: "body")), "a.swift")
        XCTAssertEqual(CleanupText.title(record(file: nil, excerpt: "body")), "body")
        XCTAssertEqual(CleanupText.title(record(file: "", excerpt: "")), "Code")
        XCTAssertEqual(CleanupText.title(record(file: nil, excerpt: nil, unreadable: true)), "Can’t read this item")
        XCTAssertEqual(CleanupText.detail(record(file: nil, excerpt: "body")),
                       "Code · Notes · \(CleanupText.day(base)) · Proxy")
        XCTAssertEqual(CleanupText.detail(record(file: nil, excerpt: "body"), exact: true),
                       "Code · Notes · \(CleanupText.moment(base)) · Proxy")
    }

    /// History shows nothing about such a row except when it was copied and whether it is pinned.
    func testAnUnreadableRecordShowsOnlyItsDateAndPin() {
        for type in PrimaryType.allCases where type != .credential && type != .personalInfo {
            func record(pinned: Bool) -> HistoryCleanupRecord {
                HistoryCleanupRecord(id: UUID(), revision: UUID(), capturedAt: base, type: type, pinned: pinned,
                                     isProxy: true, app: "VaultApp", file: "Vault-7.pem", excerpt: "hunter fixture",
                                     unreadable: true)
            }
            XCTAssertEqual(CleanupText.title(record(pinned: false)), "Can’t read this item")
            XCTAssertEqual(CleanupText.detail(record(pinned: false)), CleanupText.day(base))
            XCTAssertEqual(CleanupText.detail(record(pinned: true)), CleanupText.day(base) + " · Pinned")
            XCTAssertEqual(CleanupText.detail(record(pinned: true), exact: true), CleanupText.moment(base) + " · Pinned")
            let breakdown = CleanupBreakdown([record(pinned: false), record(pinned: true)])
            XCTAssertEqual(breakdown.label, "Unreadable item\u{00A0}2", type.rawValue)
            XCTAssertTrue(breakdown.counts.isEmpty)
            XCTAssertEqual(CleanupText.proxies([record(pinned: false)]), "0 proxies")
        }
    }

    func testTypeChipsFollowTheFilterOrderAndLeaveOtherForLast() {
        XCTAssertEqual(CleanupText.chipTypes.map(CleanupText.typeName),
                       ["Text", "Links", "Images", "Code", "Data", "Secrets", "Personal", "Files", "Colors",
                        "Video", "Music"])
        XCTAssertEqual(Set(CleanupText.chipTypes).union([.other]), Set(PrimaryType.allCases))
    }

    func testReviewTextFromStoredRecordsNeverNamesAProtectedKindSourceOrContent() async throws {
        let box = try fixture()
        try await box.add("hunter fixture", type: .credential, app: "VaultApp", file: "Vault-7.pem", capturedAt: base)
        try await box.add("hunter fixture", type: .personalInfo, app: "VaultApp", file: "Vault-7.pem",
                          pinned: true, capturedAt: base)
        try await box.add("plain", app: "Notes", capturedAt: base)
        let stored = try await review(box)
        let protected = stored.records.filter(\.isProtected)
        XCTAssertEqual(protected.count, 2)
        let facts = CleanupText.facts(stored)
        var shown = protected.flatMap { [CleanupText.title($0), CleanupText.detail($0)] }
        shown += [CleanupBreakdown(stored.records).label, CleanupText.warning(stored),
                  CleanupText.protectedNote(stored.protectedCount),
                  CleanupText.reviewTitle(stored, unpinned: false), CleanupText.reviewNote(unpinned: false)]
        // "Included" counts protected records by that generic word only.
        shown += facts.map(\.value)
        assertNothingRevealed(shown)
        XCTAssertEqual(CleanupBreakdown(stored.records).label, "Text\u{00A0}1\u{00A0}· Protected item\u{00A0}2")
        XCTAssertEqual(facts.map(\.label), ["Selected", "Time", "Captured", "Types", "Included"])
        XCTAssertEqual(facts.map(\.value), [
            "3 items of 3", "All time", CleanupText.day(base), "Text\u{00A0}1\u{00A0}· Protected item\u{00A0}2",
            "1 pinned · 2 protected · 0 proxies"
        ])
        XCTAssertEqual(CleanupText.warning(stored),
                       "This selection includes pinned or protected items. This cannot be undone.")
    }

    func testSearchAndPeriodFactsAndAnOrdinaryWarning() async throws {
        let box = try fixture()
        try await box.add("needle one", capturedAt: base.addingTimeInterval(-3 * 86400))
        try await box.add("needle two", capturedAt: base.addingTimeInterval(-86400 / 2))
        try await box.add("other", capturedAt: base)
        var scope = HistoryCleanupScope()
        scope.query = "needle"
        let contains = try await review(box, scope: scope)
        var facts = CleanupText.facts(contains)
        XCTAssertEqual(facts.map(\.label), ["Selected", "Time", "Captured", "Types", "Search", "Match", "Included"])
        XCTAssertEqual(facts.map(\.value), [
            "2 items of 3", "All time",
            CleanupText.days(from: base.addingTimeInterval(-3 * 86400), through: base.addingTimeInterval(-86400 / 2)),
            "Text\u{00A0}2", "needle", "Contains in any field", "0 pinned · 0 protected · 0 proxies"
        ])
        XCTAssertEqual(CleanupText.warning(contains), "This cannot be undone.")

        scope.query = "need*"
        let wildcard = try await review(box, scope: scope)
        facts = CleanupText.facts(wildcard)
        XCTAssertEqual(facts.first { $0.label == "Match" }?.value, "Wildcard in any field")

        scope.query = ""
        scope.period = .olderThan(1, .days)
        let older = try await review(box, scope: scope)
        XCTAssertEqual(CleanupText.period(older), "Older than 1 day as of \(CleanupText.moment(base))")
        scope.period = .withinLast(2, .weeks)
        let recent = try await review(box, scope: scope)
        XCTAssertEqual(CleanupText.period(recent), "Within the last 2 weeks as of \(CleanupText.moment(base))")
    }

    func testTitlesNotesAndPluralForms() async throws {
        XCTAssertEqual(CleanupText.items(0), "0 items")
        XCTAssertEqual(CleanupText.items(1), "1 item")
        XCTAssertEqual(CleanupText.items(2), "2 items")
        XCTAssertEqual(CleanupText.items(2025), "2,025 items")

        let box = try fixture()
        let first = try await box.add("one", capturedAt: base)
        let second = try await box.add("two", capturedAt: base)
        try await box.add("three", capturedAt: base)
        let one = try await review(box, only: [first])
        let two = try await review(box, only: [first, second])
        let all = try await review(box)
        XCTAssertEqual(CleanupText.reviewTitle(one, unpinned: false), "Delete 1 item?")
        XCTAssertEqual(CleanupText.reviewTitle(two, unpinned: false), "Delete 2 items?")
        XCTAssertEqual(CleanupText.reviewTitle(all, unpinned: false), "Delete all 3 items?")
        XCTAssertEqual(CleanupText.reviewTitle(one, unpinned: true), "Remove 1 unpinned item?")
        XCTAssertEqual(CleanupText.reviewTitle(all, unpinned: true), "Remove 3 unpinned items?")
        XCTAssertEqual(CleanupText.reviewNote(unpinned: false),
                       "Only these History records will be removed. Original files and the current clipboard stay unchanged.")
        XCTAssertEqual(CleanupText.reviewNote(unpinned: true),
                       "This includes all unpinned records across all filters. Pinned records stay in History."
                           + " Original files and the current clipboard stay unchanged.")
        XCTAssertEqual(CleanupText.protectedNote(1), "Your selection includes 1 protected record. "
            + "Deleting the selection cannot be undone. Original files and the current clipboard stay unchanged.")
        XCTAssertEqual(CleanupText.protectedNote(2), "Your selection includes 2 protected records. "
            + "Deleting the selection cannot be undone. Original files and the current clipboard stay unchanged.")
    }

    func testPagesOfFiftyWithClampedIndexAndLabels() {
        let first = RecordPage(0, count: 2025)
        XCTAssertEqual(first.label, "1–50 of 2,025")
        XCTAssertEqual(first.range, 0..<50)
        XCTAssertEqual(first.last, 40)
        XCTAssertTrue(first.isPaged)
        let last = RecordPage(99, count: 2025)
        XCTAssertEqual(last.index, 40)
        XCTAssertEqual(last.range, 2000..<2025)
        XCTAssertEqual(last.label, "2,001–2,025 of 2,025")
        XCTAssertEqual(RecordPage(-3, count: 120).index, 0)
        XCTAssertEqual(RecordPage(1, count: 120).label, "51–100 of 120")
        XCTAssertFalse(RecordPage(0, count: 50).isPaged)
        XCTAssertTrue(RecordPage(0, count: 51).isPaged)
        XCTAssertEqual(RecordPage(4, count: 0).index, 0)
        XCTAssertTrue(RecordPage(4, count: 0).range.isEmpty)
    }

    func testLimitSummaryWordingAndReceipt() async throws {
        let box = try fixture()
        let old = base.addingTimeInterval(-10 * 86400), newer = base.addingTimeInterval(-5 * 86400)
        let secret = try await box.add("hunter fixture", type: .credential, app: "VaultApp",
                                       file: "Vault-7.pem", capturedAt: old)
        let code = try await box.add("body", type: .code, app: "Notes", capturedAt: newer)
        let personal = try await box.add("hunter fixture", type: .personalInfo, app: "VaultApp",
                                         capturedAt: newer.addingTimeInterval(1))
        for index in 0..<5 {
            try await box.add("kept \(index)", capturedAt: base.addingTimeInterval(Double(index)))
        }
        try await box.add("pinned", pinned: true, capturedAt: old)
        let plan = try await box.store.planCapacity(maxItems: 5)
        let summary = HistoryLimitSummary(plan, saved: 2000, needsAuthentication: true)
        XCTAssertEqual(summary.saved, 2000)
        XCTAssertEqual(summary.limit, 5)
        XCTAssertEqual(summary.removed, 3)
        XCTAssertEqual(summary.unpinnedKept, 5)
        XCTAssertEqual(summary.pinned, 1)
        XCTAssertEqual(summary.title, "Reduce History to 5 unpinned items?")
        XCTAssertEqual(summary.note, "Remove the 3 least recently seen unpinned items. Keep 5 unpinned and 1 pinned.")
        XCTAssertEqual(summary.facts.map(\.label), ["History limit", "Captured", "Types", "Protected"])
        XCTAssertEqual(summary.facts.map(\.value), [
            "2,000 → 5", CleanupText.days(from: old, through: newer.addingTimeInterval(1)),
            "Code\u{00A0}1\u{00A0}· Protected item\u{00A0}2", "2 · Verification required"
        ])
        XCTAssertEqual(summary.lines.map(\.id), [secret, code, personal])
        XCTAssertEqual(summary.lines.map(\.title), ["Protected item", "Code", "Protected item"])
        XCTAssertEqual(summary.lines.map(\.detail), [
            "Protected · \(CleanupText.day(old))", CleanupText.day(newer),
            "Protected · \(CleanupText.day(newer))"
        ])
        XCTAssertEqual(summary.receipt, "History limit set to 5. 3 items removed. 6 items remaining.")
        assertNothingRevealed([summary.title, summary.note, summary.receipt]
            + summary.facts.map(\.value) + summary.lines.flatMap { [$0.title, $0.detail] })

        let unverified = HistoryLimitSummary(plan, saved: 2000, needsAuthentication: false)
        XCTAssertEqual(unverified.facts.last?.value, "2")
        XCTAssertFalse(unverified.facts.contains { $0.value.contains("Verification") })

        let single = try await box.store.planCapacity(maxItems: 7)
        let one = HistoryLimitSummary(single, saved: 25, needsAuthentication: false)
        XCTAssertEqual(one.note, "Remove the 1 least recently seen unpinned item. Keep 7 unpinned and 1 pinned.")
        XCTAssertEqual(one.receipt, "History limit set to 7. 1 item removed. 8 items remaining.")
    }
}
