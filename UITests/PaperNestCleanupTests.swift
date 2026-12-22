// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import XCTest

@MainActor
final class PaperNestCleanupTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingControl, unexpectedState }

    private func launch(_ appearance: String) throws -> XCUIApplication {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw Failure.unauthorized }
        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning else { throw Failure.alreadyRunning }
        app.launchEnvironment[Guest.variable] = Guest.name
        app.launchArguments = Guest.fixtureArguments("history", appearance) + ["--paper-flow", "cleanup"]
        if ProcessInfo.processInfo.environment["COPYNEST_NATIVE_REVIEW"] == "1" {
            app.launchArguments.append("--debug-allow-screen-capture")
        }
        app.launch()
        addTeardownBlock { @MainActor in
            if app.state != .notRunning {
                app.terminate()
                XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
            }
        }
        let window = app.windows["fixture.cleanup"]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        XCTAssertEqual(window.title, "Clean Up History")
        try expect("25 items in History", in: window)
        try expect("21 items matched", in: window)
        try expect("21 selected", in: window)
        XCTAssertTrue(record("Revision notes", in: window).waitForExistence(timeout: 5))
        XCTAssertFalse(record("Studio brief", in: window).exists)
        XCTAssertFalse(record("Personal item", in: window).exists)
        try assertRedacted(window)
        return app
    }

    private func capture(_ state: String, window: XCUIElement, theme: String) throws {
        guard ProcessInfo.processInfo.environment["COPYNEST_NATIVE_REVIEW"] == "1" else { return }
        guard Guest.isEnabled, window.exists, window.identifier.hasPrefix("fixture.cleanup"),
              window.title == "Clean Up History", CGDisplayBounds(CGMainDisplayID()).contains(window.frame),
              window.frame.width >= 790, window.frame.height >= 540 else {
            throw Failure.unexpectedState
        }
        try assertRedacted(window)
        let frame = window.frame
        let shot = window.screenshot()
        guard window.exists, window.frame == frame else { throw Failure.unexpectedState }
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "PaperNest-" + theme + "-cleanup-" + state
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func control(_ id: String, in window: XCUIElement) throws -> XCUIElement {
        let control = window.descendants(matching: .any)[id]
        guard control.waitForExistence(timeout: 5) else {
            XCTFail("Missing cleanup control \(id)")
            throw Failure.missingControl
        }
        return control
    }

    private func expect(_ text: String, in window: XCUIElement,
                        file: StaticString = #filePath, line: UInt = #line) throws {
        guard window.staticTexts[text].waitForExistence(timeout: 5) else {
            XCTFail("Missing cleanup state \(text)", file: file, line: line)
            throw Failure.unexpectedState
        }
    }

    private func record(_ text: String, in window: XCUIElement) -> XCUIElement {
        let match = NSPredicate(format: "label BEGINSWITH %@ OR title BEGINSWITH %@", text, text)
        return window.descendants(matching: .any).matching(match).firstMatch
    }

    private func rowCheckBox(_ title: String, in window: XCUIElement) throws -> XCUIElement {
        let row = record(title, in: window)
        guard row.waitForExistence(timeout: 5) else { throw Failure.missingControl }
        if row.elementType == .checkBox { return row }
        // Some macOS versions expose a separate combined label beside the native checkbox.
        let band = (row.frame.minY - 10)...(row.frame.maxY + 10)
        let candidates = window.checkBoxes.allElementsBoundByIndex.filter {
            $0.isHittable && !$0.identifier.hasPrefix("cleanup.") && band.contains($0.frame.midY)
        }
        guard candidates.count == 1, let box = candidates.first else { throw Failure.missingControl }
        return box
    }

    private func checked(_ box: XCUIElement) throws -> Bool {
        if let n = box.value as? NSNumber { return n.boolValue }
        if let s = box.value as? String, ["0", "1"].contains(s) { return s == "1" }
        throw Failure.unexpectedState
    }

    private func assertRedacted(_ window: XCUIElement) throws {
        guard window.exists else { throw Failure.missingControl }
        let exposed = NSPredicate(format: "label CONTAINS %@ OR title CONTAINS %@", "Hidden fixture", "Hidden fixture")
        XCTAssertFalse(window.descendants(matching: .any).matching(exposed).firstMatch.exists)
        let raw = NSPredicate(format: "value CONTAINS %@", "Hidden fixture")
        XCTAssertFalse(window.staticTexts.matching(raw).firstMatch.exists)
    }

    private func enter(_ value: String, field id: String, in window: XCUIElement) throws {
        let field = try control(id, in: window)
        XCTAssertTrue(field.isHittable)
        field.click()
        field.typeText(value)
        XCTAssertEqual(field.value as? String, value)
    }

    func testDateRangeCombinesTypesAndResetRestoresTheSafeSelection() throws {
        for theme in ["light", "dark"] {
            let app = try launch(theme)
            let window = app.windows["fixture.cleanup"]
            // macOS exposes the picker label as a separate static text. The
            // period picker is always first, with its current choice as value.
            let period = window.popUpButtons.firstMatch
            XCTAssertTrue(period.waitForExistence(timeout: 4) && period.isHittable)
            XCTAssertTrue(window.staticTexts["Time period"].exists)
            XCTAssertEqual(period.value as? String, "All time")
            period.click()
            let older = app.menuItems["Older than"]
            XCTAssertTrue(older.waitForExistence(timeout: 4) && older.isEnabled)
            XCTAssertTrue(app.menuItems["Within the last"].exists && app.menuItems["All time"].exists)
            older.click()
            try expect("16 items matched", in: window)
            let age = window.popUpButtons.element(boundBy: 1)
            XCTAssertTrue(age.waitForExistence(timeout: 4) && age.isHittable)
            XCTAssertEqual(age.value as? String, "1 week")
            XCTAssertGreaterThan(age.frame.midY, period.frame.midY)
            age.click()
            for title in ["1 day", "1 week", "1 month", "Custom…"] {
                XCTAssertTrue(app.menuItems[title].waitForExistence(timeout: 3))
            }
            app.menuItems["1 month"].click()
            try expect("10 items matched", in: window)
            period.click()
            let range = app.menuItems["Date range"]
            XCTAssertTrue(range.waitForExistence(timeout: 4))
            range.click()
            try expect("11 items matched", in: window)
            XCTAssertEqual(period.value as? String, "Date range")
            XCTAssertFalse(window.staticTexts["Age"].exists)
            XCTAssertTrue(window.staticTexts["From"].exists && window.staticTexts["Through"].exists)
            for name in ["Text", "Files", "Data"] {
                let chip = window.buttons[name]
                XCTAssertTrue(chip.waitForExistence(timeout: 3) && chip.isHittable)
                chip.click()
                XCTAssertTrue(chip.isSelected)
            }
            try expect("8 items matched", in: window)
            try expect("8 selected", in: window)
            XCTAssertTrue(record("Revision notes", in: window).exists)
            XCTAssertFalse(record("Review final captions", in: window).exists)
            XCTAssertTrue(window.buttons["cleanup.review"].isEnabled)
            try capture("range", window: window, theme: theme)
            let reset = try control("Reset", in: window)
            XCTAssertTrue(reset.isHittable && reset.isEnabled)
            reset.click()
            try expect("21 items matched", in: window)
            try expect("21 selected", in: window)
            XCTAssertFalse(try checked(control("cleanup.pinned", in: window)))
            XCTAssertFalse(try checked(control("cleanup.protected", in: window)))
            try assertRedacted(window)
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
    }

    func testFilterReviewCancelAndDeleteExactSelection() throws {
        try reviewAndDelete("dark")
    }

    func testLightCleanupSelectionAndReview() throws { try reviewAndDelete("light") }

    private func reviewAndDelete(_ theme: String) throws {
        let app = try launch(theme)
        let window = app.windows["fixture.cleanup"]
        try capture("initial", window: window, theme: theme)
        try enter("Note*", field: "cleanup.app", in: window)
        try expect("4 items matched", in: window)
        try enter("*review*", field: "cleanup.text", in: window)
        try expect("3 items matched", in: window)
        try expect("3 selected", in: window)
        XCTAssertFalse(record("Revision notes", in: window).exists)
        XCTAssertTrue(record("Review Chapter 2", in: window).exists)
        XCTAssertTrue(record("Review final captions", in: window).exists)

        let matches = try control("cleanup.matches", in: window)
        XCTAssertTrue(try checked(matches))
        matches.click()
        try expect("No items selected", in: window)
        XCTAssertFalse(try control("cleanup.review", in: window).isEnabled)
        matches.click()
        try expect("3 selected", in: window)
        let draft = try rowCheckBox("Review the draft", in: window)
        XCTAssertTrue(try checked(draft))
        draft.click()
        try expect("2 selected", in: window)
        XCTAssertFalse(try checked(draft))
        try capture("matched", window: window, theme: theme)
        try control("cleanup.review", in: window).click()
        try expect("2 items of 25", in: window)
        try expect("Automatic wildcards · all fields", in: window)
        try expect("Note*", in: window)
        try expect("*review*", in: window)
        XCTAssertFalse(record("Review the draft", in: window).exists)
        XCTAssertFalse(window.checkBoxes["cleanup.confirmProtected"].exists)
        XCTAssertTrue(try control("cleanup.delete", in: window).isEnabled)
        try capture("confirm", window: window, theme: theme)
        try control("cleanup.cancelReview", in: window).click()

        try expect("3 items matched", in: window)
        try expect("2 selected", in: window)
        XCTAssertFalse(try checked(rowCheckBox("Review the draft", in: window)))
        XCTAssertEqual(try control("cleanup.text", in: window).value as? String, "*review*")
        try control("cleanup.review", in: window).click()
        try expect("2 items of 25", in: window)
        let delete = try control("cleanup.delete", in: window)
        XCTAssertTrue(delete.isHittable && delete.isEnabled)
        delete.click()

        // This identifier is published only after an independent store read verifies all 23 survivors.
        let verified = app.windows["fixture.cleanup.verified.23"]
        XCTAssertTrue(verified.waitForExistence(timeout: 8))
        try expect("2 items removed", in: verified)
        try expect("23 items left in History. No original files were deleted.", in: verified)
        XCTAssertFalse(verified.buttons["cleanup.delete"].exists)
        try capture("done", window: verified, theme: theme)
        verified.buttons["Done"].click()
        XCTAssertTrue(app.windows.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertNotEqual(app.state, .notRunning)
    }

    func testSelectAllRedactsProtectedItemsAndCancelPreservesHistory() throws {
        try protectedSelection("light")
    }

    func testDarkCleanupProtectedAndEmptyResults() throws { try protectedSelection("dark") }

    private func protectedSelection(_ theme: String) throws {
        let app = try launch(theme)
        let window = app.windows["fixture.cleanup"]
        try control("cleanup.all", in: window).click()
        try expect("25 items matched", in: window)
        try expect("25 selected", in: window)
        XCTAssertTrue(record("Studio brief", in: window).waitForExistence(timeout: 5))
        XCTAssertTrue(record("Personal item", in: window).waitForExistence(timeout: 5))
        let secret = NSPredicate(format: "(label BEGINSWITH 'Secret' AND NOT (label BEGINSWITH 'Secrets')) OR title == 'Secret'")
        XCTAssertTrue(window.descendants(matching: .any).matching(secret).firstMatch.waitForExistence(timeout: 5))
        try assertRedacted(window)

        try control("cleanup.review", in: window).click()
        try expect("25 items of 25", in: window)
        try expect("2 pinned · 2 protected · 0 proxies", in: window)
        let delete = try control("cleanup.delete", in: window)
        let confirm = try control("cleanup.confirmProtected", in: window)
        XCTAssertFalse(try checked(confirm))
        XCTAssertFalse(delete.isEnabled)
        try capture("all", window: window, theme: theme)
        confirm.click()
        XCTAssertTrue(delete.isEnabled)
        try assertRedacted(window)
        try control("cleanup.cancelReview", in: window).click()
        try expect("25 selected", in: window)
        try control("cleanup.review", in: window).click()
        XCTAssertFalse(try control("cleanup.delete", in: window).isEnabled)
        XCTAssertFalse(try checked(control("cleanup.confirmProtected", in: window)))
        try control("cleanup.cancelReview", in: window).click()
        try expect("25 selected", in: window)

        try enter("Hidden*", field: "cleanup.app", in: window)
        try expect("No matching items", in: window)
        XCTAssertFalse(try control("cleanup.review", in: window).isEnabled)
        try capture("empty", window: window, theme: theme)
        window.buttons["Reset filters"].click()
        try expect("21 items matched", in: window)
        try expect("25 items in History", in: window)
        window.buttons["Cancel"].click()
        XCTAssertTrue(app.windows.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertNotEqual(app.state, .notRunning)
    }
}
#endif
