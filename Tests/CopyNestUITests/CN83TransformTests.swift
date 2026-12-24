// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import XCTest
import CopyNestCore
@testable import CopyNestUI

@MainActor
final class CN83TransformTests: XCTestCase {
    private func withEditor(_ draft: TransformDraft, config: TransformConfig = .empty,
                            check: ([NSTextView]) throws -> Void) rethrows {
        func fields(in view: NSView) -> [NSTextView] {
            if let text = view as? NSTextView { return [text] }
            return view.subviews.flatMap { fields(in: $0) }
        }

        let host = NSHostingView(rootView: TransformEditor(config: .constant(config), initial: draft))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        try check(fields(in: host))
    }

    private func checkSourceLine(_ sourceText: String, mode: RecipeMode) throws {
        var draft = TransformDraft()
        draft.mode = mode
        draft.source = sourceText
        try withEditor(draft) { fields in
            let source = try XCTUnwrap(fields.first { $0.string == draft.source })
            let sample = try XCTUnwrap(fields.first { $0.string == draft.sample })
            XCTAssertTrue(source.isEditable && sample.isEditable)
            XCTAssertTrue(try XCTUnwrap(sample.textContainer).widthTracksTextView)
            let layout = try XCTUnwrap(source.layoutManager)
            let container = try XCTUnwrap(source.textContainer)
            layout.ensureLayout(for: container)
            var fragments = 0
            layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { _, _, _, _, _ in
                fragments += 1
            }
            XCTAssertEqual(fragments, sourceText.components(separatedBy: "\n").count,
                           "A single source line wrapped onto multiple lines")
            XCTAssertTrue(try XCTUnwrap(source.enclosingScrollView).hasHorizontalScroller)
        }
    }

    func testStepsKeepOneLongInstructionOnOneScrollableLine() throws {
        let replacement = String(repeating: "title ", count: 30)
        try checkSourceLine("replaceAll(\"draft\", \"\(replacement)\")", mode: .steps)
    }

    #if DEBUG && COPYFROST_CODE_TOOLS
    func testCodeKeepsIndentedReturnOnOneScrollableLine() throws {
        let suffix = String(repeating: "title ", count: 30)
        try checkSourceLine("def transform(text):\n    return text + \"\(suffix)\"", mode: .code)
    }
    #endif

    /// The same draft in every build. Release has no New Transform to start one from.
    private static func sampleDraft() -> TransformDraft {
        let example = TransformExample.examples(for: .steps)[0]
        var draft = TransformDraft()
        draft.source = example.source
        draft.sample = example.sample
        return draft
    }

