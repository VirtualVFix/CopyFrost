// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

@MainActor
final class TransformRecipePinTests: XCTestCase {
    private func library() async throws -> TransformConfig {
        var config = TransformConfig.empty
        let engine = TransformEngine(runner: TestRecipeRunner())
        for enabled in [true, false] {
            var draft = TransformDraft()
            draft.name = enabled ? "Example A" : "Example B"
            draft.enabled = enabled
            let tested = try await engine.test(draft)
            try config.save(tested)
        }
        return config
    }

    func testDeferredDeletionUpdatesOnlyTheLatestSavedCustomPins() async throws {
        let original = try await library()
        let deleted = try XCTUnwrap(original.recipes.first?.transformID)
        let disabled = try XCTUnwrap(original.recipes.last?.transformID)
        let guide = GuideCapacityCommit()
        guide.begin()
        var pending = guide.editingValue(original)
        pending.removeRecipe(id: deleted)
        XCTAssertTrue(guide.deferIfWriting(pending))
        var second = guide.editingValue(original)
        second.options.jsonIndent = .tab
        XCTAssertTrue(guide.deferIfWriting(second))

        var latest = AppSettings.default
        latest.maxItems = 71
        latest.maskRecords = true
        latest.activitySelections.transforms = "code"
        latest.activitySelections.customFilters = ["json"]
        latest.activitySelections.customTransforms = ["plain", deleted.rawValue, disabled.rawValue, "frame", "unknown"]
        XCTAssertNil(latest.removingDeletedRecipePins(from: original, to: original))
        let committed = try XCTUnwrap(guide.end())
        XCTAssertEqual(committed.options.jsonIndent, .tab)
        let updated = try XCTUnwrap(latest.removingDeletedRecipePins(from: original, to: committed))
        var expected = latest
        expected.activitySelections.customTransforms = ["plain", disabled.rawValue, "frame", "unknown"]
        XCTAssertEqual(updated, expected)
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        store.save(updated)
        XCTAssertEqual(store.load(), expected)
    }

    func testResetAndDisablePreservePinsAndDeletionCanLeaveAnEmptyCustomList() async throws {
        let original = try await library()
        let id = try XCTUnwrap(original.recipes.first?.transformID)
        var settings = AppSettings.default
        settings.activitySelections.transforms = "custom"
        settings.activitySelections.customTransforms = [id.rawValue]
        var edited = original
        edited.setEnabled(false, for: id)
        XCTAssertNil(settings.removingDeletedRecipePins(from: original, to: edited))
        edited.restoreDefaults()
        XCTAssertNil(settings.removingDeletedRecipePins(from: original, to: edited))
        var deleted = edited
        deleted.removeRecipe(id: id)
        let updated = try XCTUnwrap(settings.removingDeletedRecipePins(from: edited, to: deleted))
        XCTAssertEqual(updated.activitySelections.transforms, "custom")
        XCTAssertEqual(updated.activitySelections.customTransforms, [])
        XCTAssertNil(updated.removingDeletedRecipePins(from: edited, to: deleted))
        XCTAssertNil(AppSettings.default.removingDeletedRecipePins(from: edited, to: deleted))
    }
}
