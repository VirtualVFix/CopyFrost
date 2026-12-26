// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

final class CN84ActivityFilterEditorTests: XCTestCase {
    func testFilterEditorProvidesSampleTestAndSaveActions() throws {
        let settings = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CopyFrostUI/Settings")
        let search = try String(contentsOf: settings.appendingPathComponent("SettingsSearch.swift"), encoding: .utf8)
        XCTAssertTrue(search.contains(#""settings.search.empty""#))

        let files = try FileManager.default.contentsOfDirectory(at: settings, includingPropertiesForKeys: nil)
        let sheet = settings.deletingLastPathComponent().appendingPathComponent("Components/EditorSheet.swift")
        let editor = try (files.filter { $0.lastPathComponent.hasPrefix("ActivityFilter") } + [sheet])
            .map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")
        for label in ["Test sample", "Run test", "Save & pin"] {
            XCTAssertTrue(editor.contains("\"\(label)\""), "Missing filter editor control: \(label)")
        }
    }

    @MainActor
    func testFilterEditorStandsOnTheEditorPlate() throws {
        let view = LaidOutView(ActivityFilterEditor(existingNames: [], onSave: { _ in }, onCancel: {}))
        defer { view.close() }
        let ground = try view.bitmap().rgb(6, view.host.bounds.height / 2, width: view.host.bounds.width)
        // The design's plate, drawn through the same color conversion.
        let design = LaidOutView(Color(.sRGB, red: 245 / 255, green: 245 / 255, blue: 248 / 255)
            .frame(width: 20, height: 20))
        defer { design.close() }
        XCTAssertEqual(ground, try design.bitmap().rgb(10, 10, width: 20))
    }

    @MainActor
    func testTheFilterEditorShowsItsWholeBodyWhereTheScreenHasRoom() throws {
        let rule = ActivityFilterRule(id: "user-1", name: "Review", conditions: [.init(.text, "TODO")])
        let view = LaidOutView(ActivityFilterEditor(rule: rule, existingNames: [rule.name],
                                                    onSave: { _ in }, onCancel: {}))
        defer { view.close() }
        let document = try XCTUnwrap(view.outerScroll().documentView).frame.height
        let screen = NSScreen.main?.visibleFrame.height ?? 800
        XCTAssertEqual(view.host.bounds.height, min(ceil(document) + 107, screen - 92), accuracy: 1)
        XCTAssertEqual(view.host.bounds.width, 586)
    }

    /// The design's sheet is 729 points high with one condition.
    @MainActor
    func testFilterEditorHasTheHeightOfTheDesign() throws {
        let document = ActivityFilterEditor(existingNames: [], onSave: { _ in }, onCancel: {})
        let view = LaidOutView(document, size: CGSize(width: 586, height: 900))
        defer { view.close() }
        let body = try XCTUnwrap(view.outerScroll().documentView).frame.height
        XCTAssertEqual(body + 55 + 52, 729, accuracy: 3)
    }

    @MainActor
    func testPatternHintShowsItsBackslashes() {
        let words = #"* matches any number of characters. ? matches one. Use \* or \? for a literal symbol. "#
            + "Example: *review*."
        XCTAssertEqual(ActivityFilterEditor.patternHint, Text(verbatim: words))
        // The control: read as Markdown, the same words are a different text and lose the backslashes.
        XCTAssertNotEqual(Text(LocalizedStringKey(words)), Text(verbatim: words))
    }

    func testANewFilterStartsNamedAfterTheFirstFreeExampleName() {
        XCTAssertEqual(ActivityFilterDraft(rule: nil).rule.name, "Action items")
        var draft = ActivityFilterDraft(rule: nil, existingNames: ["action items", "Action items 2"])
        XCTAssertEqual(draft.rule.name, "Action items 3")
        draft.apply(.links)
        XCTAssertEqual(draft.rule.name, "Markdown links", "A numbered name follows the example too")
        draft = ActivityFilterDraft(rule: nil)
        draft.apply(.links)
        XCTAssertEqual(draft.rule.name, "Markdown links", "The name follows the example")
        draft.rule.name = "Mine"
        draft.apply(.json)
        XCTAssertEqual(draft.rule.name, "Mine")
        var saved = ActivityFilterDraft(rule: ActivityFilterRule(name: "Action items", conditions: [.init(.text, "a")]))
        saved.apply(.links, editing: true)
        XCTAssertEqual(saved.rule.name, "Action items", "A saved filter keeps its name")
    }

    func testTryAnotherShowsASampleThatTheExampleDoesNotMatch() {
        for example in ActivityFilterDraft.Example.allCases {
            var draft = ActivityFilterDraft(rule: nil)
            draft.apply(example)
            draft.run()
            draft.tryAnother()
            XCTAssertNil(draft.result)
            draft.run()
            XCTAssertEqual(draft.result, false, example.rawValue)
            draft.tryAnother()
            XCTAssertEqual(draft.sample, example.sample)
        }
        var custom = ActivityFilterDraft(rule: ActivityFilterRule(name: "Mine", conditions: [.init(.text, "a")]))
        var seen: [ActivityFilterSample] = []
        for _ in 0..<10 {
            custom.tryAnother()
            if !seen.contains(custom.sample) { seen.append(custom.sample) }
        }
        XCTAssertEqual(seen.count, 10)
        XCTAssertEqual(custom.rule.conditions, [.init(.text, "a")])
    }

    func testMatchAndNoMatchBothRequireCurrentTestAndUniqueName() throws {
        var draft = ActivityFilterDraft(rule: nil)
        draft.apply(.action)
        XCTAssertNil(draft.validatedRule(excluding: []))
        draft.run()
        XCTAssertEqual(draft.result, true)
        let saved = try XCTUnwrap(draft.validatedRule(excluding: []))
        XCTAssertNil(draft.validatedRule(excluding: [" action ITEMS "]))
        for name in [" ", "All", "Music", "Audio", "json", String(repeating: "a", count: 45)] {
            draft.rule.name = name
            XCTAssertNil(draft.validatedRule(excluding: []))
        }
        draft.rule.name = "  Changed name  "
        draft.sample.text = "Finished"
        XCTAssertNil(draft.result)
        XCTAssertNil(draft.validatedRule(excluding: []))
        draft.run()
        XCTAssertEqual(draft.result, false)
        let updated = try XCTUnwrap(draft.validatedRule(excluding: []))
        XCTAssertEqual(updated.name, "Changed name")
        XCTAssertEqual(updated.id, saved.id)
        draft.rule.conditions[0].value = "Finished"
        XCTAssertNil(draft.result)
        draft.run()
        XCTAssertEqual(draft.result, true)
        draft.rule.logic = .any
        XCTAssertNil(draft.result)
    }

    func testExamplesUseSampleMetadataAndNeverEncodeItInTheRule() throws {
        var draft = ActivityFilterDraft(rule: nil)
        for example in ActivityFilterDraft.Example.allCases {
            draft.apply(example)
            draft.run()
            XCTAssertEqual(draft.result, true, example.rawValue)
        }
        draft.apply(.wildcard)
        draft.sample.app = "Other Notes"
        draft.run()
        XCTAssertEqual(draft.result, false)
        draft.sample.app = "Notebook"
        XCTAssertNil(draft.result)
        draft.sample.text = "review1 sample-only-identifier"
        draft.run()
        let rule = try XCTUnwrap(draft.validatedRule(excluding: []))
        let encoded = try JSONEncoder().encode(rule)
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains("sample-only-identifier"))
        var edit = ActivityFilterDraft(rule: rule)
        XCTAssertEqual(edit.rule.id, rule.id)
        XCTAssertNil(edit.result)
        edit.sample.text = String(repeating: "x", count: 65_537)
        edit.run()
        XCTAssertNotNil(edit.error)
        XCTAssertNil(edit.validatedRule(excluding: []))
    }

    #if DEBUG && COPYFROST_CODE_TOOLS
    func testCodeAcceptsOnlyFixedSampleExamplesAndNeverProducesASavableRule() {
        var draft = ActivityFilterDraft(rule: nil)
        draft.apply(.action)
        draft.code = true
        draft.run()
        XCTAssertEqual(draft.result, true)
        XCTAssertNil(draft.validatedRule(excluding: []))
        let original = draft.rule
        draft.apply(.json)
        XCTAssertEqual(draft.rule, original)
        draft.run()
        XCTAssertEqual(draft.result, true)
        draft.source = "def matches(text):\n    return True"
        XCTAssertNil(draft.result)
        draft.run()
        XCTAssertNil(draft.result)
        XCTAssertNotNil(draft.error)
        draft.source = String(repeating: "x", count: 4097)
        draft.run()
        XCTAssertNil(draft.result)
        XCTAssertNotNil(draft.error)
        draft.code = false
        XCTAssertNil(draft.error)
        XCTAssertNil(draft.validatedRule(excluding: []))
        draft.run()
        XCTAssertNotNil(draft.validatedRule(excluding: []))
    }

    func testCodeErrorExamplesFailAndRestoreBringsTheExampleBack() {
        var draft = ActivityFilterDraft(rule: nil)
        draft.code = true
        draft.apply(.links)
        for (error, message) in [(EditorCodeTools.Example.type, "Compare text with a quoted string."),
                                 (.limit, "Use up to 16 comparisons.")] {
            draft.showCodeExample(error)
            XCTAssertEqual(draft.error, message)
            XCTAssertNil(draft.validatedRule(excluding: []))
            draft.showCodeExample(.restore)
            XCTAssertNil(draft.error)
            XCTAssertEqual(draft.example, .links)
        }
    }
    #endif
}
