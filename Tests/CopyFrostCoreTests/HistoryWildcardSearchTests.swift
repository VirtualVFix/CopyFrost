// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import GRDB
import XCTest
@testable import CopyFrostCore

final class HistoryWildcardSearchTests: ClipStoreTestCase {
    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    func testLiteralFindsInfixButStarStartsAtBeginningOfField() async throws {
        let exact = try await insertTextItem("text")
        let first = try await insertTextItem("Text1")
        let second = try await insertTextItem("TEXT2")
        let infix = try await insertTextItem("2text")
        let token = try await insertTextItem("2 text")
        let line = try await insertTextItem("other\ntext3")

        let literal = try await query.panelPage(needle: "tEXt", now: now)
        XCTAssertEqual(Set(literal.rows.map(\.id)), [exact, first, second, infix, token, line])
        let prefix = try await query.panelPage(needle: "tEXt*", now: now)
        XCTAssertEqual(Set(prefix.rows.map(\.id)), [exact, first, second])
    }

    func testOneUnicodeCharacterAndEscapedSignsWithLiteralPunctuation() async throws {
        let single = try await insertTextItem("Cafe\u{301}雪.[1]+")
        try await insertTextItem("Café.[1]+")
        try await insertTextItem("Café雪雪.[1]+")
        try await insertTextItem("Café雪x1")
        let signs = try await insertTextItem(#"a*?\b.end"#)
        try await insertTextItem(#"axy\b.end"#)

        let one = try await query.panelPage(needle: "CAFÉ?.[1]+", now: now)
        XCTAssertEqual(one.rows.map(\.id), [single])
        let escaped = try await query.panelPage(needle: #"a\*\?\\b.*"#, now: now)
        XCTAssertEqual(escaped.rows.map(\.id), [signs])
    }

    func testIndexedSuffixBeyondPreviewIsCheckedBeforeCountingAndPaging() async throws {
        let body = String(repeating: "x", count: 200)
        let older = try await insertTextItem(body + "finish", capturedAt: now.addingTimeInterval(-3))
        let newer = try await insertTextItem(body + "FINISH", capturedAt: now.addingTimeInterval(-2))
        try await insertTextItem(body + "finish later", capturedAt: now.addingTimeInterval(-1))
        let index = SearchIndex()
        let entries = try await query.indexableEntries(now: now)
        await index.rebuildIfNeeded { entries }
        let literal = await index.matchingIDs(for: "finish")
        XCTAssertEqual(literal?.count, 3)

        let ids = await index.matchingIDs(for: "*finish")
        let first = try await query.panelPage(limit: 1, needle: "*finish", contentIDs: ids, now: now)
        let next = try await query.panelPage(limit: 1, offset: 1, needle: "*finish", contentIDs: ids, now: now)
        XCTAssertEqual(first.total, 2)
        XCTAssertEqual(first.rows.map(\.id), [newer])
        XCTAssertEqual(next.rows.map(\.id), [older])
    }

    func testFallbackUsesFieldEndInsteadOfTruncatedPreview() async throws {
        let match = try await insertTextItem(String(repeating: "x", count: 200) + "finish")
        let decoy = try await insertTextItem(String(repeating: "x", count: 140 - "finish".count) + "finish later")
        let unfiltered = try await query.panelPage(now: now)
        XCTAssertTrue(unfiltered.rows.contains { $0.id == decoy && $0.preview.hasSuffix("finish") })

        let page = try await query.panelPage(needle: "*finish", now: now)
        XCTAssertEqual(page.rows.map(\.id), [match])
    }

    func testIndexNarrowsCandidatesWithoutLosingAnUnindexedSuffix() async throws {
        let prefix = String(repeating: "x", count: SearchIndex.indexedTextBudget)
        let long = try await insertTextItem(prefix + "résumé")
        let short = try await insertTextItem("re\u{301}sume\u{301}")
        try await insertTextItem("unrelated")
        let entries = try await query.indexableEntries(now: now)
        let index = SearchIndex()
        await index.rebuildIfNeeded { entries }
        let candidates = await index.matchingIDs(for: "*RÉSUMÉ")
        XCTAssertEqual(candidates, [short, long])
        let page = try await query.panelPage(needle: "*RÉSUMÉ", contentIDs: candidates, now: now)
        XCTAssertEqual(Set(page.rows.map(\.id)), [short, long])
        let metadata = await index.matchingIDs(for: "partial")
        XCTAssertEqual(metadata, [])
        let scan = await index.matchingIDs(for: "*é")
        XCTAssertNil(scan)
    }

    func testFilenameAndOCRMatchIndependentlyAndPlainTextWins() async throws {
        let bytes = Data([1, 2, 3])
        let image = ClipItem(
            contentRefs: [ContentRef(uti: PasteboardUTI.png, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: .image, capturedAt: now, byteSize: bytes.count, contentHash: Self.randomHash(),
            encryption: EncryptionMetadata(keyID: crypto.keyID), fileName: "Example.png"
        )
        try await store.insert(image)
        let plain = try await insertTextItem("ordinary", capturedAt: now)
        for id in [image.id, plain] {
            let attached = try await store.attachOCRText(itemID: id, text: "Sample receipt", now: now)
            XCTAssertTrue(attached)
        }
        let names = try await query.panelPage(needle: "*.PNG", contentIDs: [], now: now)
        XCTAssertEqual(names.rows.map(\.id), [image.id])
        let ocr = try await query.panelPage(needle: "sample*receipt", now: now)
        XCTAssertEqual(ocr.rows.map(\.id), [image.id])
        XCTAssertEqual(ocr.rows.first?.preview, "")
        let mixed = try await query.panelPage(needle: "Example*receipt", now: now)
        XCTAssertEqual(mixed.total, 0)
        let secured = try await store.reclassifyAsCredential(id: image.id, now: now)
        XCTAssertTrue(secured)
        let hidden = try await query.panelPage(needle: "*.png", contentIDs: [image.id], now: now)
        XCTAssertEqual(hidden.total, 0)
    }

    func testWildcardExcludesProtectedSourcesStaleHitsAndRecordingMaskedRows() async throws {
        let visible = try await insertTextItem("ordinary", sourceAppName: "Notebook")
        let credential = try await insertTextItem("Notes", primaryType: .credential, sourceAppName: "Note*")
        let redacted = try await insertTextItem("Notes", redacted: true, sourceAppName: "Notes")
        let labelled = try await insertTextItem("Notes", labels: [.apiKey], sourceAppName: "Notes")
        let stale: Set<UUID> = [credential, redacted, labelled]

        let ordinary = try await query.panelPage(needle: "book", contentIDs: [], now: now)
        XCTAssertEqual(ordinary.rows.map(\.id), [visible])
        let page = try await query.panelPage(needle: "Note*", contentIDs: stale, now: now)
        XCTAssertEqual(page.rows.map(\.id), [visible])
        XCTAssertEqual(page.total, 1)
        let masked = try await query.panelPage(needle: "*", contentIDs: [visible], includePreviews: false, now: now)
        XCTAssertEqual(masked.total, 0)
    }

    func testWildcardCannotFindSourceHiddenByUnreadablePreview() async throws {
        let visible = try await insertTextItem("ordinary", sourceAppName: "Notebook")
        let unreadable = try await insertTextItem("broken", sourceAppName: "Notebook")
        try await store.dbQueue.write { db in
            try db.execute(sql: "UPDATE payloads SET ciphertext = ? WHERE item_id = ?",
                           arguments: [Data(repeating: 0, count: 6), unreadable.uuidString])
        }
        let unfiltered = try await query.panelPage(now: now)
        XCTAssertTrue(unfiltered.rows.contains { $0.id == unreadable && $0.unreadable && $0.sourceAppName == nil })
        let page = try await query.panelPage(needle: "Note*", contentIDs: [], now: now)
        XCTAssertEqual(page.rows.map(\.id), [visible])
        XCTAssertEqual(page.total, 1)
    }
}
