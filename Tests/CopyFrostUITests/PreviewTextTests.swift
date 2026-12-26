// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

final class PreviewTextTests: XCTestCase {
    func testSixLanguagesPreserveOriginalUTF8AndHaveNoActiveLinks() {
        let cases: [(TextSyntax, String)] = [
            (.swift, "let count = 2 // café\n"),
            (.python, "def double(x):\n    return x * 2\n"),
            (.html, "<main><a href='https://example.invalid'>link</a></main>"),
            (.json, "{\"count\": 2, \"valid\": true}"),
            (.yaml, "count: 2\r\nvalid: true"),
            (.xml, "<?xml version=\"1.0\"?><note>e\u{301}</note>")
        ]
        for (language, source) in cases {
            XCTAssertEqual(PreviewText.language(source), language)
            let styled = PreviewText.styled(source, syntax: language)
            XCTAssertTrue(String(styled.characters).utf8.elementsEqual(source.utf8))
            XCTAssertTrue(styled.runs.contains { run in
                let color: Color? = run.foregroundColor
                return color != nil
            })
            XCTAssertTrue(styled.runs.allSatisfy { $0.link == nil })
        }
    }

    func testLiteralSearchCrossesPunctuationAndColorBoundaries() {
        let source = "let café = 123"
        let styled = PreviewText.styled(source, syntax: .swift, search: "CAFÉ = 1")
        let matched = styled.runs.filter { run in
            let color: Color? = run.backgroundColor
            return color != nil
        }
            .map { String(styled.characters[$0.range]) }.joined()
        XCTAssertTrue(matched == "café = 1")
        XCTAssertTrue(String(styled.characters).utf8.elementsEqual(source.utf8))
        let missing = PreviewText.styled(source, syntax: .swift, search: ".*")
        XCTAssertFalse(missing.runs.contains { run in
            let color: Color? = run.backgroundColor
            return color != nil
        })
    }

    func testMarkdownFormatsHeadingsTasksQuotesAndCodeWithoutLoadingMarkup() {
        let text = "# Notes\r\n- [x] Done\r\n> Block\n```swift\nlet x = 1\n```\n<img src='https://example.invalid'>"
        XCTAssertTrue(PreviewText.markdown(text))
        let blocks = MarkdownBlock.parse(text)
        XCTAssertEqual(blocks.map(\.style), [.heading(1), .bullet, .quote, .code(.swift), .prose])
        XCTAssertTrue(blocks.last?.text.hasPrefix("<img") == true)
        XCTAssertFalse(PreviewText.markdown("Plain prose"))
    }

    func testMediaIdentityRejectsMismatchedRepresentationAndUnavailableReference() {
        func row(proxy: Bool, status: FileAvailability? = nil, protected: Bool = false) -> HistoryRow {
            HistoryRow(id: UUID(), primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                       capturedAt: Date(), expiresAt: nil, pinned: false, redacted: protected,
                       byteSize: 0, preview: "", labels: [], revision: UUID(), isProxy: proxy,
                       fileAvailability: status)
        }
        let bytes = HistoryMedia.inline(uti: PasteboardUTI.png, data: Data([1]))
        let normal = row(proxy: false)
        XCTAssertTrue(PreviewIdentity.matchesMedia(bytes, row: normal))
        XCTAssertFalse(PreviewIdentity.matchesMedia(bytes, row: row(proxy: true, status: .available)))
        XCTAssertFalse(PreviewIdentity.matchesMedia(bytes, row: row(proxy: false, protected: true)))
        XCTAssertNil(PreviewIdentity(row(proxy: true, status: .deleted), masked: false, revealed: false))
        XCTAssertNil(PreviewIdentity(normal, masked: true, revealed: false))
        XCTAssertNotNil(PreviewIdentity(normal, masked: true, revealed: true))
    }
}
#endif
