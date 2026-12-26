// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import XCTest
@testable import CopyFrostUI

final class CN84PredicateTests: XCTestCase {
    func testOrdinaryRulesStillTestAndSaveInBothBuilds() {
        var draft = ActivityFilterDraft(rule: nil)
        draft.apply(.wildcard)
        draft.run()
        XCTAssertEqual(draft.result, true)
        XCTAssertEqual(draft.validatedRule(excluding: []), draft.rule)
    }

    #if DEBUG && COPYFROST_CODE_TOOLS
    private func codeDraft() -> ActivityFilterDraft {
        var draft = ActivityFilterDraft(rule: nil)
        draft.apply(.action)
        draft.code = true
        return draft
    }

    func testEditedTemplateUsesOnlyCurrentTextAndCannotReplaceRules() {
        var draft = codeDraft()
        let original = draft.rule
        draft.run()
        XCTAssertEqual(draft.result, true)
        draft.source = "def matches(text):\n    return \"lighthouse\" in text"
        XCTAssertNil(draft.result)
        draft.sample.app = "lighthouse"
        draft.sample.fileName = "lighthouse.txt"
        draft.run()
        XCTAssertNil(draft.error)
        XCTAssertEqual(draft.result, false)
        draft.sample.text = "Review lighthouse footage"
        XCTAssertNil(draft.result)
        draft.run()
        XCTAssertEqual(draft.result, true)
        XCTAssertNil(draft.validatedRule(excluding: []))
        draft.code = false
        XCTAssertNil(draft.result)
        draft.run()
        XCTAssertEqual(draft.result, false)
        XCTAssertEqual(draft.validatedRule(excluding: []), original)
    }

