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

    func testSearchFindsTheLanguageInStartupAndIcons() throws {
        for query in ["language", "japanese", "locale"] {
            XCTAssertTrue(SettingsSearch.matches(query).contains { $0.id == "general.language" }, query)
        }
        let item = try XCTUnwrap(SettingsSearch.catalog.first { $0.id == "general.language" })
        XCTAssertEqual(item.title, "Language")
        XCTAssertEqual(item.group, "General")
        XCTAssertEqual(item.section, .general)
        XCTAssertEqual(item.part?.slug, "startup")
    }

    /// The rows the Startup pane declares once the expected ones are there.
    private func rows(_ language: AppLanguageModel?, waitingFor expected: Set<String>) async throws -> [String] {
        _ = NSApplication.shared
        let found = OSAllocatedUnfairLock(initialState: [String]())
        let host = NSHostingView(rootView: GeneralTab(settings: .constant(.default), contentBlocked: false,
                                                      onReset: nil, language: language)
            .environment(\.settingsPart, "startup")
            .onPreferenceChange(SettingsDeclarations.self) { value in
                found.withLock { $0 = value.compactMap(\.control) }
            })
        host.frame = NSRect(x: 0, y: 0, width: 690, height: 1600)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        for _ in 0..<100 {
            host.layoutSubtreeIfNeeded()
            if expected.isSubset(of: found.withLock { Set($0) }) { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        return found.withLock { $0 }
    }

    func testStartupShowsTheLanguageRowsOnlyWithAModel() async throws {
        let animate = "Animate the menu icon on copy"
        let restart = "Restart CopyFrost to use Deutsch"

        let without = try await rows(nil, waitingFor: [animate])
        XCTAssertTrue(without.contains(animate), "The pane rendered")
        XCTAssertFalse(without.contains("Language"))

        let model = model()
        let current = try await rows(model, waitingFor: [animate, "Language"])
        XCTAssertTrue(current.contains("Language"), "\(current)")
        XCTAssertFalse(current.contains { $0.hasPrefix("Restart CopyFrost") }, "\(current)")

        model.choose("de")
        let waiting = try await rows(model, waitingFor: [animate, "Language", restart])
        XCTAssertTrue(waiting.contains("Language"), "\(waiting)")
        XCTAssertTrue(waiting.contains(restart), "\(waiting)")
    }
}
#endif
