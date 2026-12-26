// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

/// Legacy JavaScript remains decodable but cannot become a menu or rule action.
final class TransformStoreTests: XCTestCase {
    /// Throwaway UserDefaults domain per test (the SettingsStoreTests pattern): nothing
    /// touches the real app defaults or leaks across tests. The store's key is fixed
    /// (`ai.copyfrost.transforms.v1`), so the corrupt-data case writes under that exact key.
    private let storeKey = "ai.copyfrost.transforms.v1"

    private func makeStore() -> (TransformStore, UserDefaults) {
        let suiteName = "test.copyfrost.transforms.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suiteName) }
        return (TransformStore(defaults: defaults), defaults)
    }

    // 1. save then load returns the equal scripts + rules (the round-trip contract).
    func testRoundTripsScriptsAndRules() {
        let (store, _) = makeStore()
        let script = UserScript(name: "Shout", source: "function transform(i){ return i.toUpperCase() }", enabled: true)
        let config = TransformConfig(
            userScripts: [script],
            rulesByBundleID: ["com.example.app": BuiltinTransform.trimWhitespace.id]
        )

        store.save(config)

        XCTAssertEqual(store.load(), config, "scripts and rules round-trip through UserDefaults JSON")
    }

    // 2. Garbage bytes under the key degrade to .empty (no throw, no crash). Back-compat: a
    // missing key also returns .empty (a fresh install has no transforms).
    func testDegradesToEmptyOnCorruptData() {
        let (store, defaults) = makeStore()

        XCTAssertEqual(store.load(), .empty, "a missing key loads the empty config (back-compat)")

        defaults.set(Data("not json".utf8), forKey: storeKey)
        XCTAssertEqual(store.load(), .empty, "a corrupt blob degrades to empty, never throwing")
    }

    // 3. An imported user script defaults enabled == false, and availableTransforms() excludes
    // it even if a legacy configuration explicitly enabled it.
    func testImportedScriptDisabledByDefault() {
        let imported = UserScript(name: "Imported", source: "function transform(i){ return i }")
        XCTAssertFalse(imported.enabled, "a freshly imported script starts disabled (§4)")

        let config = TransformConfig(userScripts: [imported])
        let available = config.availableTransforms()
        XCTAssertEqual(available.count, BuiltinTransform.allCases.count,
                       "only the built-ins are available; the disabled script is excluded")
        XCTAssertFalse(available.contains { $0.id == imported.transformID },
                       "a disabled user script is never offered")

        var enabled = imported
        enabled.enabled = true
        let withEnabled = TransformConfig(userScripts: [enabled]).availableTransforms()
        XCTAssertFalse(withEnabled.contains { $0.id == enabled.transformID })
    }

    // 4. A rule resolves to the mapped transform for a matching bundle id; an unmapped bundle
    // (and a nil bundle) resolves to nil.
    func testRuleResolvesByBundleID() {
        let config = TransformConfig(rulesByBundleID: ["com.example.console": BuiltinTransform.trimWhitespace.id])

        XCTAssertEqual(config.autoTransform(forBundleID: "com.example.console")?.id,
                       BuiltinTransform.trimWhitespace.id,
                       "a matching bundle id resolves to its mapped built-in")
        XCTAssertNil(config.autoTransform(forBundleID: "com.other.app"), "an unmapped bundle id resolves to nil")
        XCTAssertNil(config.autoTransform(forBundleID: nil), "a nil bundle id resolves to nil")
    }

    // 5. A rule pointing at a DISABLED (or deleted) script resolves to nil: re-checking
    // availability means a script the user turned off cannot auto-fire, and a dangling id
    // never crashes. Legacy JavaScript stays inactive even when the persisted flag is on.
    func testRuleToDisabledScriptResolvesNil() {
        let script = UserScript(name: "Off", source: "function transform(i){ return i }", enabled: false)
        let config = TransformConfig(
            userScripts: [script],
            rulesByBundleID: ["com.example.app": script.transformID]
        )

        XCTAssertNil(config.autoTransform(forBundleID: "com.example.app"),
                     "a rule pointing at a disabled script does not fire")

        // A rule pointing at a script that does not exist at all also resolves to nil.
        let dangling = TransformConfig(rulesByBundleID: ["com.example.app": TransformID(UUID().uuidString)])
        XCTAssertNil(dangling.autoTransform(forBundleID: "com.example.app"),
                     "a rule pointing at a missing script resolves to nil, not a crash")

        var enabled = script
        enabled.enabled = true
        let live = TransformConfig(userScripts: [enabled], rulesByBundleID: ["com.example.app": enabled.transformID])
        XCTAssertNil(live.autoTransform(forBundleID: "com.example.app"))
    }

