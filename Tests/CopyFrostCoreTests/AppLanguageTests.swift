// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import XCTest
@testable import CopyFrostCore

/// Each test has preferences of its own, so no test changes the language of the test process.
final class AppLanguageTests: XCTestCase {
    private let available = ["de", "en", "es", "fr", "it", "nl", "pt-BR", "ru", "ko", "ja", "zh-Hans", "zh-Hant"]
    private var suite = ""
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        suite = "ai.copyfrost.tests.language." + UUID().uuidString
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    private func language(system: [String] = ["en-US"]) -> AppLanguage {
        AppLanguage(available: available, defaults: defaults, domain: suite, system: { system })
    }

    private var stored: [String: Any] { defaults.persistentDomain(forName: suite) ?? [:] }

    func testWithoutAChoiceTheLanguageFollowsMacOS() {
        XCTAssertNil(language().choice)
        for (system, expected) in [(["de-AT"], "de"), (["fr-CA"], "fr"), (["pt-PT"], "pt-BR"), (["zh-HK"], "zh-Hant"),
                                   (["zh-CN"], "zh-Hans"), (["pl", "ja-JP"], "ja"), (["zz"], "en")] {
            XCTAssertEqual(language(system: system).used(with: nil), expected, "\(system)")
        }
        XCTAssertEqual(language(system: ["ja-JP"]).used(with: "de"), "de", "A choice outranks macOS")
    }

    func testWithoutAnyLanguageOfTheMacTheAppFallsBackToEnglish() {
        XCTAssertNil(language(system: []).choice)
        XCTAssertEqual(language(system: []).used(with: nil), "en")
    }

    func testTheValueMacOSWroteCountsAsTheChoice() {
        for (value, expected) in [(["de"], "de"), (["de-DE"], "de"), (["pl", "de"], "de"), (["zh-TW"], "zh-Hant"),
                                  (["pl"], "en")] {
            defaults.set(value, forKey: "AppleLanguages")
            XCTAssertEqual(language(system: ["ja-JP"]).choice, expected, "\(value)")
        }
    }

    func testAnEmptyListOrAWrongTypeIsNoChoice() {
        for value: Any in [[String](), "de", 7, [1, 2]] {
            // A real choice first, so a getter that never reads can't pass.
            defaults.set(["fr"], forKey: "AppleLanguages")
            XCTAssertEqual(language().choice, "fr")
            defaults.set(value, forKey: "AppleLanguages")
            XCTAssertNil(language().choice, "\(value)")
        }
    }

    func testSettingALanguageStoresItAloneAndNilRemovesOnlyThatKey() {
        defaults.set("kept", forKey: "other")
        language().choice = "pt-BR"
        XCTAssertEqual(stored["AppleLanguages"] as? [String], ["pt-BR"])
        XCTAssertEqual(language().choice, "pt-BR")

        language().choice = nil
        XCTAssertNil(stored["AppleLanguages"])
        XCTAssertNil(language().choice)
        XCTAssertEqual(stored["other"] as? String, "kept")
    }

    func testAGlobalOrRegisteredValueIsNotTheAppsOwnChoice() {
        defaults.register(defaults: ["AppleLanguages": ["de"]])
        // The suite answers with the value of macOS although nothing was stored in it.
        XCTAssertNotNil(defaults.object(forKey: "AppleLanguages"))
        XCTAssertNil(stored["AppleLanguages"])
        XCTAssertNil(language().choice)

        defaults.set(["fr"], forKey: "AppleLanguages")
        XCTAssertEqual(language().choice, "fr")
    }

    func testEveryLanguageIsNamedInItself() {
        XCTAssertEqual(available.map { AppLanguage.name(of: $0) },
                       ["Deutsch", "English", "Español", "Français", "Italiano", "Nederlands", "Português (Brasil)",
                        "Русский", "한국어", "日本語", "简体中文", "繁體中文"])
    }
}
