// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import XCTest

@MainActor
final class CopyFrostSettingsTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingHost }

    private func launch(_ scene: String, _ appearance: String, _ flags: [String] = []) throws -> XCUIApplication {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw Failure.unauthorized }
        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning || app.wait(for: .notRunning, timeout: 3),
              NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID).isEmpty else {
            throw Failure.alreadyRunning
        }
        app.launchEnvironment[Guest.variable] = Guest.name
        app.launchArguments = Guest.fixtureArguments(scene, appearance) + flags
        app.launch()
        let hosts = NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID)
        guard hosts.count == 1, let host = hosts.first else { throw Failure.missingHost }
        addTeardownBlock { @MainActor in
            guard !host.isTerminated, app.state != .notRunning else { return }
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 5))
        return app
    }

    private func control(_ root: XCUIElement, _ id: String,
                         file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let item = root.descendants(matching: .any)[id]
        XCTAssertTrue(item.exists || item.waitForExistence(timeout: 4), id, file: file, line: line)
        return item
    }

    private func waitUntil(_ message: String, file: StaticString = #filePath, line: UInt = #line,
                           _ ready: () -> Bool) {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        repeat {
            if ready() { return }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        } while ContinuousClock.now < deadline
        XCTFail(message, file: file, line: line)
    }

    private typealias Part = (slug: String, label: String, anchor: String)
    private typealias Section = (id: String, title: String, parts: [Part])

    // The protections page is read-only. Its anchor is the visible App Sandbox label.
    private let sections: [Section] = [
        ("general", "General", [
            ("setup", "Setup & files", "general.setup"),
            ("startup", "Startup & icons", "general.animate"),
            ("delivery", "Menu & paste", "general.recent"),
            ("reset", "Updates & reset", "general.reset")
        ]),
        ("view", "View", [
            ("layout", "Layout", "view.preview-pane"),
            ("rows", "Row actions", "view.history-action"),
            ("content", "Content", "view.density"),
            ("strip", "Quick strip", "view.strip.rows"),
            ("font", "Font & window", "view.font")
        ]),
        ("activities", "Activity sets", []),
        ("filters", "Filters", []),
        ("transforms", "Transforms", [
            ("pinned", "Pinned", "activity.transforms.set"),
            ("recipes", "Recipes & examples", "transforms.example"),
            ("format", "Terminal & color", "transforms.terminal.auto"),
            ("rules", "App rules", "transforms.rule.add"),
            ("builtins", "Built-ins", "transforms.enabled.builtin.terminalLayout")
        ]),
        ("capture", "Capture", [
            ("limits", "History & limits", "capture.cleanup"),
            ("media", "Images, video & audio", "capture.media"),
            ("proxies", "Proxies", "capture.proxy.large"),
            ("excluded", "Ignored apps", "capture.add-app")
        ]),
        ("cleanup", "Clean Up History", []),
        ("security", "Security", [
            ("recording", "Recording", "security.review-access"),
            ("lock", "Lock & secrets", "security.authenticate"),
            ("expiration", "Expiration", "security.expiration.text"),
            ("history", "Protected items", "security.maskStyle")
        ]),
        ("keyboard", "Keyboard", [
            ("keys", "Global & numbered", "keyboard.numbered"),
            ("panel", "History & editor", "keyboard.paste")
        ]),
        ("permissions", "Permissions", [
            ("macos", "macOS", "permissions.review.clipboard"),
            ("app", "CopyFrost", "permissions.autoPaste"),
            ("protection", "App protections", "App Sandbox")
        ]),
        ("telemetry", "Telemetry", []),
        ("logs", "Logs", [])
    ]

    func testTelemetryChartCardKeepsItsControlsAndSizes() throws {
        let app = try launch("settings-telemetry", "light",
                             ["--fixture-state", "after", "--debug-allow-screen-capture"])
        let window = app.windows.firstMatch
        let badge = control(window, "settings.debugBadge")
        XCTAssertLessThan(badge.frame.midY, window.frame.minY + 80, "The badge sits in the page heading")

        let copies = control(window, "telemetry.view.copies")
        let features = control(window, "telemetry.view.features")
        XCTAssertTrue(copies.isSelected)
        XCTAssertEqual(copies.frame.width, features.frame.width, accuracy: 1)
        // 222 pt with a 2 pt inset on each side.
        XCTAssertEqual(features.frame.maxX - copies.frame.minX, 218, accuracy: 2)
        let period = window.menuButtons["telemetry.period"]
        XCTAssertEqual(period.frame.midY, copies.frame.midY, accuracy: 4, "The period shares the card toolbar")

        let rows = window.scrollViews["telemetry.rows"]
        XCTAssertEqual(rows.frame.height, 198, accuracy: 1)
        let review = control(window, "telemetry.review")
        let clear = control(window, "telemetry.clear")
        for button in [review, clear] {
            XCTAssertEqual(button.frame.height, 26, accuracy: 1)
            XCTAssertGreaterThanOrEqual(button.frame.width, 117)
            XCTAssertTrue(button.isEnabled)
        }
        attachTelemetry(window, "telemetry-copies")

        // The clicked selector takes the arrows.
        copies.click()
        app.typeKey(.rightArrow, modifierFlags: [])
        waitUntil("Right Arrow should choose Features") { features.isSelected && !copies.isSelected }
        attachTelemetry(window, "telemetry-keyboard-focus")

        let filters = ["all", "used", "unused"].map { control(window, "telemetry.filter." + $0) }
        XCTAssertTrue(filters[0].isSelected)
        for filter in filters.dropFirst() {
            XCTAssertEqual(filter.frame.width, filters[0].frame.width, accuracy: 1)
        }
        XCTAssertEqual(filters[2].frame.maxX - filters[0].frame.minX, 296, accuracy: 2)
        XCTAssertEqual(rows.frame.height, 198, accuracy: 1, "Fifteen features scroll inside the list")
        attachTelemetry(window, "telemetry-features")
        filters[2].click()
        XCTAssertTrue(filters[2].isSelected)
        XCTAssertEqual(rows.frame.height, 44, accuracy: 1)

        clear.click()
        let confirm = window.sheets.buttons["Clear Data"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 4))
        confirm.click()
        waitUntil("Cleared totals leave nothing to clear") { !clear.isEnabled && !review.isEnabled }
        control(window, "telemetry.collect").click()
    }

    private func attachTelemetry(_ window: XCUIElement, _ name: String) {
        let shot = XCTAttachment(screenshot: window.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testGeneralStartsWithSetupAndKeepsStartupSeparate() throws {
        let app = try launch("settings-general", "light")
        let window = app.windows.firstMatch
        XCTAssertTrue(control(window, "settings.section.general").isSelected)
        XCTAssertTrue(control(window, "general.setup").isHittable)
        XCTAssertTrue(control(window, "settings.part.general.setup").isSelected)
        XCTAssertFalse(window.descendants(matching: .any)["general.animate"].exists)
        control(window, "settings.part.general.startup").click()
        XCTAssertTrue(control(window, "general.animate").isHittable)
        XCTAssertFalse(window.buttons["general.setup"].exists)
    }

    func testNormalSectionsLight() throws { try checkSections("light", compact: false) }
    func testNormalSectionsDark() throws { try checkSections("dark", compact: false) }
    func testCompactSectionsLight() throws { try checkSections("light", compact: true) }
    func testCompactSectionsDark() throws { try checkSections("dark", compact: true) }

    private func checkSections(_ appearance: String, compact: Bool) throws {
        // Only these four guest-only fixtures read pixels from subsection labels.
        let flags = ["--debug-allow-screen-capture"] + (compact ? ["--fixture-small-settings"] : [])
        let app = try launch("settings-general", appearance, flags)
        let window = app.windows.firstMatch
        if compact {
            checkMinimum(window)
            checkDestinations(in: app, compact: true, revisiting: false)
            let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1))
            let grip = corner.withOffset(CGVector(dx: -2, dy: -2))
            grip.click(forDuration: 0.2, thenDragTo: grip.withOffset(CGVector(dx: 40, dy: 20)))
        }
        let size = compact ? CGSize(width: 720, height: 508) : CGSize(width: 908, height: 644)
        waitUntil("Settings should settle at \(size) including the title bar") {
            let frame = window.frame
            return abs(frame.width - size.width) <= 3 && abs(frame.height - size.height) <= 3
        }
        checkDestinations(in: app, compact: compact, revisiting: compact)
    }

    private func checkDestinations(in app: XCUIApplication, compact: Bool, revisiting: Bool) {
        let window = app.windows.firstMatch
        let bounds = window.frame
        let search = control(window, "settings.search").frame
        var previous = search
        var visited = Set<String>()
        for section in sections {
            let sidebar = control(window, "settings.section." + section.id)
            XCTAssertTrue(sidebar.isHittable && bounds.contains(sidebar.frame), section.id)
            XCTAssertGreaterThanOrEqual(sidebar.frame.minY, previous.maxY)
            XCTAssertEqual(sidebar.label.isEmpty ? sidebar.title : sidebar.label, section.title)
            previous = sidebar.frame
            guard !section.parts.isEmpty else { continue }
            if revisiting || section.id != "general" { sidebar.click() }
            let prefix = "settings.part." + section.id + "."
            let buttons = section.parts.map { control(window, prefix + $0.slug) }
            XCTAssertTrue(sidebar.isSelected)
            XCTAssertEqual(window.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'settings.part.'")).count,
                           buttons.count, section.id)
            var bar = checkBar(buttons, section: section, app: app, sidebar: previous, compact: compact)
            XCTAssertLessThan(search.maxX, bar.minX)
            // After resizing, each section should reopen on its last visited pane.
            let order = revisiting ? Array(buttons.indices.reversed()) : Array(buttons.indices)
            for (step, index) in order.enumerated() {
                let part = section.parts[index]
                if step > 0 { buttons[index].click() }
                if section.id == "transforms", step > 0 {
                    // The explanation above the tabs belongs only to Pinned.
                    bar = buttons.map(\.frame).reduce(CGRect.null) { $0.union($1) }
                }
                checkContent(part, section: section, window: window, bar: bar)
                if section.id == "transforms", ["format", "rules", "builtins"].contains(part.slug) {
                    checkHeadingNewTransform(app, buttons: buttons, bar: bar, open: part.slug == "rules" && !revisiting)
                    XCTAssertTrue(buttons[index].isSelected, part.label)
                }
                XCTAssertEqual(buttons.filter { $0.isSelected }.map(\.identifier), [prefix + part.slug])
                if section.id == "transforms", part.slug == "pinned", !revisiting {
                    let pinned = buttons[index]
                    let recipes = window.buttons["settings.part.transforms.recipes"]
                    let explanation = "Pin built-in or custom actions to put them first in Transform."
                    let hints = window.staticTexts.matching(NSPredicate(
                        format: "label == %@ OR value == %@ OR title == %@", explanation, explanation, explanation
                    ))
                    let actions = window.buttons.matching(NSPredicate(
                        format: "identifier IN %@ OR label == %@ OR title == %@",
                        ["activity.transforms.add", "transforms.new"], "New transform…", "New transform…"
                    ))
                    @MainActor func creation(_ id: String) -> XCUIElement {
                        let button = control(window, id)
                        XCTAssertEqual(actions.count, 1)
                        XCTAssertTrue(button.isEnabled && button.isHittable, id)
                        XCTAssertEqual(button.label.isEmpty ? button.title : button.label, "New transform…")
                        return button
                    }
                    @MainActor func checkPinned() -> XCUIElement {
                        XCTAssertTrue(pinned.isSelected && !recipes.isSelected)
                        let add = creation("activity.transforms.add")
                        let tab = pinned.frame
                        let button = add.frame
                        XCTAssertLessThanOrEqual(button.maxY, tab.minY, "New transform… must fit above Pinned")
                        XCTAssertEqual(hints.count, 1)
                        let hint = hints.element.frame
                        XCTAssertLessThanOrEqual(hint.maxY, tab.minY, "The explanation must fit above Pinned")
                        XCTAssertTrue(!hint.isEmpty && !button.isEmpty && bounds.contains(hint.union(button)))
                        XCTAssertGreaterThan(hint.minX, sidebar.frame.maxX)
                        XCTAssertLessThan(hint.maxX, button.minX)
                        XCTAssertEqual(button.maxX, bar.maxX, accuracy: 6)
                        return add
                    }

                    checkPinned().click()
                    let editor = window.sheets.containing(.button, identifier: "transform.editor.cancel").element
                    XCTAssertTrue(editor.waitForExistence(timeout: 4))
                    XCTAssertFalse(control(editor, "transform.editor.save").isEnabled)
                    control(editor, "transform.editor.cancel").click()
                    XCTAssertTrue(editor.waitForNonExistence(timeout: 4))
                    XCTAssertTrue(pinned.isSelected && !recipes.isSelected)
                    recipes.click()
                    let newRecipe = creation("transforms.new")
                    XCTAssertTrue(recipes.isSelected && !pinned.isSelected)
                    XCTAssertGreaterThanOrEqual(newRecipe.frame.minY, recipes.frame.maxY)
                    XCTAssertEqual(hints.count, 0)
                    XCTAssertFalse(window.buttons.matching(NSPredicate(
                        format: "identifier BEGINSWITH 'transforms.delete.'"
                    )).firstMatch.exists, "Cancel must leave the empty recipe list unchanged")
                    pinned.click()
                    _ = checkPinned()
                }
                visited.insert(prefix + part.slug)
            }
            XCTAssertEqual(window.frame, bounds, section.id)
        }
        XCTAssertEqual(visited.count, 27)
    }

    private func checkHeadingNewTransform(_ app: XCUIApplication, buttons: [XCUIElement], bar: CGRect, open: Bool) {
        let window = app.windows.firstMatch
        let actions = window.buttons.matching(NSPredicate(
            format: "identifier IN %@ OR label == %@ OR title == %@",
            ["activity.transforms.add", "transforms.new"], "New transform…", "New transform…"
        ))
        let add = control(window, "transforms.new")
        XCTAssertEqual(actions.count, 1)
        XCTAssertTrue(add.isEnabled && add.isHittable)
        XCTAssertLessThanOrEqual(add.frame.maxY, buttons.map(\.frame.minY).min() ?? 0,
                                 "New transform… must sit above the tabs")
        XCTAssertEqual(add.frame.maxX, bar.maxX, accuracy: 6)
        XCTAssertFalse(staticText(window, "Pin built-in or custom actions to put them first in Transform.").exists)
        guard open else { return }
        add.click()
        let editor = window.sheets.containing(.button, identifier: "transform.editor.cancel").element
        XCTAssertTrue(editor.waitForExistence(timeout: 4))
        control(editor, "transform.editor.cancel").click()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 4))
    }

    /// The key cap opens the package's recorder, which records and clears there.
    func testGlobalShortcutKeyCapRecordsClearsAndRestores() throws {
        let app = try launch("settings-keyboard", "dark")
        let window = app.windows.firstMatch
        let cap = control(window, "keyboard.showHistory")
        func record(_ key: () -> Void, showing keys: String) {
            cap.click()
            _ = control(app, "keyboard.global.recorder")
            key()
            waitUntil("the key cap shows " + keys) { cap.value as? String == keys }
            control(app, "keyboard.global.done").click()
        }
        // The guest keeps preferences between runs, so a failure must not leave the shortcut cleared.
        addTeardownBlock { @MainActor in
            guard app.state != .notRunning, !(cap.exists && cap.value as? String == "⌥⌘V") else { return }
            let done = app.buttons["keyboard.global.done"]
            if done.exists { done.click() }
            self.restoreShortcuts(window)
        }
        record({ app.typeKey("k", modifierFlags: [.control, .option, .command]) }, showing: "⌃⌥⌘K")
        cap.click()
        _ = control(app, "keyboard.global.recorder")
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["A History shortcut already uses these keys."].waitForExistence(timeout: 4))
        control(app, "keyboard.global.recorder").click()
        app.typeKey("l", modifierFlags: [.control, .option, .command])
        XCTAssertTrue(app.staticTexts["Already used by “Lock now”."].waitForExistence(timeout: 4))
        control(app, "keyboard.global.done").click()
        waitUntil("the old shortcut stays") { cap.value as? String == "⌃⌥⌘K" }
        record({ app.typeKey(.delete, modifierFlags: []) }, showing: "None")
        restoreShortcuts(window)
        waitUntil("Restore brings the default back") { cap.value as? String == "⌥⌘V" }
    }

    private func restoreShortcuts(_ window: XCUIElement) {
        // The Touch Bar of the guest repeats the sheet's buttons.
        let confirm = window.sheets.buttons["Restore Defaults"]
        // A test can fail with the question already open.
        if !confirm.exists { control(window, "keyboard.reset").click() }
        XCTAssertTrue(confirm.waitForExistence(timeout: 4))
        confirm.click()
    }

    private func staticText(_ window: XCUIElement, _ text: String) -> XCUIElement {
        window.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@ OR title == %@",
                                                text, text, text)).firstMatch
    }

    func testCaptureLimitFieldsSaveRestoreAndExplain() throws {
        let app = try launch("settings-capture", "light")
        let window = app.windows.firstMatch
        let image = control(window, "capture.size.image")
        let text = control(window, "capture.size.text")
        let error = staticText(window, "Enter a whole number from 1 to 50 MB.")
        func replace(_ field: XCUIElement, with value: String) {
            // The test host has no Edit menu, so Command-A does nothing in these fields.
            field.doubleClick()
            field.typeText(value)
        }

        replace(image, with: "13")
        XCTAssertEqual(image.value as? String, "13")
        app.typeKey(.return, modifierFlags: [])
        waitUntil("Return keeps the new image limit") { image.value as? String == "13" }
        XCTAssertFalse(error.exists)
        replace(image, with: "51")
        XCTAssertTrue(error.waitForExistence(timeout: 4))
        app.typeKey(.escape, modifierFlags: [])
        waitUntil("Escape restores the saved image limit") { image.value as? String == "13" && !error.exists }

        replace(text, with: "7")
        control(window, "settings.part.capture.media").click()
        XCTAssertTrue(text.waitForNonExistence(timeout: 3))
        control(window, "settings.part.capture.limits").click()
        waitUntil("Leaving the field saved the text limit") {
            text.exists && text.value as? String == "7" && image.value as? String == "13"
        }
    }

    func testProtectedItemsAndActiveAppTitles() throws {
        let app = try launch("settings-general", "light")
        let window = app.windows.firstMatch
        control(window, "settings.part.general.delivery").click()
        let paste = control(window, "general.delivery.paste")
        let shown = [paste.label, paste.title, paste.value as? String ?? ""].joined(separator: " ")
        XCTAssertTrue(shown.contains("Paste into active app"), shown)
        control(window, "settings.section.security").click()
        let history = control(window, "settings.part.security.history")
        XCTAssertEqual(history.label.isEmpty ? history.title : history.label, "Protected items")
    }

    private func checkMinimum(_ window: XCUIElement) {
        XCTAssertEqual(window.frame.width, 680, accuracy: 3)
        XCTAssertEqual(window.frame.height, 488, accuracy: 3)
    }

    private func checkBar(_ buttons: [XCUIElement], section: Section, app: XCUIApplication,
                          sidebar: CGRect, compact: Bool) -> CGRect {
        let window = app.windows.firstMatch
        let bounds = window.frame
        let frames = buttons.map(\.frame)
        let bar = frames.reduce(CGRect.null) { $0.union($1) }
        XCTAssertTrue(bounds.contains(bar), section.id)
        XCTAssertGreaterThan(bar.minX, sidebar.maxX)
        XCTAssertEqual(bar.minX - bounds.minX, 194, accuracy: 12, section.id)
        XCTAssertEqual(bounds.maxX - bar.maxX, 21, accuracy: 10, section.id)
        XCTAssertLessThanOrEqual(bar.height, compact ? 44 : 28, section.id)
        let titles = window.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@ OR title == %@",
                                                              section.title, section.title, section.title))
        XCTAssertTrue(titles.allElementsBoundByIndex.contains {
            let frame = $0.frame
            return !frame.isEmpty && frame.minX > sidebar.maxX && frame.minY >= bounds.minY + 27 &&
                frame.maxY <= bar.minY && frame.maxX <= bounds.maxX
        }, "Expected \(section.title) above its subsection buttons")

        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        var tallest: CGFloat = 0
        for (index, button) in buttons.enumerated() {
            let label = section.parts[index].label
            let frame = frames[index]
            XCTAssertEqual(button.label.isEmpty ? button.title : button.label, label)
            XCTAssertTrue(button.isEnabled && button.isHittable, label)
            XCTAssertEqual(frame.width, bar.width / CGFloat(buttons.count), accuracy: 1, label)
            XCTAssertEqual(frame.height, bar.height, accuracy: 1, label)
            if index > 0 {
                XCTAssertLessThanOrEqual(frames[index - 1].maxX, frame.minX, label)
            }
            // Each segment reserves 5 pt on each side and 4 pt above and below the text.
            let available = frame.width - 10
            let text = (label as NSString).boundingRect(
                with: CGSize(width: available, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font])
            XCTAssertLessThanOrEqual(text.width, available + 1, label)
            XCTAssertGreaterThan(text.height, 0, label)
            tallest = max(tallest, text.height)
            // AX combines the text into its button. Check the drawn lines as well as the shared row height.
            let wraps = text.height > 20
            if wraps || label == "Recipes & examples" || label == "App rules" {
                checkLabelInk(button, in: app, wraps: wraps, label: label)
            }
        }
        XCTAssertEqual(bar.height, max(26, ceil(tallest) + 8), accuracy: 2, section.id)
        return bar
    }

    private func checkLabelInk(_ button: XCUIElement, in app: XCUIApplication, wraps: Bool, label: String) {
        let frame = button.frame
        guard Guest.isEnabled, app.state == .runningForeground, button.isHittable, !frame.isEmpty,
              app.windows.firstMatch.frame.contains(frame), CGDisplayBounds(CGMainDisplayID()).contains(frame),
              let pixels = NSBitmapImageRep(data: button.screenshot().pngRepresentation) else {
            return XCTFail("Could not measure the fixture segment for \(label)")
        }
        let width = pixels.pixelsWide
        let height = pixels.pixelsHigh
        let scale = CGFloat(height) / frame.height
        let inset = Int(ceil(3 * scale))
        guard inset > 0, width > 2 * inset, height > 2 * inset,
              let background = pixels.colorAt(x: width / 2, y: inset - 1)?.usingColorSpace(.sRGB) else {
            return XCTFail("Missing segment background for \(label)")
        }
        var first = height
        var last = -1
        for y in inset ..< height - inset {
            for x in inset ..< width - inset {
                guard let color = pixels.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      abs(color.greenComponent - background.greenComponent) > 0.18 else { continue }
                first = min(first, y)
                last = y
                break
            }
        }
        let span = CGFloat(last - first + 1) / scale
        XCTAssertGreaterThanOrEqual(span, wraps ? 19 : 7, label)
        XCTAssertLessThanOrEqual(span, wraps ? 30 : 16, label)
    }

    private func checkContent(_ part: Part, section: Section, window: XCUIElement, bar: CGRect) {
        let readOnly = part.slug == "protection"
        let item = readOnly ? window.staticTexts[part.anchor] : control(window, part.anchor)
        waitUntil("Expected \(part.anchor) in the selected pane without scrolling") {
            guard item.exists else { return false }
            let frame = item.frame
            return !frame.isEmpty && frame.minX >= bar.minX - 10 && frame.minY >= bar.maxY &&
                window.frame.contains(frame) && (readOnly || (item.isEnabled && item.isHittable))
        }
        if part.slug == "strip" {
            let label = window.staticTexts["Row limit"]
            XCTAssertTrue(label.waitForExistence(timeout: 3))
            XCTAssertEqual(item.elementType, .menuButton)
            XCTAssertTrue(window.frame.contains(label.frame) && !label.frame.isEmpty)
            XCTAssertLessThan(label.frame.maxX, item.frame.minX)
            XCTAssertEqual(label.frame.midY, item.frame.midY, accuracy: 3)
        }
        let siblings = section.parts.filter { $0.slug != part.slug }
        for sibling in siblings {
            if sibling.slug == "protection" { XCTAssertFalse(window.staticTexts[sibling.anchor].exists) }
            if sibling.slug == "strip" { XCTAssertFalse(window.staticTexts["Row limit"].exists) }
        }
        let hidden = NSPredicate(format: "identifier IN %@", siblings.map(\.anchor) as NSArray)
        XCTAssertFalse(window.descendants(matching: .any).matching(hidden).firstMatch.exists,
                       "Another \(section.title) pane is still exposed alongside \(part.label)")
    }

    /// A clicked tab holds the keyboard. A section clicked next has to take it over, or the search field gets it.
    func testArrowKeysFollowASectionClickedAfterATab() throws {
        let app = try launch("settings-general", "light")
        let window = app.windows.firstMatch
        for (section, tab, next) in [("view", "view.content", "activities"), ("capture", "capture.media", "cleanup")] {
            control(window, "settings.section." + section).click()
            control(window, "settings.part." + tab).click()
            control(window, "settings.section.permissions").click()
            control(window, "settings.section." + section).click()
            waitUntil("\(section) opens") { window.buttons["settings.part." + tab].isSelected }
            app.typeKey(.downArrow, modifierFlags: [])
            waitUntil("Down moves on from \(section)") { window.buttons["settings.section." + next].isSelected }
        }
    }

    func testMinimumKeyboardNavigationRemembersEachSection() throws {
        let app = try launch("settings-general", "dark", ["--fixture-small-settings"])
        let window = app.windows.firstMatch
        checkMinimum(window)
        control(window, "settings.section.general").click()
        app.typeKey(.downArrow, modifierFlags: [])
        XCTAssertTrue(control(window, "settings.part.view.layout").isSelected)
        let rows = control(window, "settings.part.view.rows")
        let content = window.buttons["settings.part.view.content"]
        let density = window.descendants(matching: .any)["view.density"]
        rows.click()
        XCTAssertTrue(control(window, "view.menu-action").isHittable)
        XCTAssertTrue(rows.isSelected)
        XCTAssertFalse(content.isSelected)
        XCTAssertFalse(density.exists)
        app.typeKey(.rightArrow, modifierFlags: [])
        waitUntil("Right Arrow should select Content from Row actions") {
            content.isSelected && !rows.isSelected
        }
        XCTAssertFalse(window.descendants(matching: .any)["view.menu-action"].exists)
        checkDestination(window, "view.content", "view.density")
        XCTAssertTrue(control(window, "view.density").isHittable)
        XCTAssertTrue(window.buttons["settings.part.view.content"].isSelected)
        app.typeKey(.leftArrow, modifierFlags: [])
        waitUntil("Left Arrow should return to Row actions from Content") {
            rows.isSelected && !content.isSelected
        }
        XCTAssertFalse(density.exists)
        XCTAssertTrue(control(window, "view.history-action").isHittable)
        XCTAssertTrue(rows.isSelected)

        control(window, "settings.section.capture").click()
        control(window, "settings.part.capture.proxies").click()
        XCTAssertTrue(control(window, "capture.proxy.large").isHittable)
        control(window, "settings.section.view").click()
        XCTAssertTrue(control(window, "view.history-action").isHittable && rows.isSelected)
        control(window, "settings.section.capture").click()
        XCTAssertTrue(control(window, "capture.proxy.large").isHittable)
        XCTAssertTrue(window.buttons["settings.part.capture.proxies"].isSelected)

        control(window, "settings.section.permissions").click()
        control(window, "settings.part.permissions.app").click()
        let folders = control(window, "permissions.folders")
        XCTAssertTrue(folders.isHittable)
        folders.click()
        checkDestination(window, "capture.media", "capture.watch")
        XCTAssertFalse(window.descendants(matching: .any)["capture.proxy.large"].exists)
        XCTAssertFalse(window.buttons["settings.part.capture.proxies"].isSelected)
        control(window, "settings.section.view").click()
        checkDestination(window, "view.rows", "view.history-action")
        for id in ["activities", "filters", "transforms", "capture", "cleanup", "security", "keyboard"] {
            app.typeKey(.downArrow, modifierFlags: [])
            waitUntil("Down selects \(id)") { window.buttons["settings.section." + id].isSelected }
        }
        for id in ["security", "cleanup", "capture", "transforms", "filters", "activities", "view"] {
            app.typeKey(.upArrow, modifierFlags: [])
            waitUntil("Up selects \(id)") { window.buttons["settings.section." + id].isSelected }
        }
        checkDestination(window, "view.rows", "view.history-action")
    }

    func testSinglePagesDoNotInheritSubsections() throws {
        let app = try launch("settings-logs", "light")
        let window = app.windows.firstMatch
        XCTAssertTrue(control(window, "logs.search").isHittable)
        // The sidebar must move among visible matches even if another section is open.
        control(window, "settings.section.general").click()
        let field = control(window, "settings.search")
        app.typeKey("f", modifierFlags: .command)
        app.typeText("library")
        let filters = control(window, "settings.section.filters")
        let transforms = control(window, "settings.section.transforms")
        waitUntil("Library starts on Filters") {
            field.value as? String == "library" && filters.isSelected && transforms.isHittable
        }
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey(.downArrow, modifierFlags: [])
        waitUntil("Down from the Filters button should keep the query and select Transforms") {
            field.value as? String == "library" && transforms.isSelected && !filters.isSelected
        }
        XCTAssertFalse(window.buttons["settings.section.view"].exists)
        XCTAssertTrue(window.buttons["settings.part.general.setup"].isSelected)
        app.typeKey(.space, modifierFlags: [])
        waitUntil("Space should activate the focused sidebar button") {
            field.value as? String == "" && window.buttons["settings.part.transforms.pinned"].isSelected
        }
        control(window, "settings.section.general").click()
        control(window, "settings.section.transforms").click()
        XCTAssertTrue(control(window, "settings.part.transforms.pinned").isSelected)
        let parts = window.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'settings.part.'"))
        for (section, anchor) in [("activities", "activity.current.filters"), ("filters", "filters.multiple"),
                                  ("telemetry", "telemetry.collect"), ("logs", "logs.search")] {
            let button = control(window, "settings.section." + section)
            button.click()
            let content = control(window, anchor)
            XCTAssertTrue(button.isSelected && window.frame.contains(content.frame), section)
            XCTAssertFalse(parts.firstMatch.exists, section)
            XCTAssertFalse(window.descendants(matching: .any)["activity.transforms.set"].exists)
        }

        // A row preview should open that filter, even if a different filter was last used.
        control(window, "settings.section.filters").click()
        let filterSearch = control(window, "activity.filters.search")
        filterSearch.click()
        filterSearch.typeText("Proxies")
        let proxies = control(window, "activity.filters.example.proxies")
        XCTAssertTrue(proxies.isEnabled && proxies.isHittable)
        proxies.click()
        let chosen = control(app, "history.filter.proxies")
        waitUntil("Preview the selected filter in History") { chosen.isSelected }
        XCTAssertFalse(control(app, "history.filter.all").isSelected)
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'history.row.'"))
        let brief = rows.matching(NSPredicate(format: "label CONTAINS %@", "Studio brief.pdf")).firstMatch
        XCTAssertTrue(brief.waitForExistence(timeout: 8))
        XCTAssertFalse(rows.matching(NSPredicate(format: "label CONTAINS %@", "rate-limiter retry storm")).firstMatch.exists)
    }

    @discardableResult
    private func checkDestination(_ window: XCUIElement, _ destination: String, _ anchor: String) -> XCUIElement {
        let section = String(destination.prefix { $0 != "." })
        let target = control(window, anchor)
        let page = control(window, "settings.page")
        waitUntil("Expected \(anchor) fully visible in \(destination) without manual scrolling") {
            let frame = target.frame
            return window.buttons["settings.section." + section].isSelected &&
                window.buttons["settings.part." + destination].isSelected &&
                target.isEnabled && target.isHittable && !frame.isEmpty &&
                page.frame.contains(frame) && window.frame.contains(frame)
        }
        return target
    }

    func testMinimumSearchSelectsSectionAndPaneWithoutScrolling() throws {
        let app = try launch("settings-general", "light", ["--fixture-small-settings"])
        let window = app.windows.firstMatch
        checkMinimum(window)
        let field = control(window, "settings.search")
        // The Row actions link must override the previously visited Quick strip pane.
        control(window, "settings.section.view").click()
        control(window, "settings.part.view.strip").click()
        checkDestination(window, "view.strip", "view.strip.rows")
        control(window, "settings.section.general").click()
        let setup = control(window, "general.setup")
        let setupFrame = setup.frame
        func checkSetup() {
            XCTAssertTrue(window.buttons["settings.part.general.setup"].isSelected)
            XCTAssertTrue(setup.isHittable && window.frame.contains(setup.frame))
            XCTAssertEqual(setup.frame, setupFrame)
            XCTAssertFalse(window.buttons["general.rowActions"].exists)
            XCTAssertFalse(window.descendants(matching: .any)["view.history-action"].exists)
        }
        checkSetup()
        for (phrase, section) in [("assistant", "general"), ("privacy", "security"),
                                  ("writing", "activities"), ("last hour", "filters"),
                                  ("remove terminal colors", "transforms")] {
            app.typeKey("f", modifierFlags: .command)
            app.typeText(phrase)
            let button = control(window, "settings.section." + section)
            waitUntil(phrase) { field.value as? String == phrase && button.isHittable }
            XCTAssertFalse(window.buttons["settings.section.keyboard"].exists, phrase)
            app.typeKey(.escape, modifierFlags: [])
            waitUntil("Clear library search") { field.value as? String == "" }
            checkSetup()
        }
        // A section-only query can be navigated from the search field without a mouse.
        app.typeKey("f", modifierFlags: .command)
        app.typeText("library")
        let filters = control(window, "settings.section.filters")
        let transforms = control(window, "settings.section.transforms")
        waitUntil("Library offers both sections") {
            field.value as? String == "library" && filters.isSelected && transforms.isHittable
        }
        XCTAssertFalse(window.descendants(matching: .any)["settings.search.empty"].exists)
        app.typeKey(.downArrow, modifierFlags: [])
        waitUntil("Down selects Transforms in search") {
            transforms.isSelected && !filters.isSelected
        }
        app.typeKey(.return, modifierFlags: [])
        waitUntil("Return opens Transforms and clears search") {
            field.value as? String == "" && window.buttons["settings.part.transforms.pinned"].isSelected
        }
        control(window, "settings.section.general").click()
        checkSetup()

        app.typeKey("f", modifierFlags: .command)
        app.typeText("paste on click")
        let first = control(window, "settings.result.view.stripPaste")
        let second = control(window, "settings.result.view.actions")
        XCTAssertTrue(first.isSelected && second.isHittable)
        checkSetup()
        app.typeKey(.downArrow, modifierFlags: [])
        waitUntil("Down selects the row actions") { second.isSelected && !first.isSelected }
        checkSetup()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(second.waitForNonExistence(timeout: 3))
        app.typeKey("f", modifierFlags: .command)
        app.typeText("active app")
        let delivery = control(window, "settings.result.general.delivery")
        XCTAssertTrue(delivery.isSelected && delivery.isHittable)
        checkSetup()
        app.typeKey(.return, modifierFlags: [])
        let rowActions = checkDestination(window, "general.delivery", "general.rowActions")
        XCTAssertTrue(setup.waitForNonExistence(timeout: 3))
        XCTAssertEqual(field.value as? String, "")
        XCTAssertTrue(delivery.waitForNonExistence(timeout: 3))
        for (delivery, phrase, title) in [("copy", "numbered paste", "Numbered copy"),
                                          ("paste", "numbered copy", "Numbered paste")] {
            control(window, "general.delivery." + delivery).click()
            app.typeKey("f", modifierFlags: .command)
            app.typeText(phrase)
            let hit = control(window, "settings.result.keyboard.numbered")
            waitUntil(phrase) {
                hit.isSelected && hit.isHittable && hit.label == title + ", Keyboard · " + title
            }
            app.typeKey(.return, modifierFlags: [])
            checkDestination(window, "keyboard.keys", "keyboard.numbered")
            XCTAssertTrue(window.staticTexts[title].exists)
            app.typeKey("f", modifierFlags: .command)
            app.typeText("active app")
            control(window, "settings.result.general.delivery").click()
            checkDestination(window, "general.delivery", "general.rowActions")
        }
        rowActions.click()
        var visible = checkDestination(window, "view.rows", "view.history-action")
        XCTAssertFalse(window.descendants(matching: .any)["view.strip.rows"].exists)

        var current = "view.rows"
        for (phrase, result, destination, anchor) in [
            ("row buttons", "view.buttons", "view.rows", "view.row-buttons.history.transform"),
            ("row limit", "view.rows", "view.strip", "view.strip.rows"),
            ("open history in", "view.layout", "view.layout", "view.preview-pane"),
            ("font and size", "view.font", "view.font", "view.font"),
            ("proxy copy", "capture.proxy", "capture.proxies", "capture.proxy.large"),
            ("capture media", "capture.mediaGate", "capture.media", "capture.media"),
            ("icon appearance", "view.icon", "view.layout", "view.iconAppearance"),
            ("rules by source app", "transforms.rules", "transforms.rules", "transforms.rule.add"),
            ("terminal copies", "transforms.terminal", "transforms.format", "transforms.terminal.auto"),
            ("show what", "general.updates", "general.setup", "general.showUpdates"),
            ("menu bar symbol", "general.symbol", "general.startup", "general.symbol.fox")
        ] {
            app.typeKey("f", modifierFlags: .command)
            app.typeText(phrase)
            let hit = control(window, "settings.result." + result)
            waitUntil(phrase) { hit.isSelected && hit.isHittable && field.value as? String == phrase }
            if result == "general.updates" {
                XCTAssertEqual(hit.label, "Show What’s New after updates, General · Get started")
            }
            XCTAssertTrue(window.buttons["settings.part." + current].isSelected, phrase)
            XCTAssertTrue(visible.isHittable && window.frame.contains(visible.frame), phrase)
            hit.click()
            let target = checkDestination(window, destination, anchor)
            XCTAssertTrue(hit.waitForNonExistence(timeout: 3), phrase)
            XCTAssertEqual(field.value as? String, "", phrase)
            if current != destination { XCTAssertFalse(visible.exists, phrase) }
            current = destination
            visible = target
        }
        app.typeKey("f", modifierFlags: .command)
        app.typeText("expiration")
        let expiration = control(window, "settings.result.security.expiration")
        XCTAssertTrue(expiration.isSelected && expiration.isHittable)
        XCTAssertTrue(visible.isHittable && window.buttons["settings.part.general.startup"].isSelected)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(expiration.waitForNonExistence(timeout: 3))
        checkDestination(window, "general.startup", "general.symbol.fox")
        XCTAssertEqual(field.value as? String, "")

        let page = control(window, "settings.page")
        for (query, title, path, part, value) in [
            ("save to file", "Save to File…", "Keyboard · File", "keyboard.keys", "⇧⌘S"),
            ("protected exports", "Protected exports", "Security · File export", "security.history", "Always confirm"),
            ("what", "What’s New", "General · Get started", "general.setup", "View slides…")
        ] {
            app.typeKey("f", modifierFlags: .command)
            app.typeText(query)
            if part == "keyboard.keys" {
                XCTAssertTrue(control(window, "settings.result.general.save").isHittable)
            }
            let result = window.buttons.matching(NSPredicate(
                format: "identifier BEGINSWITH 'settings.result.' AND label == %@", title + ", " + path
            )).element
            waitUntil("Expected search result for \(title) in \(path)") {
                field.value as? String == query && result.exists && result.isHittable
            }
            result.click()
            XCTAssertTrue(result.waitForNonExistence(timeout: 3), title)
            XCTAssertEqual(field.value as? String, "")
            app.assertSettingsPart(part)
            let label = window.staticTexts[title]
            let detail = part == "general.setup" ? control(window, "general.updates") : window.staticTexts[value]
            waitUntil("Search should reveal \(title) and \(value) together") {
                [label, detail].allSatisfy {
                    $0.exists && !$0.frame.isEmpty && page.frame.contains($0.frame) && window.frame.contains($0.frame)
                }
            }
        }
        let slides = checkDestination(window, "general.setup", "general.updates")
        XCTAssertEqual(slides.label.isEmpty ? slides.title : slides.label, "View slides…")
        XCTAssertFalse(app.windows["fixture.updates"].exists)
        slides.click()
        XCTAssertTrue(app.windows["fixture.updates"].waitForExistence(timeout: 4))
    }

    func testHistoryLimitOnlyPersistsAfterApply() throws {
        let app = try launch("settings-capture", "light")
        let window = app.windows.firstMatch
        let limit = control(window, "capture.limit")
        let apply = control(window, "capture.apply-limit")
        XCTAssertEqual(limit.value as? String, "25")
        XCTAssertFalse(apply.isEnabled)
        limit.doubleClick()
        limit.typeText("29")
        waitUntil("A valid draft should enable Apply") { apply.isEnabled }
        let media = control(window, "settings.part.capture.media")
        let limits = control(window, "settings.part.capture.limits")
        media.click()
        XCTAssertTrue(control(window, "capture.visualMedia").isHittable)
        XCTAssertFalse(limit.exists)
        limits.click()
        XCTAssertTrue(window.staticTexts["Current limit · 25"].waitForExistence(timeout: 4))
        limit.doubleClick()
        limit.typeText("37")
        waitUntil("Editing a limit should leave the saved value unchanged") {
            apply.isEnabled && window.staticTexts["Current limit · 25"].exists
        }
        apply.click()
        waitUntil("Apply should commit the synthetic limit") {
            !apply.isEnabled && window.staticTexts["Current limit · 37"].exists
        }
        media.click()
        XCTAssertFalse(limit.exists)
        limits.click()
        waitUntil("Reopening History & limits should show the committed value") {
            limit.exists && limit.value as? String == "37" && !apply.isEnabled
        }
    }

    func testLockedSettingsKeepLibraryHidden() throws {
        try checkBlockedSettings("light", "--fixture-locked")
    }

    func testMaskedSettingsKeepLibraryHidden() throws {
        try checkBlockedSettings("dark", "--fixture-mask")
    }

    private func checkBlockedSettings(_ appearance: String, _ flag: String) throws {
        let app = try launch("settings-capture", appearance, [flag])
        let window = app.windows.firstMatch
        XCTAssertTrue(control(window, "settings.section.capture").isSelected)
        XCTAssertFalse(window.descendants(matching: .any)["capture.enabled"].exists)
        XCTAssertFalse(control(window, "capture.cleanup").isEnabled)
        let privateControls = NSPredicate(format: """
            identifier BEGINSWITH 'activity.' OR identifier BEGINSWITH 'transforms.' OR
            identifier BEGINSWITH 'logs.' OR identifier == 'filters.multiple'
            """)
        for section in ["activities", "filters", "transforms", "logs"] {
            control(window, "settings.section." + section).click()
            let message = section == "logs" ? "Logs are hidden" : "Settings are hidden"
            let notice = NSPredicate(format: "label CONTAINS %@ OR title CONTAINS %@", message, message)
            waitUntil("Expected blocked \(section) content") {
                window.staticTexts[message].exists ||
                    window.descendants(matching: .any).matching(notice).firstMatch.exists
            }
            XCTAssertTrue(window.buttons["settings.section." + section].isSelected)
            XCTAssertFalse(window.descendants(matching: .any).matching(privateControls).firstMatch.exists, section)
            if section == "transforms" {
                let hint = "Pin built-in or custom actions to put them first in Transform."
                let header = NSPredicate(format: "label == %@ OR value == %@ OR title == %@ OR label == %@ OR title == %@",
                                         hint, hint, hint, "New transform…", "New transform…")
                XCTAssertFalse(window.descendants(matching: .any).matching(header).firstMatch.exists)
            }
        }
    }
}
#endif
