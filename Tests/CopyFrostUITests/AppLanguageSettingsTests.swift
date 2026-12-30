// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import Combine
import CopyFrostCore
import SwiftUI
import XCTest
import os
@testable import CopyFrostUI

@MainActor
final class AppLanguageSettingsTests: XCTestCase {
    private let available = ["de", "en", "es", "fr", "it", "nl", "pt-BR", "ru", "ko", "ja", "zh-Hans", "zh-Hant"]
    private var suite = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suite = "ai.copyfrost.tests.language." + UUID().uuidString
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private var stored: [String]? { defaults.persistentDomain(forName: suite)?["AppleLanguages"] as? [String] }

    private func model(system: String = "en-US", available: [String]? = nil,
                       restart: @escaping () -> Void = {}) -> AppLanguageModel {
        AppLanguageModel(AppLanguage(available: available ?? self.available, defaults: defaults, domain: suite,
                                     system: { [system] }), restart: restart)
    }

    func testMacOSComesFirstAndTheLanguagesKeepOneOrder() {
        let choices = model(available: available.reversed()).choices
        XCTAssertEqual(choices.map(\.name),
                       ["Same as macOS", "Deutsch", "English", "Español", "Français", "Italiano", "Nederlands",
                        "Português (Brasil)", "Русский", "한국어", "日本語", "简体中文", "繁體中文"])
        XCTAssertEqual(choices.map(\.value),
                       [nil, "de", "en", "es", "fr", "it", "nl", "pt-BR", "ru", "ko", "ja", "zh-Hans", "zh-Hant"])
    }

    func testARestartWaitsOnlyWhileTheChoiceDiffersFromTheRunningLanguage() {
        let model = model()
        XCTAssertNil(model.choice)
        XCTAssertNil(model.pending)
        for back: String? in ["en", nil] {
            model.choose("de")
            XCTAssertEqual(model.choice, "de")
            XCTAssertEqual(model.pending, "Deutsch")
            model.choose(back)
            XCTAssertEqual(model.choice, back)
            XCTAssertNil(model.pending, back ?? "Same as macOS")
        }
    }

    func testSameAsMacOSWaitsForARestartWhenTheAppStartedInItsOwnLanguage() {
        defaults.set(["ja"], forKey: "AppleLanguages")
        let model = model()
        XCTAssertEqual(model.choice, "ja")
        XCTAssertNil(model.pending)

        model.choose(nil)
        XCTAssertNil(stored)
        XCTAssertEqual(model.pending, "English")

        model.choose("ja")
        XCTAssertNil(model.pending)
    }

    func testChoosingTheCurrentValueAgainWritesNothing() {
        // macOS stores the region too. A rewrite would drop it.
        defaults.set(["de-DE"], forKey: "AppleLanguages")
        let model = model()
        model.choose("de")
        XCTAssertEqual(stored, ["de-DE"])
        model.choose("fr")
        XCTAssertEqual(stored, ["fr"])
    }

    func testRefreshTakesAnOutsideValueAndKeepsWhatRuns() {
        let model = model()
        defaults.set(["fr-FR"], forKey: "AppleLanguages")
        model.refresh()
        XCTAssertEqual(model.choice, "fr")
        XCTAssertEqual(model.pending, "Français")

        model.choose("en")
        XCTAssertNil(model.pending, "English still runs")

        defaults.removeObject(forKey: "AppleLanguages")
        model.refresh()
        XCTAssertNil(model.choice)
        XCTAssertNil(model.pending)
    }

    func testANewLanguageOfTheMacShowsWhileSettingsIsOpen() {
        var system = "en-US"
        let model = AppLanguageModel(AppLanguage(available: available, defaults: defaults, domain: suite,
                                                 system: { [system] }), restart: {})
        var changes = 0
        let watch = model.objectWillChange.sink { changes += 1 }
        defer { watch.cancel() }
        model.refresh()
        XCTAssertEqual(changes, 0, "Nothing is new")

        for (language, pending): (String, String?) in [("de-DE", "Deutsch"), ("en-US", nil)] {
            let before = changes
            system = language
            model.refresh()
            XCTAssertNil(model.choice, language)
            XCTAssertEqual(model.pending, pending, language)
            XCTAssertGreaterThan(changes, before, "\(language) is published")

            let published = changes
            model.refresh()
            XCTAssertEqual(changes, published, "\(language) again is not new")
        }
    }

