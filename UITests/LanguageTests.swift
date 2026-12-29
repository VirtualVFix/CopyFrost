// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import XCTest

/// The expected words are written here and not read from the catalog, so a launch that stayed in English fails.
@MainActor
final class LanguageTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingHost }

    private let sections = ["general", "view", "activities", "filters", "transforms", "capture", "cleanup",
                            "security", "keyboard", "permissions", "telemetry", "logs"]

    private func launch(_ scene: String, _ language: String, _ flags: [String] = []) throws -> XCUIApplication {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw Failure.unauthorized }
        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning || app.wait(for: .notRunning, timeout: 3),
              NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID).isEmpty else {
            throw Failure.alreadyRunning
        }
        app.launchEnvironment[Guest.variable] = Guest.name
        app.launchArguments = Guest.fixtureArguments(scene, "light") + flags
            + ["-AppleLanguages", "(\(language))"]
        app.launch()
        let hosts = NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID)
        guard hosts.count == 1, let host = hosts.first else { throw Failure.missingHost }
        addTeardownBlock { @MainActor in
            guard !host.isTerminated, app.state != .notRunning else { return }
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        return app
    }

    private func finish(_ app: XCUIApplication) {
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }

    private func checkSidebar(_ language: String, _ general: String, _ security: String) throws {
        let app = try launch("settings-general", language)
        let window = app.windows.firstMatch
        for (section, word) in [("general", general), ("security", security)] {
            let button = window.buttons["settings.section." + section]
            XCTAssertTrue(button.waitForExistence(timeout: 6), "\(language) \(section)")
            XCTAssertEqual(button.label, word, "\(language) \(section)")
        }
        for section in sections {
            XCTAssertTrue(window.buttons["settings.section." + section].exists, "\(language) \(section)")
        }
        finish(app)
    }

    /// The popup names every language in itself, so this list is the same in every running language.
    private let languages = ["Deutsch", "English", "Español", "Français", "Italiano", "Nederlands",
                             "Português (Brasil)", "Русский", "한국어", "日本語", "简体中文", "繁體中文"]

    private func openLanguages(_ app: XCUIApplication, _ window: XCUIElement) -> XCUIElement {
        let popup = window.descendants(matching: .any)["general.language"]
        XCTAssertTrue(popup.waitForExistence(timeout: 6) && popup.isHittable, "general.language")
        popup.click()
        XCTAssertTrue(app.menuItems["English"].waitForExistence(timeout: 3))
        return popup
    }

    private func pick(_ title: String, _ app: XCUIApplication) {
        let item = app.menuItems[title]
        XCTAssertTrue(item.waitForExistence(timeout: 3) && item.isEnabled, title)
        item.click()
    }

    func testChoosingALanguageOffersARestartUntilItIsTakenBack() throws {
        let app = try launch("settings-general", "en", ["--fixture-gallery"])
        let window = app.windows.firstMatch
        let restart = window.buttons["general.restart"]
        _ = openLanguages(app, window)
        for name in ["Same as macOS"] + languages {
            XCTAssertTrue(app.menuItems[name].exists, name)
        }
        XCTAssertFalse(restart.exists)
        pick("Deutsch", app)
        XCTAssertTrue(restart.waitForExistence(timeout: 5))
        XCTAssertTrue(window.staticTexts["Restart CopyFrost to use Deutsch"].exists)
        restart.click()
        XCTAssertTrue(app.windows["fixture.restart"].waitForExistence(timeout: 5))
        _ = openLanguages(app, app.windows["fixture.restart"])
        pick("Same as macOS", app)
        XCTAssertTrue(app.windows["fixture.restart"].buttons["general.restart"].waitForNonExistence(timeout: 5))
        finish(app)
    }

    /// Identifiers only: the translations of the new texts come later.
    func testLanguagePopupInGermanAndJapanese() throws {
        for (language, own) in [("de", "Deutsch"), ("ja", "日本語")] {
            let app = try launch("settings-general", language, ["--fixture-gallery"])
            let window = app.windows.firstMatch
            let restart = window.buttons["general.restart"]
            _ = openLanguages(app, window)
            XCTAssertTrue(app.menuItems[own].exists, language)
            XCTAssertFalse(restart.exists, language)
            pick("English", app)
            XCTAssertTrue(restart.waitForExistence(timeout: 5), language)
            _ = openLanguages(app, window)
            pick(own, app)
            XCTAssertTrue(restart.waitForNonExistence(timeout: 5), language)
            finish(app)
        }
    }

    func testSidebarInGermanFrenchAndSpanish() throws {
        try checkSidebar("de", "Allgemein", "Sicherheit")
        try checkSidebar("fr", "Général", "Sécurité")
        try checkSidebar("es", "General", "Seguridad")
    }

    func testSidebarInItalianBrazilianPortugueseAndDutch() throws {
        try checkSidebar("it", "Generali", "Sicurezza")
        try checkSidebar("pt-BR", "Geral", "Segurança")
        try checkSidebar("nl", "Algemeen", "Beveiliging")
    }

    func testSidebarInJapaneseKoreanAndRussian() throws {
        try checkSidebar("ja", "一般", "セキュリティ")
        try checkSidebar("ko", "일반", "보안")
        try checkSidebar("ru", "Основные", "Безопасность")
    }

    func testSidebarInBothChineseScripts() throws {
        try checkSidebar("zh-Hans", "通用", "安全")
        try checkSidebar("zh-Hant", "一般", "安全性")
    }

    func testUnknownLanguageShowsEnglishAndEuropeanPortugueseShowsBrazilian() throws {
        try checkSidebar("zz", "General", "Security")
        try checkSidebar("pt-PT", "Geral", "Segurança")
    }

    func testSearchFindsTheSamePaneWithGermanJapaneseAndRussianWords() throws {
        for (language, word) in [("de", "Bildschirmaufnahme"), ("ja", "画面収録"), ("ru", "Запись экрана")] {
            try checkSearch(language, word, finds: "security.recording", in: "security.recording")
        }
    }

    /// Someone in an app they can't read types the name of their own language.
    func testTheLanguagePopupIsFoundByTheOwnNameOfEveryLanguage() throws {
        for (language, word) in [("ja", "Русский"), ("ru", "日本語"), ("de", "français")] {
            // General opens on the page that has the popup, so the search starts from another one.
            try checkSearch(language, word, finds: "general.language", in: "general.setup", from: "general.startup")
        }
    }

    private func checkSearch(_ language: String, _ word: String, finds item: String, in part: String,
                             from start: String? = nil) throws {
        let app = try launch("settings-general", language)
        if let start { app.selectSettingsPart(start) }
        let field = app.descendants(matching: .any)["settings.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 6), language)
        field.click()
        field.typeText(word)
        let result = app.descendants(matching: .any)["settings.result." + item]
        XCTAssertTrue(result.waitForExistence(timeout: 5), "\(language) \(word)")
        result.click()
        app.assertSettingsPart(part)
        finish(app)
    }

    func testDeleteQuestionInGermanKeepsTheRow() throws {
        try checkDeleteQuestion("de", cancel: "Abbrechen", remove: "Entfernen")
    }

    func testDeleteQuestionInJapaneseKeepsTheRow() throws {
        try checkDeleteQuestion("ja", cancel: "キャンセル", remove: "削除")
    }

    private func checkDeleteQuestion(_ language: String, cancel: String, remove: String) throws {
        let app = try launch("history", language)
        let row = app.descendants(matching: .any)["history.row.3"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), language)
        XCTAssertTrue(row.label.contains("meadow trail"), row.label)
        let window = app.descendants(matching: .any)["history.window"]
        XCTAssertTrue(window.exists, language)
        row.click()
        XCTAssertTrue(row.wait(for: \.isSelected, toEqual: true, timeout: 5), language)
        let sheet = app.sheets.element
        for useEscape in [true, false] {
            app.typeKey(.delete, modifierFlags: [])
            XCTAssertTrue(sheet.waitForExistence(timeout: 5), language)
            let keep = sheet.buttons[cancel], confirm = sheet.buttons[remove]
            XCTAssertTrue(keep.exists, "\(language) \(cancel)")
            XCTAssertTrue(confirm.exists, "\(language) \(remove)")
            XCTAssertNotEqual(keep.label + keep.title, confirm.label + confirm.title, language)
            for button in [keep, confirm] {
                XCTAssertTrue(button.isHittable, "\(language) \(button.title)")
                XCTAssertTrue(window.frame.contains(button.frame),
                              "\(language) \(button.title) \(button.frame) outside \(window.frame)")
            }
            XCTAssertFalse(keep.frame.intersects(confirm.frame), language)
            if useEscape {
                app.typeKey(.escape, modifierFlags: [])
            } else {
                keep.click()
            }
            XCTAssertTrue(sheet.waitForNonExistence(timeout: 5), language)
            XCTAssertTrue(row.exists && row.label.contains("meadow trail"), language)
        }
    }
}
#endif