    // 6. resolve(explicit:bundleID:) precedence (the rule the paste path runs): an explicit pick
    // wins over a source-app rule; with no explicit pick, the rule applies; an explicit id that
    // is no longer available falls through to the rule; nothing on either side resolves to nil.
    func testResolveExplicitWinsOverRuleThenFallsThrough() {
        let config = TransformConfig(
            rulesByBundleID: ["com.example.console": BuiltinTransform.trimWhitespace.id]
        )

        XCTAssertEqual(config.resolve(explicit: BuiltinTransform.jsonMinify.id, bundleID: "com.example.console")?.id,
                       BuiltinTransform.jsonMinify.id, "an explicit pick wins over the source-app rule")
        XCTAssertEqual(config.resolve(explicit: nil, bundleID: "com.example.console")?.id,
                       BuiltinTransform.trimWhitespace.id, "no explicit pick falls back to the rule")

        // An explicit id that is not available (a dangling script) falls through to the rule.
        let stale = TransformID(UUID().uuidString)
        XCTAssertEqual(config.resolve(explicit: stale, bundleID: "com.example.console")?.id,
                       BuiltinTransform.trimWhitespace.id, "an unavailable explicit id falls through to the rule")
        XCTAssertNil(config.resolve(explicit: stale, bundleID: "com.other.app"),
                     "no explicit pick and no matching rule resolves to nil")
    }

    func testLegacyDocumentKeepsRulesAndDoesNotActivateScripts() throws {
        struct OldDocument: Encodable {
            let userScripts: [UserScript]
            let rulesByBundleID: [String: TransformID]
        }
        let (store, defaults) = makeStore()
        let script = UserScript(name: "Old", source: "trim()", enabled: true)
        let legacy = OldDocument(userScripts: [script], rulesByBundleID: [
            "example.app": script.transformID, "example.other": BuiltinTransform.jsonPretty.id
        ])
        defaults.set(try JSONEncoder().encode(legacy), forKey: storeKey)
        let config = store.load()
        XCTAssertEqual(config.userScripts, [script])
        XCTAssertNil(config.autoTransform(forBundleID: "example.app"))
        XCTAssertEqual(config.autoTransform(forBundleID: "example.other"), .builtin(.jsonPretty))
        XCTAssertFalse(config.restoreTerminalOnCopy)
        XCTAssertEqual(config.options, TransformOptions())
        XCTAssertEqual(config.rulesByBundleID, legacy.rulesByBundleID)
        XCTAssertTrue(config.ruleAppNames.isEmpty)
    }

    func testRuleKeepsTheAppNameAcrossRelaunchAndRemovalDropsIt() {
        let (store, _) = makeStore()
        var config = TransformConfig()
        config.setRule(BuiltinTransform.trimWhitespace.id, for: "com.example.editor", appName: "Example Editor")
        config.setRule(BuiltinTransform.jsonPretty.id, for: "com.example.console", appName: "Example Console")
        config.setRule(BuiltinTransform.jsonMinify.id, for: "com.example.unnamed")
        XCTAssertEqual(config.rulesByBundleID, [
            "com.example.editor": BuiltinTransform.trimWhitespace.id,
            "com.example.console": BuiltinTransform.jsonPretty.id,
            "com.example.unnamed": BuiltinTransform.jsonMinify.id
        ])
        let names = ["com.example.editor": "Example Editor", "com.example.console": "Example Console"]
        XCTAssertEqual(config.ruleAppNames, names)

        store.save(config)
        var restored = store.load()
        XCTAssertEqual(restored, config)
        XCTAssertEqual(restored.ruleAppNames, names)

        restored.removeRule(for: "com.example.editor")
        XCTAssertNil(restored.rulesByBundleID["com.example.editor"])
        XCTAssertEqual(restored.ruleAppNames, ["com.example.console": "Example Console"])
        XCTAssertEqual(restored.rulesByBundleID.count, 2)

        restored.restoreDefaults()
        XCTAssertTrue(restored.rulesByBundleID.isEmpty)
        XCTAssertTrue(restored.ruleAppNames.isEmpty)
    }

