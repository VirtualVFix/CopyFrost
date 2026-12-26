// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

final class PolishPreviewTests: XCTestCase {
    @MainActor
    func testOnlyVerifiedAutomaticSecretsGetAnAutomaticLabel() {
        XCTAssertEqual(PreviewRetention.origin(.manual), "Marked by you")
        XCTAssertEqual(PreviewRetention.origin(.automatic), "Detected automatically")
        XCTAssertEqual(PreviewRetention.origin(.legacy), "Origin unknown")
        XCTAssertEqual(PreviewRetention.origin(nil), "Origin unknown")
    }

    func testPreviewStylesWebAddressesWithoutMakingExternalLinks() {
        let text = "Review https://example.invalid/notes/12. Open locally."
        let colored = PreviewText.styled(text, syntax: nil)
        XCTAssertEqual(String(colored.characters), text)
        XCTAssertTrue(colored.runs.contains {
            $0.foregroundColor == Color.accentColor &&
                String(colored[$0.range].characters) == "https://example.invalid/notes/12"
        })
        XCTAssertTrue(colored.runs.allSatisfy { $0.link == nil })
    }

    @MainActor
    func testEditorPrefersDetectedSyntaxUnlessDocumentIsExplicitlyMarkdown() {
        let row = HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                             capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                             byteSize: 4, preview: "Note", labels: [], hasPlainText: true)
        let file = HistoryRow(id: UUID(), primaryType: .file, sourceBundleID: nil, sourceAppName: nil,
                              capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                              byteSize: 0, preview: "", labels: [], hasFileURL: true)
        for source in ["# Setup\ndef start():\n    pass", "def __init__(self):\n    pass"] {
            XCTAssertTrue(PreviewText.markdown(source))
            let edited = PreviewEditor.draftPreview(source, row: row, documentIsMarkdown: nil)
            XCTAssertEqual(edited.syntax, .python)
            XCTAssertFalse(edited.markdown)

            let document = PreviewEditor.draftPreview(source, row: file, documentIsMarkdown: true)
            XCTAssertTrue(document.markdown)
            XCTAssertNil(document.syntax)
        }
        let note = "# Notes\n- Item"
        let automatic = PreviewEditor.draftPreview(note, row: row, documentIsMarkdown: nil)
        let plainFile = PreviewEditor.draftPreview(note, row: file, documentIsMarkdown: false)
        XCTAssertTrue(automatic.markdown)
        XCTAssertFalse(plainFile.markdown)
    }

    func testMediaSummaryIncludesOnlyMeasuredDuration() {
        var metadata = MediaMetadata(fileName: nil, byteCount: 4000, format: "MP4")
        metadata.width = 640
        metadata.height = 360
        metadata.frameRate = 24
        metadata.sampleRate = 48_000
        XCTAssertTrue(metadata.summary.contains("640 × 360 px"))
        XCTAssertFalse(metadata.summary.contains(":"))
        metadata.duration = 67.8
        XCTAssertEqual(metadata.summary, "MP4 · 4 KB · 1:07")
        XCTAssertTrue(metadata.details.contains("640 × 360 px") && metadata.details.contains("24.00 FPS"))
    }

    func testDataKeysAndValuesHaveDistinctStylesWithoutChangingSearchOffsets() throws {
        let source = #"{"café": "café"}"#
        let styled = PreviewText.styled(source, syntax: .json, search: "CAFÉ")
        XCTAssertTrue(String(styled.characters).utf8.elementsEqual(source.utf8))
        let hits = styled.runs.filter { run in
            let background: Color? = run.backgroundColor
            return background != nil
        }
        XCTAssertEqual(hits.map { String(styled.characters[$0.range]) }, ["café", "café"])
        let colors: [Color] = hits.compactMap { $0.foregroundColor }
        XCTAssertEqual(colors.count, 2)
        XCTAssertNotEqual(try XCTUnwrap(colors.first), try XCTUnwrap(colors.last))
    }

    func testSwiftCommentsAreItalicButQuotedSlashesAreNot() {
        let source = #"let value = "// sample" // comment"#
        let styled = PreviewText.styled(source, syntax: .swift)
        XCTAssertTrue(String(styled.characters).utf8.elementsEqual(source.utf8))
        let italic = styled.runs.filter { $0.inlinePresentationIntent?.contains(.emphasized) == true }
        XCTAssertEqual(italic.map { String(styled.characters[$0.range]) }, ["// comment"])
    }
}
#endif