    func testTheChoiceIsStoredBeforeARestartCanRun() {
        var seen: [[String]?] = []
        let model = model(restart: { [unowned self] in seen.append(stored) })
        model.choose("de")
        XCTAssertEqual(seen, [], "Choosing alone restarts nothing")
        model.restart()
        XCTAssertEqual(seen, [["de"]])
    }

    func testSearchFindsTheLanguageUnderGetStarted() throws {
        for query in ["language", "japanese", "locale"] {
            XCTAssertTrue(SettingsSearch.matches(query).contains { $0.id == "general.language" }, query)
        }
        let item = try XCTUnwrap(SettingsSearch.catalog.first { $0.id == "general.language" })
        XCTAssertEqual(item.title, "Language")
        XCTAssertEqual(item.group, "Get started")
        XCTAssertEqual(item.section, .general)
        XCTAssertEqual(item.part?.slug, "setup")
    }

    /// The controls a General pane declares, top to bottom, once the expected ones are there.
    private func rows(_ part: String, _ language: AppLanguageModel?,
                      waitingFor expected: Set<String>) async throws -> [SettingsDeclaration] {
        _ = NSApplication.shared
        let found = OSAllocatedUnfairLock(initialState: [SettingsDeclaration]())
        let host = NSHostingView(rootView: GeneralTab(settings: .constant(.default), contentBlocked: false,
                                                      onReset: nil, onSetup: {}, language: language)
            .environment(\.settingsPart, part)
            .onPreferenceChange(SettingsDeclarations.self) { value in
                found.withLock { $0 = value.filter { $0.control != nil } }
            })
        host.frame = NSRect(x: 0, y: 0, width: 690, height: 1600)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        for _ in 0..<100 {
            host.layoutSubtreeIfNeeded()
            if expected.isSubset(of: found.withLock { Set($0.compactMap(\.control)) }) { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        return found.withLock { $0 }
    }

    func testGetStartedOpensWithTheLanguageRowsOnlyWithAModel() async throws {
        let setUp = "Set up CopyFrost"
        let restart = "Restart CopyFrost to use Deutsch"

        let without = try await rows("setup", nil, waitingFor: [setUp]).compactMap(\.control)
        XCTAssertEqual(without.first, setUp, "\(without)")
        XCTAssertFalse(without.contains("Language"), "\(without)")

        let model = model()
        let current = try await rows("setup", model, waitingFor: [setUp, "Language"])
        XCTAssertEqual(Array(current.compactMap(\.control).prefix(2)), ["Language", setUp])
        XCTAssertTrue(current.first?.groups.contains("Get started") == true, "\(current)")

        model.choose("de")
        let waiting = try await rows("setup", model, waitingFor: [setUp, "Language", restart])
        XCTAssertEqual(Array(waiting.compactMap(\.control).prefix(3)), ["Language", restart, setUp])
        for row in waiting.prefix(3) {
            XCTAssertTrue(row.groups.contains("Get started"), "\(row)")
        }
    }

    func testStartupHasNoLanguageRows() async throws {
        let animate = "Animate the menu icon on copy"
        let model = model()
        model.choose("de")

        let startup = try await rows("startup", model, waitingFor: [animate]).compactMap(\.control)
        XCTAssertTrue(startup.contains(animate), "The pane rendered")
        XCTAssertFalse(startup.contains("Language"), "\(startup)")
        XCTAssertFalse(startup.contains { $0.hasPrefix("Restart CopyFrost") }, "\(startup)")
    }
}
#endif
