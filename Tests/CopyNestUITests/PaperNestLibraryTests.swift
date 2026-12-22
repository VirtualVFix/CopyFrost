// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyNestCore
@testable import CopyNestUI

@MainActor
final class PaperNestLibraryTests: XCTestCase {
    let catalog = PaperNestCatalog.make(available: TransformConfig.empty.availableTransforms())

    func testLibraryDestinationsAndHistoryUseStableIDs() {
        let sections = Set(SettingsSection.allCases.map(\.rawValue))
        XCTAssertTrue(sections.contains("view"))
        XCTAssertTrue(sections.contains("activities"))
        XCTAssertTrue(sections.contains("filters"))
        XCTAssertEqual(CategoryFilter(rawValue: "music"), .music)
        XCTAssertEqual(CategoryFilter(rawValue: "media")?.label, "Media")
        XCTAssertEqual(CategoryFilter(rawValue: "json")?.label, "JSON")
        XCTAssertNil(CategoryFilter(rawValue: "unknown filter"))
    }

    func testSetupUsesTheMatchingActivityListsWithoutDiscardingCustomOrders() {
        var settings = AppSettings.default
        settings.activitySelections.filters = "video"
        settings.activitySelections.transforms = "code"
        settings.activitySelections.customFilters = ["json", "data"]
        settings.activitySelections.customTransforms = []
        let snapshot = catalog.snapshot(settings, captureEnabled: false)
        XCTAssertEqual(snapshot.filters.ids.first, "video")
        XCTAssertTrue(snapshot.filters.ids.contains("proxies"))
        XCTAssertTrue(snapshot.transforms.ids.contains("pretty"))
        XCTAssertFalse(snapshot.transforms.ids.contains("cssToken"))
        XCTAssertEqual(snapshot.appliedSettings.activitySelections, settings.activitySelections)
        settings.activitySelections.transforms = "custom"
        XCTAssertEqual(catalog.snapshot(settings, captureEnabled: false).transforms.ids, [])
    }

    func testCustomFilterKeepsItsConditionsAndNeverLogsItsContent() throws {
        let rule = ActivityFilterRule(id: "user-1", name: "Synthetic category",
                                      conditions: [.init(.text, "prefix*")])
        var json = try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode(AppSettings.default))
                                 as? [String: Any])
        json["customHistoryFilters"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode([rule]))
        let value = try JSONDecoder().decode(AppSettings.self, from: JSONSerialization.data(withJSONObject: json))
        let saved = try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
                                  as? [String: Any])
        let persisted = try XCTUnwrap(saved["customHistoryFilters"] as? [[String: Any]])
        XCTAssertEqual(persisted.first?["id"] as? String, rule.id)
        let messages = value.changeMessages(since: .default)
        XCTAssertEqual(messages.count, 1)
        XCTAssertFalse(messages.joined().contains("prefix"))
        XCTAssertFalse(messages.joined().contains(rule.name))
    }
}
