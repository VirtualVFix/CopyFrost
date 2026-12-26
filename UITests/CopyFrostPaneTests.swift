// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import XCTest

@MainActor
final class CopyFrostPaneTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingHost }

    private func withSettings(_ scene: String, _ appearance: String, _ flags: [String] = [],
                              check: (XCUIApplication, XCUIElement) throws -> Void) throws {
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
        @MainActor func finish() {
            guard !host.isTerminated, app.state != .notRunning else { return }
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
        // A failing XCTest assertion can abort the method without unwinding this helper.
        addTeardownBlock { @MainActor in finish() }
        defer { finish() }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        try check(app, window)
    }

    private func control(_ root: XCUIElement, _ id: String,
                         file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let item = root.descendants(matching: .any).matching(identifier: id).firstMatch
        XCTAssertTrue(item.exists || item.waitForExistence(timeout: 5), id, file: file, line: line)
        return item
    }

    // macOS can expose text as AXValue, and XCTest rejects long notes as identifiers.
    private func staticTexts(_ window: XCUIElement, _ text: String) -> XCUIElementQuery {
        window.staticTexts.matching(NSPredicate(
            format: "label == %@ OR value == %@ OR title == %@", text, text, text
        ))
    }

    private func absent(_ root: XCUIElement, _ ids: [String],
                        file: StaticString = #filePath, line: UInt = #line) {
        let unwanted = root.descendants(matching: .any).matching(NSPredicate(format: "identifier IN %@", ids as NSArray))
        XCTAssertTrue(unwanted.firstMatch.waitForNonExistence(timeout: 3), ids.joined(separator: ", "),
                      file: file, line: line)
    }

    private func reveal(_ item: XCUIElement, in window: XCUIElement) {
        let page = control(window, "settings.page")
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        repeat {
            let frame = page.frame
            if frame.contains(item.frame) && item.isHittable { return }
            page.scroll(byDeltaX: 0, deltaY: max(-180, min(180, frame.midY - item.frame.midY)))
        } while ContinuousClock.now < deadline
        XCTFail("Could not reach \(item.identifier)")
    }

    func testHeadingActionsAndBlockedContent() throws {
        func notice(_ window: XCUIElement, _ message: String) {
            let title = staticTexts(window, message).firstMatch
            // Only the masked notices have a description that can be grouped with the title.
            let format = message == "Logs unavailable"
                ? "label == %@ OR title == %@"
                : "label CONTAINS %@ OR title CONTAINS %@"
            let notice = window.descendants(matching: .any).matching(
                NSPredicate(format: format, message, message)
            ).firstMatch
            XCTAssertTrue(title.exists || notice.exists || title.waitForExistence(timeout: 5) || notice.exists, message)
        }

        func logs(_ window: XCUIElement, message: String?) {
            let sidebar = control(window, "settings.section.logs")
            XCTAssertTrue(sidebar.wait(for: \.isSelected, toEqual: true, timeout: 4))
            if let message {
                notice(window, message)
                absent(window, ["logs.search"])
            } else {
                XCTAssertTrue(control(window, "logs.search").isHittable)
            }
            let sidebarEdge = sidebar.frame.maxX
            let contentTop = window.frame.minY + 27
            let headings = staticTexts(window, "Logs").allElementsBoundByIndex.filter {
                let frame = $0.frame
                return !frame.isEmpty && frame.minX > sidebarEdge && frame.minY >= contentTop
            }
            XCTAssertEqual(headings.count, 1)
            guard let heading = headings.first?.frame else { return }
            let marks = staticTexts(window, "Debug").allElementsBoundByIndex.filter {
                $0.frame.minX > heading.maxX && abs($0.frame.midY - heading.midY) < 6
            }
            XCTAssertEqual(marks.count, 1)
        }

        func links(_ window: XCUIElement, filters: String, transforms: String, blocked: Bool) {
            for (id, label, value) in [
                ("general.filters.multiple", "History filters", filters),
                ("general.transforms.pinned", "Pinned transforms", transforms),
                ("general.activities", "Browse built-in activities", "Activity sets…")
            ] {
                let button = control(window, id)
                XCTAssertEqual(button.elementType, id == "general.activities" ? .link : .button, id)
                XCTAssertTrue(button.isEnabled, id)
                XCTAssertEqual(button.label, label, id)
                XCTAssertEqual(button.value as? String ?? "", blocked ? "" : value)
            }
        }

        try withSettings("settings-logs", "light", ["--fixture-small-settings"]) { _, window in
            logs(window, message: nil)
            control(window, "settings.section.general").click()
            links(window, filters: "Basic", transforms: "Basic", blocked: false)
            let about = control(window, "settings.about")
            XCTAssertEqual(about.label.isEmpty ? about.title : about.label, "About CopyFrost")
            XCTAssertNotEqual(window.identifier, "fixture.about")
            about.click()
            XCTAssertTrue(window.wait(for: \.identifier, toEqual: "fixture.about", timeout: 4))
            control(window, "settings.section.view").click()
            XCTAssertTrue(control(window, "settings.openHistory").isHittable)
            absent(window, ["settings.about"])
            control(window, "settings.section.filters").click()
            let preview = control(window, "activity.filters.preview")
            XCTAssertEqual(preview.label.isEmpty ? preview.title : preview.label, "Preview in History")
            preview.click()
            XCTAssertTrue(window.wait(for: \.identifier, toEqual: "fixture.history", timeout: 4))
        }

        for blocked in [false, true] {
            let flags = ["--fixture-pane-fallback"] + (blocked ? ["--fixture-mask"] : [])
            try withSettings("settings-general", "dark", flags) { _, window in
                links(window, filters: "Writing", transforms: "Documents", blocked: blocked)
                absent(window, ["settings.about"])
                // Scan all exposed strings without assuming a control's value is text.
                let attributes = try window.snapshot().dictionaryRepresentation
                func exposes(_ name: String, in value: Any) -> Bool {
                    if let text = value as? String { return text.contains(name) }
                    if let node = value as? NSDictionary { return exposes(name, in: node.allValues) }
                    if let children = value as? [Any] { return children.contains { exposes(name, in: $0) } }
                    return false
                }
                for name in ["Writing", "Documents"] {
                    XCTAssertEqual(exposes(name, in: attributes), !blocked, name)
                }
                for name in ["Code", "AI & prompts"] {
                    XCTAssertFalse(exposes(name, in: attributes), name)
                }
                control(window, "settings.section.logs").click()
                logs(window, message: blocked ? "Logs are hidden" : "Logs unavailable")
                for section in ["filters", "transforms"] {
                    control(window, "settings.section." + section).click()
                    let id = "activity." + section + ".preview"
                    if blocked {
                        notice(window, "Settings are hidden")
                        absent(window, [id])
                    } else {
                        let button = control(window, id)
                        XCTAssertEqual(button.label.isEmpty ? button.title : button.label, "Preview in History")
                        if section == "transforms" {
                            XCTAssertNotEqual(window.identifier, "fixture.history")
                            button.click()
                            XCTAssertTrue(window.wait(for: \.identifier, toEqual: "fixture.history", timeout: 4))
                        }
                    }
                }
            }
        }
    }

    func testInitialPanesAndSiblingDestinations() throws {
        try withSettings("settings-general", "light") { app, window in
            // Avoid XCTest's first polling delay on each already-settled pane.
            @MainActor func verifyPart(_ part: String, select: Bool = false) {
                let button = app.buttons.matching(identifier: "settings.part." + part).element
                @MainActor func ready() {
                    XCTAssertTrue(button.exists || button.waitForExistence(timeout: 5), part)
                    XCTAssertTrue(button.isHittable || button.wait(for: \.isHittable, toEqual: true, timeout: 5), part)
                }
                if select {
                    ready()
                    XCTAssertTrue(button.isEnabled, part)
                    button.click()
                }
                ready()
                XCTAssertTrue(button.isSelected || button.wait(for: \.isSelected, toEqual: true, timeout: 5), part)
                let section = part.prefix { $0 != "." }
                XCTAssertTrue(app.buttons["settings.section.\(section)"].isSelected, part)
            }

            @MainActor func check(_ part: String, _ visible: [String], _ hidden: [String]) {
                verifyPart(part)
                for id in visible { _ = control(window, id) }
                absent(window, hidden)
            }
            check("general.setup", ["general.setup", "general.exportFolder"],
                  ["general.animate", "general.recent", "general.reset"])
            control(window, "settings.section.capture").click()
            check("capture.limits", ["capture.limit", "capture.cleanup"],
                  ["capture.proxy.large", "capture.media", "capture.add-app"])
            control(window, "settings.section.security").click()
            check("security.recording", ["security.review-access"],
                  ["security.authenticate", "security.expiration.text"])
            control(window, "settings.section.keyboard").click()
            check("keyboard.keys", ["keyboard.showHistory", "keyboard.numbered", "keyboard.numberedPlain", "keyboard.reset"],
                  ["keyboard.paste"])

            let search = control(window, "settings.search")
            for (sibling, before, part, after, phrase, result) in [
                ("capture.limits", "capture.limit", "capture.proxies", "capture.proxy.large", "proxy copy", "capture.proxy"),
                ("capture.proxies", "capture.proxy.large", "capture.limits", "capture.limit", "maximum image", "capture.limits"),
                ("capture.excluded", "capture.add-app", "capture.limits", "capture.limit", "maximum image", "capture.limits"),
                ("capture.excluded", "capture.add-app", "capture.media", "capture.media", "capture media", "capture.mediaGate"),
                ("security.lock", "security.authenticate", "security.recording", "security.review-access", "screen recording", "security.recording"),
                ("view.rows", "view.history-action", "view.strip", "view.strip.rows", "row limit", "view.rows"),
                ("capture.proxies", "capture.proxy.large", "capture.limits", "capture.limit", "", ""),
                ("keyboard.panel", "keyboard.peek", "keyboard.keys", "keyboard.numbered", "", ""),
                ("permissions.app", "permissions.ignored", "permissions.macos", "permissions.review.recording", "", ""),
                ("permissions.protection", "App Sandbox", "permissions.macos", "permissions.review.clipboard", "", ""),
                ("view.rows", "view.history-action", "view.layout", "view.iconAppearance", "", ""),
                ("transforms.format", "transforms.terminal.auto", "transforms.pinned", "activity.transforms.set", "", "")
            ] {
                let section = String(sibling.prefix { $0 != "." })
                control(window, "settings.section." + section).click()
                verifyPart(sibling, select: true)
                let old: XCUIElement
                if before == "App Sandbox" {
                    old = staticTexts(window, before).element
                    XCTAssertTrue(old.exists || old.waitForExistence(timeout: 4), before)
                } else {
                    old = control(window, before)
                }
                absent(window, [after])
                app.typeKey("f", modifierFlags: .command)
                app.typeText(phrase.isEmpty ? "expiration" : phrase)
                let hit = control(window, "settings.result." + (phrase.isEmpty ? "security.expiration" : result))
                XCTAssertTrue(old.exists)
                if phrase.isEmpty {
                    // Choosing a pane interrupts the pending result, even in the current section.
                    verifyPart(part, select: true)
                } else {
                    hit.click()
                }
                XCTAssertTrue(hit.waitForNonExistence(timeout: 4))
                XCTAssertEqual(search.value as? String, "")
                verifyPart(part)
                XCTAssertTrue(control(window, after).isEnabled, after)
                XCTAssertTrue(old.waitForNonExistence(timeout: 4), before)
            }
        }

        var layoutIssues: [String] = []
        for appearance in ["light", "dark"] {
            try withSettings("settings-general", appearance) { app, window in
                XCTAssertEqual(window.frame.width, 908, accuracy: 3)
                XCTAssertEqual(window.frame.height, 644, accuracy: 3)

                // Tab-relative centers from the regular design. Switch frames include their captions.
                @MainActor func checkRows(_ part: String, _ rows: [(String, CGFloat, CGFloat)]) {
                    let section = part.prefix { $0 != "." }
                    control(window, "settings.section.\(section)").click()
                    app.selectSettingsPart(part)
                    let tab = control(window, "settings.part." + part).frame
                    let viewport = control(window, "settings.page").frame.intersection(window.frame)
                    var previous = tab
                    for (id, offset, tolerance) in rows {
                        let item = control(window, id)
                        let frame = item.frame
                        let context = "\(appearance) \(part) \(id)"
                        XCTAssertFalse(frame.isEmpty, context)
                        XCTAssertGreaterThan(frame.minY, previous.maxY, context)
                        let distance = frame.midY - tab.midY
                        if abs(distance - offset) > tolerance {
                            layoutIssues.append("\(context) is \(distance) pt below the tab, expected \(offset) ± \(tolerance)")
                        }
                        if !viewport.contains(frame) || !item.isHittable {
                            layoutIssues.append("\(context) must be fully visible and hittable without scrolling")
                        }
                        previous = frame
                    }
                }

                checkRows("capture.media", [
                    ("capture.media", 84, 18), ("capture.visualMedia", 186, 28),
                    ("capture.watch", 241, 28), ("capture.videos", 390, 30)
                ])
                checkRows("view.font", [
                    ("view.font", 74, 12), ("view.font.size", 114, 14), ("view.font.reset", 155, 18),
                    ("view.restore-size", 264, 24), ("view.open-history", 353, 24)
                ])
                checkRows("keyboard.panel", [
                    ("keyboard.paste", 66, 14), ("keyboard.actions", 218, 20), ("keyboard.reset", 478, 26)
                ])
                let page = control(window, "settings.page")
                let heading = page.descendants(matching: .any).matching(NSPredicate(
                    format: "label == 'In the panel' OR title == 'In the panel' OR value == 'In the panel'"
                )).firstMatch
                XCTAssertTrue(heading.exists)
                if heading.frame.isEmpty || !page.frame.contains(heading.frame) {
                    layoutIssues.append("\(appearance) In the panel must be fully visible with Restore default shortcuts…")
                }
            }
        }
        XCTAssertTrue(layoutIssues.isEmpty, layoutIssues.joined(separator: "\n"))
    }

    func testLayoutAndShortcutBindings() throws {
        for manual in [false, true] {
            var flags = ["--fixture-shift-peek", "-AppleLanguages", "(zz)"]
            if manual {
                flags += ["--fixture-small-settings", "--fixture-gallery", "--fixture-match", "manualCopy"]
            }
            try withSettings("settings-keyboard", manual ? "dark" : "light", flags) { app, window in
                let verb = manual ? "Copy" : "Paste"
                let action = verb.lowercased()
                let numbered = control(window, "keyboard.numbered")
                _ = control(window, "keyboard.showHistory")
                let plain = control(window, "keyboard.numberedPlain")
                for (button, suffix) in [(numbered, ""), (plain, " as text")] {
                    let title = "\(verb) items 1–9" + suffix
                    XCTAssertEqual(button.label, "Change shortcut for " + title)
                    XCTAssertTrue(staticTexts(window, title).firstMatch.exists, title)
                }
                func hint(_ action: String) -> String {
                    "The first nine slots keep their numbers when you scroll or filter. In Quick strip, bare 1–9 also \(action). Plain digits stay in the search field while typing."
                }
                // A heading can have a different AX role from a plain text note.
                for (id, expected) in [("keyboard.numbered.heading", "Numbered " + action),
                                       ("keyboard.numbered.note", hint(action))] {
                    let text = control(window, id)
                    XCTAssertFalse(text.frame.isEmpty, id)
                    XCTAssertTrue([text.label, text.title, text.value as? String ?? ""].contains(expected),
                                  "\(id) (\(text.elementType)) should read \(expected)")
                }
                // The two note variants share one identifier. Asking every slider, menu and
                // pop-up in the window for AXValue can stall the accessibility server.
                let notes = window.descendants(matching: .any).matching(identifier: "keyboard.numbered.note")
                XCTAssertEqual(notes.count, 1)
                let wrongAction = manual ? "paste" : "copy"
                let stale = "bare 1–9 also \(wrongAction)."
                let note = notes.firstMatch
                for field in [note.label, note.title, note.value as? String ?? ""] {
                    XCTAssertFalse(field.contains(stale))
                }
                let wrongHint = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@ OR title CONTAINS %@",
                                            stale, stale, stale)
                XCTAssertFalse(window.staticTexts.matching(wrongHint).firstMatch.exists)
                XCTAssertEqual(numbered.value as? String, "⌘1–9")
                reveal(numbered, in: window)
                numbered.click()
                control(app, "keyboard.editor.modifier.⌃").click()
                control(app, "keyboard.editor.modifier.⌘").click()
                let save = control(app, "keyboard.editor.save")
                XCTAssertTrue(save.isEnabled)
                save.click()
                XCTAssertTrue(save.waitForNonExistence(timeout: 4))
                XCTAssertEqual(numbered.value as? String, "⌃1–9")
                app.selectSettingsPart("keyboard.panel")

                @MainActor func checkPeek(_ note: String) {
                    let peek = control(window, "keyboard.peek")
                    reveal(peek, in: window)
                    XCTAssertEqual(peek.value as? String, "⇧Space")
                    let help = staticTexts(window, note).firstMatch
                    XCTAssertTrue(help.exists || help.waitForExistence(timeout: 4), note)
                    let obsolete = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@ OR title CONTAINS %@",
                                               "enable Space peek", "enable Space peek", "enable Space peek")
                    XCTAssertFalse(window.staticTexts.matching(obsolete).firstMatch.exists)
                }
                checkPeek("Use this shortcut in List only, Space peek or Quick strip.")
                control(window, "settings.section.view").click()
                app.assertSettingsPart("view.layout")
                let open = control(window, "settings.openHistory")
                XCTAssertTrue(open.isHittable)
                let cards = ["view.preview-pane", "view.space-peek", "view.list-only", "view.quick-strip"].map {
                    control(window, $0)
                }
                XCTAssertTrue(cards[0].isEnabled && cards[1].isEnabled)
                reveal(cards[0], in: window)
                cards[0].click()
                let click = control(window, "view.layout.paste")
                reveal(click, in: window)
                click.click()
                XCTAssertTrue(cards[1].wait(for: \.isEnabled, toEqual: false, timeout: 4))
                XCTAssertTrue(cards[0].isEnabled)
                reveal(cards[0], in: window)
                let frames = cards.map(\.frame)
                if manual {
                    for frame in frames {
                        XCTAssertGreaterThan(frame.width, 400)
                        XCTAssertEqual(frame.minX, frames[0].minX, accuracy: 1)
                    }
                    for (above, below) in zip(frames, frames.dropFirst()) {
                        XCTAssertGreaterThan(below.minY, above.maxY)
                    }
                } else {
                    XCTAssertEqual(frames[0].minY, frames[1].minY, accuracy: 1)
                    XCTAssertEqual(frames[1].minX - frames[0].maxX, 7, accuracy: 1)
                }
                control(window, "settings.section.keyboard").click()
                app.assertSettingsPart("keyboard.panel")
                checkPeek("Side preview shows the selected item. Switch to List only or Quick strip to peek.")
                control(window, "settings.section.view").click()
                app.assertSettingsPart("view.layout")
                absent(window, ["view.layout.rows"])
                reveal(cards[3], in: window)
                cards[3].click()
                _ = control(window, "view.layout.rows")
                control(window, "settings.section.keyboard").click()
                app.selectSettingsPart("keyboard.keys")
                XCTAssertEqual(numbered.value as? String, "⌃1–9")
            }
        }
    }
}
#endif
