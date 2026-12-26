// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

/// `ReleaseNotesLoader` parses the bundled notes. The security-relevant property is that a
/// missing or corrupt file degrades to EMPTY notes (no badge, no popup) rather than throwing:
/// a broken notes file must never crash launch. The real-bundle canary proves the JSON
/// actually ships in the CopyFrostCore resource bundle, keyed to the current version.
final class ReleaseNotesTests: XCTestCase {

    /// The first release. Its entry stays in the bundled `release-notes.json`.
    private let bundledVersionKey = "0.9.1"

    /// The version in `Info.plist`, which `make bump` raises together with the notes.
    private func currentVersion() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Sources/CopyFrostApp/Resources/Info.plist"))
        let info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        return try XCTUnwrap(info?["CFBundleShortVersionString"] as? String)
    }

    private func json(_ object: [String: Any]) -> Data {
        try! JSONSerialization.data(withJSONObject: object)
    }

    // MARK: - Injected data

    /// A well-formed blob decodes and `entry(for:)` returns the entry with its features + fixes.
    func testLoadsValidNotesFromData() {
        let data = json([
            "versions": [
                "1.2.0": [
                    "date": "March 2027",
                    "features": ["Feature A", "Feature B"],
                    "fixes": ["Fix A"]
                ]
            ]
        ])
        let loader = ReleaseNotesLoader(data: data)
        let entry = loader.notes.entry(for: "1.2.0")
        XCTAssertNotNil(entry)
        XCTAssertEqual(entry?.features, ["Feature A", "Feature B"])
        XCTAssertEqual(entry?.fixes, ["Fix A"])
        XCTAssertEqual(entry?.date, "March 2027")
    }

    /// `date` is optional and may be absent (it is cosmetic; the version key carries identity).
    func testEntryDateIsOptional() {
        let data = json([
            "versions": ["1.0.0": ["features": ["X"], "fixes": []]]
        ])
        let entry = ReleaseNotesLoader(data: data).notes.entry(for: "1.0.0")
        XCTAssertNotNil(entry)
        XCTAssertNil(entry?.date)
    }

    /// The model preserves each array in author order. Features rendering ABOVE fixes is the
    /// VIEW's job; the model's contract is just that the two lists come back intact and in
    /// order, so the view can lay features-then-fixes without reordering.
    func testFeaturesAndFixesPreserveOrder() {
        let features = ["first feature", "second feature", "third feature"]
        let fixes = ["first fix", "second fix"]
        let data = json(["versions": ["1.0.0": ["features": features, "fixes": fixes]]])

        let entry = ReleaseNotesLoader(data: data).notes.entry(for: "1.0.0")
        XCTAssertEqual(entry?.features, features, "features stay in author order")
        XCTAssertEqual(entry?.fixes, fixes, "fixes stay in author order")
    }

    /// A version not present in the file -> nil. This is what drives `hasNotesForCurrent =
    /// false` in the decision (an advance to a notes-less version never shows an empty window).
    func testMissingVersionReturnsNil() {
        let data = json(["versions": ["1.0.0": ["features": ["X"], "fixes": []]]])
        let loader = ReleaseNotesLoader(data: data)
        XCTAssertNil(loader.notes.entry(for: "9.9.9"))
    }

    func testOnlyReadableExactNotesQualifyForAutomaticUpdates() {
        let notes = ReleaseNotes(versions: [
            "1.0": .init(features: [], fixes: ["A fix"]),
            "1.1": .init(features: [], fixes: [], date: "December"),
            "1.2": .init(features: ["  "], fixes: ["\n"])
        ])
        func launch(_ version: String, enabled: Bool = true) -> UpdateNotesDecision.Outcome {
            UpdateNotesDecision.evaluate(
                currentVersion: version, lastSeenVersion: "0.9",
                showUpdateNotesOnLaunch: enabled, hasNotesForCurrent: notes.entry(for: version) != nil
            )
        }
        XCTAssertEqual(notes.entry(for: "1.0")?.fixes, ["A fix"])
        XCTAssertTrue(launch("1.0").autoShow)
        XCTAssertFalse(launch("1.0", enabled: false).autoShow)
        XCTAssertTrue(launch("1.0", enabled: false).badge)
        for version in ["1.0.0", "1.1", "1.2", "2.0"] {
            let outcome = launch(version)
            XCTAssertFalse(outcome.autoShow, version)
            XCTAssertFalse(outcome.badge, version)
        }
    }

    func testManualExactNotesWinAndOnlyAdvanceTheMarker() throws {
        let current = ReleaseNotes.Entry(features: ["Current"], fixes: [])
        let notes = ReleaseNotes(versions: [
            "1.0": current, "2.0": .init(features: ["Later"], fixes: [])
        ])
        let shown = try XCTUnwrap(notes.presentation(for: "1.0"))
        XCTAssertEqual(shown.version, "1.0")
        XCTAssertEqual(shown.entry, current)
        XCTAssertTrue(shown.isCurrent)
        XCTAssertEqual(shown.markerToStore(after: nil), "1.0")
        XCTAssertEqual(shown.markerToStore(after: "0.9"), "1.0")
        XCTAssertNil(shown.markerToStore(after: "1.0.0"))
        XCTAssertNil(shown.markerToStore(after: "2.0"))
    }

    func testManualFallbackUsesLatestReadableVersionWithoutMarkingItSeen() throws {
        let latest = ReleaseNotes.Entry(features: [], fixes: ["A fix"], date: "December")
        let notes = ReleaseNotes(versions: [
            "0.0.0": .init(features: ["Placeholder"], fixes: []),
            "1.9": .init(features: ["Older"], fixes: []),
            "1.10": latest,
            "2.0": .init(features: [" "], fixes: []),
            "3.0": .init(features: [], fixes: []),
            "99.preview": .init(features: ["Invalid key"], fixes: [])
        ])
        for version: String? in [nil, "", "0.0.0", "1.10.0", "2.0", "4.0"] {
            let shown = try XCTUnwrap(notes.presentation(for: version))
            XCTAssertEqual(shown.version, "1.10")
            XCTAssertEqual(shown.entry, latest)
            XCTAssertFalse(shown.isCurrent)
            XCTAssertNil(shown.markerToStore(after: nil))
            XCTAssertNil(shown.markerToStore(after: "1.0"))
            XCTAssertNil(shown.markerToStore(after: "5.0"))
        }
    }

    func testManualNotesUnavailableWithoutAnyReadableRelease() {
        let notes = ReleaseNotes(versions: [
            "": .init(features: ["Unknown version"], fixes: []),
            "1.0": .init(features: [], fixes: ["\t"], date: "December")
        ])
        XCTAssertNil(notes.presentation(for: "1.0"))
        XCTAssertNil(ReleaseNotesLoader(data: Data()).notes.presentation(for: nil))
    }

    /// Garbage bytes -> empty `versions`, NO throw. A corrupt notes file can't crash launch.
    func testMalformedJSONDegradesToEmpty() {
        let loader = ReleaseNotesLoader(data: Data("this is not json {{{".utf8))
        XCTAssertTrue(loader.notes.versions.isEmpty, "malformed JSON degrades to empty notes")
        XCTAssertNil(loader.notes.entry(for: bundledVersionKey))
    }

    /// Zero bytes (the path a missing resource takes through `init(bundle:)`) -> empty notes,
    /// no throw.
    func testEmptyDataDegradesToEmpty() {
        let loader = ReleaseNotesLoader(data: Data())
        XCTAssertTrue(loader.notes.versions.isEmpty)
    }

    /// Well-formed JSON whose shape is wrong (an entry missing the required `features`/`fixes`
    /// keys) also degrades to empty rather than throwing: the decode fails as a whole and the
    /// loader falls back to empty notes.
    func testStructurallyWrongJSONDegradesToEmpty() {
        let data = json(["versions": ["1.0.0": ["unexpected": "shape"]]])
        let loader = ReleaseNotesLoader(data: data)
        XCTAssertTrue(loader.notes.versions.isEmpty, "a missing required key degrades to empty")
    }

    // MARK: - Real bundle (the canary that the resource actually ships)

    /// Loads the REAL `release-notes.json` from the CopyFrostCore resource bundle via the
    /// parameterless `ReleaseNotesLoader()` (which resolves `Bundle.module` inside the Core
    /// module). This is the canary that the `.process` resource is wired AND the version key
    /// matches: if this FAILS, the JSON is not bundling or the key is wrong (a real bug), not a
    /// test to delete.
    func testRealBundledNotesLoadAndContainCurrentVersionKey() throws {
        let version = try currentVersion()
        let loader = ReleaseNotesLoader()
        XCTAssertFalse(
            loader.notes.versions.isEmpty,
            "the bundled release-notes.json failed to load — check Package.swift `.process(\"Resources/release-notes.json\")`"
        )
        XCTAssertNotNil(
            loader.notes.entry(for: version),
            "no readable entry for \(version), the version in Info.plist. Write What's New for it."
        )
    }

    func testBundledHighlightsKeepTheirTitlesAndPlainEntriesStillDecode() throws {
        let version = try XCTUnwrap(ReleaseNotesLoader().notes.entry(for: bundledVersionKey))
        XCTAssertEqual(version.featureItems.first?.title, "A wider preview")
        XCTAssertTrue((version.featureItems + version.fixItems).allSatisfy {
            $0.title?.isEmpty == false && $0.symbol?.isEmpty == false && !$0.text.isEmpty
        })
        let mixed = json(["versions": ["1.0": [
            "features": ["Plain", ["title": "Headline", "symbol": "pin", "text": "Explanation"]] as [Any],
            "fixes": ["Another"]
        ]]])
        let decoded = ReleaseNotesLoader(data: mixed).notes
        let actual = try XCTUnwrap(decoded.entry(for: "1.0"))
        XCTAssertNil(actual.featureItems.first?.title)
        XCTAssertEqual(actual.featureItems.last?.symbol, "pin")
        XCTAssertEqual(actual.features, ["Plain", "Explanation"])
        XCTAssertEqual(ReleaseNotesLoader(data: try JSONEncoder().encode(decoded)).notes, decoded)
    }

    func testBundledInstructionsDistinguishDefaultsFromCurrentPreferences() throws {
        let version = try XCTUnwrap(ReleaseNotesLoader().notes.entry(for: bundledVersionKey))
        let notes = version.features.joined(separator: " ")
        XCTAssertFalse(AppSettings.default.peekOnClick)
        XCTAssertTrue(notes.contains("Enable Space peek in View"))
        XCTAssertEqual(AppSettings.default.categoryTTLs[.credential], .minutes(10))
        XCTAssertTrue(notes.contains("Unpinned secrets expire after 10 minutes by default"))
        var custom = AppSettings.default
        custom.categoryTTLs[.credential] = .forever
        custom.previewPaneEnabled = false
        custom.peekOnClick = true
        let restored = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(custom))
        XCTAssertEqual(restored.categoryTTLs[.credential], .forever)
        XCTAssertTrue(restored.peekOnClick)
    }

    /// The shipped entry renders features ABOVE fixes: both lists are present and non-empty in
    /// the bundled v0.1.0 entry, so the view's features-then-fixes layout has content in the
    /// right order. (The model preserves order; this pins the shipped data has both sections.)
    func testRealBundledEntryHasFeaturesAndFixes() {
        guard let entry = ReleaseNotesLoader().notes.entry(for: bundledVersionKey) else {
            return XCTFail("missing bundled entry for \(bundledVersionKey)")
        }
        XCTAssertFalse(entry.features.isEmpty, "the shipped entry has New features (rendered first)")
        XCTAssertFalse(entry.fixes.isEmpty, "the shipped entry has Fixes (rendered after features)")
    }
}
