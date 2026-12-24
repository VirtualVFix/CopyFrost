// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import XCTest
import CopyNestCore
@testable import CopyNestUI

@MainActor
final class PolishTransformsTests: XCTestCase {
    func testCMYKWarningSurvivesReplacementConfirmation() throws {
        let cmyk = try TransformColorFormat.cmyk.convert("#0A84FF")
        let warning = "Approximate CMYK. No printer profile applied."
        XCTAssertTrue(TransformNotice.result.text(for: cmyk).contains(warning))
        let confirmation = TransformNotice.replacement.text(for: cmyk)
        XCTAssertTrue(confirmation.contains(warning))
        XCTAssertTrue(confirmation.contains("Nothing will be pasted."))
        XCTAssertTrue(confirmation.contains("removes old text formats"))
        XCTAssertTrue(confirmation.contains("may expire sooner"))
        XCTAssertFalse(confirmation.contains("expiration and attached media stay the same"))
        XCTAssertFalse(TransformNotice.replacement.text(for: "rgb(10, 132, 255)").contains(warning))
    }

    func testLongReviewUsesPlainTextWithinEngineByteLimit() {
        XCTAssertEqual(TransformTextPresentation("let count = 1"), .styled)
        let atLimit = String(repeating: "é", count: TransformLimits.bytes / 2)
        XCTAssertEqual(TransformTextPresentation(atLimit), .plain)
        XCTAssertEqual(TransformTextPresentation(atLimit + "x"), .oversized)
    }

    private func reviewSize(_ builtin: BuiltinTransform, original: String) -> CGSize {
        var options = TransformOptions()
        options.colorFormat = .cmyk
        let pane = TransformPreviewPane(
            original: original, transform: .builtin(builtin), options: options,
            onUse: { _, _ in XCTFail("Measuring a review must not use it") },
            onReplace: { _ in XCTFail("Measuring a review must not replace text") },
            onCancel: {}
        )
        return NSHostingView(rootView: pane.fixedSize()).fittingSize
    }

    func testReviewIdealSizeDistinguishesTerminalFromCompactColor() {
        let terminal = reviewSize(.terminalLayout, original: "- First. - Second.")
        let color = reviewSize(.colorFormat, original: "#0A84FF")
        XCTAssertGreaterThan(color.width, 0)
        XCTAssertLessThanOrEqual(terminal.height, 541)
        XCTAssertEqual(terminal, CGSize(width: 680, height: 541))
        XCTAssertEqual(color, CGSize(width: 550, height: 382))
    }

    func testWarningsLeaveRoomForTwoUsableScrollAreas() {
        for confirming in [false, true] {
            let viewport: CGFloat = confirming ? 348 : 373
            let sizes = TransformReviewHeights(viewport: viewport, terminal: true, color: false, confirming: confirming)
            let overhead: CGFloat = confirming ? 75 : 142
            XCTAssertGreaterThanOrEqual(sizes.original, 80)
            XCTAssertGreaterThanOrEqual(sizes.result, 130)
            XCTAssertLessThanOrEqual(sizes.original + sizes.result + overhead, viewport)
        }
        let small = TransformReviewHeights(viewport: 95, terminal: false, color: true, confirming: false)
        XCTAssertEqual(small.original, 40)
        XCTAssertEqual(small.result, 40)
    }

    func testTransformSheetFitsTheBodyAndReservesSpaceForAnError() {
        let base = TransformEditor.sheetHeight(code: false, document: 350, issue: 0, available: 740)
        let guide = TransformEditor.sheetHeight(code: false, document: 450, issue: 0, available: 740)
        let error = TransformEditor.sheetHeight(code: false, document: 350, issue: 36, available: 740)
        let short = TransformEditor.sheetHeight(code: true, document: 640, issue: 70, available: 630)
        XCTAssertEqual(base, 490)
        XCTAssertGreaterThanOrEqual(guide, 569)
        XCTAssertGreaterThanOrEqual(error, 515)
        XCTAssertLessThanOrEqual(short, 538)
    }

    func testTransformSheetNeverOutgrowsItsWindow() {
        for code in [false, true] {
            for document: CGFloat in [350, 640, 900] {
                for issue: CGFloat in [0, 70] {
                    let free = TransformEditor.sheetHeight(code: code, document: document, issue: issue,
                                                           available: 900)
                    let roomy = TransformEditor.sheetHeight(code: code, document: document, issue: issue,
                                                            available: 900, window: 1_200)
                    XCTAssertEqual(roomy, free, "A tall window keeps the present height")
                    let capped = TransformEditor.sheetHeight(code: code, document: document, issue: issue,
                                                             available: 900, window: 460)
                    XCTAssertLessThanOrEqual(capped, 460, "code \(code), document \(document), issue \(issue)")
                    XCTAssertGreaterThanOrEqual(capped, 320)
                    XCTAssertEqual(TransformEditor.sheetHeight(code: code, document: document, issue: issue,
                                                               available: 900, window: 200), 320)
                }
            }
        }
    }

    func testStepsSampleInputUsesTheFullEditorWidth() throws {
        let draft = TransformDraft()
        let host = NSHostingView(rootView: TransformEditor(config: .constant(.empty), initial: draft))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        func fields(in view: NSView) -> [NSTextView] {
            if let field = view as? NSTextView { return [field] }
            return view.subviews.flatMap { fields(in: $0) }
        }
        let sample = try XCTUnwrap(fields(in: host).first { $0.string == draft.sample })
        let width = try XCTUnwrap(sample.enclosingScrollView).frame.width
        XCTAssertGreaterThanOrEqual(width, 480)
        XCTAssertLessThanOrEqual(width, 540)
    }

    func testStepsEditorIsNarrowerThanCodeEditor() {
        func width(_ mode: RecipeMode) -> CGFloat {
            var draft = TransformDraft()
            draft.mode = mode
            let editor = TransformEditor(config: .constant(.empty), initial: draft)
            return NSHostingView(rootView: editor.fixedSize()).fittingSize.width
        }
        XCTAssertEqual(width(.code), 620)
        XCTAssertEqual(width(.steps), 540)
    }
}
