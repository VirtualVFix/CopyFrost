// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class CN83TransformDraftTests: XCTestCase {
    func testStepsRequireAnotherPassAfterExceedingTheInstructionLimit() async throws {
        let engine = TransformEngine(runner: TestRecipeRunner())
        var draft = TransformDraft()
        draft.name = "Trim title"
        draft.source = Array(repeating: "trim()", count: 16).joined(separator: "\n")
        draft.sample = "  Example  "
        draft = try await engine.test(draft)
        XCTAssertEqual(draft.output, "Example")
        var config = TransformConfig.empty
        try config.save(draft)
        let saved = config

        draft.source += "\nuppercase()"
        XCTAssertNil(draft.output)
        do {
            _ = try await engine.test(draft)
            XCTFail("The seventeenth instruction must fail")
        } catch let failure as TransformFailure {
            XCTAssertEqual(failure.presentationMessage, "Line 17 · Use at most 16 instructions.")
        }
        XCTAssertThrowsError(try config.save(draft))
        XCTAssertEqual(config, saved)
        draft.source = "trim()\nuppercase()"
        XCTAssertThrowsError(try config.save(draft))
        draft = try await engine.test(draft)
        XCTAssertEqual(draft.output, "EXAMPLE")
        try config.save(draft)
        XCTAssertEqual(config.recipes.map(\.id), [draft.id])
    }

    #if DEBUG
    func testBlockedAndOverBudgetCodeReportTheLineAndCannotReplaceAPassingRecipe() async throws {
        let engine = TransformEngine(runner: TestRecipeRunner())
        var draft = TransformDraft()
        draft.mode = .code
        draft.name = "Repeat lines"
        draft.sample = "Coast"
        draft.source = #"""
        def transform(text):
            out = []
            for i in range(2):
                out.append(text)
            return "\n".join(out)
        """#
        draft = try await engine.test(draft)
        XCTAssertEqual(draft.output, "Coast\nCoast")
        var config = TransformConfig.empty
        try config.save(draft)
        let saved = config
        let blocked = "def transform(text):\n    return read_document(text)"
        let exhausted = draft.source.replacingOccurrences(of: "range(2)", with: "range(1001)")
        for (source, message) in [(blocked, "Line 2 · Unsupported function."),
                                  (exhausted, "Line 3 · Use at most 1,000 iterations.")] {
            draft.source = source
            XCTAssertNil(draft.output)
            do {
                _ = try await engine.test(draft)
                XCTFail("The invalid draft must fail")
            } catch let failure as TransformFailure {
                XCTAssertEqual(failure.presentationMessage, message)
            }
            XCTAssertThrowsError(try config.save(draft))
            XCTAssertEqual(config, saved)
        }
    }
    #endif
}
