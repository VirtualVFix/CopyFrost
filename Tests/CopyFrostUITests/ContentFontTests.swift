// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
import CryptoKit
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class ContentFontTests: XCTestCase {
    func testHistoryRowGrowsAndReturnsToItsOriginalHeightWhenSettingsChange() throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto))
        let row = HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                             capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                             byteSize: 64, preview: String(repeating: "Sample text ", count: 10), labels: [])
        model.selectedID = row.id
        let panel = HistoryPanelView(viewModel: model)
        func height() -> CGFloat {
            let view = panel.historyRow(row).frame(width: 340).fixedSize(horizontal: false, vertical: true)
            return NSHostingView(rootView: view).fittingSize.height
        }

        let original = height()
        XCTAssertGreaterThan(original, 0)
        let large = Data(#"{"contentFontSize":20}"#.utf8)
        model.setSettings(try JSONDecoder().decode(AppSettings.self, from: large))
        XCTAssertGreaterThan(height(), original)
        model.setSettings(.default)
        XCTAssertEqual(height(), original)
    }

    func testFontResetCommitsOnceAndPreservesOtherPreferences() {
        var expected = AppSettings.default
        expected.rowDensity = .rich
        expected.renderMarkdown = false
        expected.maskRecords = true
        var settings = expected
        settings.contentFont = .rounded
        settings.contentFontSize = 20
        var writes = 0
        let controls = ContentFontControls(settings: Binding(get: { settings }, set: {
            writes += 1
            settings = $0
        }))
        controls.reset()
        XCTAssertEqual(writes, 1)
        XCTAssertEqual(settings, expected)
    }

    func testSampleReflectsLiveSizeInTheNarrowViewOptionsPopover() {
        var settings = AppSettings.default
        let controls = ContentFontControls(settings: Binding(get: { settings }, set: { settings = $0 }))
        func sampleWidth() -> CGFloat {
            NSHostingView(rootView: controls.sample.fixedSize()).fittingSize.width
        }
        let original = sampleWidth()
        settings.contentFont = .monospaced
        settings.contentFontSize = 20
        XCTAssertGreaterThan(sampleWidth(), original)
        let viewport = CGSize(width: 336, height: 390)
        let size = NSHostingController(rootView: controls).sizeThatFits(in: viewport)
        XCTAssertLessThanOrEqual(size.width, viewport.width)
        controls.reset()
        XCTAssertEqual(sampleWidth(), original)
    }

    func testCaptionFaceChangesProseButPreservesCodeDataAndRecordingMask() {
        func width(_ type: PrimaryType, _ font: ContentFont, masked: Bool = false) -> CGFloat {
            let row = HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: nil,
                                 capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                                 byteSize: 10, preview: "iiiiiiiiii", labels: [])
            let caption = ClipCaption(row: row, masked: masked, revealedText: nil, fragments: nil)
                .environment(\.contentTypography, ContentTypography(font: font, size: 18))
                .fixedSize()
            return NSHostingView(rootView: caption).fittingSize.width
        }
        let mono = width(.text, .monospaced)
        XCTAssertGreaterThan(mono, width(.text, .rounded))
        XCTAssertEqual(width(.code, .rounded), mono)
        XCTAssertEqual(width(.data, .serif), mono)
        // Mask dots follow the chosen face but never the record's type.
        let dots = width(.text, .serif, masked: true)
        XCTAssertEqual(width(.code, .serif, masked: true), dots)
        XCTAssertEqual(width(.data, .serif, masked: true), dots)
    }

    func testCaptionOffsetsAndFixedPitchOverrideAtBothSizeLimits() {
        for size in [11, 13, 20] {
            var settings = AppSettings.default
            settings.contentFont = .serif
            settings.contentFontSize = size
            let typography = ContentTypography(settings)
            for (density, offset) in [(RowDensity.compact, -1), (.comfortable, 0), (.rich, 1)] {
                let base = RowDensityMetrics.forDensity(density).previewFontSize
                XCTAssertEqual(typography.font(at: base), .system(size: CGFloat(size + offset), design: .serif))
                XCTAssertEqual(typography.font(at: base, monospaced: true),
                               .system(size: CGFloat(size + offset), design: .monospaced))
            }
            XCTAssertEqual(typography.font(at: 12), .system(size: CGFloat(size - 1), design: .serif))
            XCTAssertEqual(typography.font(at: 11.5), .system(size: CGFloat(size) - 1.5, design: .serif))
        }
    }

    func testEditorReadsInTheContentFontAndKeepsCodeFixedPitch() {
        let original = ContentTypography(.default)
        XCTAssertEqual(original.sourceFont(isCode: false), .system(size: 12, design: .monospaced))
        XCTAssertEqual(original.editorFont(isCode: false), .systemFont(ofSize: 13))
        XCTAssertEqual(original.editorFont(isCode: true), .monospacedSystemFont(ofSize: 13, weight: .regular))

        var settings = AppSettings.default
        settings.contentFont = .rounded
        settings.contentFontSize = 18
        let typography = ContentTypography(settings)
        XCTAssertEqual(typography.sourceFont(isCode: false), .system(size: 17, design: .rounded))
        XCTAssertEqual(typography.sourceFont(isCode: true), .system(size: 17, design: .monospaced))
        XCTAssertEqual(typography.editorFont(isCode: false).pointSize, 18)
        XCTAssertNotEqual(typography.editorFont(isCode: false), typography.editorFont(isCode: true))
        XCTAssertEqual(typography.editorFont(isCode: true), .monospacedSystemFont(ofSize: 18, weight: .regular))
    }
}
#endif