    private func savedConfig(mode: RecipeMode = .code) throws -> TransformConfig {
        let source = mode == .code ? #"def transform(text):\n    return text.upper()"# : "uppercase()"
        let record = #"""
        {"id":"C8E472C4-837D-4342-98A8-5FB8F7776E49","name":"Capitalize",
         "source":"\#(source)","mode":"\#(mode.rawValue)","enabled":true}
        """#
        let data = Data(#"{"userScripts":[],"rulesByBundleID":{},"recipes":[\#(record)]}"#.utf8)
        return try JSONDecoder().decode(TransformConfig.self, from: data)
    }

    func testReopeningSavedCodeOnlyOffersEditableSourceAndSampleInDebug() throws {
        let config = try savedConfig()
        let recipe = try XCTUnwrap(config.recipes.first)
        let draft = TransformDraft(editing: recipe)
        XCTAssertEqual(draft.mode, .code)
        XCTAssertEqual(draft.id, recipe.id)
        XCTAssertNil(draft.output)
        withEditor(draft, config: config) { fields in
            let editable = fields.filter { $0.isEditable }
            #if DEBUG && COPYFROST_CODE_TOOLS
            XCTAssertTrue(editable.contains { $0.string == draft.source })
            XCTAssertTrue(editable.contains { $0.string == draft.sample })
            #else
            XCTAssertFalse(editable.contains { $0.string == draft.source || $0.string == draft.sample },
                           "A saved Code recipe reopened in the Release editor")
            #endif
        }
    }

    func testOnlySupportedMethodsCanStartATestIncludingReopenedRecipes() throws {
        let config = try savedConfig()
        let saved = try XCTUnwrap(config.recipes.first)
        var session = TransformEditorSession(TransformDraft(editing: saved), in: config)
        session.beginTest(in: config)
        #if DEBUG && COPYFROST_CODE_TOOLS
        XCTAssertNotNil(session.runID)
        XCTAssertFalse(session.examples.isEmpty)
        #else
        XCTAssertNil(session.runID)
        XCTAssertTrue(session.examples.isEmpty)
        session.draft.mode = .steps
        session.beginTest(in: config)
        XCTAssertNil(session.runID, "A Steps draft must not overwrite an existing Code record in Release")
        #endif
        var steps = TransformEditorSession(Self.sampleDraft())
        XCTAssertEqual(steps.selectedExample?.title, "Replace text")
        XCTAssertEqual(steps.status, "Not tested")
        steps.beginTest(in: config)
        let token = try XCTUnwrap(steps.runID)
        steps.beginTest(in: config)
        XCTAssertEqual(steps.runID, token)
        XCTAssertEqual(steps.status, "Running…")
        XCTAssertEqual(config.transform(withID: saved.transformID), .recipe(saved))
    }

    func testChangingExamplesDropsLateDiagnosticsAndKeepsTheDraftEditable() throws {
        var session = TransformEditorSession(Self.sampleDraft())
        session.draft.name = "My title"
        session.draft.enabled = false
        session.beginTest(in: .empty)
        let previous = try XCTUnwrap(session.runID)
        let example = try XCTUnwrap(session.examples.first { $0.title == "Unsupported operation" })
        session.select(example)
        XCTAssertNil(session.runID)
        XCTAssertEqual(session.status, "Run again")
        XCTAssertEqual(session.draft.name, "My title")
        XCTAssertFalse(session.draft.enabled)
        session.beginTest(in: .empty)
        let current = try XCTUnwrap(session.runID)
        session.finishTest(previous, result: .failure(TransformFailure("Stale")))
        XCTAssertEqual(session.runID, current)
        XCTAssertNil(session.errorText)
        session.finishTest(current, result: .failure(TransformFailure("Choose a supported step.", line: 2)))
        XCTAssertEqual(session.status, "Failed")
        XCTAssertEqual(session.errorText, "Line 2 · Choose a supported step.")
        XCTAssertNil(session.draft.output)
        XCTAssertEqual(session.draft.source, "trim()\ncapitalizeWords()")
        XCTAssertEqual(session.draft.sample, "   field notes  ")
        var config = TransformConfig.empty
        XCTAssertThrowsError(try config.save(session.draft))
        session.clear()
        XCTAssertNil(session.errorText)
        XCTAssertTrue(session.draft.sample.isEmpty)
    }

    #if DEBUG && COPYFROST_CODE_TOOLS
    func testDebugFailureExamplesKeepSourceSampleAndLineFeedbackInPlace() throws {
        var session = TransformEditorSession(Self.sampleDraft())
        let steps = session.draft
        session.switchMode(.code)
        XCTAssertEqual(session.status, "Not tested")
        XCTAssertEqual(session.selectedExample?.title, "Numbered list to bullets")
        XCTAssertEqual(session.draft.sample.components(separatedBy: "\n").count, 3)
        for (title, name, line, instruction, reason) in [
            ("Blocked operation", "Read a document", 2, "return read_document(text)", "Unsupported function."),
            ("Loop limit", "Repeat lines", 3, "for i in range(1001):", "Use at most 1,000 iterations.")
        ] {
            let example = try XCTUnwrap(session.examples.first { $0.title == title })
            session.select(example)
            XCTAssertEqual(session.draft.name, name)
            XCTAssertNil(session.errorText)
            XCTAssertNil(session.runID)
            let lines = session.draft.source.components(separatedBy: "\n")
            XCTAssertTrue(lines.dropFirst(line - 1).first?.contains(instruction) == true)
            session.beginTest(in: .empty)
            let token = try XCTUnwrap(session.runID)
            session.finishTest(token, result: .failure(TransformFailure(reason, line: line)))
            XCTAssertEqual(session.status, "Failed")
            XCTAssertEqual(session.errorText, "Line \(line) · \(reason)")
            XCTAssertEqual(session.draft.sample, example.sample)
            XCTAssertEqual(session.draft.source, example.source)
            XCTAssertNil(session.draft.output)
        }
        let code = session.draft
        session.switchMode(.steps)
        XCTAssertEqual(session.draft.source, steps.source)
        XCTAssertEqual(session.draft.sample, steps.sample)
        XCTAssertNil(session.errorText)
        session.switchMode(.code)
        XCTAssertEqual(session.draft.source, code.source)
        XCTAssertEqual(session.draft.sample, code.sample)
        XCTAssertNil(session.runID)
    }
    #endif

    func testOnlyNewEnabledRecipesOfferToPinOnSuccessfulSave() throws {
        var config = try savedConfig(mode: .steps)
        let recipe = try XCTUnwrap(config.recipes.first)
        let draft = TransformDraft(editing: recipe)
        let edit = TransformEditorSession(draft, in: config)
        XCTAssertEqual(edit.saveTitle(canPin: true), "Save changes")
        XCTAssertNil(edit.pinCandidate(in: config))

        var creation = TransformEditorSession(draft, in: .empty)
        XCTAssertEqual(creation.saveTitle(canPin: false), "Save transform")
        XCTAssertEqual(creation.saveTitle(canPin: true), "Save & pin")
        XCTAssertNil(creation.pinCandidate(in: .empty))
        XCTAssertEqual(creation.pinCandidate(in: config), recipe.transformID)
        config.setEnabled(false, for: recipe.transformID)
        XCTAssertNil(creation.pinCandidate(in: config))
        creation.draft.enabled = false
        XCTAssertEqual(creation.saveTitle(canPin: true), "Save transform")
        XCTAssertNil(creation.pinCandidate(in: config))
    }

    func testPinsOrderOnlyUniqueEligibleChoicesAndPreserveUnpinnedOrder() throws {
        var config = try savedConfig()
        let saved = try XCTUnwrap(config.recipes.first)
        let json = Transform.builtin(.jsonPretty)
        let trim = Transform.builtin(.trimWhitespace)
        let color = Transform.builtin(.colorFormat)
        let duplicate = Transform.builtin(.jsonMinify)
        let legacy = Transform.userScript(UserScript(name: "Inactive", source: "", enabled: true))
        let pins = [color.id, saved.transformID, legacy.id, duplicate.id, color.id, TransformID("unknown")]
        let available: [Transform] = [json, trim, duplicate, color, duplicate, legacy, .recipe(saved)]
        XCTAssertEqual(TransformReviewContainer.orderedTransforms(available, pinnedIDs: pins).map(\.id),
                       [color.id, saved.transformID, json.id, trim.id])
        config.setEnabled(false, for: saved.transformID)
        let disabled = try XCTUnwrap(config.recipes.first)
        let remaining: [Transform] = [json, trim, .recipe(disabled), color]
        XCTAssertEqual(TransformReviewContainer.orderedTransforms(remaining, pinnedIDs: pins), [color, json, trim])
        XCTAssertEqual(TransformReviewContainer.orderedTransforms(remaining, pinnedIDs: []), [json, trim, color])
    }

    func testStackedReviewBudgetReservesBothFieldsWithOptionsOrConfirmation() {
        for builtin in [BuiltinTransform.terminalLayout, .jsonPretty, .straightQuotes, .colorFormat] {
            let terminal = builtin == .terminalLayout
            let color = builtin == .colorFormat
            let size = TransformPreviewPane.preferredSize(for: .builtin(builtin))
            for confirming in [false, true] {
                // Fixed header, footer, dividers and space for the consequence or warning.
                let viewport = size.height - 109 - (confirming ? 90 : 60)
                let heights = TransformReviewHeights(viewport: viewport, terminal: terminal,
                                                     color: color, confirming: confirming)
                let controls: CGFloat = confirming ? 0 : terminal ? 67 : color ? 52 : 0
                let captionsAndSpacing: CGFloat = 17 + 2 * (18 + 5) + 12
                XCTAssertGreaterThanOrEqual(heights.original, 40, builtin.title)
                XCTAssertGreaterThanOrEqual(heights.result, 46, builtin.title)
                XCTAssertLessThanOrEqual(heights.original + heights.result + controls + captionsAndSpacing,
                                         viewport, builtin.title)
            }
        }
    }

    func testChangingColorFormatInvalidatesTheReviewedReplacement() throws {
        let input = "#0A84FF"
        let transform = Transform.builtin(.colorFormat)
        var options = TransformOptions()
        let rgb = try BuiltinTransform.colorFormat.apply(input, options: options)
        let reviewed = try XCTUnwrap(TransformReview(original: input, output: rgb,
                                                    transform: transform, options: options))
        options.colorFormat = .cmyk
        XCTAssertNotEqual(reviewed, TransformReview(original: input, output: rgb,
                                                    transform: transform, options: options))
        let cmyk = try BuiltinTransform.colorFormat.apply(input, options: options)
        XCTAssertNotNil(TransformReview(original: input, output: cmyk, transform: transform, options: options))
        XCTAssertTrue(TransformNotice.replacement.text(for: cmyk).contains("Approximate CMYK"))
    }
}
