// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CopyFrostCore
@testable import CopyFrostTransformRuntime
@testable import CopyFrostUI

final class TransformStepTests: XCTestCase {
    /// Spacing, quotes, raw strings and blank lines as someone may have typed them.
    private static let saved = #"""
          trim( )

        replaceAll('a b', "c")
        replace(r"\d", "\\")
        color( "RGB" )
        """#

    private func open(_ source: String) -> TransformEditorSession {
        var draft = TransformDraft()
        draft.source = source
        return TransformEditorSession(draft)
    }

    func testRowsShowEverySavedStepAndKeepItsTextUntilOneIsEdited() throws {
        var session = open(Self.saved)
        let rows = try XCTUnwrap(session.steps)
        XCTAssertEqual(rows.map(\.kind), [.trim, .replaceAll, .replace, .color])
        XCTAssertEqual(rows.map(\.value), ["", "a b", #"\d"#, "RGB"])
        XCTAssertEqual(rows.map(\.replacement), ["", "c", #"\"#, ""])
        XCTAssertEqual(session.draft.source, Self.saved)
        session.editSteps { $0[1].value = "a b" }
        XCTAssertEqual(session.draft.source, Self.saved, "Typing the same text is not an edit")
        session.showText()
        session.showSteps()
        XCTAssertEqual(session.draft.source, Self.saved)
        session.editSteps { $0[1].replacement = #"say "\" #"# }
        XCTAssertEqual(session.draft.source.components(separatedBy: "\n"), [
            "  trim( )", #"replaceAll("a b", "say \"\\\" #")"#, #"replace(r"\d", "\\")"#, #"color( "RGB" )"#
        ], "Only the edited line is written again")
    }

    func testRecipesThatRowsCannotShowStayAsText() {
        for source in [
            "trim() # keep the comment", "# only a comment\ntrim()", #"replaceAll("a\nb", "c")"#,
            #"replaceAll("\t", " ")"#, "replaceAll(\"\t\", \" \")", "capitalizeWords()", #"color("PMS")"#,
            #"replaceAll("a")"#, #"replaceAll("a", "b") trim()"#, #"prefix("a"#, "trim", ""
        ] {
            var session = open(source)
            XCTAssertNil(session.steps, source)
            XCTAssertFalse(session.canShowSteps, source)
            session.editSteps { $0.append(TransformStep()) }
            session.showSteps()
            XCTAssertEqual(session.draft.source, source)
        }
    }

    func testEveryRowIsReadByTheEngineAsItIsShown() throws {
        let tricky = #"q " \ ' # r"x" (),"#
        let steps: [(TransformStep, String)] = [
            (TransformStep(.trim), "Sail Away\n\nToday"), (TransformStep(.uppercase), " SAIL AWAY\n\nTODAY "),
            (TransformStep(.lowercase), " sail away\n\ntoday "),
            (TransformStep(.replaceAll, "a", tricky), " S\(tricky)il Aw\(tricky)y\n\nTod\(tricky)y "),
            (TransformStep(.replace, "a", "o"), " Soil Away\n\nToday "),
            (TransformStep(.prefix, tricky), tricky + " Sail Away\n\nToday "),
            (TransformStep(.suffix, "!"), " Sail Away\n\nToday !"),
            (TransformStep(.removeBlankLines), " Sail Away\nToday ")
        ]
        for (step, expected) in steps {
            XCTAssertEqual(try RecipeProgram.run(step.source, mode: .steps, input: " Sail Away\n\nToday "), expected,
                           step.source)
            let row = try XCTUnwrap(TransformStep.rows(from: step.source)?.first)
            XCTAssertEqual([row.kind.rawValue, row.value, row.replacement],
                           [step.kind.rawValue, step.value, step.replacement])
        }
        XCTAssertEqual(Set(steps.map(\.0.kind)).union([.color]), Set(TransformStep.Kind.allCases))
        XCTAssertEqual(try RecipeProgram.run(TransformStep(.color, "RGB").source, mode: .steps, input: "#0A84FF"),
                       try TransformColorFormat.rgb.convert("#0A84FF"))
        for source in [Self.saved, "trim()"] {
            let rows = try XCTUnwrap(TransformStep.rows(from: source))
            let rewritten = rows.map { TransformStep($0.kind, $0.value, $0.replacement) }
            for text in source == "trim()" ? [" a "] : [" #0A84FF "] {
                XCTAssertEqual(try RecipeProgram.run(TransformStep.source(of: rewritten), mode: .steps, input: text),
                               try RecipeProgram.run(source, mode: .steps, input: text))
            }
        }
    }

    func testChangingAStepClearsWhatItsNewKindCannotUse() {
        var step = TransformStep(.replaceAll, "a", "b")
        step.kind = .prefix
        XCTAssertEqual(step.source, #"prefix("a")"#)
        step.kind = .color
        XCTAssertEqual(step.source, #"color("HEX")"#)
        step.kind = .suffix
        XCTAssertEqual(step.value, "")
    }

    func testEditingMovingAndRemovingRowsDropsTheOldResult() throws {
        let other = open("lowercase()")
        var session = open("trim()\nuppercase()")
        func test(_ session: inout TransformEditorSession) throws {
            session.beginTest(in: .empty)
            session.finishTest(try XCTUnwrap(session.runID), result: .failure(TransformFailure("No", line: 2)))
            XCTAssertEqual(session.errorText, "Step 2 · No")
        }
        try test(&session)
        session.editSteps { $0.swapAt(0, 1) }
        XCTAssertNil(session.errorText)
        XCTAssertEqual(session.draft.source, "uppercase()\ntrim()")
        try test(&session)
        session.editSteps { $0.append(TransformStep(.prefix, "> ")) }
        session.editSteps { $0.removeFirst() }
        XCTAssertEqual(session.draft.source, "trim()\nprefix(\"> \")")
        XCTAssertEqual(session.status, "Run again")
        XCTAssertEqual(other.draft.source, "lowercase()")
    }

    func testAFailedStepIsNumberedByItsRowAndATextRecipeByItsLine() throws {
        var session = open("\ntrim()\n\nprefix(\"\")")
        for (shown, message) in [(true, "Step 2 · Enter the text to add."), (false, "Line 4 · Enter the text to add.")] {
            if !shown { session.showText() }
            session.beginTest(in: .empty)
            var failure: Error?
            XCTAssertThrowsError(try RecipeProgram.run(session.draft.source, mode: .steps, input: "a")) { failure = $0 }
            session.finishTest(try XCTUnwrap(session.runID), result: .failure(try XCTUnwrap(failure)))
            XCTAssertEqual(session.errorText, message)
        }
    }

    func testEveryExamplePassesWithBothSamplesAndShowsAsRows() throws {
        for mode in RecipeMode.allCases {
            let examples = TransformExample.examples(for: mode)
            XCTAssertEqual(Set(examples.map(\.title)).count, examples.count)
            for example in examples {
                for sample in [example.sample, example.counter] {
                    XCTAssertFalse(try RecipeProgram.run(example.source, mode: mode, input: sample).isEmpty, example.title)
                }
                if mode == .steps { XCTAssertNotNil(TransformStep.rows(from: example.source), example.title) }
            }
        }
        let steps = TransformExample.examples(for: .steps)
        XCTAssertEqual(steps.prefix(4).map(\.title), ["Tidy heading", "Quote a line", "Review label", "Clean lines"])
        XCTAssertEqual(try steps.prefix(4).map { try RecipeProgram.run($0.source, mode: .steps, input: $0.sample) },
                       ["HARBOR LIGHT", "> A good day for sailing.", "Review: Verify three saved files.",
                        "Harbor\nShore\nDunes"])
        #if DEBUG && COPYFROST_CODE_TOOLS
        for (step, code) in zip(steps, TransformExample.examples(for: .code)).prefix(4) {
            XCTAssertEqual(step.title, code.title)
            for sample in [step.sample, step.counter] {
                XCTAssertEqual(try RecipeProgram.run(code.source, mode: .code, input: sample),
                               try RecipeProgram.run(step.source, mode: .steps, input: sample), step.title)
            }
        }
        #endif
    }

    func testTryAnotherGoesBetweenTheSamplesOfTheExample() throws {
        let example = TransformExample.examples(for: .steps)[1]
        var session = open("trim()\ntrim()")
        session.select(example)
        session.tryAnother()
        XCTAssertEqual(session.draft.sample, example.counter)
        session.tryAnother()
        XCTAssertEqual(session.draft.sample, example.sample)
        session.editSteps { $0.append(TransformStep(.uppercase)) }
        XCTAssertNil(session.selectedExample)
        var seen: Set<String> = []
        for _ in 0..<40 {
            session.tryAnother()
            seen.insert(session.draft.sample)
        }
        XCTAssertEqual(seen, Set(session.examples.flatMap { [$0.sample, $0.counter] }))
        XCTAssertEqual(session.steps?.count, 3, "The recipe stays")
    }

    #if COPYFROST_NEW_TRANSFORM
    func testANewTransformStartsNamedAfterTheFirstFreeExampleName() throws {
        XCTAssertEqual(TransformExample.newDraft(in: .empty).name, "Tidy heading")
        let records = ["TIDY heading", "Tidy heading 2"].map {
            #"{"id":"\#(UUID().uuidString)","name":"\#($0)","source":"trim()","mode":"Steps","enabled":true}"#
        }
        let data = Data(#"{"userScripts":[],"rulesByBundleID":{},"recipes":[\#(records.joined(separator: ","))]}"#.utf8)
        let config = try JSONDecoder().decode(TransformConfig.self, from: data)
        var session = TransformEditorSession(TransformExample.newDraft(in: config), in: config)
        XCTAssertEqual(session.name, "Tidy heading 3")
        session.select(session.examples[1])
        XCTAssertEqual(session.name, "Quote a line", "The name follows the example")
        session.name = "Mine"
        session.select(session.examples[2])
        XCTAssertEqual(session.name, "Mine")
    }
    #endif

    #if DEBUG && COPYFROST_CODE_TOOLS
    func testCodeErrorExamplesFailAndRestoreBringsTheExampleBack() throws {
        var session = open("trim()")
        session.switchMode(.code)
        let example = try XCTUnwrap(session.selectedExample)
        XCTAssertEqual(example.title, "Tidy heading")
        for (error, message) in [(EditorCodeTools.Example.type, "Line 2 · Expected text."),
                                 (.limit, "Line 3 · Use at most 1,000 iterations.")] {
            session.showCodeExample(error)
            XCTAssertThrowsError(try RecipeProgram.run(session.draft.source, mode: .code, input: "a")) {
                XCTAssertEqual($0.localizedDescription, message)
            }
            session.showCodeExample(.restore)
            XCTAssertEqual(session.draft.source, example.source)
        }
    }
    #endif
}
