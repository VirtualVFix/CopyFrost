// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import XCTest

/// The Help windows with synthetic text. No address is configured, so nothing leaves the guest.
@MainActor
final class CopyFrostSupportTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingControl }

    private func launch(_ appearance: String) throws -> XCUIApplication {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw Failure.unauthorized }
        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning else { throw Failure.alreadyRunning }
        app.launchEnvironment[Guest.variable] = Guest.name
        app.launchArguments = Guest.fixtureArguments("history", appearance) + ["--paper-flow", "support"]
        if ProcessInfo.processInfo.environment["COPYFROST_NATIVE_REVIEW"] == "1" {
            app.launchArguments.append("--debug-allow-screen-capture")
        }
        app.launch()
        addTeardownBlock { @MainActor in
            if app.state != .notRunning {
                app.terminate()
                XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
            }
        }
        XCTAssertTrue(app.windows["fixture.support"].waitForExistence(timeout: 10))
        return app
    }

    private func open(_ entry: String, titled title: String, in app: XCUIApplication) -> XCUIElement {
        app.windows["fixture.support"].buttons[entry].click()
        let window = app.windows[title]
        XCTAssertTrue(window.waitForExistence(timeout: 5), title)
        return window
    }

    private func control(_ id: String, in window: XCUIElement) throws -> XCUIElement {
        let control = window.descendants(matching: .any)[id]
        guard control.waitForExistence(timeout: 5) else {
            XCTFail("Missing " + id)
            throw Failure.missingControl
        }
        return control
    }

    private func text(_ id: String, in window: XCUIElement) throws -> String {
        let item = try control(id, in: window)
        return (item.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? item.label
    }

    private func capture(_ name: String, _ window: XCUIElement) {
        guard ProcessInfo.processInfo.environment["COPYFROST_NATIVE_REVIEW"] == "1" else { return }
        let attachment = XCTAttachment(screenshot: window.screenshot())
        attachment.name = "CopyFrost-support-" + name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testBugReportFromFirstFieldToCopiedText() throws {
        let app = try launch("light")
        var window = open("Report a Bug…", titled: "Report a Bug", in: app)
        XCTAssertEqual(try text("support.heading", in: window), "Private email")
        XCTAssertTrue(try text("support.environment", in: window).hasPrefix("CopyFrost "))
        capture("bug-edit-light", window)

        try control("support.review", in: window).click()
        XCTAssertEqual(try text("support.problem", in: window), "Complete the highlighted field before reviewing.")
        XCTAssertTrue(try control("support.problem", in: window).isHittable, "The message must be in view")
        capture("bug-problem-light", window)

        // The first bad field has focus, and Tab leaves a multi-line field.
        app.typeText("Preview stays empty\tOpen a preview\tAn image\tNothing\t")
        for (key, value) in [("subject", "Preview stays empty"), ("steps", "Open a preview"),
                             ("expected", "An image"), ("actual", "Nothing")] {
            XCTAssertEqual(try control("support.field." + key, in: window).value as? String, value)
        }
        app.typeText("not an address")
        try control("support.review", in: window).click()
        XCTAssertEqual(try text("support.problem", in: window), "Enter a valid email address or leave it blank.")
        // The host has no Edit menu, so there is no Select All.
        app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "not an address".count))

        try control("support.logs", in: window).click()
        XCTAssertTrue(try control("support.logs.preview", in: window).exists)
        try control("support.review", in: window).click()
        XCTAssertEqual(try text("support.heading", in: window), "Review your report")
        XCTAssertEqual(try text("support.logs.summary", in: window), "App logs attached · 3 events")
        XCTAssertEqual(try text("support.review.steps", in: window), "Open a preview")
        XCTAssertFalse(window.descendants(matching: .any)["support.review.email"].exists)
        let log = try XCTUnwrap(try control("support.logs.text", in: window).value as? String)
        XCTAssertTrue(log.contains("\"category\" : \"settings\""))
        XCTAssertFalse(log.contains("Hidden fixture"))
        XCTAssertFalse(window.buttons["support.mail"].exists)
        XCTAssertFalse(window.buttons["support.page"].exists)
        capture("bug-review-light", window)

        try control("support.edit", in: window).click()
        XCTAssertEqual(try control("support.field.subject", in: window).value as? String, "Preview stays empty")
        try control("support.review", in: window).click()
        try control("support.copy", in: window).click()
        XCTAssertEqual(try text("support.heading", in: window), "Copied")
        capture("bug-copied-light", window)
        try control("support.done", in: window).click()
        XCTAssertTrue(window.waitForNonExistence(timeout: 5))

        window = open("Report a Bug…", titled: "Report a Bug", in: app)
        XCTAssertEqual(try control("support.field.subject", in: window).value as? String ?? "", "")
        XCTAssertFalse(window.descendants(matching: .any)["support.logs.preview"].exists)
        window.buttons[XCUIIdentifierCloseWindow].click()
        XCTAssertTrue(window.waitForNonExistence(timeout: 5), "An empty form closes at once")
    }

    func testClosingADraftAsksFirstAndEscapeKeepsIt() throws {
        let app = try launch("dark")
        let window = open("Send Feedback…", titled: "Send Feedback", in: app)
        capture("feedback-edit-dark", window)
        XCTAssertTrue(window.staticTexts["Debug"].exists)
        XCTAssertEqual(try control("support.cancel", in: window).frame.size, CGSize(width: 82, height: 28))
        XCTAssertEqual(try control("support.review", in: window).frame.size, CGSize(width: 94, height: 28))
        app.typeText("Row spacing\tThe rows are easy to read.")
        let editing = window.frame.height
        try control("support.review", in: window).click()
        XCTAssertEqual(try text("support.heading", in: window), "Review your message")
        XCTAssertLessThan(window.frame.height, editing - 100, "The review is as tall as its text")
        capture("feedback-review-dark", window)
        try control("support.edit", in: window).click()
        XCTAssertEqual(window.frame.height, editing)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(try text("support.heading", in: window), "Discard this draft?")
        XCTAssertLessThan(try control("support.keep", in: window).frame.minX,
                          try control("support.discard", in: window).frame.minX)
        capture("feedback-discard-dark", window)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertEqual(try text("support.heading", in: window), "Private email")
        XCTAssertEqual(try control("support.field.message", in: window).value as? String, "The rows are easy to read.")
        window.buttons[XCUIIdentifierCloseWindow].click()
        XCTAssertEqual(try text("support.heading", in: window), "Discard this draft?")
        try control("support.discard", in: window).click()
        XCTAssertTrue(window.waitForNonExistence(timeout: 5))
    }

    func testSuggestionAndUnpublishedPages() throws {
        let app = try launch("dark")
        let form = open("Suggest a Feature…", titled: "Suggest a Feature", in: app)
        XCTAssertTrue(form.staticTexts["Debug"].exists)
        capture("feature-edit-dark", form)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(form.waitForNonExistence(timeout: 5))
        for (entry, title, detail) in [
            ("Getting Started", "Getting Started", "This will open the Getting Started guide on the CopyFrost website."),
            ("Frequently Asked Questions", "Frequently Asked Questions", "This will open the FAQ on the CopyFrost website."),
            ("Rate on the App Store…", "Rate on the App Store", "This will open the CopyFrost app page in the App Store once the listing is available."),
            ("Website", "Website", "This will open the CopyFrost website when it is available.")
        ] {
            let window = open(entry, titled: title, in: app)
            XCTAssertEqual(try text("support.heading", in: window), "Link coming soon")
            XCTAssertEqual(try text("support.note", in: window), detail)
            capture("soon-\(title)-dark", window)
            try control("support.done", in: window).click()
            XCTAssertTrue(window.waitForNonExistence(timeout: 5))
        }
    }
}
#endif
