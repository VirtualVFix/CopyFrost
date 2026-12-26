// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore
@testable import CopyFrostTransformRuntime

final class TransformRecipeTests: XCTestCase {
    func testStoredRecipeRejectsProtectedOrUncertainOutputBeforePreviewAndDelivery() async throws {
        let engine = TransformEngine(runner: TestRecipeRunner())
        let marker = String(repeating: "a", count: 32)
        let uncertain = "https://example.invalid/page?view=one"
        let dense = Data("The trail continues beside the lake.".utf8).base64EncodedString()
        let types = [PasteboardUTI.utf8PlainText]
        XCTAssertEqual(Classifier().classify(text: marker, types: types).rule, .shortTTL)
        XCTAssertEqual(Classifier().classify(text: uncertain, types: types).rule, .storeMasked)
        XCTAssertEqual(Classifier().classify(text: dense, types: types).labels, [.highEntropySecret])
        for result in [marker, uncertain, dense] {
            var draft = TransformDraft()
            draft.name = "Substitute"
            draft.source = "replaceAll(\"marker\", \"\(result)\")"
            draft.sample = "ordinary sample"
            let tested = try await engine.test(draft)
            var config = TransformConfig()
            try config.save(tested)
            let choice = Transform.recipe(try XCTUnwrap(config.recipes.first))
            let control = try await engine.apply(choice, to: "ordinary sample")
            XCTAssertEqual(control, "ordinary sample")
            let request = PasteRequest(formats: [], plainText: "marker", concealed: false, sourceBundleID: nil)
            await XCTAssertThrowsErrorAsync(try await engine.apply(choice, to: "marker")) { error in
                XCTAssertTrue(error.localizedDescription == "This result cannot be used.")
            }
            await XCTAssertThrowsErrorAsync(try await engine.preparePaste(request, transform: choice)) { error in
                XCTAssertTrue(error.localizedDescription == "This result cannot be used.")
            }
        }
    }

    func testNamedSuccessfulRevisionOnlyAndSourceRuleLifecycle() async throws {
        var config = TransformConfig()
        var draft = TransformDraft()
        let engine = TransformEngine(runner: TestRecipeRunner())
        XCTAssertThrowsError(try config.save(draft))
        draft = try await engine.test(draft)
        XCTAssertThrowsError(try config.save(draft))
        draft.name = "Shout"
        try config.save(draft)
        let recipe = try XCTUnwrap(config.recipes.first)
        config.rulesByBundleID["example.app"] = recipe.transformID
        let transform = try XCTUnwrap(config.autoTransform(forBundleID: "example.app"))
        let applied = try await engine.apply(transform, to: "  another  ")
        XCTAssertEqual(applied, "ANOTHER")
        config.setEnabled(false, for: recipe.transformID)
        XCTAssertNil(config.autoTransform(forBundleID: "example.app"))
        let disabled = try XCTUnwrap(config.recipes.first)
        await XCTAssertThrowsErrorAsync(try await engine.apply(.recipe(disabled), to: "another"))
        config.setEnabled(true, for: recipe.transformID)
        XCTAssertNotNil(config.autoTransform(forBundleID: "example.app"))
        var duplicate = try await engine.test(TransformDraft())
        duplicate.name = " SHOUT "
        XCTAssertThrowsError(try config.save(duplicate))
        duplicate.name = BuiltinTransform.jsonPretty.title
        XCTAssertThrowsError(try config.save(duplicate))
        var reopened = TransformDraft(editing: recipe)
        XCTAssertNil(reopened.output)
        reopened.sample = "New sample"
        XCTAssertThrowsError(try config.save(reopened))
        config.removeRecipe(id: recipe.transformID)
        XCTAssertNil(config.transform(withID: recipe.transformID))
        XCTAssertTrue(config.rulesByBundleID.isEmpty)
    }

    func testEditingInvalidatesPassEvenIfSampleIsRestored() async throws {
        let tested = try await TransformEngine(runner: TestRecipeRunner()).test(TransformDraft())
        var config = TransformConfig()
        var draft = tested
        draft.name = "Test"
        draft.sample += "!"
        draft.sample = tested.sample
        XCTAssertNil(draft.output)
        XCTAssertThrowsError(try config.save(draft))
        draft = tested
        draft.source += "\nlowercase()"
        XCTAssertNil(draft.output)
        draft = tested
        draft.mode = .code
        XCTAssertNil(draft.output)
    }

