// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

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
        XCTAssertEqual(color, CGSize(width: 550, height: 385))
    }

    func testAFailedReviewIsAsTallAsItsContent() async throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let initial = Transform.builtin(.jsonPretty)
        let window = NSPanel(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let review = TransformReviewContainer(
            original: "{synthetic", initial: initial, options: .init(),
            transforms: TransformConfig.empty.availableTransforms(), canPaste: true,
            onUse: { _, _, _ in XCTFail("A failed result must not be used") },
            onReplace: { _, _ in XCTFail("A failed result must not replace text") },
            onCancel: {},
            onResize: { [weak window] size in
                if let window { TransformReviewContainer.resize(window, to: size) }
            }
        )
        TransformReviewContainer.install(review, in: window, initial: initial)
        window.orderFront(nil)
        defer {
            window.orderOut(nil)
            window.contentViewController = nil
        }
        // Header, footer and dividers 109, margins 29, caption and one line of text 63, gap 12, card 62.
        let fitted: CGFloat = 275
        for _ in 0..<100 where abs(window.frame.height - fitted) > 4 {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(window.frame.height, fitted, accuracy: 4)
        XCTAssertEqual(window.frame.width, 550)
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

    func testAShortOriginalLeavesItsRoomToTheResult() {
        func heights(_ needed: CGFloat) -> TransformReviewHeights {
            TransformReviewHeights(viewport: 316, terminal: false, color: false, confirming: false, needed: needed)
        }
        XCTAssertEqual(heights(.infinity).original + heights(.infinity).result, 241)
        XCTAssertEqual(heights(54).original, heights(.infinity).original)
        XCTAssertEqual(heights(54).result, 187)
        XCTAssertEqual(heights(10).result, 201, "An empty field is 40 points high")
        XCTAssertEqual(heights(400).result, heights(.infinity).result)
    }

    func testColorAndJSONReviewsShowTheirWholeResult() throws {
        let json = #"{"region":"west","timeout":30,"retry":{"limit":5,"delay":2},"enabled":true}"#
        var options = TransformOptions()
        options.colorFormat = .cmyk
        for (transform, text) in [(BuiltinTransform.colorFormat, "#0A84FF"), (.jsonPretty, json)] {
            let size = TransformPreviewPane.preferredSize(for: .builtin(transform))
            let view = LaidOutView(TransformPreviewPane(original: text, transform: .builtin(transform), options: options,
                                                        onUse: { _, _ in }, onReplace: { _ in }, onCancel: {},
                                                        onOpenSettings: { _ in }), size: size)
            defer { view.close() }
            let end = Date().addingTimeInterval(4)
            func scrolls(in view: NSView) -> [NSScrollView] {
                ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap { scrolls(in: $0) }
            }
            // The article, the original and the result.
            while scrolls(in: view.host).count < 3, Date() < end {
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            let all = scrolls(in: view.host)
            XCTAssertEqual(all.count, 3, transform.title)
            for (index, scroll) in all.enumerated() {
                let content = try XCTUnwrap(scroll.documentView).frame.height
                XCTAssertLessThanOrEqual(content, scroll.contentView.bounds.height + 0.5,
                                         "\(transform.title), scroll view \(index)")
            }
        }
    }

    func testEditorSheetShowsItsWholeBodyUntilTheScreenIsTooSmall() {
        typealias Sheet = EditorSheet<EmptyView, EmptyView, EmptyView>
        XCTAssertEqual(Sheet.height(document: 545.2, available: 900), 653)
        XCTAssertEqual(Sheet.height(document: 900, available: 900), 808)
        XCTAssertEqual(Sheet.height(document: 545, available: 630), 538)
        XCTAssertEqual(Sheet.height(document: 545, available: 300), 320)
    }

    func testRowCardGrowsToThreeRowsAndThenScrolls() {
        XCTAssertEqual([1, 2, 3, 16].map { EditorRows<EmptyView>.height($0) }, [73, 85, 122, 122])
    }

    /// The design's sheets are 665 points high with two steps and 696 with code.
    func testTransformEditorsHaveTheHeightsOfTheDesign() throws {
        var heights: [(RecipeMode, CGFloat)] = [(.steps, 665)]
        #if DEBUG && COPYFROST_CODE_TOOLS
        heights.append((.code, 696))
        #endif
        for (mode, height) in heights {
            var draft = TransformDraft()
            draft.mode = mode
            draft.source = TransformExample.examples(for: mode)[0].source
            let view = LaidOutView(TransformEditor(config: .constant(.empty), initial: draft),
                                   size: CGSize(width: 586, height: 900))
            defer { view.close() }
            let body = try XCTUnwrap(view.outerScroll().documentView).frame.height
            XCTAssertEqual(body + 55 + 52, height, accuracy: 3, "\(mode)")
        }
    }

    func testTheEditorShowsItsWholeBodyWhereTheScreenHasRoom() throws {
        for mode in RecipeMode.allCases {
            #if !(DEBUG && COPYFROST_CODE_TOOLS)
            if mode == .code { continue }
            #endif
            var draft = TransformDraft()
            draft.mode = mode
            draft.source = mode == .steps ? "trim()" : "def transform(text):\n    return text.strip()"
            draft.sample = "synthetic sample"
            let view = LaidOutView(TransformEditor(config: .constant(.empty), initial: draft))
            defer { view.close() }
            let document = try XCTUnwrap(view.outerScroll().documentView).frame.height
            let screen = NSScreen.main?.visibleFrame.height ?? 800
            XCTAssertEqual(view.host.bounds.height, min(ceil(document) + 107, screen - 92), accuracy: 1, "\(mode)")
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
        XCTAssertEqual(width, 548)
    }

    func testBothMethodsShareOneWidth() {
        func width(_ mode: RecipeMode) -> CGFloat {
            var draft = TransformDraft()
            draft.mode = mode
            let editor = TransformEditor(config: .constant(.empty), initial: draft)
            return NSHostingView(rootView: editor.fixedSize()).fittingSize.width
        }
        XCTAssertEqual(width(.code), 586)
        XCTAssertEqual(width(.steps), 586)
    }
}

@objc private protocol ReviewElement {
    @objc optional func accessibilityChildren() -> [Any]?
    @objc optional func accessibilityIdentifier() -> String?
    @objc optional func accessibilityPerformPress() -> Bool
}

/// The window followed the heights of the replacement question and changed its size twice after Back.
extension PolishTransformsTests {
    @MainActor private func element(_ identifier: String, in view: LaidOutView) -> ReviewElement? {
        var queue: [AnyObject] = [view.host], seen: Set<ObjectIdentifier> = []
        while let next = queue.popLast() {
            guard seen.insert(ObjectIdentifier(next)).inserted else { continue }
            let element = unsafeBitCast(next, to: ReviewElement.self)
            if (element.accessibilityIdentifier?() ?? nil) == identifier { return element }
            queue += (element.accessibilityChildren?() ?? nil)?.map { $0 as AnyObject } ?? []
        }
        return nil
    }

    @MainActor func testBackFromTheReplacementQuestionAsksForNoNewWindowHeight() throws {
        let enhanced = NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")
        NSApplication.shared.accessibilitySetValue(true, forAttribute: enhanced)
        defer { NSApplication.shared.accessibilitySetValue(false, forAttribute: enhanced) }
        var fits: [CGFloat?] = []
        let color = Transform.builtin(.colorFormat)
        let view = LaidOutView(TransformPreviewPane(original: "#0A84FF", transform: color, options: TransformOptions(),
                                                    onUse: { _, _ in }, onReplace: { _ in }, onCancel: {},
                                                    onFit: { fits.append($0) }),
                               size: TransformPreviewPane.preferredSize(for: color))
        defer { view.close() }
        func settle(until done: () -> Bool = { false }, seconds: TimeInterval = 1) {
            let end = Date().addingTimeInterval(seconds)
            while !done(), Date() < end {
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                view.host.layoutSubtreeIfNeeded()
            }
        }
        settle(until: { element("transform.replace", in: view) != nil }, seconds: 4)
        settle()
        fits = []
        _ = try XCTUnwrap(element("transform.replace", in: view)).accessibilityPerformPress?()
        settle()
        _ = try XCTUnwrap(element("transform.back", in: view), "The question did not open").accessibilityPerformPress?()
        settle()
        XCTAssertNotNil(element("transform.replace", in: view), "Back did not return to the review")
        XCTAssertEqual(fits, [])
    }
}
