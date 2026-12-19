// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

@MainActor
final class HistoryPanelSmokeTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingControl, timedOut }

    private func launch(_ scene: String, _ appearance: String, arguments: [String] = []) throws -> XCUIApplication {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw Failure.unauthorized }
        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning || app.wait(for: .notRunning, timeout: 3) else { throw Failure.alreadyRunning }
        app.launchEnvironment[Guest.variable] = Guest.name
        app.launchArguments = ["--fixture-scene", scene, "--fixture-appearance", appearance] + arguments
        app.launch()
        addTeardownBlock { @MainActor in
            if app.state != .notRunning {
                app.terminate()
                XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
            }
        }
        return app
    }

    private func finish(_ app: XCUIApplication) {
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }

    private func row(_ app: XCUIApplication, _ preview: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", preview)).firstMatch
    }

    private func slot(_ app: XCUIApplication, _ number: Int, _ preview: String,
                      pinned: Bool = false) -> XCUIElement {
        let prefix = "Item \(number)," + (pinned ? " Pinned," : "")
        let condition = pinned ? "label BEGINSWITH %@ AND label CONTAINS %@"
            : "label BEGINSWITH %@ AND label CONTAINS %@ AND NOT (label CONTAINS 'Pinned,')"
        let predicate = NSPredicate(format: condition, prefix, preview)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    private func waitUntil(_ message: String, file: StaticString = #filePath, line: UInt = #line,
                           _ ready: () -> Bool) throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        repeat {
            if ready() { return }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        } while ContinuousClock.now < deadline
        XCTFail(message, file: file, line: line)
        throw Failure.timedOut
    }

    private func toggle(_ app: XCUIApplication, _ title: String) throws -> XCUIElement {
        let names = ["Preview pane": "view.preview-pane", "Space peek": "view.space-peek"]
        if let identifier = names[title] {
            let item = app.descendants(matching: .any)[identifier]
            guard item.waitForExistence(timeout: 5) else {
                recordControls(app, context: "missing " + identifier)
                throw Failure.missingControl
            }
            return item
        }
        let checks = app.checkBoxes[title]
        let switches = app.switches[title]
        try waitUntil("Missing toggle \(title)") { checks.exists || switches.exists }
        return checks.exists ? checks : switches
    }

    private func recordControls(_ app: XCUIApplication, context: String) {
        // Only identifiers and geometry from the synthetic host. Never dump a live accessibility tree.
        let controls = app.descendants(matching: .any).allElementsBoundByIndex.filter {
            $0.identifier.hasPrefix("view.") || $0.identifier.hasPrefix("history.") ||
            $0.identifier.hasPrefix("strip.") || $0.elementType == .window || $0.elementType == .dialog
        }
        print("Fixture state", context, app.state.rawValue, "windows", app.windows.count)
        for e in controls.prefix(10) { print("Fixture control", e.elementType.rawValue, e.identifier, e.frame) }
    }

    private func isOn(_ control: XCUIElement) throws -> Bool {
        guard control.exists else { throw Failure.missingControl }
        if let n = control.value as? NSNumber { return n.boolValue }
        if let text = control.value as? String, ["0", "1"].contains(text) { return text == "1" }
        throw Failure.missingControl
    }

    func testKeyboardSearchAndEscape() throws {
        let app = try launch("keyboard", "light")
        defer { finish(app) }
        let search = app.descendants(matching: .any)["history.search"]
        let lake = slot(app, 1, "alpine lake")
        let grove = slot(app, 4, "cedar grove")
        let pinned = slot(app, 4, "cedar grove", pinned: true)
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        XCTAssertTrue(lake.waitForExistence(timeout: 5))
        XCTAssertTrue(grove.waitForExistence(timeout: 5))
        let originalSlot = grove.label.split(separator: ",").first
        XCTAssertEqual(originalSlot, "Item 4")
        search.click()
        let query = "cedar"
        search.typeText(query)
        XCTAssertTrue(row(app, "alpine lake").waitForNonExistence(timeout: 5))
        XCTAssertTrue(grove.waitForExistence(timeout: 5))
        XCTAssertEqual(grove.label.split(separator: ",").first, originalSlot)
        XCTAssertEqual(search.value as? String, query)
        XCTAssertFalse(pinned.exists)
        search.typeKey("p", modifierFlags: .command)
        XCTAssertTrue(pinned.waitForExistence(timeout: 5))
        XCTAssertEqual(pinned.label.split(separator: ",").first, originalSlot)
        XCTAssertEqual(search.value as? String, query)
        XCTAssertFalse(row(app, "alpine lake").exists)
        search.typeKey("p", modifierFlags: .command)
        XCTAssertTrue(grove.waitForExistence(timeout: 5))
        XCTAssertFalse(pinned.exists)
        XCTAssertEqual(grove.label.split(separator: ",").first, originalSlot)

        search.typeText("x")
        let reset = app.buttons["history.resetSearch"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "cedar grove").exists)
        XCTAssertFalse(row(app, "alpine lake").exists)
        XCTAssertEqual(search.value as? String, query + "x")
        search.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(grove.waitForExistence(timeout: 5))
        for _ in query { search.typeKey(.delete, modifierFlags: []) }
        XCTAssertTrue(lake.waitForExistence(timeout: 5))
        XCTAssertTrue(grove.waitForExistence(timeout: 5))
        search.typeText("7")
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "7")
        XCTAssertFalse(row(app, "alpine lake").exists)
        XCTAssertFalse(row(app, "cedar grove").exists)
        reset.click()
        XCTAssertTrue(lake.waitForExistence(timeout: 5))
        XCTAssertTrue(grove.waitForExistence(timeout: 5))
        XCTAssertTrue(reset.waitForNonExistence(timeout: 5))

        search.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
        XCTAssertFalse(lake.exists)
        XCTAssertFalse(grove.exists)
        XCTAssertNotEqual(app.state, .notRunning, "Escape should close only the panel.")
    }

    func testClickPeekTransfersAndCollapses() throws {
        let app = try launch("peek", "dark")
        defer { finish(app) }
        let lake = slot(app, 1, "alpine lake")
        let bend = slot(app, 2, "river bend", pinned: true)
        let trail = slot(app, 3, "meadow trail")
        XCTAssertTrue(trail.waitForExistence(timeout: 10))
        XCTAssertTrue(lake.exists && bend.exists)
        let info = app.buttons["Show item details"]
        XCTAssertFalse(info.exists)
        let gap = bend.frame.midY - lake.frame.midY
        let nextGap = trail.frame.midY - bend.frame.midY
        lake.click()
        XCTAssertTrue(info.waitForExistence(timeout: 5))
        try waitUntil("Click should open a preview immediately below the first row") {
            bend.frame.midY - lake.frame.midY > gap + 70
        }
        bend.click()
        try waitUntil("Only the second row should remain expanded") {
            abs(bend.frame.midY - lake.frame.midY - gap) < 8 &&
                trail.frame.midY - bend.frame.midY > nextGap + 70
        }
        bend.click()
        XCTAssertTrue(info.waitForNonExistence(timeout: 5))
        try waitUntil("Clicking the same row should collapse it") {
            abs(trail.frame.midY - bend.frame.midY - nextGap) < 8
        }
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(info.waitForExistence(timeout: 5))
        try waitUntil("Space should reopen the selected row") {
            trail.frame.midY - bend.frame.midY > nextGap + 70
        }
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(info.waitForNonExistence(timeout: 5))
        try waitUntil("Escape should close the preview without hiding history") {
            trail.exists && bend.exists && abs(trail.frame.midY - bend.frame.midY - nextGap) < 8
        }
        let search = app.descendants(matching: .any)["history.search"]
        search.click()
        search.typeText("cedar grove")
        XCTAssertEqual(search.value as? String, "cedar grove")
        XCTAssertTrue(row(app, "river bend").waitForNonExistence(timeout: 5))
        XCTAssertTrue(slot(app, 4, "cedar grove").waitForExistence(timeout: 5))
    }

    func testStripExpansionAndUnnumberedSearch() throws {
        let app = try launch("strip", "light", arguments: ["--fixture-strip-rows", "3", "--fixture-no-icons",
                                                            "--fixture-state", "after"])
        defer { finish(app) }
        let expand = app.buttons["strip.openHistory"]
        XCTAssertTrue(expand.waitForExistence(timeout: 10))
        let fourth = slot(app, 4, "cedar grove", pinned: true)
        let tenth = row(app, "cedar ridge")
        XCTAssertTrue(fourth.waitForExistence(timeout: 5))
        XCTAssertTrue(tenth.waitForExistence(timeout: 5))
        XCTAssertFalse(tenth.label.hasPrefix("Item "))
        XCTAssertGreaterThan(tenth.frame.midY, fourth.frame.midY + 50)
        XCTAssertTrue(expand.isHittable)
        expand.click()
        let search = app.descendants(matching: .any)["history.search"]
        let opened = search.waitForExistence(timeout: 5)
        if !opened { recordControls(app, context: "after strip expansion") }
        XCTAssertTrue(opened, "A click on Full history must show its search field")
        XCTAssertTrue(expand.waitForNonExistence(timeout: 5))
        search.click()
        search.typeText("cedar")
        XCTAssertTrue(row(app, "alpine lake").waitForNonExistence(timeout: 5))
        XCTAssertTrue(fourth.waitForExistence(timeout: 5))
        XCTAssertTrue(tenth.waitForExistence(timeout: 5))
        XCTAssertFalse(tenth.label.hasPrefix("Item "))
        XCTAssertLessThan(fourth.frame.midY, tenth.frame.midY)
    }

    func testResizePreview() throws {
        let app = try launch("resize", "dark")
        defer { finish(app) }
        let divider = app.descendants(matching: .any)["Resize preview"]
        XCTAssertTrue(divider.waitForExistence(timeout: 10))
        let lake = slot(app, 1, "alpine lake")
        XCTAssertTrue(lake.waitForExistence(timeout: 5))
        let window = app.descendants(matching: .any)["history.window"]
        let shown = window.waitForExistence(timeout: 5)
        if !shown { recordControls(app, context: "resize target") }
        XCTAssertTrue(shown)
        XCTAssertTrue(window.frame.contains(divider.frame))
        let frame = window.frame
        let originalX = divider.frame.midX
        let dragStart = divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        let target = window.coordinate(withNormalizedOffset: CGVector(
            dx: (originalX - frame.minX - 40) / frame.width,
            dy: (divider.frame.minY + divider.frame.height * 0.3 - frame.minY) / frame.height
        ))
        dragStart.click(forDuration: 0.2, thenDragTo: target)
        try waitUntil("The divider did not change the preview width") {
            divider.frame.midX < originalX - 15
        }
        XCTAssertEqual(window.frame.width, frame.width, accuracy: 3)
        let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1 - 2 / frame.width, dy: 1 - 2 / frame.height))
        corner.click(forDuration: 0.2, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.92)))
        try waitUntil("The lower corner should resize both axes") {
            window.frame.width < frame.width - 15 && window.frame.height < frame.height - 15
        }
        XCTAssertTrue(divider.exists && lake.exists)
    }

    func testMenuPinAndMask() throws {
        let app = try launch("menu", "light", arguments: ["--fixture-recording"])
        defer { finish(app) }
        let fourth = slot(app, 4, "cedar grove")
        let lake = slot(app, 1, "alpine lake")
        let beyondLimit = row(app, "sunrise map")
        XCTAssertTrue(fourth.waitForExistence(timeout: 10))
        XCTAssertTrue(lake.exists && beyondLimit.exists)
        XCTAssertTrue(beyondLimit.label.hasPrefix("Pinned,"))
        XCTAssertLessThan(beyondLimit.frame.midY, lake.frame.midY)
        XCTAssertLessThan(lake.frame.midY, fourth.frame.midY)
        XCTAssertFalse(row(app, "cedar ridge").exists)
        fourth.click()
        app.typeKey("p", modifierFlags: .command)
        let pinned = slot(app, 4, "cedar grove", pinned: true)
        XCTAssertTrue(pinned.waitForExistence(timeout: 5))
        try waitUntil("Pinned slot 4 should precede regular slot 1") { pinned.frame.midY < lake.frame.midY }
        app.typeKey("p", modifierFlags: .command)
        XCTAssertTrue(fourth.waitForExistence(timeout: 5))
        try waitUntil("Unpin should restore regular order") { lake.frame.midY < fourth.frame.midY }
        let warning = app.descendants(matching: .any)["recording.warning"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        XCTAssertTrue((warning.label + " " + (warning.value as? String ?? "")).contains("Screen recording detected"))
        let mask = try toggle(app, "Mask records")
        mask.click()
        XCTAssertTrue(app.descendants(matching: .any)["recording.masked"].waitForExistence(timeout: 5))
        XCTAssertTrue(slot(app, 4, "Protected item").waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "cedar grove").exists)
        XCTAssertFalse(row(app, "Field Notes").exists)
        XCTAssertTrue(warning.exists)
        mask.click()
        XCTAssertTrue(fourth.waitForExistence(timeout: 5))
        XCTAssertTrue(warning.exists)
    }

    func testSettingsPeekExclusivity() throws {
        let app = try launch("settings-view", "dark")
        defer { finish(app) }
        let pane = try toggle(app, "Preview pane")
        let peek = try toggle(app, "Space peek")
        XCTAssertTrue(try isOn(pane))
        XCTAssertFalse(try isOn(peek))
        peek.click()
        XCTAssertTrue(try isOn(peek))
        XCTAssertFalse(try isOn(pane))
        pane.click()
        XCTAssertTrue(try isOn(pane))
        XCTAssertFalse(try isOn(peek))
    }

    func testPDFNavigationAndZoom() throws {
        let app = try launch("pdf-preview", "light")
        defer { finish(app) }
        let next = app.buttons["Next page"]
        let previous = app.buttons["Previous page"]
        let zoom = app.buttons["Zoom in"]
        let fit = app.buttons["Fit page"]
        let position = app.descendants(matching: .any)["preview.pdf.position"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        XCTAssertTrue(next.isEnabled && !previous.isEnabled)
        XCTAssertTrue(zoom.isEnabled && !fit.isEnabled)
        next.click()
        try waitUntil("Second page did not replace the first") {
            !next.isEnabled && previous.isEnabled &&
                (position.label + " " + (position.value as? String ?? "")).contains("2 of 2")
        }
        zoom.click()
        try waitUntil("Zooming should enable Fit page") { fit.isEnabled }
        fit.click()
        XCTAssertFalse(fit.isEnabled)
        previous.click()
        try waitUntil("Returning to the first page should restore the navigation limits") {
            next.isEnabled && !previous.isEnabled
        }
    }

    func testVideoStartsPausedAndShowsDetails() throws {
        let app = try launch("video-preview", "dark")
        defer { finish(app) }
        let play = app.buttons["Play"]
        let pause = app.buttons["Pause"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        XCTAssertFalse(pause.exists)
        let metadata = app.descendants(matching: .any)["preview.media.summary"]
        XCTAssertTrue(metadata.waitForExistence(timeout: 5))
        let summary = metadata.label + " " + (metadata.value as? String ?? "")
        XCTAssertTrue(summary.contains("FPS") && summary.contains("px"))
        app.buttons["Show item details"].click()
        XCTAssertTrue(app.staticTexts["Item details"].waitForExistence(timeout: 5))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Item details"].waitForNonExistence(timeout: 5))
        let visible = play.waitForExistence(timeout: 3)
        if !visible { recordControls(app, context: "after closing video details") }
        XCTAssertTrue(visible, "Escape should close Item details and keep the video available")
        play.click()
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        pause.click()
        XCTAssertTrue(play.waitForExistence(timeout: 5))
    }

    func testEditorUndoRedoAndSave() throws {
        let app = try launch("text-editor", "light")
        defer { finish(app) }
        let editor = app.textViews["Edit stored text"]
        let save = app.buttons["Save changes"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        let original = try XCTUnwrap(editor.value as? String)
        XCTAssertTrue(original.contains("Trail notes"))
        XCTAssertFalse(save.isEnabled)
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeKey("z", modifierFlags: [])
        if (editor.value as? String) != "z" || !save.isEnabled {
            print("Fixture state edit", editor.exists, (editor.value as? String) == original,
                  (editor.value as? String) == "z", save.isEnabled)
        }
        try waitUntil("Typing should change the local draft") { (editor.value as? String) == "z" && save.isEnabled }
        app.typeKey("z", modifierFlags: .control)
        try waitUntil("Control Z should restore the previous draft") {
            (editor.value as? String) == original && !save.isEnabled
        }
        app.typeKey("z", modifierFlags: [.command, .shift])
        try waitUntil("Redo should restore the change") { (editor.value as? String) == "z" && save.isEnabled }
        save.click()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
        XCTAssertTrue(slot(app, 1, "z").waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "Trail notes").exists)
    }

    func testWholeRowReordersDigits() throws {
        let app = try launch("history", "dark")
        defer { finish(app) }
        let start = slot(app, 3, "meadow trail")
        let top = slot(app, 1, "alpine lake")
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        XCTAssertTrue(top.exists)
        let from = start.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.55))
        let to = top.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.3))
        from.click(forDuration: 0.25, thenDragTo: to)
        let moved = slot(app, 1, "meadow trail")
        XCTAssertTrue(moved.waitForExistence(timeout: 5))
        let shifted = slot(app, 2, "alpine lake")
        XCTAssertTrue(shifted.exists)
        XCTAssertTrue(slot(app, 3, "river bend", pinned: true).exists)
        XCTAssertLessThan(moved.frame.midY, shifted.frame.midY)
        XCTAssertFalse(start.exists)
    }

    func testProxyFilterKeepsBinItemUnnumbered() throws {
        let app = try launch("proxy-history", "light", arguments: ["--fixture-state", "after"])
        defer { finish(app) }
        let proxies = app.buttons["history.filter.proxies"]
        let original = slot(app, 1, "EveningSail.jpg")
        let inBin = row(app, "In Bin")
        XCTAssertTrue(proxies.waitForExistence(timeout: 10))
        XCTAssertTrue(original.waitForExistence(timeout: 5))
        XCTAssertTrue(inBin.exists && !inBin.label.hasPrefix("Item "))
        XCTAssertTrue(app.buttons["Go to Folder"].exists)
        XCTAssertFalse(row(app, "meadow trail").exists)
        app.buttons["history.filter.all"].click()
        XCTAssertTrue(slot(app, 3, "meadow trail").waitForExistence(timeout: 5))
        proxies.click()
        XCTAssertTrue(row(app, "meadow trail").waitForNonExistence(timeout: 5))
        XCTAssertTrue(original.exists && inBin.exists)
    }

    func testMaskWithoutDetectionRevealsOnlyOneSelection() throws {
        let app = try launch("history", "dark", arguments: ["--fixture-mask"])
        defer { finish(app) }
        let masked = app.descendants(matching: .any)["recording.masked"]
        XCTAssertTrue(masked.waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["recording.warning"].exists)
        let first = slot(app, 1, "Protected item")
        let second = slot(app, 2, "Protected item", pinned: true)
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(second.exists && !row(app, "Field Notes").exists)
        app.buttons.matching(identifier: "Reveal item").firstMatch.click()
        XCTAssertTrue(slot(app, 1, "alpine lake").waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "river bend").exists)
        second.click()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "alpine lake").exists)
        XCTAssertTrue(masked.exists && second.exists)
        XCTAssertFalse(app.buttons["history.filter.proxies"].exists)
    }

    func testEveryNumberedCommandUsesItsOriginalSlot() throws {
        let app = try launch("paste-slots", "light")
        defer { finish(app) }
        let search = app.descendants(matching: .any)["history.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        XCTAssertTrue(slot(app, 1, "alpine lake").waitForExistence(timeout: 5))
        // The fixture only acknowledges the callback. No pasteboard or other app is involved.
        for n in 1...9 {
            app.typeKey(String(n), modifierFlags: .command)
            let accepted = app.descendants(matching: .any)["fixture.paste.\(n)"]
            XCTAssertTrue(accepted.waitForExistence(timeout: 3), "Expected numbered slot \(n)")
        }
        search.click()
        search.typeText("cedar")
        XCTAssertTrue(slot(app, 1, "alpine lake").waitForNonExistence(timeout: 5))
        XCTAssertTrue(slot(app, 4, "cedar grove").waitForExistence(timeout: 5))
        app.typeKey("4", modifierFlags: .command)
        XCTAssertTrue(app.descendants(matching: .any)["fixture.paste.4"].waitForExistence(timeout: 3))
        app.typeKey("1", modifierFlags: .command)
        XCTAssertEqual(search.value as? String, "cedar")
        XCTAssertTrue(app.descendants(matching: .any)["fixture.paste.4"].exists)
    }

    func testTerminalReplacementNeedsConfirmation() throws {
        let app = try launch("terminal-review", "dark")
        defer { finish(app) }
        let replace = app.buttons["Replace stored item…"]
        let confirm = app.buttons["Replace stored item"]
        XCTAssertTrue(replace.waitForExistence(timeout: 10))
        XCTAssertTrue(replace.isEnabled && !confirm.exists)
        replace.click()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Paste result"].exists)
        app.buttons["Back"].click()
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        XCTAssertFalse(confirm.exists)
        app.buttons["Cancel"].click()
        XCTAssertTrue(replace.waitForNonExistence(timeout: 5))
        XCTAssertNotEqual(app.state, .notRunning)
    }

    func testUnavailableWorkerCannotSaveAnUntestedTransform() throws {
        let app = try launch("settings-transforms", "light")
        defer { finish(app) }
        let new = app.buttons["New transform…"]
        XCTAssertTrue(new.waitForExistence(timeout: 10))
        new.click()
        let run = app.buttons["Run test"]
        let save = app.buttons["Save transform"]
        XCTAssertTrue(run.waitForExistence(timeout: 5))
        XCTAssertTrue(save.exists && !save.isEnabled)
        run.click()
        // The standalone fixture does not bundle or authorize the product service.
        XCTAssertTrue(app.staticTexts["Result · Failed"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["The isolated transform service is unavailable."].exists)
        XCTAssertTrue(run.isEnabled && !save.isEnabled)
        app.buttons["Cancel"].click()
        XCTAssertTrue(run.waitForNonExistence(timeout: 5))
        XCTAssertTrue(new.exists)
    }

    func testOpeningPeekKeepsItsActionBarAboveTheFooter() throws {
        let app = try launch("peek", "dark", arguments: ["--fixture-state", "after"])
        defer { finish(app) }
        let window = app.descendants(matching: .any)["history.window"]
        let transform = app.descendants(matching: .any)["preview.transform"]
        XCTAssertTrue(transform.waitForExistence(timeout: 10))
        let fourth = slot(app, 4, "cedar grove", pinned: true)
        XCTAssertTrue(fourth.exists && window.exists)
        try waitUntil("The full preview action bar must clear the fixed 34-point footer") {
            transform.isHittable && transform.frame.maxY + 34 <= window.frame.maxY && fourth.isHittable
        }
    }
}
