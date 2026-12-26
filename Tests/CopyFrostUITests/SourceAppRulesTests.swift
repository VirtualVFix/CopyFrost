// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import XCTest
@testable import CopyFrostUI

@MainActor
final class SourceAppRulesTests: XCTestCase {
    private let trim = BuiltinTransform.trimWhitespace.id
    private let pretty = BuiltinTransform.jsonPretty.id
    private let paused = "Paused while this transform is off."

    func testRowsPreferTheInstalledNameThenTheStoredNameThenTheIdentifier() {
        var config = TransformConfig()
        config.setRule(trim, for: "com.example.installed", appName: "Old name")
        config.setRule(trim, for: "com.example.removed", appName: "Removed Editor")
        config.setRule(trim, for: "com.example.unknown")
        let url = URL(fileURLWithPath: "/synthetic-apps/Installed Editor.app")
        let lookup: (String) -> URL? = { $0 == "com.example.installed" ? url : nil }
        let installed = CaptureTab.appDisplayName(forBundleID: "com.example.installed", lookup: lookup)

        XCTAssertEqual(SourceAppRule.rows(in: config, lookup: lookup), [
            SourceAppRule(id: "com.example.unknown", name: "com.example.unknown", transform: trim,
                          note: "Not installed"),
            SourceAppRule(id: "com.example.installed", name: installed, transform: trim, note: nil),
            SourceAppRule(id: "com.example.removed", name: "Removed Editor", transform: trim, note: nil)
        ])
    }

    func testRowsExplainARuleWhoseTransformIsOff() {
        var config = TransformConfig()
        config.setRule(pretty, for: "com.example.a", appName: "Example Editor")
        config.setRule(pretty, for: "com.example.b")
        config.setRule(trim, for: "com.example.c", appName: "Zeta")
        config.setEnabled(false, for: pretty)

        XCTAssertEqual(SourceAppRule.rows(in: config, lookup: { _ in nil }), [
            SourceAppRule(id: "com.example.b", name: "com.example.b", transform: pretty,
                          note: "Not installed. " + paused),
            SourceAppRule(id: "com.example.a", name: "Example Editor", transform: pretty, note: paused),
            SourceAppRule(id: "com.example.c", name: "Zeta", transform: trim, note: nil)
        ])
    }

    func testRowsSortByNameIgnoringCaseThenByIdentifier() {
        var config = TransformConfig()
        config.setRule(trim, for: "com.example.z", appName: "alpha")
        config.setRule(trim, for: "com.example.a", appName: "beta")
        config.setRule(trim, for: "com.example.b", appName: "Alpha")

        let rows = SourceAppRule.rows(in: config, lookup: { _ in nil })

        XCTAssertEqual(rows.map(\.id), ["com.example.b", "com.example.z", "com.example.a"])
        XCTAssertEqual(rows.map(\.name), ["Alpha", "alpha", "beta"])
    }

    private func draft(_ bundleID: String, _ transform: TransformID?) -> TransformRuleDraft {
        TransformRuleDraft(app: SourceApp(bundleID: bundleID, name: "Example Editor"), transform: transform)
    }

    func testDraftAddsTheRuleWithItsAppNameAndKeepsTheRest() throws {
        var config = TransformConfig()
        config.setRule(pretty, for: "com.example.other", appName: "Other")

        for bundleID in ["com.example.Editor-2", String(repeating: "a", count: 255), "com.example_editor",
                         "com.example editor", "com/example", "com.exämple"] {
            XCTAssertNil(draft(bundleID, trim).issue(in: config))
            let next = try XCTUnwrap(draft(bundleID, trim).applied(to: config), bundleID)
            XCTAssertEqual(next.rulesByBundleID, ["com.example.other": pretty, bundleID: trim])
            XCTAssertEqual(next.ruleAppNames, ["com.example.other": "Other", bundleID: "Example Editor"])
        }
    }

    func testDraftRefusesASecondRuleForOneApp() {
        var config = TransformConfig()
        config.setRule(pretty, for: "com.example.editor", appName: "Example Editor")

        XCTAssertEqual(draft("com.example.editor", trim).issue(in: config), "This app already has a rule.")
        XCTAssertEqual(draft("com.example.editor", nil).issue(in: config), "This app already has a rule.")
        XCTAssertNil(draft("com.example.editor", trim).applied(to: config))
        XCTAssertNil(draft("com.example.other", trim).issue(in: config))
        XCTAssertNil(TransformRuleDraft(app: nil, transform: trim).issue(in: config))
    }

    func testDraftNeedsAnAppAnEnabledTransformAndASafeIdentifier() {
        var config = TransformConfig()
        config.setEnabled(false, for: pretty)

        XCTAssertNotNil(draft("com.example.editor", trim).applied(to: config), "The complete draft is accepted")
        XCTAssertNil(TransformRuleDraft(app: nil, transform: trim).applied(to: config))
        XCTAssertNil(draft("com.example.editor", nil).applied(to: config))
        XCTAssertNil(draft("com.example.editor", pretty).applied(to: config))
        XCTAssertNil(draft("com.example.editor", TransformID("recipe.missing")).applied(to: config))
        for bundleID in ["", String(repeating: "a", count: 256), "com.example\n", "com.exa\u{0}mple",
                         "com.exa\u{7}mple", "com.example\u{202E}"] {
            XCTAssertNil(draft(bundleID, trim).applied(to: config), bundleID)
        }
    }
}
#endif
