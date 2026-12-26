// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CopyFrostCore

final class CN83ActivityConfigTests: XCTestCase {
    func testTextCatalogResolvesByStableIDAndExcludesMediaOnlyActions() {
        let expected = [
            "fence": "Wrap as a code block", "ansi": "Remove terminal colors",
            "prompt": "Prepare a prompt", "context": "Wrap as context", "extract": "Extract code blocks",
            "cleanmd": "Markdown to plain text", "unwrap": "Join wrapped lines", "hyphens": "Repair split words",
            "bullets": "Make a bullet list", "quote": "Quote as Markdown", "linkmd": "Link as Markdown",
            "cite": "Format citation", "dedupe": "Remove duplicate lines", "sort": "Sort lines",
            "csv": "Table to CSV", "tablemd": "Table to Markdown", "cssToken": "Make CSS variable",
            "imageMd": "Image as Markdown", "fileName": "File name only", "duration": "Duration as timecode",
            "timecode": "Timecode to seconds", "srt": "SRT to WebVTT", "untimed": "Remove timestamps",
            "cueList": "Create cue list"
        ]
        let config = TransformConfig.empty
        let ids = config.availableTransforms().map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        for key in ["dimensions", "mediaInfo", "frame"] {
            XCTAssertNil(config.transform(withID: TransformID("builtin." + key)))
        }
        let missing = expected.keys.filter { !ids.contains(TransformID("builtin." + $0)) }
        XCTAssertEqual(missing.sorted(), [])
        for (key, title) in expected where !missing.contains(key) {
            let id = TransformID("builtin." + key)
            XCTAssertEqual(config.transform(withID: id)?.displayTitle, title, key)
        }
    }

    func testExistingRecipeAndRuleSurviveAnActivityWithTheSameTitle() throws {
        let rules = try JSONEncoder().encode(["example.notes": BuiltinTransform.jsonPretty.id])
        let legacy = #"""
        {"userScripts":[],"rulesByBundleID":\#(String(decoding: rules, as: UTF8.self)),
         "recipes":[{"id":"7D126FFC-171C-4D05-B1E4-63805F4F7CBF","name":"Sort lines",
                     "source":"trim()","mode":"Steps","enabled":true}]}
        """#
        var config = try JSONDecoder().decode(TransformConfig.self, from: Data(legacy.utf8))
        let recipe = try XCTUnwrap(config.recipes.first)
        XCTAssertEqual(config.autoTransform(forBundleID: "example.notes"), .builtin(.jsonPretty))
        XCTAssertEqual(config.transform(withID: recipe.transformID), .recipe(recipe))
        let id = TransformID("builtin.sort")
        let choice = try XCTUnwrap(config.transform(withID: id))
        XCTAssertEqual(choice.displayTitle, recipe.name)
        XCTAssertNotEqual(choice.id, recipe.transformID)
        config.rulesByBundleID["example.data"] = id
        config.setEnabled(false, for: id)
        let encoded = try JSONEncoder().encode(config)
        var restored = try JSONDecoder().decode(TransformConfig.self, from: encoded)
        XCTAssertNil(restored.autoTransform(forBundleID: "example.data"))
        XCTAssertTrue(restored.disabledBuiltins.contains(id))
        XCTAssertEqual(restored.recipes, [recipe])
        XCTAssertEqual(restored.transform(withID: recipe.transformID), .recipe(recipe))
        restored.setEnabled(true, for: id)
        XCTAssertEqual(restored.autoTransform(forBundleID: "example.data"), choice)
        XCTAssertEqual(restored.autoTransform(forBundleID: "example.notes"), .builtin(.jsonPretty))
    }

    func testExtractionUsesExistingPreviewAndPasteProtection() async throws {
        let engine = TransformEngine()
        let choice = try XCTUnwrap(TransformConfig.empty.transform(withID: TransformID("builtin.extract")))
        func request(_ body: String, concealed: Bool = false) -> PasteRequest {
            PasteRequest(formats: [], plainText: "~~~\n" + body + "\n~~~", concealed: concealed,
                         sourceBundleID: "example.notes")
        }
        let ordinary = try await engine.preparePaste(request("Review notes"), transform: choice)
        XCTAssertEqual(ordinary.plainText, "Review notes")
        XCTAssertEqual(ordinary.sourceBundleID, "example.notes")
        XCTAssertFalse(ordinary.concealed)
        await XCTAssertThrowsErrorAsync(try await engine.preparePaste(request("Review notes", concealed: true),
                                                                    transform: choice))
        let protected = request(String(repeating: "a", count: 32))
        let source = try XCTUnwrap(protected.plainText)
        await XCTAssertThrowsErrorAsync(try await engine.apply(choice, to: source)) { error in
            XCTAssertTrue(error.localizedDescription == "This result cannot be used.")
        }
        await XCTAssertThrowsErrorAsync(try await engine.preparePaste(protected, transform: choice))
    }
}
