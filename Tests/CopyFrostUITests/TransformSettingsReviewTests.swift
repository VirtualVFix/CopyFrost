// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CopyFrostCore
@testable import CopyFrostUI

final class TransformSettingsReviewTests: XCTestCase {
    private func configured() throws -> TransformConfig {
        let json = """
        {"userScripts":[],"rulesByBundleID":{},"recipes":[
          {"id":"C8E472C4-837D-4342-98A8-5FB8F7776E49","name":"Example",
           "source":"trim()","mode":"Steps","enabled":true}
        ]}
        """
        var config = try JSONDecoder().decode(TransformConfig.self, from: Data(json.utf8))
        config.rulesByBundleID["example.recipe"] = try XCTUnwrap(config.recipes.first?.transformID)
        config.rulesByBundleID["example.builtin"] = BuiltinTransform.jsonPretty.id
        config.setEnabled(false, for: BuiltinTransform.jsonPretty.id)
        config.options.colorFormat = .cmyk
        config.options.jsonIndent = .tab
        config.options.terminalWidth = .columns(53)
        config.options.collapseWhitespace = false
        config.restoreTerminalOnCopy = true
        return config
    }

    @MainActor
    func testBuiltinsNoteNamesTheAssignedRepeatKeyOnlyWhenItWorks() {
        var shortcuts = ShortcutPreferences()
        let plain = "Turn off a transform to hide it and pause its rules."
        XCTAssertEqual(TransformsSettingsPane.builtinsNote(repeatKey: TransformsSettingsPane.repeatKey(shortcuts)),
                       plain + " Use ⌥⌘↩ to repeat your last successful transform.")
        shortcuts.bindings[.repeatTransform] = LocalShortcut(key: "t", modifiers: [.control, .command])
        XCTAssertEqual(TransformsSettingsPane.repeatKey(shortcuts), "⌃⌘T")
        shortcuts.bindings[.repeatTransform] = shortcuts[.pin]
        XCTAssertEqual(TransformsSettingsPane.builtinsNote(repeatKey: TransformsSettingsPane.repeatKey(shortcuts)), plain)
    }

    func testRestoreRequiresExplicitConfirmationAndKeepsRecipes() throws {
        let original = try configured()
        let review = TransformSettingsReview.restore(original)
        XCTAssertEqual(review.title, "Restore transform defaults?")
        XCTAssertEqual(review.action, "Restore defaults")
        XCTAssertEqual(review.message, "This removes all source app rules, turns on all built-in transforms and turns off your custom recipes without deleting them. It also resets formatting options and turns off “Restore layout on copy” for Terminal.")
        XCTAssertNil(review.change(over: original, confirmed: false))
        let result = try XCTUnwrap(review.change(over: original, confirmed: true))
        XCTAssertTrue(result.rulesByBundleID.isEmpty)
        XCTAssertEqual(result.availableTransforms(), BuiltinTransform.allCases.map(Transform.builtin))
        XCTAssertEqual(result.recipes.map(\.id), original.recipes.map(\.id))
        XCTAssertEqual(result.recipes.map(\.source), original.recipes.map(\.source))
        XCTAssertTrue(result.recipes.allSatisfy { !$0.enabled })
        XCTAssertEqual(result.options, TransformOptions())
        XCTAssertFalse(result.restoreTerminalOnCopy)
    }

    func testConcurrentEditsInvalidateDestructiveReview() throws {
        let original = try configured()
        var latest = original
        latest.rulesByBundleID["example.new"] = BuiltinTransform.urlDecode.id
        XCTAssertNil(TransformSettingsReview.restore(original).change(over: latest, confirmed: true))
        let recipe = try XCTUnwrap(original.recipes.first)
        latest.setEnabled(false, for: recipe.transformID)
        XCTAssertNil(TransformSettingsReview.delete(recipe).change(over: latest, confirmed: true))
    }

    func testDeleteRemovesOnlyReviewedRecipeAndItsRules() throws {
        let original = try configured()
        let review = TransformSettingsReview.delete(try XCTUnwrap(original.recipes.first))
        XCTAssertEqual(review.title, "Delete transform?")
        XCTAssertEqual(review.action, "Delete")
        XCTAssertEqual(review.message, "This also removes its source app rules and any pin in your Custom transform list.")
        XCTAssertNil(review.change(over: original, confirmed: false))
        var latest = original
        latest.options.jsonIndent = .fourSpaces
        let result = try XCTUnwrap(review.change(over: latest, confirmed: true))
        XCTAssertTrue(result.recipes.isEmpty)
        XCTAssertEqual(result.rulesByBundleID, ["example.builtin": BuiltinTransform.jsonPretty.id])
        XCTAssertEqual(result.options, latest.options)
        XCTAssertNil(review.change(over: result, confirmed: true))
    }
}
