// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import GRDB
import XCTest
@testable import CopyFrostCore

final class CN84ActivityFilterPageTests: ClipStoreTestCase {
    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    func testMediaOverlapsAudioAndVideoAfterSearchBeforePaging() async throws {
        let audio = try await insertTextItem("sample one", primaryType: .music, capturedAt: now.addingTimeInterval(-2))
        let video = try await insertTextItem("sample two", primaryType: .video, capturedAt: now.addingTimeInterval(-1))
        try await insertTextItem("unrelated", primaryType: .video, capturedAt: now)
        try await insertTextItem("sample expired", primaryType: .music, capturedAt: now.addingTimeInterval(-4),
                                 expiresAt: now.addingTimeInterval(-3))

        let first = try await query.panelPage(limit: 1, needle: "sample", now: now)
        let next = try await query.panelPage(limit: 1, offset: 1, needle: "sample", now: now)
        XCTAssertEqual(first.rows.map(\.id), [video])
        XCTAssertEqual(next.rows.map(\.id), [audio])
        XCTAssertEqual(first.counts, [.music: 1, .video: 1])
        XCTAssertEqual(first.total, 2)

        let counts = first.activityCounts
        XCTAssertEqual(counts["all"], 2)
        XCTAssertEqual(counts["media"], 2)
        XCTAssertEqual(counts["video"], 1)
        XCTAssertEqual(counts["audio"], 1)
        XCTAssertNil(counts["music"])
        XCTAssertEqual(next.activityCounts, counts)
    }

    func testProtectedRowsBelongOnlyToAllAndSecretsEvenWhenPinnedAndRecent() async throws {
        let hidden = try await insertTextItem("sample", primaryType: .video, labels: [.apiKey],
                                              sourceAppName: "Example", capturedAt: now, pinned: true)
        try await insertTextItem("ordinary", primaryType: .personalInfo, capturedAt: now.addingTimeInterval(-7200))
        let page = try await query.panelPage(now: now)
        let row = try XCTUnwrap(page.rows.first { $0.id == hidden })
        XCTAssertTrue(row.isProtected && row.preview.isEmpty && row.sourceAppName == nil)
        XCTAssertEqual(page.counts, [.credential: 1, .personalInfo: 1])

        let counts = page.activityCounts
        XCTAssertEqual(counts["all"], 2)
        XCTAssertEqual(counts["secret"], 1)
        XCTAssertEqual(counts["personal"], 1)
        for id in ["video", "media", "pinned", "recent"] {
            XCTAssertEqual(counts[id, default: 0], 0, id)
        }
        let masked = try await query.panelPage(includePreviews: false, now: now)
        XCTAssertEqual(masked.total, 2)
        XCTAssertTrue(masked.activityCounts.isEmpty)
    }

