// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import XCTest

@MainActor
final class CopyFrostRowTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingHost }

    private func withFixture(_ scene: String, _ arguments: [String] = [],
                             check: (XCUIApplication) -> Void) throws {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw Failure.unauthorized }
        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning || app.wait(for: .notRunning, timeout: 3),
              NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID).isEmpty else {
            throw Failure.alreadyRunning
        }
        app.launchEnvironment[Guest.variable] = Guest.name
        let manual = arguments.contains("--fixture-manual-delivery") || arguments.contains("manualCopy")
        app.launchArguments = Guest.fixtureArguments(scene, manual ? "dark" : "light") + arguments
        app.launchArguments += ["-AppleLanguages", "(zz)"]
        app.launch()
        let hosts = NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID)
        guard hosts.count == 1, let host = hosts.first else { throw Failure.missingHost }
        @MainActor func finish() {
            guard !host.isTerminated, app.state != .notRunning else { return }
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
        // A failing XCTest assertion can abort the method without unwinding this helper.
        addTeardownBlock { @MainActor in finish() }
        defer { finish() }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        check(app)
    }

    private func control(_ root: XCUIElement, _ id: String) -> XCUIElement {
        let item = root.descendants(matching: .any)[id]
        XCTAssertTrue(item.exists || item.waitForExistence(timeout: 6), id)
        return item
    }

    private func expectLabel(_ item: XCUIElement, _ title: String) {
        XCTAssertEqual(item.label.isEmpty ? item.title : item.label, title, item.identifier)
    }

    private func checked(_ item: XCUIElement) -> Bool {
        if item.isSelected { return true }
        if let number = item.value as? NSNumber { return number.boolValue }
        return ["On", "1", "Selected"].contains(item.value as? String ?? "")
    }

    private func reveal(_ item: XCUIElement, in root: XCUIElement) {
        if item.isHittable { return }
        let scroll = root.scrollViews.containing(.any, identifier: item.identifier).firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 3))
        for _ in 0..<12 {
            if item.isHittable { return }
            scroll.scroll(byDeltaX: 0, deltaY: max(-180, min(180, scroll.frame.midY - item.frame.midY)))
        }
        XCTAssertTrue(item.isHittable, item.identifier)
    }

    private func expectValue(_ picker: XCUIElement, _ expected: String) {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while (picker.value as? String) != expected && ContinuousClock.now < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        XCTAssertEqual(picker.value as? String, expected, picker.identifier)
    }

    func testClickPreferencesAndHistoryToolsFollowDelivery() throws {
        for manual in [false, true] {
            let flags = manual ? ["--fixture-match", "manualCopy"] : []
            let verb = manual ? "Copy" : "Paste"
            let click = verb + " on click"
            try withFixture("settings-view", ["--fixture-gallery"] + flags) { app in
                app.selectSettingsPart("view.layout")
                let layout = control(app, "view.layout.paste")
                reveal(layout, in: app)
                expectLabel(layout, click)
                layout.click()
                expectLabel(layout, click)
                app.selectSettingsPart("view.strip")
                let strip = control(app, "view.strip.paste")
                reveal(strip, in: app)
                expectLabel(strip, click)
                app.selectSettingsPart("view.rows")
                let history = control(app, "view.history-action")
                let menu = control(app, "view.menu-action")
                expectValue(history, click)
                expectValue(menu, verb + " button")
                let historyButton = control(app, "view.row-buttons.history.paste")
                let menuButton = control(app, "view.row-buttons.menu.paste")
                reveal(menuButton, in: app)
                expectLabel(historyButton, verb + " in History")
                expectLabel(menuButton, verb + " in Menu")
                menuButton.click()
                reveal(menu, in: app)
                expectValue(menu, "Select on click")
                expectValue(history, click)
                menu.click()
                let option = app.menuItems[click]
                XCTAssertTrue(option.waitForExistence(timeout: 3) && option.isEnabled)
                option.click()
                expectValue(menu, click)
                app.selectSettingsPart("view.strip")
                reveal(strip, in: app)
                strip.click()
                expectLabel(strip, click)
                app.selectSettingsPart("view.layout")
                expectLabel(control(app, "view.layout.paste"), click)
                app.selectSettingsPart("view.rows")
                // The strip switch leaves History and the menu on their own choices.
                expectValue(history, click)
                expectValue(control(app, "view.strip-action"), click)
                expectValue(menu, click)
                reveal(menuButton, in: app)
                menuButton.click()
                reveal(menu, in: app)
                expectValue(menu, click)
            }

            try withFixture("paste-slots", ["--fixture-gallery"] + flags) { app in
                // The host can reach foreground before seeding and the panel's first reload finish.
                // The floating History panel can have either the window or dialog AX role.
                let panel = app.descendants(matching: .any).matching(identifier: "history.window").element
                guard panel.exists || panel.waitForExistence(timeout: 30) else {
                    return XCTFail("paste-slots (\(verb)) did not present history.window")
                }
                XCTAssertTrue(panel.elementType == .window || panel.elementType == .dialog)
                let first = panel.descendants(matching: .any).matching(identifier: "history.row.1").element
                guard first.exists || first.waitForExistence(timeout: 15) else {
                    return XCTFail("paste-slots (\(verb)) did not expose history.row.1 in history.window")
                }
                XCTAssertTrue(first.isHittable || first.wait(for: \.isHittable, toEqual: true, timeout: 5),
                              "paste-slots (\(verb)) history.row.1 is not hittable")
                XCTAssertTrue(first.label.hasPrefix("Item 1,") && first.label.contains("alpine lake"))
                first.click()
                XCTAssertTrue(first.wait(for: \.isSelected, toEqual: true, timeout: 4))
                XCTAssertTrue(panel.exists, "Selecting slot 1 must not deliver it")
                let inline = control(app, "history.row.paste")
                expectLabel(inline, verb)
                XCTAssertTrue(inline.isEnabled)
                control(app, "history.viewOptions").click()
                let options = control(app, "history.viewOptions.controls")
                let tool = control(options, "view.row-buttons.history.paste")
                reveal(tool, in: options)
                expectLabel(tool, verb)
                tool.click()
                control(app, "history.viewOptions.done").click()
                XCTAssertTrue(options.waitForNonExistence(timeout: 4))
                XCTAssertTrue(first.isSelected)
                XCTAssertTrue(inline.waitForNonExistence(timeout: 4))

                control(app, "history.viewOptions").click()
                control(app, "view.quick-strip").click()
                // macOS drops a click that lands just as the fading popover closes.
                XCTAssertTrue(options.waitForNonExistence(timeout: 4))
                let hint = control(app, "strip.useSelection")
                @MainActor func checkHint() {
                    XCTAssertEqual(hint.elementType, .button)
                    XCTAssertEqual(hint.label, "\(verb) selected item")
                }
                @MainActor func setClickDelivery(_ enabled: Bool) {
                    control(app, "strip.layout").click()
                    let option = control(app, "strip.pasteOnClick")
                    expectLabel(option, click)
                    XCTAssertTrue(option.isHittable || option.wait(for: \.isHittable, toEqual: true, timeout: 4))
                    XCTAssertTrue(option.isEnabled)
                    XCTAssertEqual(checked(option), !enabled)
                    option.click()
                    XCTAssertTrue(option.waitForNonExistence(timeout: 4))
                    XCTAssertTrue(hint.waitForExistence(timeout: 4), "The explicit action stays with click delivery on")
                }

                checkHint()
                setClickDelivery(true)
                // The fixture changes the panel identifier on approved delivery.
                XCTAssertTrue(panel.exists)
                let second = control(app, "strip.row.2")
                second.click()
                XCTAssertTrue(control(app, "fixture.paste.2").exists)
                XCTAssertTrue(second.isSelected)

                setClickDelivery(false)
                checkHint()
                let selected = control(app, "strip.row.1")
                selected.click()
                XCTAssertTrue(selected.wait(for: \.isSelected, toEqual: true, timeout: 4))
                XCTAssertTrue(app.descendants(matching: .any)["fixture.paste.2"].exists)
                app.typeKey(.return, modifierFlags: [])
                XCTAssertTrue(control(app, "fixture.paste.1").exists)
            }
        }
    }

    /// The sample Mac has paste turned on but refuses the key press. A new install has it off.
    func testPasteWithoutPermissionReadsCopyAndPointsAtSettings() throws {
        for refused in [true, false] {
            let flags = refused ? ["--fixture-match", "manualCopy"] : []
            try withFixture("history", ["--fixture-gallery", "--fixture-design"] + flags) { app in
                control(app, "history.row.1").rightClick()
                XCTAssertTrue(app.menuItems["Copy"].waitForExistence(timeout: 4))
                XCTAssertFalse(app.menuItems["Paste"].exists)
                app.typeKey(.escape, modifierFlags: [])
                let hint = app.descendants(matching: .any)["history.pasteHint"].firstMatch
                XCTAssertEqual(hint.waitForExistence(timeout: 3), refused)
                if refused { XCTAssertEqual(hint.label, "Allow Accessibility to paste") }
            }
        }
        // The usual width has room for the icon only. A wide window spells it out.
        for wide in [false, true] {
            let flags = ["--fixture-gallery", "--fixture-design", "--fixture-match", "manualCopy",
                         "--fixture-state", wide ? "after" : "before"]
            try withFixture("resize", flags) { app in
                XCTAssertTrue(control(app, "history.pasteHint").waitForExistence(timeout: 4))
                XCTAssertEqual(app.staticTexts["history.pasteHint"].exists, wide)
            }
        }
    }

    func testStatusAndMissingProxyDeliveryButtons() throws {
        for manual in [false, true] {
            let flags = manual ? ["--fixture-manual-delivery"] : []
            let verb = manual ? "Copy" : "Paste"
            try withFixture("menu", flags) { app in
                let buttons = app.buttons.matching(identifier: "menu.row.paste")
                let mask = control(app, "menu.maskRecords")
                let more = app.descendants(matching: .any).matching(identifier: "menu.row.more").firstMatch
                for masked in [false, true] {
                    XCTAssertTrue(buttons.firstMatch.waitForExistence(timeout: 5))
                    XCTAssertEqual(buttons.count, 5)
                    for button in buttons.allElementsBoundByIndex {
                        expectLabel(button, verb)
                        XCTAssertEqual(button.isEnabled, !masked)
                    }
                    mask.click()
                    XCTAssertTrue(masked ? more.waitForNonExistence(timeout: 5) : more.waitForExistence(timeout: 5))
                }
                let restored = buttons.firstMatch
                XCTAssertTrue(restored.waitForExistence(timeout: 5) && restored.isEnabled && restored.isHittable)
                expectLabel(restored, verb)
                restored.click()
                XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
            }
        }

        try withFixture("proxies", ["--fixture-state", "after", "--fixture-manual-delivery"]) { app in
            let buttons = app.buttons.matching(identifier: "menu.proxy.paste")
            XCTAssertTrue(buttons.firstMatch.waitForExistence(timeout: 6))
            let items = buttons.allElementsBoundByIndex
            XCTAssertEqual(items.count, 4)
            XCTAssertEqual(items.filter(\.isEnabled).count, 1)
            for item in items { expectLabel(item, "Copy") }
        }
        try withFixture("proxy-history", ["--fixture-gallery", "--fixture-original", "deleted",
                                           "--fixture-manual-delivery"]) { app in
            control(app, "history.row.1").click()
            let deleted = app.descendants(matching: .any).matching(NSPredicate(
                format: "identifier BEGINSWITH 'history.row.' AND label CONTAINS 'Deleted'"
            )).firstMatch
            XCTAssertTrue(deleted.waitForExistence(timeout: 5))
            deleted.click()
            let locate = control(app, "preview.locate")
            let copy = control(app, "history.proxy.paste")
            expectLabel(copy, "Copy")
            XCTAssertFalse(copy.isEnabled)
            XCTAssertTrue(locate.isEnabled && locate.isHittable)
            locate.click()
            XCTAssertTrue(app.descendants(matching: .any)["fixture.locate"].waitForExistence(timeout: 4))
        }
    }

    func testOpenImageLosesTransformWhenOriginalDisappears() throws {
        try withFixture("proxy-history", ["--fixture-gallery", "--fixture-match", "filterProxies",
                                           "--fixture-expire-original"]) { app in
            let row = app.descendants(matching: .any).matching(NSPredicate(
                format: "identifier BEGINSWITH 'history.row.' AND label CONTAINS 'Evening sail.jpg'"
            )).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 6))
            XCTAssertTrue(row.wait(for: \.isSelected, toEqual: true, timeout: 6))
            let summary = app.loadedPreview("preview.media.summary")
            let dimensions = control(app, "preview.media.dimensions")
            XCTAssertTrue([dimensions.label, dimensions.title, dimensions.value as? String ?? ""].contains {
                $0.contains("960 × 540 px")
            })
            let transform = control(app, "preview.transform")
            XCTAssertTrue(transform.wait(for: \.isEnabled, toEqual: true, timeout: 5) && transform.isHittable)
            // The guest callback invalidates only this temporary original and never opens Finder.
            control(app, "preview.proxy").click()
            XCTAssertTrue(app.descendants(matching: .any)["fixture.folder"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Preview unavailable"].waitForExistence(timeout: 6))
            XCTAssertTrue(summary.waitForNonExistence(timeout: 4))
            XCTAssertTrue(transform.waitForNonExistence(timeout: 4))
            XCTAssertTrue(row.exists && row.isSelected)
        }
    }
}
#endif
