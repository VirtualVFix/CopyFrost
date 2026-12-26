// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI
import XCTest
@testable import CopyFrostUI

@MainActor
final class LibrarySelectionViewTests: XCTestCase {
    func testFilterSearchKeepsNameMatches() throws {
        let view = library(.filters)
        let all = view.matches("", category: "All").map(\.id)
        XCTAssertTrue(all.contains("recent") && all.contains("pinned"))
        let results = view.matches("Last hour", category: "All").map(\.id)
        XCTAssertTrue(results.contains("recent"))
        XCTAssertFalse(results.contains("pinned"))
    }

    func testFilterSearchFindsCategory() throws {
        let view = library(.filters)
        let ids = view.matches("  sTaTuS  ", category: "All").map(\.id)
        for id in ["pinned", "recent", "missing"] {
            XCTAssertTrue(ids.contains(id), id)
        }
        XCTAssertFalse(ids.contains("proxies"))
        XCTAssertEqual(view.matches("Last hour", category: "Status").map(\.id), ["recent"])
        XCTAssertTrue(view.matches("Last hour", category: "Custom").isEmpty)
    }

    func testCustomCategoryKeepsEditorAccessWithoutMatchingRuleContents() throws {
        var settings = AppSettings.default
        settings.customHistoryFilters = [
            ActivityFilterRule(id: "user-1", name: "Review", conditions: [.init(.text, "synthetic-condition")])
        ]
        let view = library(.filters, settings: settings)
        let rule = try XCTUnwrap(view.matches("Custom", category: "All").first { $0.id == "user-1" })
        XCTAssertTrue(view.editableIDs.contains(rule.id))
        XCTAssertFalse(view.editableIDs.contains("recent"))
        let pinned = view.selection.applying(.pin(rule.id, in: .filters), to: view.snapshot)
        XCTAssertEqual(pinned.filters.ids, view.snapshot.filters.ids + [rule.id])
        XCTAssertTrue(view.matches("synthetic-condition", category: "All").isEmpty)
    }

    func testTransformSearchFindsCategoryWithWildcard() throws {
        let view = library(.transforms)
        let ids = view.matches("Code & d?ta", category: "All").map(\.id)
        XCTAssertTrue(ids.contains("pretty"))
        XCTAssertTrue(ids.contains("minify"))
        XCTAssertFalse(ids.contains("trim"))
        XCTAssertEqual(view.matches("Trim *whitespace", category: "Text").map(\.id), ["trim"])
        XCTAssertTrue(view.matches("Code & d?ta", category: "Text").isEmpty)
    }

    func testBuiltInFiltersAreDescribedByWhatTheyMatch() throws {
        let rules = Dictionary(uniqueKeysWithValues: ActivityFilterCatalog.builtIns.map { ($0.id, $0) })
        for filter in PaperNestCatalog.filters {
            let rule = try XCTUnwrap(rules[filter.id], filter.id)
            XCTAssertEqual(filter.description, rule.description, filter.id)
            XCTAssertFalse(filter.description.isEmpty, filter.id)
            XCTAssertEqual(filter.name, rule.name, filter.id)
        }
    }

    func testEveryActivitySymbolExists() {
        for activity in PaperNestCatalog.make(available: []).activities {
            XCTAssertNotNil(NSImage(systemSymbolName: activity.choice.symbol, accessibilityDescription: nil), activity.id)
        }
    }

    func testActivitySelectorUsesTwoColumnsThrough820Points() throws {
        for width: CGFloat in [800, 820, 821, 908] {
            let layout = LibrarySelectionView.Layout(width: width)
            XCTAssertEqual(layout.activityColumns, width <= 820 ? 2 : 1, "Width \(width)")
        }
    }

    func testLibrariesStackThrough820Points() throws {
        _ = NSApplication.shared
        for mode in [ActivitySelectionPane.Mode.filters, .transforms] {
            let view = library(mode)
            for width: CGFloat in [800, 820, 821, 908] {
                let layout = LibrarySelectionView.Layout(width: width)
                let sidebar = width <= 820 ? SettingsLayout.sidebarWidth : SettingsLayout.regularSidebarWidth
                let column = VStack(alignment: .leading, spacing: 11) {
                    view.lists(compact: layout.compact)
                }
                .font(.system(size: 12.5)).frame(width: width - sidebar - 40)
                let height = NSHostingView(rootView: column).fittingSize.height
                let wideHeight: CGFloat = mode == .filters ? 350 : 362
                XCTAssertEqual(height, width <= 820 ? 559 : wideHeight, accuracy: 1, "\(mode) at \(width)")
            }
        }
    }

    func testPreviewingAnotherSetKeepsAppliedStateAccessible() throws {
        let view = library(.activities)
        XCTAssertEqual(view.card("basic", previewID: nil).value, "Previewing, applied to both lists")
        XCTAssertEqual(view.card("code", previewID: nil).value, "Not applied")
        XCTAssertEqual(view.card("basic", previewID: "code").value, "Applied to both lists")
        XCTAssertEqual(view.card("code", previewID: "code").value, "Previewing, not applied")
        XCTAssertEqual(view.card("basic", previewID: "retired").value, "Previewing, applied to both lists")
    }

    func testSeparateAppliedListsAndPreviewAreAnnounced() throws {
        var settings = AppSettings.default
        settings.activitySelections.transforms = "code"
        let view = library(.activities, settings: settings)
        XCTAssertEqual(view.card("basic", previewID: nil).value, "Previewing, applied to filters only")
        XCTAssertEqual(view.card("code", previewID: nil).value, "Applied to transforms only")
        XCTAssertEqual(view.card("basic", previewID: "code").value, "Applied to filters only")
        XCTAssertEqual(view.card("code", previewID: "code").value, "Previewing, applied to transforms only")
    }

    func testActivityCardKeepsItsActionsAtTheBottom() throws {
        let size = CGSize(width: 908, height: 700)
        let bottoms = try ["basic", "audio", "code"].map { id -> Int in
            var settings = AppSettings.default
            settings.activitySelections.filters = id
            let view = LaidOutView(library(.activities, settings: settings), size: size)
            defer { view.close() }
            let bitmap = try view.bitmap()
            // The lowest blue of the right column is the card's main button.
            return try XCTUnwrap(stride(from: Int(size.height) - 1, to: 0, by: -1).first { y in
                try stride(from: Int(size.width * 0.6), to: Int(size.width), by: 4).contains { x in
                    let color = try bitmap.rgb(CGFloat(x), CGFloat(y), width: size.width)
                    return color[0] < 60 && color[2] > 200
                }
            })
        }
        XCTAssertEqual(Set(bottoms).count, 1, "\(bottoms)")
    }

    private func library(_ mode: ActivitySelectionPane.Mode, settings: AppSettings = .default) -> LibrarySelectionView {
        LibrarySettingsPane(settings: .constant(settings), transforms: .constant(.empty), mode: mode).selection
    }
}
#endif