    func testJSONSelectedBeforeOffsetAndLimitWithCountsAcrossAllMatches() async throws {
        let old = try await insertTextItem(#"{"sample":1}"#, primaryType: .data, capturedAt: now.addingTimeInterval(-3))
        let new = try await insertTextItem(#"["sample"]"#, primaryType: .data, capturedAt: now.addingTimeInterval(-2))
        try await insertTextItem("sample", primaryType: .data, capturedAt: now.addingTimeInterval(-1))
        try await insertTextItem(#"{"other":2}"#, primaryType: .data, capturedAt: now)
        let context = ActivityFilterContext(selectedID: "json", orderedIDs: ["data", "json"])
        let first = try await query.panelPage(limit: 1, needle: "sample", now: now, activity: context)
        let second = try await query.panelPage(limit: 1, offset: 1, needle: "sample", now: now, activity: context)
        XCTAssertEqual(first.rows.map(\.id), [new])
        XCTAssertEqual(second.rows.map(\.id), [old])
        XCTAssertEqual(first.rows.first?.quickNumber, 3)
        XCTAssertEqual(first.activityCounts, second.activityCounts)
        XCTAssertEqual(first.activityCounts["data"], 3)
        XCTAssertEqual(first.activityCounts["json"], 2)
        XCTAssertEqual(first.activityCounts["all"], 3)
        XCTAssertEqual(first.total, 3)
        XCTAssertEqual(first.snapshot, second.snapshot)
    }

    func testSingleWinnerUsesActiveListThenCatalogAndNeverDuplicatesTemporarySelection() async throws {
        let id = try await insertTextItem(#"{"key":1}"#, primaryType: .data, capturedAt: now)
        func page(_ selected: String, _ order: [String]) async throws -> HistoryPage {
            try await query.panelPage(now: now, activity: .init(selectedID: selected, orderedIDs: order,
                                                              allowsMultiple: false))
        }
        let json = try await page("json", ["data", "json"])
        XCTAssertEqual(json.rows.map(\.id), [id])
        XCTAssertEqual(json.activityCounts, ["all": 1, "json": 1])
        let temporary = try await page("json", ["data"])
        XCTAssertTrue(temporary.rows.isEmpty)
        XCTAssertEqual(temporary.activityCounts, ["all": 1, "data": 1])
        let fallback = try await page("all", [])
        XCTAssertEqual(fallback.rows.map(\.id), [id])
        XCTAssertEqual(fallback.activityCounts, json.activityCounts)
    }

    func testTieOrderCustomRulesAndCompleteTextBeyondPreview() async throws {
        let value = String(repeating: "x", count: 200) + "Review1"
        let id = try await insertTextItem(value, sourceAppName: "Notes", capturedAt: now)
        try await insertTextItem(value, sourceAppName: "Other Notes", capturedAt: now)
        let a = ActivityFilterRule(name: "First choice", conditions: [.init(.text, "*review?"), .init(.app, "Note*")])
        let b = ActivityFilterRule(name: "Second choice", conditions: [.init(.text, "review1"), .init(.app, "Note*")])
        let context = ActivityFilterContext(selectedID: b.id, orderedIDs: ["text", b.id, b.id, a.id],
                                            customRules: [a, b], allowsMultiple: false)
        let page = try await query.panelPage(now: now, activity: context)
        XCTAssertEqual(page.rows.map(\.id), [id])
        XCTAssertEqual(page.activityCounts, ["all": 2, b.id: 1, "text": 1])
        XCTAssertFalse(page.rows.first?.preview.contains("Review") == true)
        let multiple = try await query.panelPage(now: now, activity: .init(
            selectedID: nil, orderedIDs: [], customRules: [a, b]))
        XCTAssertEqual(multiple.activityCounts[a.id], 1)
        XCTAssertEqual(multiple.activityCounts[b.id], 1)
        XCTAssertEqual(multiple.activityCounts["text"], 2)
        XCTAssertEqual(multiple.rows.count, 2)
    }

    func testPrivateFieldsCannotParticipateInCustomRulesOrRecordingCounts() async throws {
        let visible = try await insertTextItem("TODO: sample", sourceAppName: "Notes", capturedAt: now)
        try await insertTextItem("TODO: sample", primaryType: .credential, sourceAppName: "Notes", capturedAt: now)
        try await insertTextItem("TODO: sample", redacted: true, sourceAppName: "Notes", capturedAt: now)
        try await insertTextItem("TODO: sample", labels: [.apiKey], sourceAppName: "Notes", capturedAt: now)
        try await insertTextItem("TODO: sample", primaryType: .personalInfo, sourceAppName: "Notes", capturedAt: now)
        let rule = ActivityFilterRule(name: "Review sample", logic: .any, conditions: [
            .init(.text, "TODO*"), .init(.app, "Note*"), .init(.pinned, "no")
        ])
        let context = ActivityFilterContext(selectedID: rule.id, orderedIDs: [rule.id], customRules: [rule])
        let page = try await query.panelPage(now: now, activity: context)
        XCTAssertEqual(page.rows.map(\.id), [visible])
        XCTAssertEqual(page.activityCounts[rule.id], 1)
        XCTAssertEqual(page.activityCounts["todo"], 1)
        XCTAssertEqual(page.activityCounts["secret"], 3)
        XCTAssertEqual(page.activityCounts["personal"], 1)
        XCTAssertEqual(page.activityCounts["all"], 5)
        let masked = try await query.panelPage(includePreviews: false, now: now, activity: context)
        XCTAssertTrue(masked.activityCounts.isEmpty && masked.rows.isEmpty)
    }

    func testLastHourTracksCaptureTimeAndReevaluatesAtBoundary() async throws {
        let id = try await insertTextItem("sample", capturedAt: now.addingTimeInterval(-3599))
        try await insertTextItem("older", capturedAt: now.addingTimeInterval(-3600), pinned: true)
        let context = ActivityFilterContext(selectedID: "recent", orderedIDs: ["recent"])
        let page = try await query.panelPage(now: now, activity: context)
        XCTAssertEqual(page.rows.map(\.id), [id])
        XCTAssertEqual(page.activityCounts["pinned"], 1)
        XCTAssertEqual(page.nextExpiry, now.addingTimeInterval(1))
        let later = try await query.panelPage(now: now.addingTimeInterval(1), activity: context)
        XCTAssertTrue(later.rows.isEmpty)
        XCTAssertEqual(later.total, 2)
    }

    func testActivityReadGatesPrecedeDecryptionEvenForOffPageCandidates() async throws {
        let ordinary = try await insertTextItem("sample", capturedAt: now)
        try await insertTextItem("sample", redacted: true, capturedAt: now)
        try await insertTextItem("sample", labels: [.apiKey], capturedAt: now)
        try await insertTextItem("sample", primaryType: .personalInfo, capturedAt: now)
        try await insertTextItem("sample", capturedAt: now.addingTimeInterval(-2), expiresAt: now.addingTimeInterval(-1))
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE payloads SET ciphertext = ?", arguments: [Data(repeating: 0, count: 6)])
        }
        let recorder = DecryptFailureSummaryRecorder()
        await query.setFailureSink { recorder.record($0) }
        let context = ActivityFilterContext(selectedID: "json", orderedIDs: ["json"])
        _ = try await query.panelPage(limit: 0, now: now)
        _ = try await query.panelPage(includePreviews: false, now: now, activity: context)
        XCTAssertTrue(recorder.summaries.isEmpty)
        let page = try await query.panelPage(now: now, activity: context)
        XCTAssertTrue(page.rows.isEmpty)
        XCTAssertEqual(recorder.last?.itemIDs, [ordinary])
    }

    func testProxyUsesCapturedBasenameAndNeverTreatsTheReferenceAsText() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
        try Data("fixture".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let ref = try FileResolver().capture(url)
        let bytes = try ref.encoded()
        let item = ClipItem(
            contentRefs: [.init(uti: PasteboardUTI.fileReference, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: ref.primaryType, capturedAt: now, byteSize: bytes.count,
            contentHash: ref.fingerprint(using: crypto), encryption: .init(keyID: crypto.keyID)
        )
        try await store.insert(item)
        let file = ActivityFilterRule(name: "Read later", conditions: [
            .init(.fileName, "*.pdf"), .init(.fileExtension, "p?f"), .init(.proxy, "yes")
        ])
        let text = ActivityFilterRule(name: "Text only", conditions: [.init(.text, "*")])
        let context = ActivityFilterContext(selectedID: file.id, orderedIDs: [file.id], customRules: [file, text])
        let page = try await query.panelPage(now: now, activity: context)
        XCTAssertEqual(page.rows.map(\.id), [item.id])
        XCTAssertEqual(page.activityCounts["pdf"], 1)
        XCTAssertEqual(page.activityCounts["proxies"], 1)
        XCTAssertNil(page.activityCounts[text.id])
        let protected = try await store.reclassifyAsCredential(id: item.id, now: now)
        XCTAssertTrue(protected)
        let hidden = try await query.panelPage(now: now, activity: context)
        XCTAssertTrue(hidden.rows.isEmpty)
        XCTAssertEqual(hidden.activityCounts, ["all": 1, "secret": 1])
    }
}
