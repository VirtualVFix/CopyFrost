// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import XCTest

@MainActor
final class PaperNestExportTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingHost }

    private func launch(appearance: String) throws -> XCUIApplication {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw Failure.unauthorized }
        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning || app.wait(for: .notRunning, timeout: 3),
              NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID).isEmpty
        else { throw Failure.alreadyRunning }
        app.launchEnvironment[Guest.variable] = Guest.name
        app.launchArguments = Guest.fixtureArguments("history", appearance) + ["--paper-flow", "export"]
        if ProcessInfo.processInfo.environment["COPYFROST_NATIVE_REVIEW"] == "1" {
            app.launchArguments.append("--debug-allow-screen-capture")
        }
        app.launch()
        guard let launched = NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID).first
        else { throw Failure.missingHost }
        addTeardownBlock { @MainActor in
            guard !launched.isTerminated, app.state != .notRunning else { return }
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
        XCTAssertTrue(app.staticTexts["fixture.export.ready"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["fixture.export.text"].exists)
        XCTAssertTrue(app.buttons["fixture.export.protected"].exists)
        return app
    }

    private func formatPicker(_ app: XCUIApplication) -> XCUIElement {
        let picker = app.popUpButtons["File format"]
        if !picker.waitForExistence(timeout: 3) {
            for title in ["Show Options", "Options"] where app.buttons[title].exists {
                app.buttons[title].click()
                break
            }
        }
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        return picker
    }

    private func filename(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.textFields.matching(NSPredicate(format: "value == %@", name)).firstMatch
    }

    private func assertDismissed(_ app: XCUIApplication, status: String) {
        XCTAssertTrue(app.staticTexts["fixture.export." + status].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["fixture.export.failed"].exists)
        XCTAssertFalse(app.popUpButtons["File format"].exists)
        XCTAssertFalse(app.buttons["Save unprotected copy"].exists)
        XCTAssertFalse(app.buttons["Continue…"].exists)
        XCTAssertTrue(app.buttons["fixture.export.text"].isEnabled)
    }

    func testTextSelectsMarkdownAndCancelsWithoutWriting() throws {
        let app = try launch(appearance: "dark")
        let open = app.buttons["fixture.export.text"]
        open.click()
        let picker = formatPicker(app)
        XCTAssertTrue(picker.isEnabled)
        XCTAssertTrue(filename("CopyFrost item.txt", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Continue…"].exists)
        picker.click()
        let markdown = app.menuItems["Markdown (.md)"]
        XCTAssertTrue(markdown.waitForExistence(timeout: 3))
        XCTAssertTrue(app.menuItems["Plain text · UTF-8 (.txt)"].exists)
        XCTAssertFalse(app.menuItems["Caption only (.txt)"].exists)
        markdown.click()
        XCTAssertTrue(filename("CopyFrost item.md", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(filename("CopyFrost item.txt", in: app).exists)
        app.buttons["CancelButton"].click()
        assertDismissed(app, status: "cancelled")

        // A cancelled choice must not become the next request's preference.
        open.click()
        XCTAssertTrue(filename("CopyFrost item.txt", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(filename("CopyFrost item.md", in: app).exists)
        app.typeKey(.escape, modifierFlags: [])
        assertDismissed(app, status: "cancelled")
    }

    func testSaveOptionsClosesThePanelAndAsksForSettings() throws {
        let app = try launch(appearance: "dark")
        app.buttons["fixture.export.text"].click()
        XCTAssertTrue(formatPicker(app).exists)
        app.buttons["export.options"].click()
        assertDismissed(app, status: "settings")

        let allow = app.checkBoxes["fixture.export.allow"]
        allow.click()
        app.buttons["fixture.export.protected"].click()
        XCTAssertTrue(app.buttons["export.options"].waitForExistence(timeout: 8))
        app.buttons["export.options"].click()
        assertDismissed(app, status: "settings")
    }

    func testProtectedDenialThenCancelAtUnprotectedCopyWarning() throws {
        try checkProtectedWarning("light")
    }

    func testProtectedWarningInDarkAppearanceNeverWritesTheUnprotectedFile() throws {
        try checkProtectedWarning("dark")
    }

    private func checkProtectedWarning(_ theme: String) throws {
        let app = try launch(appearance: theme)
        let open = app.buttons["fixture.export.protected"]
        open.click()
        assertDismissed(app, status: "denied")
        XCTAssertFalse(filename("Protected item.txt", in: app).exists)

        let allow = app.checkBoxes["fixture.export.allow"]
        XCTAssertTrue(allow.isHittable)
        allow.click()
        open.click()
        let proceed = app.buttons["OKButton"]
        XCTAssertTrue(proceed.waitForExistence(timeout: 8))
        XCTAssertTrue(proceed.title == "Continue…" || proceed.label == "Continue…")
        XCTAssertFalse(formatPicker(app).isEnabled)
        XCTAssertTrue(filename("Protected item.txt", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(filename("CopyFrost item.txt", in: app).exists)
        XCTAssertFalse(app.buttons["Save unprotected copy"].exists)
        proceed.click()
        let confirm = app.buttons["Save unprotected copy"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Save an unprotected copy?"].exists)
        if ProcessInfo.processInfo.environment["COPYFROST_NATIVE_REVIEW"] == "1" {
            // Capture only the app's static warning. Never capture the system file browser.
            let warnings = [app.dialogs, app.alerts, app.windows].flatMap { $0.allElementsBoundByIndex }
            guard Guest.isEnabled, app.state == .runningForeground,
                  let warning = warnings.first(where: { candidate in
                      candidate.staticTexts["Save an unprotected copy?"].exists &&
                      candidate.buttons["Save unprotected copy"].isHittable && candidate.buttons["Cancel"].exists &&
                      candidate.textFields.count == 0 && candidate.outlines.count == 0 &&
                      candidate.tables.count == 0 && (180...540).contains(candidate.frame.width) &&
                      (100...485).contains(candidate.frame.height) &&
                      CGDisplayBounds(CGMainDisplayID()).contains(candidate.frame)
                  }) else { throw Failure.missingHost }
            let frame = warning.frame
            let attachment = XCTAttachment(screenshot: warning.screenshot())
            XCTAssertTrue(warning.exists && warning.frame == frame)
            attachment.name = "PaperNest-" + theme + "-export-warning"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        app.typeKey(.escape, modifierFlags: [])
        assertDismissed(app, status: "cancelled")

        open.click()
        assertDismissed(app, status: "denied")
    }
}
#endif