    func testRemovingARecipeDropsOnlyItsRulesAndAppNames() async throws {
        var config = TransformConfig()
        var draft = TransformDraft()
        draft.name = "Example"
        let tested = try await TransformEngine(runner: TestRecipeRunner()).test(draft)
        try config.save(tested)
        let recipe = try XCTUnwrap(config.recipes.first?.transformID)
        config.setRule(recipe, for: "com.example.editor", appName: "Example Editor")
        config.setRule(BuiltinTransform.jsonPretty.id, for: "com.example.console", appName: "Example Console")
        XCTAssertEqual(config.ruleAppNames.count, 2)

        config.removeRecipe(id: recipe)

        XCTAssertEqual(config.rulesByBundleID, ["com.example.console": BuiltinTransform.jsonPretty.id])
        XCTAssertEqual(config.ruleAppNames, ["com.example.console": "Example Console"])
    }

    func testDisabledBuiltinPausesRuleAndDefaultsKeepRecipes() async throws {
        let (store, _) = makeStore()
        var config = TransformConfig()
        var draft = TransformDraft()
        draft.name = "Example"
        draft.sample = "synthetic input marker"
        let tested = try await TransformEngine(runner: TestRecipeRunner()).test(draft)
        try config.save(tested)
        let id = BuiltinTransform.jsonPretty.id
        config.rulesByBundleID["example.app"] = id
        config.setEnabled(false, for: id)
        config.options.terminalWidth = .columns(53)
        config.options.jsonIndent = .tab
        config.restoreTerminalOnCopy = true
        store.save(config)
        let restored = store.load()
        XCTAssertEqual(restored, config)
        XCTAssertNil(restored.autoTransform(forBundleID: "example.app"))
        XCTAssertNil(restored.transform(withID: id))
        config.setEnabled(true, for: id)
        XCTAssertEqual(config.autoTransform(forBundleID: "example.app")?.id, id)
        let data = try JSONEncoder().encode(config)
        let saved = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(saved.contains(draft.sample))
        let output = try XCTUnwrap(tested.output)
        XCTAssertFalse(saved.contains(output))
        config.restoreDefaults()
        XCTAssertEqual(config.recipes.count, 1)
        XCTAssertEqual(config.options, .init())
        XCTAssertFalse(config.restoreTerminalOnCopy)
        XCTAssertTrue(config.rulesByBundleID.isEmpty)
    }

    func testResetRetainsRecipesDisabledAcrossRelaunchUntilExplicitlyEnabled() async throws {
        let (store, _) = makeStore()
        var config = TransformConfig()
        let engine = TransformEngine(runner: TestRecipeRunner())
        for enabled in [true, false] {
            var draft = TransformDraft()
            draft.name = enabled ? "Uppercase" : "Lowercase"
            draft.source = enabled ? "uppercase()" : "lowercase()"
            draft.enabled = enabled
            let tested = try await engine.test(draft)
            try config.save(tested)
        }
        let original = config.recipes
        let id = try XCTUnwrap(original.first?.transformID)
        config.rulesByBundleID["example.app"] = id
        config.setEnabled(false, for: BuiltinTransform.jsonPretty.id)
        store.save(config)
        var loaded = store.load()
        XCTAssertEqual(loaded.autoTransform(forBundleID: "example.app")?.id, id)
        loaded.restoreDefaults()
        XCTAssertTrue(loaded.recipes.allSatisfy { !$0.enabled })
        store.save(loaded)

        var reopened = store.load()
        XCTAssertEqual(reopened.recipes.map(\.id), original.map(\.id))
        XCTAssertEqual(reopened.recipes.map(\.source), original.map(\.source))
        XCTAssertTrue(reopened.recipes.allSatisfy { !$0.enabled })
        XCTAssertTrue(reopened.rulesByBundleID.isEmpty)
        XCTAssertNil(reopened.transform(withID: id))
        XCTAssertEqual(reopened.availableTransforms(), BuiltinTransform.allCases.map(Transform.builtin))
        let retained = try XCTUnwrap(reopened.recipes.first)
        await XCTAssertThrowsErrorAsync(try await engine.apply(.recipe(retained), to: "sample"))
        reopened.setEnabled(true, for: id)
        XCTAssertNotNil(reopened.transform(withID: id))
        XCTAssertNil(reopened.autoTransform(forBundleID: "example.app"))
    }
}
