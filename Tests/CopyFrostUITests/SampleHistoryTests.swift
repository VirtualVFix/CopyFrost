// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

final class SampleHistoryTests: XCTestCase {
    private static let filterName = "Clients of Northwind"
    private static let transformName = "Sign as Casey"

    private let catalog: SetupCatalog = {
        let plain = PaperNestCatalog.make(available: TransformConfig.empty.availableTransforms())
        func own(_ id: String, _ name: String) -> SetupChoice {
            SetupChoice(id: id, name: name, description: name, symbol: "star", sample: name, isCustom: true)
        }
        return SetupCatalog(basic: plain.basic, activities: plain.activities,
                            filters: plain.filters + [own("mine", SampleHistoryTests.filterName)],
                            transforms: plain.transforms + [own("sign", SampleHistoryTests.transformName)])
    }()

    private func draft(_ activities: [String] = [], _ change: (inout SetupSnapshot) -> Void = { _ in }) -> SetupSnapshot {
        var value = SetupSnapshot(settings: .default, activities: [], filters: .init(ids: []), transforms: .init(ids: []))
        value.select(activities, catalog: catalog)
        change(&value)
        return value
    }

    private func scene(_ snapshot: SetupSnapshot, _ subject: SampleHistoryScene.Subject,
                       hidden: Bool = false) -> SampleHistoryScene {
        SampleHistoryScene(snapshot, catalog: hidden ? catalog.hidingCustomNames : catalog, subject: subject,
                           activity: snapshot.activities.last ?? "basic")
    }

    private func count(_ filter: CategoryFilter, in scene: SampleHistoryScene) -> Int? {
        scene.chips.first { $0.filter == filter }?.count
    }

    func testTheLayoutStepFollowsTheChosenLayout() {
        for layout in SetupLayout.allCases {
            let shown = scene(draft { $0.layout = layout }, .layout)
            XCTAssertEqual(shown.layout, layout)
            XCTAssertEqual(shown.title, layout == .strip ? "Quick strip" : layout.choice.name + " · All")
            XCTAssertEqual(shown.selected.id, "note")
        }
        XCTAssertEqual(scene(draft { $0.layout = .strip }, .filters(nil)).layout, .side, "Filters need a list to filter")
    }

    func testManualMaskingHidesTheRowsAndTheFilters() {
        let masked = draft {
            $0.settings.recordingMode = .manualMask
            $0.settings.maskRecords = true
        }
        let shown = scene(masked, .layout)
        XCTAssertTrue(shown.masked && shown.chips.isEmpty)
        XCTAssertEqual(shown.title, "Side preview · Masked")
        for record in SampleRecord.all {
            XCTAssertFalse(shown.spoken.contains(record.name), record.id)
        }
        XCTAssertFalse(scene(masked, .filters(nil)).masked, "The other steps explain filters and transforms")
        let off = draft {
            $0.settings.recordingMode = .manualMask
            $0.settings.maskRecords = false
        }
        XCTAssertFalse(scene(off, .layout).masked)
    }

    func testBasicShowsEveryCopyWithOneChipForEachFilterThatHasMatches() {
        let shown = scene(draft(), .filters(nil))
        XCTAssertEqual(shown.title, "History · All")
        XCTAssertEqual(shown.records.map(\.id), SampleRecord.all.map(\.id))
        let filters: [CategoryFilter] = [.all, .proxies, .text, .link, .image, .data, .file]
        XCTAssertEqual(filters.map { count($0, in: shown) }, [17, 1, 5, 1, 1, 2, 2])
        XCTAssertEqual(shown.filterSet, "Basic")
    }