    func testStepsUseLiteralReplacementAndColorPresets() throws {
        let source = #"""
        trim()
        replace("x", "$1")
        replaceAll("x", "z")
        uppercase()
        """#
        XCTAssertEqual(try RecipeProgram.run(source, mode: .steps, input: " xxx "), "$1ZZ")
        XCTAssertEqual(try RecipeProgram.run(#"color("HEX")"#, mode: .steps, input: "rgb(0 255 0 / 50%)"), "#00FF0080")
        XCTAssertThrowsError(try RecipeProgram.run("trim()", mode: .steps, input: "  "))
    }

    func testStepsAddTextAndRemoveBlankLines() throws {
        func steps(_ source: String, _ input: String) throws -> String {
            try RecipeProgram.run(source, mode: .steps, input: input)
        }
        XCTAssertEqual(try steps(#"prefix("> ")"#, "a\nb"), "> a\nb")
        XCTAssertEqual(try steps(#"suffix("!")"#, "a"), "a!")
        for (input, expected) in [("a\n\nb", "a\nb"), ("\n \t\n a\r\n\r\nb \n\n", " a\r\nb "), ("a", "a"), ("a\n", "a")] {
            XCTAssertEqual(try steps("removeBlankLines()", input), expected)
        }
        XCTAssertThrowsError(try steps("removeBlankLines()", " \n\n"))
        for source in [#"prefix("")"#, #"suffix("")"#] {
            XCTAssertThrowsError(try steps(source, "a")) {
                XCTAssertEqual($0 as? TransformFailure, TransformFailure("Enter the text to add.", line: 1))
            }
        }
        for source in ["prefix()", #"suffix("a", "b")"#, #"removeBlankLines("a")"#] {
            XCTAssertThrowsError(try steps(source, "a"))
        }
        let large = String(repeating: "a", count: TransformLimits.bytes)
        XCTAssertThrowsError(try steps(#"suffix("a")"#, large))
        let lines = String(repeating: "\n", count: 20_000)
        XCTAssertEqual(try steps("removeBlankLines()", "a" + lines + "b"), "a\nb")
    }

    func testCodeListTemplateAndPatternSubstitution() throws {
        let source = #"""
        def transform(text):
            out = []
            for line in text.splitlines():
                item = line.strip()
                if match(r"^[0-9]+[.]", item):
                    out.append("- " + sub(r"^[0-9]+[.] *", "", item))
            return "\n".join(out)
        """#
        let result = try RecipeProgram.run(source, mode: .code, input: " 1. Alpha\nskip\n27. Beta ")
        XCTAssertEqual(result, "- Alpha\n- Beta")
        let collapse = #"    return sub(r"\s+", " ", text.strip())"#
        XCTAssertEqual(try code(collapse, input: " one  two\t three "), "one two three")
        XCTAssertEqual(try code(#"    return sub(r"\d+", "$1", text)"#, input: "π123π"), "π$1π")
    }

    func testConditionsLoopsAndComparison() throws {
        let source = """
        def transform(text):
            out = []
            for i in range(3):
                if i < 1:
                    out.append(str(i) + text.lower())
                elif i == 1:
                    out.append("middle")
                else:
                    out.append(text.upper())
            return ",".join(out)
        """
        XCTAssertEqual(try RecipeProgram.run(source, mode: .code, input: "Hi"), "0hi,middle,HI")
    }

    func testUnknownOperationsAreRejectedEvenInUnselectedBlocksAndErrorsAreContentFree() throws {
        for line in ["import os", "while True:", "return read_document(text)", "return transform(text)",
                     "return text.__class__", "return text.open()", "return 1", "return [text]",
                     "return fetch(text)", "return process(text)", "return require(text)"] {
            XCTAssertThrowsError(try code("    " + line))
        }
        let hidden = "    if 0:\n        return read_document(text)\n    return text"
        XCTAssertThrowsError(try code(hidden))
        let marker = "SyntheticPrivateValue"
        XCTAssertThrowsError(try RecipeProgram.run("trim()\n\(marker)()", mode: .steps, input: marker)) { error in
            XCTAssertEqual((error as? TransformFailure)?.line, 2)
            XCTAssertFalse(error.localizedDescription.contains(marker))
        }
    }

    func testLimitsAndInvalidPatternsFailClosed() throws {
        XCTAssertThrowsError(try RecipeProgram.run(String(repeating: "trim()\n", count: 17), mode: .steps, input: "x"))
        XCTAssertThrowsError(try RecipeProgram.run(String(repeating: "é", count: 2_049), mode: .steps, input: "x"))
        XCTAssertThrowsError(try code("    for i in range(1001):\n        x = i\n    return text"))
        XCTAssertThrowsError(try code("    for i in range(50):\n        for j in range(21):\n            x = j\n    return text"))
        XCTAssertThrowsError(try code(#"    return text.replace("x", "xxxx")"#, input: String(repeating: "x", count: 16_385)))
        XCTAssertThrowsError(try code("    return text", input: String(repeating: "é", count: 32_769)))
        for pattern in ["(a+)+", "(?=a)", "a|b", "a++", "[z-a]", "[", "[]", #"\1"#, String(repeating: "a", count: 161)] {
            XCTAssertThrowsError(try RecipePattern(pattern))
        }
        XCTAssertThrowsError(try code(#"    return sub("a*", "!", text)"#))
        XCTAssertThrowsError(try code(#"    return sub("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "-", text)"#,
                                      input: String(repeating: "a", count: 64_000)))
    }

    func testCancellationPreventsEvaluation() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try RecipeProgram.run("uppercase()", mode: .steps, input: "a")
        }
        await XCTAssertThrowsErrorAsync(try await task.value) { error in
            XCTAssertTrue(error is CancellationError)
        }
    }

    private func code(_ body: String, input: String = "Sample") throws -> String {
        try RecipeProgram.run("def transform(text):\n" + body, mode: .code, input: input)
    }
}