    func testEditedComparisonsDistinguishPrefixSuffixAndExplicitTransforms() {
        var draft = codeDraft()
        let cases = [
            (#"text.startswith("clip")"#, "clip one", "one clip"),
            (#"text.strip().endswith("done")"#, "  work done \n", "done later"),
            (#"text.lower().startswith("abc")"#, "ABc123", " ABc123"),
            (#""sand and sea" in text"#, "a sand and sea note", "sea and sand")
        ]
        for (expression, match, miss) in cases {
            draft.source = expression
            draft.sample.text = match
            draft.run()
            XCTAssertNil(draft.error)
            XCTAssertEqual(draft.result, true)
            draft.sample.text = miss
            draft.run()
            XCTAssertNil(draft.error)
            XCTAssertEqual(draft.result, false)
        }
    }

    func testMatchesUsesWholeFieldWildcardsAndUnicodeCharacters() {
        var draft = codeDraft()
        draft.source = #"text.matches("text?*")"#
        for (text, expected) in [("TEXT雪", true), ("text", false), ("2 text1", false), ("other\ntext1", false)] {
            draft.sample.text = text
            draft.run()
            XCTAssertNil(draft.error)
            XCTAssertEqual(draft.result, expected)
        }
        draft.source = #"text.matches("item.?")"#
        draft.sample.text = "item.👩🏽‍💻"
        draft.run()
        XCTAssertEqual(draft.result, true)
        draft.sample.text = "itemX1"
        draft.run()
        XCTAssertEqual(draft.result, false)
    }

    func testBooleanPrecedenceAndNegation() {
        var draft = codeDraft()
        draft.source = #""keep" in text or text.startswith("draft") and not "skip" in text"#
        for (text, expected) in [("keep skip", true), ("draft one", true), ("draft skip", false), ("other", false)] {
            draft.sample.text = text
            draft.run()
            XCTAssertNil(draft.error)
            XCTAssertEqual(draft.result, expected)
        }
    }

    func testRejectsConstantsUnknownFieldsAndUncheckedBranches() {
        var draft = codeDraft()
        for source in [
            "def matches(text):\n    return True", "False", #""constant""#,
            #"app.startswith("Notes")"#, #"text.replace("a", "b")"#,
            #""TODO" in text or unknown(text)"#, #"text.startswith("TODO") trailing"#,
            "def matches(text):\n    return \"TODO\" in text\n    return False"
        ] {
            draft.source = source
            draft.run()
            XCTAssertNil(draft.result)
            XCTAssertNotNil(draft.error)
            XCTAssertNil(draft.validatedRule(excluding: []))
        }
    }

    func testMalformedComparisonHasSpecificErrorAndCanBeCorrected() {
        var draft = codeDraft()
        draft.source = "text.startswith()"
        draft.run()
        XCTAssertNil(draft.result)
        XCTAssertEqual(draft.error, "Expected a quoted string in startswith().")
        draft.source = #"text.startswith("TODO:")"#
        XCTAssertNil(draft.error)
        draft.run()
        XCTAssertEqual(draft.result, true)
        XCTAssertNil(draft.error)
    }

    func testConditionLimitAndExistingByteAndLineGuards() {
        var draft = codeDraft()
        let term = #""TODO" in text"#
        draft.source = Array(repeating: term, count: 16).joined(separator: " and ")
        draft.run()
        XCTAssertEqual(draft.result, true)
        draft.source += " and " + term
        draft.run()
        XCTAssertNil(draft.result)
        XCTAssertEqual(draft.error, "Use up to 16 comparisons.")

        for source in [String(repeating: "é", count: 2049), String(repeating: "\n", count: 100) + term] {
            draft.source = source
            draft.run()
            XCTAssertNil(draft.result)
            XCTAssertEqual(draft.error, "Use up to 4 KiB and 100 lines.")
        }
        draft.source = term
        draft.sample.text = String(repeating: "x", count: 65_537)
        draft.run()
        XCTAssertNil(draft.result)
        XCTAssertEqual(draft.error, "Shorten the sample. Text can use up to 64 KiB.")
    }

    func testEveryCodeExampleUsesTheEditableSampleAndLeavesRuleIntact() {
        var draft = codeDraft()
        let rule = draft.rule
        for example in ActivityFilterDraft.Example.allCases {
            draft.apply(example)
            draft.run()
            XCTAssertEqual(draft.result, true, example.rawValue)
            XCTAssertNil(draft.error)
            draft.sample.text = "unrelated"
            draft.run()
            XCTAssertEqual(draft.result, false, example.rawValue)
            XCTAssertNil(draft.validatedRule(excluding: []))
            XCTAssertEqual(draft.rule, rule)
        }
    }

    func testEscapesAndCaseSensitiveLiteralsAreSeparateFromPatterns() {
        var draft = codeDraft()
        draft.sample.text = "Note*"
        draft.source = #""note" in text"#
        draft.run()
        XCTAssertEqual(draft.result, false)
        draft.source = #""note" in text.lower() and text.matches("note\*")"#
        draft.run()
        XCTAssertEqual(draft.result, true)
        draft.sample.text = "Note1"
        draft.run()
        XCTAssertEqual(draft.result, false)
        draft.sample.text = "  ABC \"one\"\nnext  "
        draft.source = #"text.strip().lower().endswith("\"one\"\nnext")"#
        draft.run()
        XCTAssertEqual(draft.result, true)
    }

    func testNoExtraFormsOrPartialParsingEvenAfterAShortCircuit() {
        var draft = codeDraft()
        for source in [
            #"text.startswith("")"#, #"text.startswith("unfinished)"#, #"text.endswith("\q")"#,
            #"text.lower().lower().startswith("a")"#, #"text.strip("x").matches("*")"#,
            #"text.matches("*") or"#, #"text.matches("*") or True"#,
            #""missing" in text and text.unsupported("x")"#, #"never text.startswith("TODO")"#,
            #"not not "draft" in text"#, #"text.startswith("TODO") and (True)"#
        ] {
            draft.source = source
            draft.run()
            XCTAssertNil(draft.result)
            XCTAssertNotNil(draft.error)
            XCTAssertNil(draft.validatedRule(excluding: []))
        }
    }

    func testLimitsAreInclusiveAndHiddenSampleMetadataIsIgnored() {
        var draft = codeDraft()
        let expression = #"text.startswith("abc")"#
        let prefix = String(repeating: "\n", count: 99)
        let padding = 4096 - prefix.utf8.count - expression.utf8.count
        draft.source = prefix + expression + String(repeating: " ", count: padding)
        draft.sample.text = "abc" + String(repeating: "x", count: 65_536 - 3)
        draft.sample.app = String(repeating: "x", count: 1025)
        draft.run()
        XCTAssertEqual(draft.result, true)
        XCTAssertNil(draft.error)
        draft.source += " "
        draft.run()
        XCTAssertNil(draft.result)
        XCTAssertEqual(draft.error, "Use up to 4 KiB and 100 lines.")
    }
    #endif
}