    func testThePointedFilterFiltersTheRows() {
        let shown = scene(draft(["code"]), .filters("json"))
        XCTAssertEqual(shown.title, "History · JSON")
        XCTAssertEqual(shown.records.map(\.id), ["json"])
        XCTAssertEqual(shown.selected.id, "json")
        XCTAssertEqual(shown.filterSet, "Code")
        XCTAssertEqual(scene(draft(["code"]), .filters(nil)).title, "History · Code")
        XCTAssertEqual(scene(draft(["code", "writing"]), .filters(nil)).filterSet, "Custom")

        let unpinned = scene(draft(["code"]), .filters("audio"))
        XCTAssertEqual(unpinned.filter, .music)
        XCTAssertEqual(unpinned.chips.last, .init(filter: .music, count: 1), "History adds the filter in use to the row")
    }

    func testEveryBuiltInFilterHasASampleOfItsOwn() {
        for filter in catalog.filters where !filter.isCustom {
            let shown = scene(draft { $0.filters.ids = [filter.id] }, .filters(filter.id))
            XCTAssertEqual(shown.filter.activityID, filter.id)
            XCTAssertFalse(shown.records.isEmpty, filter.id)
            XCTAssertEqual(shown.records.contains { $0.type == .credential }, filter.id == "secret", filter.id)
        }
    }

    func testABestMatchCountsEachCopyOnce() {
        let shown = scene(draft {
            $0.filters.ids = ["text", "todo", "prompt"]
            $0.settings.allowMultipleFilterMatches = false
        }, .filters(nil))
        XCTAssertEqual(shown.chips.dropFirst().map(\.count), [3, 1, 1])
        for record in SampleRecord.all + SampleRecord.extras {
            let ranks = record.filters.map { ActivityFilterCatalog.ranks[$0] ?? 0 }
            XCTAssertEqual(ranks, ranks.sorted(by: >), "\(record.id) must list its filters as History ranks them")
        }
    }

    func testTheNoteNamesTheCopyOnShowAndFollowsThePins() {
        let general = "All shows each record once. Only filters with matches appear in History."
        func note(_ pins: [String], pointed: String? = nil, multiple: Bool = true) -> String {
            scene(draft {
                $0.filters.ids = pins
                $0.settings.allowMultipleFilterMatches = multiple
            }, .filters(pointed)).matchNote
        }
        XCTAssertEqual(scene(draft(), .filters(nil)).matchNote, "Harbor cut.mp4 appears in All, Proxies and Video.")
        XCTAssertEqual(scene(draft(), .filters("audio")).matchNote, "Low Tide.wav appears in All and Music.")
        XCTAssertEqual(note(["json", "data"], pointed: "json"), "Service response appears in All, JSON and Data.")
        XCTAssertEqual(note(["data", "json"], pointed: "json"), "Service response appears in All, Data and JSON.",
                       "The names follow the order of the chips")
        XCTAssertEqual(note(["data", "json"], pointed: "json", multiple: false), "Service response appears in All and JSON.")
        XCTAssertEqual(note(["text", "link", "code"]), general)
        XCTAssertEqual(note([]), general)
        for filter in PaperNestCatalog.filters {
            let shown = scene(draft { $0.filters.ids = [filter.id] }, .filters(filter.id))
            XCTAssertTrue(shown.matchNote.hasPrefix(shown.selected.name + " appears in All and "), filter.id)
        }
    }

    func testTheMovieFollowsTheProxyChoice() {
        XCTAssertEqual(scene(draft(), .layout).moviePath, .proxy)
        let copies = scene(draft { $0.settings.proxyPolicy.largeFilesEnabled = false }, .filters("proxies"))
        XCTAssertEqual(copies.moviePath, .copy)
        XCTAssertEqual(copies.filter, .all, "Without proxies the filter has nothing to show")
        XCTAssertEqual(scene(draft(["media"]), .filters("missing")).moviePath, .missing)
    }

