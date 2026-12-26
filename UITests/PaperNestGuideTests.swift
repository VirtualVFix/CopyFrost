// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import CoreGraphics
import XCTest

@MainActor
final class PaperNestGuideTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingControl, unsafeCapture }

    private func launch(_ flow: String, _ appearance: String, capture: Bool = false,
                        compact: Bool = false, rejectOnce: Bool = false, skipped: Bool = false,
                        tabToButtons: Bool = false) throws -> XCUIApplication {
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
        if tabToButtons { app.launchArguments += ["-AppleKeyboardUIMode", "2"] }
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

    private func isOn(_ item: XCUIElement) throws -> Bool {
        if let number = item.value as? NSNumber { return number.boolValue }
        return try XCTUnwrap(item.value as? String) == "1"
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
        attachment.name = "CopyFrostReview-" + name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testSetupLight() throws { try exerciseSetup("light") }
    func testSetupDark() throws { try exerciseSetup("dark") }
    func testCompactSetupLight() throws { try exerciseCompactSetup("light") }
    func testCompactSetupDark() throws { try exerciseCompactSetup("dark") }

    private func checkFooter(_ guide: XCUIElement, backEnabled: Bool) throws {
        let skip = try require(element(guide, "setup.skip"))
        let back = element(guide, "setup.back")
        let next = try require(element(guide, "setup.continue"))
        for control in backEnabled ? [skip, try require(back), next] : [skip, next] {
            XCTAssertFalse(control.frame.isEmpty)
            XCTAssertTrue(guide.frame.contains(control.frame))
            XCTAssertGreaterThan(control.frame.minY, guide.frame.maxY - 70)
        }
        XCTAssertTrue(skip.isEnabled && skip.isHittable && next.isEnabled && next.isHittable)
        guard backEnabled else { XCTAssertFalse(back.exists, "The first step has nothing to go back to"); return }
        XCTAssertLessThanOrEqual(skip.frame.maxX, back.frame.minX)
        XCTAssertLessThanOrEqual(back.frame.maxX, next.frame.minX)
        XCTAssertTrue(back.isEnabled && back.isHittable)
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

        let options = try require(element(guide, "setup.filters.choices"))
        let first = try require(guide.buttons["Example for Proxies"])
        let last = guide.buttons["Example for Music"]
        XCTAssertTrue(first.isHittable && options.frame.contains(first.frame))
        XCTAssertFalse(last.exists && options.frame.contains(last.frame))
        let footerFrame = next.frame
        for _ in 0..<8 {
            if last.exists && options.frame.contains(last.frame) && last.isHittable { break }
            options.scroll(byDeltaX: 0, deltaY: -180)
        }
        try click(last)
        try require(guide.staticTexts["History · Music"])
        XCTAssertTrue(options.frame.contains(last.frame))
        XCTAssertFalse(first.exists && options.frame.contains(first.frame))
        XCTAssertEqual(next.frame, footerFrame)
        try checkFooter(guide, backEnabled: true)
        try capture(app, windowID: id, anchor: "setup.continue",
                    name: "\(appearance)-setup-compact", compact: true)

        try click(element(guide, "setup.step.4"))
        try require(guide.staticTexts["How should History look?"])
        try click(guide.buttons["Quick strip"])
        try require(text(app, "Use the arrow keys to select."))
        try click(element(guide, "setup.back"))
        try require(guide.staticTexts["Pin your favorite transforms"])
        try click(next)
        try require(guide.staticTexts["How should History look?"])
        try require(text(app, "Use the arrow keys to select."))
        try click(element(guide, "setup.step.5"))
        try require(guide.staticTexts["Automatic history"])
        XCTAssertFalse(element(guide, "setup.capture.consent").exists)
        try click(element(guide, "setup.step.7"))
        try require(guide.staticTexts["Review your setup"])
        try checkFooter(guide, backEnabled: true)
        try click(element(guide, "setup.skip"))
        try require(element(app, "fixture.guide.skipped.basic.side"))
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
            "Clipboard capture and paste", "Privacy and locking", "Review your setup"
        ]
        for (index, heading) in headings.enumerated() {
            try require(guide.staticTexts[heading])
            let helpAction = link(guide, id: "setup.help", label: "How it works")
            XCTAssertTrue(try require(element(guide, "setup.step.\(index + 1)")).isHittable)
            XCTAssertTrue(try require(helpAction).isHittable)
            XCTAssertTrue(try require(element(guide, "setup.skip")).isHittable)
            switch index {
            case 0:
                XCTAssertFalse(element(guide, "setup.back").exists)
                let code = guide.buttons["Code"]
                XCTAssertTrue(try require(code).isHittable)
                try click(helpAction)
                let detail = text(app, "Pick one activity or combine several")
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
                try click(guide.buttons["Example for JSON"])
                try require(guide.staticTexts["History · JSON"])
                let sample = try require(element(guide, "setup.preview.sample"))
                XCTAssertTrue(sample.label.contains("Selected: Service response from Xcode"), sample.label)
                XCTAssertFalse(guide.buttons["Example for Proxies"].exists)
                try click(element(guide, "setup.filters.browse"))
                try require(element(guide, "chooser.filters.search"))
                try capture(app, windowID: first, anchor: "chooser.filters.done", name: "\(appearance)-setup-chooser")
                try click(element(guide, "chooser.filters.done"))
            case 2:
                try click(guide.buttons["Example for JSON pretty-print"])
                try require(guide.staticTexts["Transform menu · JSON"])
                let sample = try require(element(guide, "setup.preview.sample"))
                XCTAssertTrue(sample.label.contains("Pinned: JSON pretty-print"), sample.label)
                try click(element(guide, "setup.step.2"))
                try require(guide.staticTexts[headings[1]])
                XCTAssertTrue(try require(guide.buttons["Example for JSON"]).isHittable)
                XCTAssertFalse(guide.buttons["Example for Proxies"].exists)
                try click(next)
                try require(guide.staticTexts[heading])
            case 3:
                try click(guide.buttons["Quick strip"])
                try require(text(app, "Use the arrow keys to select."))
                try capture(app, windowID: first, anchor: "setup.layout.rows", name: "\(appearance)-setup-strip")
            case 4:
                try require(app.staticTexts["Automatic history"])
                XCTAssertFalse(element(app, "setup.capture.consent").exists)
                let paste = try require(element(guide, "setup.capture.delivery"))
                XCTAssertFalse(try isOn(paste), "A new install only copies")
                XCTAssertLessThan(paste.frame.maxY, try require(guide.staticTexts["Clipboard"]).frame.minY)
                try require(text(app, "CopyFrost copies the item. You press ⌘V to paste it."))
                paste.click()
                try require(text(app, "CopyFrost presses ⌘V for you in the app you used last."))
                XCTAssertTrue(try isOn(paste))
                paste.click()
                try require(text(app, "CopyFrost copies the item. You press ⌘V to paste it."))
            case 5:
                try click(element(guide, "setup.privacy.testLock"))
                try require(guide.staticTexts["You’re back on your Mac"])
                XCTAssertFalse(app.staticTexts["CopyFrost is locked"].exists)
                try click(element(guide, "setup.privacy.endTest"))
                try require(guide.staticTexts["Screen recording detected"])
                try click(element(guide, "setup.preview.enlarge"))
                try require(app.staticTexts["Your current choices"])
                try capture(app, windowID: first, anchor: "setup.preview.done", name: "\(appearance)-setup-enlarged")
                try click(element(app, "setup.preview.done"))
                XCTAssertTrue(app.staticTexts["Your current choices"].waitForNonExistence(timeout: 4))
                try click(element(guide, "setup.preview.enlarge"))
                try require(app.staticTexts["Your current choices"])
                app.typeKey(.escape, modifierFlags: [])
                XCTAssertTrue(app.staticTexts["Your current choices"].waitForNonExistence(timeout: 4),
                              "Escape must close the enlarged preview")
                XCTAssertTrue(next.exists && next.isHittable, "Setup must stay open")
                try require(guide.staticTexts[heading])
            case 6:
                try checkReview(guide, "filters", "Code")
                try checkReview(guide, "layout", "Quick strip")
                try checkReview(guide, "delivery", "Copy for ⌘V")
                try checkReview(guide, "capture", "25 unpinned")
                XCTAssertLessThan(element(guide, "setup.review.delivery").frame.midY,
                                  element(guide, "setup.review.capture").frame.midY)
                let login = try require(element(guide, "setup.review.login"))
                XCTAssertTrue(try isOn(login), "The first setup offers the login item")
                login.click()
                XCTAssertFalse(try isOn(login))
                try click(link(guide, id: "setup.review.edit.capture", label: "Edit History limit"))
                try require(guide.staticTexts["Automatic history"])
                try click(element(guide, "setup.step.7"))
                try require(guide.staticTexts[heading])
                XCTAssertFalse(try isOn(require(element(guide, "setup.review.login"))), "The choice is saved at once")
            default: break
            }
            try capture(app, windowID: first, anchor: "setup.continue", name: "\(appearance)-setup-\(index)")
            try click(next)
        }
        try require(element(app, "fixture.guide.finished.code.strip"))
        XCTAssertFalse(element(app, "fixture.guide.resume").exists)
        XCTAssertFalse(next.exists)
    }

    private func checkReview(_ root: XCUIElement, _ row: String, _ value: String,
                             file: StaticString = #filePath, line: UInt = #line) throws {
        let item = try require(element(root, "setup.review." + row), file: file, line: line)
        let shown = [item.label, item.value as? String ?? ""].joined(separator: " ")
        XCTAssertTrue(shown.contains(value), "\(row) shows \(shown)", file: file, line: line)
    }

    private func check(_ item: XCUIElement, _ size: CGSize, file: StaticString = #filePath, line: UInt = #line) throws {
        try require(item, file: file, line: line)
        XCTAssertEqual(item.frame.width, size.width, accuracy: 1, file: file, line: line)
        XCTAssertEqual(item.frame.height, size.height, accuracy: 1, file: file, line: line)
    }

    /// Sizes and gaps of the design, measured in the studio.
    func testSetupHasTheSizesOfTheDesign() throws {
        let app = try launch("setup", "dark")
        let guide = try require(app.windows.matching(identifier: "fixture.guide.setup.first").firstMatch)
        let window = guide.frame
        XCTAssertEqual(window.width, 894, accuracy: 1)
        XCTAssertEqual(window.height - 652, 28, accuracy: 6, "Only the title bar of macOS comes on top")
        try check(element(guide, "setup.activity.code"), CGSize(width: 119.7, height: 77))
        try check(element(guide, "setup.preview.enlarge"), CGSize(width: 440, height: 318))
        try check(element(guide, "setup.skip"), CGSize(width: 100, height: 28))
        let next = element(guide, "setup.continue")
        try check(next, CGSize(width: 94, height: 28))
        XCTAssertEqual(window.maxX - next.frame.maxX, 27, accuracy: 1)
        XCTAssertEqual(element(guide, "setup.skip").frame.minX - window.minX, 27, accuracy: 1)

        for (step, list, height) in [(2, "setup.filters.choices", 228.0), (3, "setup.transforms.choices", 314)] {
            try click(element(guide, "setup.step.\(step)"))
            try check(element(guide, list), CGSize(width: 375, height: height))
            let info = guide.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Example for'"))
            try require(info.firstMatch)
            let rows = info.allElementsBoundByIndex.prefix(3).map(\.frame.midY)
            XCTAssertEqual(rows.count, 3)
            for (upper, lower) in zip(rows, rows.dropFirst()) { XCTAssertEqual(lower - upper, 46, accuracy: 1) }
        }
        XCTAssertEqual(element(guide, "setup.transforms.choices").frame.minX - window.minX, 27, accuracy: 1)

        try click(element(guide, "setup.step.4"))
        try check(element(guide, "setup.layout.side"), CGSize(width: 184, height: 80))
        try check(element(guide, "setup.symbol.paws"), CGSize(width: 113, height: 32))
        try check(element(guide, "setup.animation.preview"), CGSize(width: 152, height: 28))
        try click(element(guide, "setup.step.6"))
        try check(element(guide, "setup.privacy.recording"), CGSize(width: 348.9, height: 28))
    }

    func testWhatsNewHasTheSizesOfTheDesignAndOffersFilterSets() throws {
        let app = try launch("tour", "dark")
        let window = try require(app.windows.matching(identifier: "fixture.guide.tour.0.match.side.auto").firstMatch).frame
        XCTAssertEqual(window.width, 894, accuracy: 1)
        XCTAssertEqual(window.height - 570, 28, accuracy: 6)
        try check(element(app, "updates.choice.code"), CGSize(width: 118.3, height: 70.5))
        for slide in [2, 3] {
            try click(element(app, "updates.slide.\(slide)"))
            try check(element(app, "updates.choice.code"), CGSize(width: 118.3, height: 64.5))
            try check(element(app, "setup.preview.enlarge"), CGSize(width: 440, height: 318))
            let custom = try require(app.buttons[slide == 2 ? "Custom filters" : "Custom transforms"])
            XCTAssertLessThan(custom.frame.maxY, element(app, "updates.apply").frame.minY)
            XCTAssertFalse(element(app, "updates.choice.todo").exists, "Never a single filter")
        }
        try click(element(app, "updates.slide.2"))
        try click(element(app, "updates.choice.code"))
        try click(element(app, "updates.apply"))
        try require(app.buttons["Applied"])
        try click(element(app, "updates.slide.3"))
        XCTAssertTrue(app.buttons["Use Basic"].isSelected, "Applying filters leaves the transforms alone")
    }

    func testTheChooserAddsAFilterToTheCustomListAndTheReview() throws {
        let app = try launch("setup", "light")
        try click(element(app, "setup.step.2"))
        try click(element(app, "setup.filters.browse"))
        let search = try require(element(app, "chooser.filters.search"))
        app.typeText("transcripts")
        XCTAssertEqual(search.value as? String, "transcripts", "The search field takes the keys first")
        try click(element(app, "chooser.filters.choice.transcript"))
        try click(element(app, "chooser.filters.done"))
        let list = try require(element(app, "setup.filters.choices"))
        let added = app.staticTexts["Added from the library"]
        for _ in 0..<8 where !added.exists { list.scroll(byDeltaX: 0, deltaY: -180) }
        try require(added)
        try require(text(app, "Custom · Your filters"))
        try click(element(app, "setup.step.7"))
        try checkReview(app, "filters", "Custom · 13")
        try require(text(app, "Only your Custom filters will be updated."))
    }

    func testLoweringTheHistoryLimitAsksOverSetupLight() throws { try exerciseLimit("light") }
    func testLoweringTheHistoryLimitAsksOverSetupDark() throws { try exerciseLimit("dark") }

    private func exerciseLimit(_ appearance: String) throws {
        let app = try launch("setup", appearance, capture: true)
        try click(element(app, "setup.step.5"))
        try click(element(app, "setup.capture.limit"))
        try click(app.menuItems["15"])
        try click(element(app, "setup.step.7"))
        try checkReview(app, "capture", "15 unpinned")
        try click(element(app, "setup.continue"))
        let cancel = try require(element(app, "limit.cancel"))
        try capture(app, windowID: "fixture.guide.setup.first", anchor: "limit.apply",
                    name: "\(appearance)-setup-limit")
        try click(cancel)
        try require(element(app, "setup.commit.error"))
        try checkReview(app, "capture", "15 unpinned")
        try click(element(app, "setup.continue"))
        try click(element(app, "limit.apply"))
        try require(element(app, "fixture.guide.finished.basic.side"))
    }

    func testTabGoesFromTheOptionsPastTheSampleToEnlarge() throws {
        let app = try launch("setup", "light", tabToButtons: true)
        let guide = try require(app.windows.matching(identifier: "fixture.guide.setup.first").firstMatch)
        let last = try require(element(guide, "setup.activity.media"))
        let tiles = guide.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'setup.activity.'")).count
        XCTAssertGreaterThan(tiles, 5)
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey(.end, modifierFlags: [])
        // How it works comes between the last step and the tiles.
        for _ in 0...tiles { app.typeKey(.tab, modifierFlags: []) }
        app.typeKey(.space, modifierFlags: [])
        let selected = expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: last)
        wait(for: [selected], timeout: 5)
        try require(element(guide, "setup.useBasic"))
        // Use Basic is the last option. The rows, chips and buttons in the sample must not come after it.
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey(.space, modifierFlags: [])
        try require(element(app, "setup.preview.done"))
    }

    func testClosingTheWindowKeepsAFirstRunPendingAndEscapeDoesNotSkipIt() throws {
        let app = try launch("setup", "light")
        try click(element(app, "setup.step.5"))
        let guide = app.windows.matching(identifier: "fixture.guide.setup.first").firstMatch
        app.typeKey(.escape, modifierFlags: [])
        try require(guide.staticTexts["Automatic history"])
        XCTAssertFalse(element(app, "fixture.guide.resume").exists)
        try click(guide.buttons[XCUIIdentifierCloseWindow])
        try require(element(app, "fixture.guide.cancelled.basic.side"))
        try click(element(app, "fixture.guide.resume"))
        try require(element(app, "fixture.guide.setup.resumed"))
        try require(app.staticTexts["Clipboard capture and paste"])
    }

    func testSkipKeepsBasicUntilResumedSetupIsApplied() throws {
        let app = try launch("setup", "light")
        try click(app.buttons["Code"])
        try click(element(app, "setup.step.5"))
        try require(app.staticTexts["Automatic history"])
        try click(element(app, "setup.skip"))
        try require(element(app, "fixture.guide.skipped.basic.side"))
        XCTAssertFalse(element(app, "setup.continue").exists)
        try click(element(app, "fixture.guide.resume"))
        try require(element(app, "fixture.guide.setup.resumed"))
        try require(app.staticTexts["Clipboard capture and paste"])
        try require(app.staticTexts["Automatic history"])
        try click(element(app, "setup.step.2"))
        try require(app.buttons["Example for JSON"])
        try click(element(app, "setup.step.7"))
        try require(app.staticTexts["Review your setup"])
        try click(element(app, "setup.continue"))
        try require(element(app, "fixture.guide.finished.code.side"))
        XCTAssertFalse(element(app, "fixture.guide.resume").exists)
    }

    func testSkippedRelaunchWithoutDraftAppliesExistingCodeLists() throws {
        let app = try launch("setup", "light", skipped: true)
        try require(element(app, "fixture.guide.setup.reopened"))
        try click(element(app, "setup.step.7"))
        try checkReview(app, "filters", "Code")
        try checkReview(app, "capture", "25 unpinned")
        XCTAssertFalse(element(app, "setup.review.login").exists, "Settings owns the switch after the first setup")
        try click(element(app, "setup.continue"))
        try require(element(app, "fixture.guide.finished.code.side"))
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
        try checkReview(app, "filters", "Code")
        XCTAssertTrue(submit.isEnabled)
        XCTAssertFalse(element(app, "fixture.guide.resume").exists)
        try click(element(app, "setup.step.4"))
        try click(app.buttons["Quick strip"])
        try click(element(app, "setup.step.7"))
        try click(submit)
        try require(element(app, "fixture.guide.finished.code.strip"))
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
        try require(element(app, "Review notes.md"))
        XCTAssertTrue(apply.isEnabled)
        try click(app.buttons["Plain text"])
        try require(element(app, "Review notes.txt"))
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
        let hint = text(app, "Use ↑ ↓ to select.")
        try require(hint)
        try click(app.buttons["Space peek"])
        XCTAssertTrue(hint.waitForNonExistence(timeout: 5))
        try click(element(app, "setup.step.7"))
        // The layout change must preserve the fixture's explicit app preference.
        let followsSystem = ProcessInfo.processInfo.environment["COPYFROST_UI_SYSTEM"] == "1"
        try checkReview(app, "layout", "Space peek")
        try checkReview(app, "appearance", followsSystem ? "System" : "Light")
        try click(element(app, "setup.continue"))
        try require(element(app, "fixture.guide.finished.basic.peek"))
    }

    func testTourLight() throws { try exerciseTour("light") }
    func testTourDark() throws { try exerciseTour("dark") }

    private func exerciseTour(_ appearance: String) throws {
        let app = try launch("tour", appearance, capture: true)
        let initial = "fixture.guide.tour.0.match.side.auto"
        let applied = "fixture.guide.tour.1.markdown.side.auto"
        let manual = "fixture.guide.tour.1.markdown.side.manual"
        let apply = element(app, "updates.apply")
        let headings = ["Activity sets", "Favorite filters", "Favorite transforms",
                        "Save any record to a file", "Choose your view", "CopyFrost in Light and Dark"]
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
                try require(element(app, "Review notes.rtf"))
                try click(app.buttons["Markdown"])
                try require(element(app, "Review notes.md"))
                try require(element(app, initial))
                try click(element(app, "updates.slide.5"))
                try require(app.staticTexts[headings[4]])
                try click(element(app, "updates.back"))
                try require(element(app, "Review notes.rtf"))
                XCTAssertFalse(element(app, "Review notes.md").exists)
                try click(app.buttons["Markdown"])
                try require(element(app, "Review notes.md"))
                try click(apply)
                try require(element(app, applied))
                XCTAssertFalse(apply.isEnabled)
                try click(element(app, "updates.automatic"))
                try require(element(app, manual))
            case 4:
                try click(app.buttons["Quick strip"])
                try require(text(app, "Browse cards and press Space to peek."))
            case 5:
                try click(app.buttons["Dark"])
                try require(text(app, "Keep CopyFrost in Dark as macOS changes"))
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
