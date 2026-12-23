// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import CoreGraphics
import XCTest

@MainActor
final class PaperNestGuideTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingControl, unsafeCapture }

    private func launch(_ flow: String, _ appearance: String, capture: Bool = false,
                        compact: Bool = false, rejectOnce: Bool = false, skipped: Bool = false) throws -> XCUIApplication {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw Failure.unauthorized }
        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning || app.wait(for: .notRunning, timeout: 3) else {
            throw Failure.alreadyRunning
        }
        app.launchEnvironment[Guest.variable] = Guest.name
        app.launchArguments = Guest.fixtureArguments("history", appearance) + ["--paper-flow", flow]
        if compact { app.launchArguments.append("--paper-guide-compact") }
        if rejectOnce { app.launchArguments.append("--paper-guide-reject-once") }
        if skipped { app.launchArguments.append("--paper-guide-skipped") }
        if capture { app.launchArguments.append("--debug-allow-screen-capture") }
        app.launch()
        let hosts = NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID)
        guard hosts.count == 1, let owned = hosts.first else { throw Failure.missingControl }
        addTeardownBlock { @MainActor in
            guard !owned.isTerminated, app.state != .notRunning else { return }
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        return app
    }

    private func element(_ root: XCUIElement, _ id: String) -> XCUIElement {
        root.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    // SwiftUI can expose link-styled actions as links on macOS.
    private func link(_ guide: XCUIElement, id: String, label: String) -> XCUIElement {
        let match = NSPredicate(format: "identifier == %@ OR label == %@", id, label)
        return guide.descendants(matching: .any).matching(match).firstMatch
    }

    @discardableResult
    private func require(_ item: XCUIElement, file: StaticString = #filePath, line: UInt = #line) throws -> XCUIElement {
        guard item.waitForExistence(timeout: 6) else {
            XCTFail("Missing guide control", file: file, line: line)
            throw Failure.missingControl
        }
        return item
    }

    private func click(_ item: XCUIElement, file: StaticString = #filePath, line: UInt = #line) throws {
        try require(item, file: file, line: line)
        guard item.isEnabled, item.isHittable else {
            XCTFail("Guide control is unavailable", file: file, line: line)
            throw Failure.missingControl
        }
        item.click()
    }

    private func text(_ app: XCUIApplication, _ fragment: String) -> XCUIElement {
        let predicate = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", fragment, fragment)
        return app.staticTexts.matching(predicate).firstMatch
    }

    // Only the foreground fixture's identified guide window can produce a review attachment.
    private func capture(_ app: XCUIApplication, windowID: String, anchor: String,
                         name: String, compact: Bool = false) throws {
        let window = app.windows.matching(identifier: windowID).firstMatch
        let control = element(app, anchor)
        guard Guest.isEnabled, app.state == .runningForeground, window.waitForExistence(timeout: 5),
              control.exists, control.isHittable, window.descendants(matching: .any)[anchor].exists else {
            throw Failure.unsafeCapture
        }
        let frame = window.frame
        let expectedSize = compact
            ? abs(frame.width - 792) <= 1 && abs(frame.height - 605) <= 1
            : (850...1010).contains(frame.width) && (480...720).contains(frame.height)
        let display = CGDisplayBounds(CGMainDisplayID())
        guard expectedSize, display.contains(frame), frame.contains(control.frame) else { throw Failure.unsafeCapture }
        let shot = window.screenshot()
        guard window.exists, window.frame == frame, CGDisplayBounds(CGMainDisplayID()).contains(frame),
              control.isHittable,
              let image = NSBitmapImageRep(data: shot.pngRepresentation) else {
            throw Failure.unsafeCapture
        }
        let fitsWindow = [1, 2].contains { scale in
            abs(image.pixelsWide - Int(frame.width) * scale) <= 2 &&
            abs(image.pixelsHigh - Int(frame.height) * scale) <= 2
        }
        guard fitsWindow else { throw Failure.unsafeCapture }
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "CopyNestReview-" + name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testSetupLight() throws { try exerciseSetup("light") }
    func testSetupDark() throws { try exerciseSetup("dark") }
    func testCompactSetupLight() throws { try exerciseCompactSetup("light") }
    func testCompactSetupDark() throws { try exerciseCompactSetup("dark") }

    private func checkFooter(_ guide: XCUIElement, backEnabled: Bool) throws {
        let skip = try require(element(guide, "setup.skip"))
        let back = try require(element(guide, "setup.back"))
        let next = try require(element(guide, "setup.continue"))
        for control in [skip, back, next] {
            XCTAssertFalse(control.frame.isEmpty)
            XCTAssertTrue(guide.frame.contains(control.frame))
            XCTAssertGreaterThan(control.frame.minY, guide.frame.maxY - 70)
        }
        XCTAssertLessThanOrEqual(skip.frame.maxX, back.frame.minX)
        XCTAssertLessThanOrEqual(back.frame.maxX, next.frame.minX)
        XCTAssertTrue(skip.isEnabled && skip.isHittable && next.isEnabled && next.isHittable)
        XCTAssertEqual(back.isEnabled, backEnabled)
        if backEnabled { XCTAssertTrue(back.isHittable) }
    }

    private func exerciseCompactSetup(_ appearance: String) throws {
        let app = try launch("setup", appearance, capture: true, compact: true)
        let id = "fixture.guide.setup.first"
        let guide = try require(app.windows.matching(identifier: id).firstMatch)
        XCTAssertEqual(guide.frame.width, 792, accuracy: 1)
        XCTAssertEqual(guide.frame.height, 605, accuracy: 1)
        XCTAssertTrue(CGDisplayBounds(CGMainDisplayID()).contains(guide.frame))
        try require(guide.staticTexts["What do you use CopyFrost for?"])
        try checkFooter(guide, backEnabled: false)
        let next = element(guide, "setup.continue")
        try click(next)
        try require(guide.staticTexts["Choose your History filters"])
        try checkFooter(guide, backEnabled: true)

        let options = try require(element(guide, "setup.options"))
        let first = try require(guide.buttons["Show example for Proxies"])
        let last = guide.buttons["Show example for Music"]
        XCTAssertTrue(first.isHittable && options.frame.contains(first.frame))
        XCTAssertFalse(last.exists && options.frame.contains(last.frame))
        let footerFrame = next.frame
        for _ in 0..<8 {
            if last.exists && options.frame.contains(last.frame) && last.isHittable { break }
            options.scroll(byDeltaX: 0, deltaY: -180)
        }
        try click(last)
        try require(guide.staticTexts["Morning notes.m4a"])
        XCTAssertTrue(options.frame.contains(last.frame))
        XCTAssertFalse(first.exists && options.frame.contains(first.frame))
        XCTAssertEqual(next.frame, footerFrame)
        try checkFooter(guide, backEnabled: true)
        try capture(app, windowID: id, anchor: "setup.continue",
                    name: "\(appearance)-setup-compact", compact: true)

        try click(element(guide, "setup.step.4"))
        try require(guide.staticTexts["How should History look?"])
        try click(guide.buttons["Quick strip"])
        try require(text(app, "Browse compact cards with the arrow keys"))
        try click(element(guide, "setup.back"))
        try require(guide.staticTexts["Pin your favorite transforms"])
        try click(next)
        try require(guide.staticTexts["How should History look?"])
        try require(text(app, "Browse compact cards with the arrow keys"))
        try click(element(guide, "setup.step.5"))
        try require(guide.staticTexts["Saving off"])
        try click(element(guide, "setup.capture.consent"))
        try require(guide.staticTexts["Saving on"])
        try click(element(guide, "setup.step.7"))
        try require(guide.staticTexts["Review your setup"])
        try checkFooter(guide, backEnabled: true)
        try click(element(guide, "setup.skip"))
        try require(element(app, "fixture.guide.skipped.basic.off.side"))
        XCTAssertTrue(try require(element(app, "fixture.guide.resume")).isHittable)
        XCTAssertFalse(guide.exists)
    }

    private func exerciseSetup(_ appearance: String) throws {
        let app = try launch("setup", appearance, capture: true)
        let first = "fixture.guide.setup.first"
        let guide = try require(app.windows.matching(identifier: first).firstMatch)
        let next = element(app, "setup.continue")
        let headings = [
            "What do you use CopyFrost for?", "Choose your History filters",
            "Pin your favorite transforms", "How should History look?",
            "Capture and delivery", "Privacy and locking", "Review your setup"
        ]
        for (index, heading) in headings.enumerated() {
            try require(guide.staticTexts[heading])
            let helpAction = link(guide, id: "setup.help", label: "How it works")
            XCTAssertTrue(try require(element(guide, "setup.step.\(index + 1)")).isHittable)
            XCTAssertTrue(try require(helpAction).isHittable)
            XCTAssertTrue(try require(element(guide, "setup.skip")).isHittable)
            switch index {
            case 0:
                XCTAssertFalse(try require(element(guide, "setup.back")).isEnabled)
                let code = guide.buttons["Code"]
                XCTAssertTrue(try require(code).isHittable)
                try click(helpAction)
                let detail = text(app, "Suggestions follow the order you select")
                let help = try require(element(app, "setup.help.detail"))
                try require(detail)
                app.typeKey(.escape, modifierFlags: [])
                XCTAssertTrue(help.waitForNonExistence(timeout: 5))
                XCTAssertTrue(detail.waitForNonExistence(timeout: 5))
                XCTAssertTrue(guide.exists, "Escape should close help and leave setup open")
                XCTAssertFalse(element(app, "fixture.guide.resume").exists, "Closing help must not skip setup")
                try require(guide.staticTexts[heading])
                try click(code)
                try require(text(app, "Group snippets, structured data and Terminal output"))
            case 1:
                try click(guide.buttons["Show example for JSON"])
                try require(text(app, #"{"section":"History","items":12}"#))
                XCTAssertFalse(guide.buttons["Show example for Proxies"].exists)
            case 2:
                try click(guide.buttons["Show example for JSON pretty-print"])
                try require(guide.staticTexts["Before"])
                try require(guide.staticTexts["After"])
                try click(element(guide, "setup.step.2"))
                try require(guide.staticTexts[headings[1]])
                XCTAssertTrue(try require(guide.buttons["Show example for JSON"]).isHittable)
                XCTAssertFalse(guide.buttons["Show example for Proxies"].exists)
                try click(next)
                try require(guide.staticTexts[heading])
            case 3:
                try click(guide.buttons["Quick strip"])
                try require(text(app, "Browse compact cards with the arrow keys"))
            case 4:
                try require(app.staticTexts["Saving off"])
                try click(element(app, "setup.capture.consent"))
                try require(app.staticTexts["Saving on"])
                XCTAssertFalse(app.staticTexts["Saving off"].exists)
            case 5:
                try click(element(guide, "setup.privacy.testLock"))
                try require(guide.staticTexts["After Mac unlock"])
                XCTAssertFalse(app.staticTexts["CopyFrost is locked"].exists)
                try click(element(guide, "setup.privacy.endTest"))
                try require(guide.staticTexts["Recording detected"])
            case 6:
                try require(guide.staticTexts["Code"])
                try require(text(app, "On · 15 unpinned + pins"))
                try click(link(guide, id: "setup.review.edit.capture", label: "Edit Capture"))
                try require(guide.staticTexts["Saving on"])
                try click(element(guide, "setup.step.7"))
                try require(guide.staticTexts[heading])
            default: break
            }
            try capture(app, windowID: first, anchor: "setup.continue", name: "\(appearance)-setup-\(index)")
            try click(next)
        }
        try require(element(app, "fixture.guide.finished.code.on.strip"))
        XCTAssertFalse(element(app, "fixture.guide.resume").exists)
        XCTAssertFalse(next.exists)
    }

    func testSkipKeepsBasicAndSavingOffUntilResumedSetupIsApplied() throws {
        let app = try launch("setup", "light")
        try click(app.buttons["Code"])
        try click(element(app, "setup.step.5"))
        try require(app.staticTexts["Saving off"])
        try click(element(app, "setup.capture.consent"))
        try require(app.staticTexts["Saving on"])
        try click(element(app, "setup.skip"))
        try require(element(app, "fixture.guide.skipped.basic.off.side"))
        XCTAssertFalse(element(app, "setup.continue").exists)
        try click(element(app, "fixture.guide.resume"))
        try require(element(app, "fixture.guide.setup.resumed"))
        try require(app.staticTexts["Capture and delivery"])
        try require(app.staticTexts["Saving on"])
        try click(element(app, "setup.step.2"))
        try require(app.buttons["Show example for JSON"])
        try click(element(app, "setup.step.7"))
        try require(app.staticTexts["Review your setup"])
        try click(element(app, "setup.continue"))
        try require(element(app, "fixture.guide.finished.code.on.side"))
        XCTAssertFalse(element(app, "fixture.guide.resume").exists)
    }

    func testSkippedRelaunchWithoutDraftAppliesExistingCodeListsAndConsent() throws {
        let app = try launch("setup", "light", skipped: true)
        try require(element(app, "fixture.guide.setup.reopened"))
        try click(element(app, "setup.step.7"))
        try require(app.staticTexts["Code"])
        try require(text(app, "On · 15 unpinned + pins"))
        try click(element(app, "setup.continue"))
        try require(element(app, "fixture.guide.finished.code.on.side"))
        XCTAssertFalse(element(app, "fixture.guide.resume").exists)
    }

    func testRejectedSetupKeepsDraftForEditingAndRetry() throws {
        let app = try launch("setup", "dark", rejectOnce: true)
        try click(app.buttons["Code"])
        try click(element(app, "setup.step.7"))
        let submit = element(app, "setup.continue")
        try click(submit)
        let warning = try require(element(app, "setup.commit.error"))
        XCTAssertTrue(warning.isHittable)
        try require(app.staticTexts["Review your setup"])
        try require(app.staticTexts["Code"])
        XCTAssertTrue(submit.isEnabled)
        XCTAssertFalse(element(app, "fixture.guide.resume").exists)
        try click(element(app, "setup.step.4"))
        try click(app.buttons["Quick strip"])
        try click(element(app, "setup.step.7"))
        try click(submit)
        try require(element(app, "fixture.guide.finished.code.off.strip"))
        XCTAssertTrue(submit.waitForNonExistence(timeout: 5))
    }

    func testRejectedTourKeepsPreviewAndAllowsANewSelection() throws {
        let app = try launch("tour", "light", rejectOnce: true)
        try click(element(app, "updates.slide.4"))
        try click(app.buttons["Markdown"])
        let apply = element(app, "updates.apply")
        try click(apply)
        let warning = try require(element(app, "updates.commit.error"))
        XCTAssertTrue(warning.isHittable)
        try require(element(app, "fixture.guide.tour.0.match.side.auto"))
        try require(element(app, "Review.md"))
        XCTAssertTrue(apply.isEnabled)
        try click(app.buttons["Plain text"])
        try require(element(app, "Review.txt"))
        try click(apply)
        try require(element(app, "fixture.guide.tour.1.plain.side.auto"))
        XCTAssertTrue(warning.waitForNonExistence(timeout: 5))
        XCTAssertFalse(apply.isEnabled)
    }

    func testClickPasteAndSpacePeekStayExclusiveThroughFinish() throws {
        let app = try launch("setup", "light")
        try click(element(app, "setup.step.4"))
        try click(app.buttons["Space peek"])
        let paste = element(app, "setup.layout.pasteOnClick")
        try click(paste)
        let hint = text(app, "Press Space to preview it.")
        try require(hint)
        try click(app.buttons["Space peek"])
        XCTAssertTrue(hint.waitForNonExistence(timeout: 5))
        try click(element(app, "setup.step.7"))
        // The layout change must preserve the fixture's explicit app preference.
        let followsSystem = ProcessInfo.processInfo.environment["COPYNEST_UI_SYSTEM"] == "1"
        try require(text(app, followsSystem ? "Space peek · System" : "Space peek · Light"))
        try click(element(app, "setup.continue"))
        try require(element(app, "fixture.guide.finished.basic.off.peek"))
    }

    func testTourLight() throws { try exerciseTour("light") }
    func testTourDark() throws { try exerciseTour("dark") }

    private func exerciseTour(_ appearance: String) throws {
        let app = try launch("tour", appearance, capture: true)
        let initial = "fixture.guide.tour.0.match.side.auto"
        let applied = "fixture.guide.tour.1.markdown.side.auto"
        let manual = "fixture.guide.tour.1.markdown.side.manual"
        let apply = element(app, "updates.apply")
        let headings = ["Activity sets", "Your own filters", "Favorite transforms",
                        "Save to File", "Choose your view", "CopyFrost in Light and Dark"]
        try require(element(app, "updates.version"))
        XCTAssertFalse(try require(element(app, "updates.back")).isEnabled)
        for (index, heading) in headings.enumerated() {
            try require(app.staticTexts[heading])
            try require(element(app, "updates.slide.\(index + 1)"))
            try require(element(app, "updates.setup"))
            switch index {
            case 0:
                try click(app.buttons["Code"])
                try require(text(app, "Group snippets, structured data and Terminal output"))
            case 1:
                try click(element(app, "updates.back"))
                try require(app.staticTexts[headings[0]])
                try require(text(app, "The current CopyFrost experience"))
                XCTAssertFalse(text(app, "Group snippets, structured data").exists)
                try click(element(app, "updates.slide.2"))
                try require(app.staticTexts[heading])
            case 2:
                try click(app.buttons["Writing"])
                try require(text(app, "Separate drafts, links and quotes"))
            case 3:
                try require(element(app, "Review.rtf"))
                try click(app.buttons["Markdown"])
                try require(element(app, "Review.md"))
                try require(element(app, initial))
                try click(element(app, "updates.slide.5"))
                try require(app.staticTexts[headings[4]])
                try click(element(app, "updates.back"))
                try require(element(app, "Review.rtf"))
                XCTAssertFalse(element(app, "Review.md").exists)
                try click(app.buttons["Markdown"])
                try require(element(app, "Review.md"))
                try click(apply)
                try require(element(app, applied))
                XCTAssertFalse(apply.isEnabled)
                try click(element(app, "updates.automatic"))
                try require(element(app, manual))
            case 4:
                try click(app.buttons["Quick strip"])
                try require(text(app, "Browse compact cards with the arrow keys"))
            case 5:
                try click(app.buttons["Dark"])
                try require(text(app, "Use dark windows throughout the day"))
                XCTAssertFalse(element(app, "updates.next").exists)
            default: break
            }
            let expected = index < 3 ? initial : manual
            try capture(app, windowID: expected, anchor: "updates.setup", name: "\(appearance)-slide-\(index)")
            if index < headings.count - 1 { try click(element(app, "updates.next")) }
        }
        try click(element(app, "updates.setup"))
        try require(element(app, "fixture.guide.setup.reopened"))
        try require(app.staticTexts["What do you use CopyFrost for?"])
        try click(element(app, "setup.skip"))
        try require(element(app, manual))
        XCTAssertFalse(element(app, "fixture.guide.resume").exists)
        try click(element(app, "updates.slide.6"))
        try click(element(app, "updates.continue"))
        XCTAssertTrue(element(app, manual).waitForNonExistence(timeout: 5))
    }
}
#endif
