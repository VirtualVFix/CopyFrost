// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

@MainActor
final class HistoryPanelSmokeTests: XCTestCase {
    func testKeyboardSearchAndEscape() {
        continueAfterFailure = false
        guard Guest.isEnabled else {
            XCTFail("Native UI tests require explicit opt-in inside the isolated CopyNest guest.")
            return
        }

        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning else {
            XCTFail("The fixture app is already running.")
            return
        }
        app.launchEnvironment[Guest.variable] = Guest.name
        app.launchEnvironment["COPYNEST_UI_SCENE"] = "keyboard"
        app.launch()
        defer { app.terminate() }

        let search = app.descendants(matching: .any)["history.search"]
        func row(containing preview: String) -> XCUIElement {
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS %@", preview)).firstMatch
        }
        let lake = row(containing: "alpine lake")
        let grove = row(containing: "cedar grove")
        guard search.waitForExistence(timeout: 10) else {
            XCTFail("No search control. App state \(app.state.rawValue), windows \(app.windows.count), fields \(app.textFields.count), buttons \(app.buttons.count)")
            return
        }
        XCTAssertTrue(lake.waitForExistence(timeout: 5))
        XCTAssertTrue(grove.waitForExistence(timeout: 5))
        XCTAssertTrue(lake.label.hasPrefix("Item "))
        XCTAssertTrue(grove.label.hasPrefix("Item "))

        search.click()
        let query = "cedar"
        search.typeText(query)
        XCTAssertTrue(lake.waitForNonExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, query)
        XCTAssertTrue(grove.exists)
        XCTAssertTrue(grove.label.hasPrefix("Item 1,"))

        let pinned = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Pinned", "cedar grove"))
            .firstMatch
        XCTAssertFalse(pinned.exists)
        search.typeKey("p", modifierFlags: .command)
        XCTAssertTrue(pinned.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, query)
        search.typeKey("p", modifierFlags: .command)
        XCTAssertTrue(pinned.waitForNonExistence(timeout: 5))
        XCTAssertTrue(grove.exists)

        search.typeText("x")
        XCTAssertTrue(grove.waitForNonExistence(timeout: 5))
        XCTAssertFalse(lake.exists)
        XCTAssertEqual(search.value as? String, query + "x")
        search.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(grove.waitForExistence(timeout: 5))
        XCTAssertFalse(lake.exists)

        for _ in query {
            search.typeKey(.delete, modifierFlags: [])
        }
        XCTAssertTrue(lake.waitForExistence(timeout: 5))
        XCTAssertTrue(grove.exists)

        search.typeText("7")
        let reset = app.buttons["history.resetSearch"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "7")
        XCTAssertFalse(lake.exists)
        XCTAssertFalse(grove.exists)
        reset.click()
        XCTAssertTrue(lake.waitForExistence(timeout: 5))
        XCTAssertTrue(grove.exists)
        XCTAssertTrue(reset.waitForNonExistence(timeout: 5))

        search.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
        XCTAssertFalse(lake.exists)
        XCTAssertFalse(grove.exists)
        XCTAssertNotEqual(app.state, .notRunning, "Escape should close only the panel.")
    }
}
