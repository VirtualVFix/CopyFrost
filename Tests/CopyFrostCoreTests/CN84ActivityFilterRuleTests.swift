// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class CN84ActivityFilterRuleTests: XCTestCase {
    func testStableCatalogAndBasicOrder() {
        let basic = "proxies text link image code data secret personal file color video audio"
        let rest = """
        pinned recent missing media recordings lossless subtitles transcript timestamps screenshot
        documents pdf word slides sheets notes quotes todo markdown prompt response fences terminal trace patch
        json tables yaml xml svg hex
        """
        let ids = (basic + " " + rest).split(whereSeparator: \.isWhitespace).map(String.init)
        XCTAssertEqual(ActivityFilterCatalog.basicIDs, basic.split(separator: " ").map(String.init))
        XCTAssertEqual(ActivityFilterCatalog.builtIns.map(\.id), ids)
        XCTAssertEqual(Set(ids).count, 43)
        XCTAssertTrue(ActivityFilterCatalog.builtIns.allSatisfy { !$0.name.isEmpty && !$0.description.isEmpty })
        XCTAssertFalse(ids.contains("all"))
    }

    func testAnyAllAndFieldSpecificPatternsSurviveCoding() throws {
        var sample = ActivityFilterSample()
        sample.text = "Text1"
        sample.app = "Notebook"
        sample.fileName = "Report-1.pdf"
        sample.fileExtension = "pdf"
        sample.pinned = true
        let rule = ActivityFilterRule(name: "Read later", conditions: [
            .init(.text, "text*"), .init(.app, "Note*"), .init(.fileName, "Report-?.pdf"),
            .init(.fileExtension, "p?f"), .init(.type, "text"), .init(.pinned, "yes"), .init(.proxy, "no")
        ])
        let restored = try JSONDecoder().decode(ActivityFilterRule.self, from: JSONEncoder().encode(rule))
        XCTAssertEqual(restored, rule)
        XCTAssertEqual(restored.test(sample), true)
        sample.text = "2 text"
        XCTAssertEqual(restored.test(sample), false)
        var either = restored
        either.logic = .any
        XCTAssertEqual(either.test(sample), true)
        either.conditions = [.init(.text, "TEXT")]
        XCTAssertEqual(either.test(sample), true)
        either.conditions = [.init(.text, #"2 \*"#)]
        XCTAssertEqual(either.test(sample), false)
        sample.text = "2 *"
        XCTAssertEqual(either.test(sample), true)
    }

    func testMalformedOrOversizedConditionsCannotBroadenAnyGroup() {
        var sample = ActivityFilterSample()
        sample.text = "sample"
        let invalid: [ActivityFilterRule.Condition] = [
            .init(.text, " "), .init(.proxy, "unknown"), .init(.type, "secret"),
            .init(.type, "personal"), .init(.text, String(repeating: "*", count: 4097))
        ]
        for condition in invalid {
            let rule = ActivityFilterRule(name: "Test", logic: .any, conditions: [.init(.text, "*"), condition])
            XCTAssertNil(rule.test(sample))
        }
        let collision = ActivityFilterRule(id: "secret", name: "Test", conditions: [.init(.text, "*")])
        XCTAssertNil(collision.test(sample))
        let over = ActivityFilterRule(name: "Test", conditions: Array(repeating: .init(.text, "*"), count: 17))
        XCTAssertNil(over.test(sample))
    }

    func testMediaAssignmentChangesWithActiveListAndMissingState() {
        var sample = ActivityFilterSample()
        sample.typeID = "video"
        sample.proxy = true
        sample.fileName = "Screen Recording 1.mov"
        func matches(_ ids: [String], missing: Bool = false) -> Set<String> {
            let plan = ActivityFilterPlan(.init(selectedID: nil, orderedIDs: ids, allowsMultiple: false))
            return plan.assignments(for: sample, recent: false, missing: missing)
        }
        XCTAssertEqual(matches(["media", "video", "proxies"]), ["video"])
        XCTAssertEqual(matches(["video", "recordings", "proxies"]), ["recordings"])
        XCTAssertEqual(matches(["recordings", "missing"], missing: true), ["missing"])
        sample.fileName = "Ordinary.mov"
        XCTAssertEqual(matches(["video", "recordings"]), ["video"])
    }

    func testLocalHintsCoverCatalogGroupsWithoutChangingPrimaryType() {
        let plan = ActivityFilterPlan(.init(selectedID: nil, orderedIDs: []))
        var sample = ActivityFilterSample()
        let cases: [(String, String, String, String, Set<String>)] = [
            ("text", "Notes", "md", "# Prompt: review\n- [ ] TODO: check\n> quote\n~~~swift\n~~~",
             ["text", "prompt", "todo", "notes", "markdown", "quotes", "fences"]),
            ("text", "Terminal", "", "Error: example\n@@ -1 +2 @@", ["terminal", "trace", "patch"]),
            ("text", "ChatGPT", "", "An example", ["response"]),
            ("text", "", "", "00:00:01,000 --> 00:00:02,000\nHello", ["timestamps", "subtitles", "transcript"]),
            ("color", "", "", "#0A84FF", ["hex"]),
            ("image", "Screenshot watcher", "png", "", ["screenshot"]),
            ("audio", "", "wav", "", ["audio", "media", "lossless"]),
            ("file", "", "docx", "", ["word", "documents"]),
            ("file", "", "key", "", ["slides", "documents"]),
            ("file", "", "pdf", "", ["pdf", "documents"]),
            ("data", "", "", "a\tb\n1\t2", ["tables", "sheets", "documents"]),
            ("data", "", "", "---\nname: sample", ["yaml"]),
            ("data", "", "", "<svg><path/></svg>", ["svg", "xml"]),
            ("data", "", "", #"{"sample":true}"#, ["json"])
        ]
        for (type, app, ext, text, expected) in cases {
            sample.typeID = type
            sample.app = app
            sample.fileExtension = ext
            sample.text = text
            let hits = plan.assignments(for: sample, recent: false, missing: false)
            XCTAssertTrue(expected.isSubset(of: hits), "Missing filters \(expected.subtracting(hits))")
            XCTAssertTrue(hits.contains(type))
        }
        sample.text = "{invalid}"
        XCTAssertFalse(plan.assignments(for: sample, recent: false, missing: false).contains("json"))
    }
}
