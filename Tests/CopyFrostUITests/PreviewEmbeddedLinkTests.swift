// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
@testable import CopyFrostUI

@MainActor
final class PreviewEmbeddedLinkTests: XCTestCase {
    func testAddressOnItsOwnLineInANoteRequestsReviewOnlyOnActivation() throws {
        let address = "https://example.org/review/42"
        let note = "First paragraph.\n\nReady for review.\n\(address)\n\nComments welcome."
        var requests: [String] = []
        let view = PreviewTextView(source: note, syntax: nil, markdown: false,
                                   openEmbeddedLink: { requests.append($0) })
        let links = try XCTUnwrap(view.embeddedLinks)
        XCTAssertTrue(view.selectable)
        XCTAssertTrue(String(links.content.characters).utf8.elementsEqual(note.utf8))
        XCTAssertTrue(requests.isEmpty)
        links.activate(0)
        XCTAssertEqual(requests, [address])
        XCTAssertTrue(PreviewText.containsEmbeddedLink(address, in: note))
        let updated = note.replacingOccurrences(of: address, with: address + "0")
        XCTAssertFalse(PreviewText.containsEmbeddedLink(address, in: updated))
    }

    func testMixedTextPreservesSearchAcrossTheURLAndReturnsEachRawSpelling() throws {
        let first = "HTTPS://example.invalid/a%2Fb?x=1&y=two#part"
        let second = "http://example.invalid/draft"
        let source = "🪺  See \(first),\tthen (\(second)).\r\nAgain \(first)!"
        var requests: [String] = []
        let view = PreviewTextView(source: source, syntax: nil, markdown: false, search: "SEE https://ex",
                                   openEmbeddedLink: { requests.append($0) })
        let links = try XCTUnwrap(view.embeddedLinks)
        let content = links.content
        XCTAssertTrue(String(content.characters).utf8.elementsEqual(source.utf8))
        XCTAssertTrue(content.runs.allSatisfy { $0.link == nil })
        let highlighted = content.runs.filter { run in
            let color: Color? = run.backgroundColor
            return color != nil
        }.map { String(content.characters[$0.range]) }.joined()
        XCTAssertEqual(highlighted, "See HTTPS://ex")
        let underlined = content.runs.filter { run in
            let style: Text.LineStyle? = run.underlineStyle
            return style != nil
        }.map { String(content.characters[$0.range]) }.joined()
        // The search mark has its own underline, so "See " is underlined too.
        XCTAssertEqual(underlined, "See " + first + second + first)
        for index in [1, 0, 2, -1, 3] { links.activate(index) }
        XCTAssertEqual(requests, [second, first, first])
    }

    func testMembershipRequiresAWholeCurrentByteExactMatch() {
        let raw = "https://example.invalid/cafe\u{301}/%2f"
        let source = "Read \(raw)."
        XCTAssertTrue(PreviewText.containsEmbeddedLink(raw, in: source))
        for other in [raw + ".", raw + " ", String(raw.dropLast()), raw.uppercased(),
                      raw.precomposedStringWithCanonicalMapping, "https://example.invalid"] {
            XCTAssertFalse(PreviewText.containsEmbeddedLink(other, in: source))
        }
        XCTAssertFalse(PreviewText.containsEmbeddedLink(raw, in: "Read \(raw)/more."))
        XCTAssertFalse(PreviewText.containsEmbeddedLink(raw, in: "Removed."))
    }

    func testOnlyOrdinarySelectableTextCanActivateEmbeddedAddresses() {
        let text = "Review https://example.invalid/page"
        let review: (String) -> Void = { _ in XCTFail("Unexpected activation") }
        let views = [
            PreviewTextView(source: text, syntax: nil, markdown: false),
            PreviewTextView(source: text, syntax: nil, markdown: false, sensitive: true, openEmbeddedLink: review),
            PreviewTextView(source: text, syntax: nil, markdown: false, block: true, openEmbeddedLink: review),
            PreviewTextView(source: text, syntax: nil, markdown: true, openEmbeddedLink: review),
            PreviewTextView(source: text, syntax: .swift, markdown: false, openEmbeddedLink: review),
            PreviewTextView(source: text, syntax: nil, markdown: false, openEmbeddedLink: review, isCode: true),
            PreviewTextView(source: text, syntax: nil, markdown: false, openEmbeddedLink: review, inEditor: true),
            PreviewTextView(source: text, syntax: nil, markdown: false, openEmbeddedLink: review, selectable: false),
            PreviewTextView(source: text, syntax: nil, markdown: false, openLink: {}, openEmbeddedLink: review)
        ]
        for view in views { XCTAssertNil(view.embeddedLinks) }
    }

    func testMarkupUnsupportedSchemesAndUnboundedInputStayInert() {
        let raw = "https://example.invalid/page"
        for source in ["[Page](\(raw))", "See <a href=\"\(raw)\">page</a>", "<img src=\"\(raw)\">",
                       "let address = \"\(raw)\"", "`\(raw)`", String(repeating: " ", count: 128 * 1024) + raw] {
            XCTAssertFalse(PreviewText.containsEmbeddedLink(raw, in: source))
        }
        for value in ["file:///tmp/sample", "mailto:test@example.invalid", "ftp://example.invalid",
                      "https:///missing-host", "xhttps://example.invalid"] {
            XCTAssertFalse(PreviewText.containsEmbeddedLink(value, in: "Read \(value)"))
        }
        let many = (0...128).map { "https://example.invalid/\($0)" }.joined(separator: " ")
        XCTAssertTrue(PreviewText.containsEmbeddedLink("https://example.invalid/127", in: many))
        XCTAssertFalse(PreviewText.containsEmbeddedLink("https://example.invalid/128", in: many))
    }
}
#endif