    func testTheTransformMenuDimsWhatDoesNotFitTheSelectedCopy() throws {
        let basic = scene(draft(), .transforms(nil))
        XCTAssertEqual(basic.title, "Transform menu · All")
        XCTAssertEqual(basic.menuTitle, "Basic transforms")
        let menu = try XCTUnwrap(basic.menu)
        XCTAssertEqual(menu.map(\.id), draft().transforms.ids)
        XCTAssertEqual(menu.filter { !$0.fits }.map(\.id), ["color", "pretty", "minify", "unb64"])

        let pretty = scene(draft(["code"]), .transforms("pretty"))
        XCTAssertEqual(pretty.selected.id, "json")
        XCTAssertEqual(pretty.title, "Transform menu · JSON")
        XCTAssertEqual(pretty.menu?.filter(\.highlighted).map(\.id), ["pretty"])
        XCTAssertNil(scene(draft(), .filters(nil)).menu)

        let ids = catalog.transforms.map(\.id)
        let far = try XCTUnwrap(ids.dropLast().last)
        let long = scene(draft { $0.transforms.ids = ids }, .transforms(far))
        XCTAssertEqual(long.menu?.count, SampleHistoryScene.menuLimit)
        XCTAssertEqual(long.menu?.last?.id, far, "The pointed transform must be in view")
    }

    func testEveryBuiltInTransformFindsACopyItFits() {
        for transform in catalog.transforms {
            let shown = scene(draft { $0.transforms.ids = [transform.id] }, .transforms(transform.id))
            XCTAssertEqual(shown.menu?.first?.fits, true, transform.id)
            XCTAssertNotEqual(shown.selected.type, .credential)
        }
    }

    func testNamesOfTheUserNeverAppearWhileTheyAreHidden() {
        let value = draft {
            $0.filters.ids = ["mine", "text"]
            $0.transforms.ids = ["sign", "trim"]
        }
        func words(_ scene: SampleHistoryScene) -> String { String(reflecting: scene) + scene.spoken }
        for subject in [SampleHistoryScene.Subject.filters("mine"), .filters(nil), .transforms("sign"), .layout] {
            let shown = words(scene(value, subject, hidden: true))
            XCTAssertFalse(shown.contains(Self.filterName) || shown.contains(Self.transformName), "\(subject)")
        }
        XCTAssertTrue(scene(value, .transforms("sign"), hidden: true).spoken.contains("Custom transform"))
        XCTAssertTrue(scene(value, .transforms("sign")).spoken.contains(Self.transformName))
        XCTAssertEqual(scene(value, .filters("mine")).filter, .all, "A preview never runs the user's rule")
    }

    func testTheProtectedCopyHoldsNothingToShow() throws {
        let secret = try XCTUnwrap(SampleRecord.all.first { $0.type == .credential })
        XCTAssertNil(secret.text)
        let row = secret.row(number: 1, opened: Date(), movie: .proxy)
        XCTAssertTrue(row.isProtected)
        XCTAssertEqual(row.preview, "")
        XCTAssertNil(row.fileName ?? row.referenceName)
        XCTAssertTrue(scene(draft(), .filters("secret")).spoken.contains("Selected: Protected item"))
    }

    func testARowJoinsTheLinesOfACopyWithoutTheirIndentation() throws {
        let code = try XCTUnwrap(SampleRecord.all.first { $0.id == "swift" })
        XCTAssertTrue(code.row(number: 1, opened: Date(), movie: .proxy).preview.hasPrefix("struct Clip { let title: String let"))
    }

    @MainActor
    func testThePictureTakesNoFocusNoClicksAndOffersNoParts() {
        let host = StillPicture<Button<Text>>.Host(rootView: Button("Paste") {})
        host.frame = CGRect(x: 0, y: 0, width: 200, height: 100)
        XCTAssertFalse(host.acceptsFirstResponder || host.canBecomeKeyView || host.isAccessibilityElement())
        XCTAssertNil(host.hitTest(NSPoint(x: 100, y: 50)))
        XCTAssertEqual(host.accessibilityChildren()?.count, 0)
    }
}
#endif
