// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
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
        app.launchArguments = Guest.fixtureArguments(scene, appearance) + arguments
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
            $0.identifier.hasPrefix("strip.") || $0.identifier.hasPrefix("preview.") ||
            $0.identifier.hasPrefix("transform.") || $0.identifier.hasPrefix("settings.") ||
            $0.elementType == .menuButton || $0.elementType == .popUpButton || $0.elementType == .window || $0.elementType == .dialog
        }
        print("Fixture state", context, app.state.rawValue, "windows", app.windows.count)
        for e in controls.filter({ !$0.identifier.hasPrefix("history.row.") }).prefix(24) {
            print("Fixture control", e.elementType.rawValue, e.identifier, e.frame)
        }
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
        XCTAssertTrue(app.buttons["history.captureSettings"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["history.numberedShortcuts"].exists)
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
        XCTAssertTrue(app.buttons["history.captureSettings"].waitForNonExistence(timeout: 5))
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
        let bend = slot(app, 2, "river bend")
        let trail = slot(app, 3, "meadow trail")
        XCTAssertTrue(trail.waitForExistence(timeout: 10))
        XCTAssertTrue(lake.exists && bend.exists)
        let more = app.buttons["preview.more"]
        XCTAssertFalse(more.exists)
        let gap = bend.frame.midY - lake.frame.midY
        let nextGap = trail.frame.midY - bend.frame.midY
        lake.click()
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        try waitUntil("Click should open a preview immediately below the first row") {
            bend.frame.midY - lake.frame.midY > gap + 70
        }
        bend.click()
        try waitUntil("Only the second row should remain expanded") {
            abs(bend.frame.midY - lake.frame.midY - gap) < 8 &&
                trail.frame.midY - bend.frame.midY > nextGap + 70
        }
        bend.click()
        XCTAssertTrue(more.waitForNonExistence(timeout: 5))
        try waitUntil("Clicking the same row should collapse it") {
            abs(trail.frame.midY - bend.frame.midY - nextGap) < 8
        }
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        try waitUntil("Space should reopen the selected row") {
            trail.frame.midY - bend.frame.midY > nextGap + 70
        }
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(more.waitForNonExistence(timeout: 5))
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
        XCTAssertFalse(app.buttons["history.numberedShortcuts"].exists)
        XCTAssertFalse(app.staticTexts["strip.useSelection"].exists, "The use action is a button, never passive text")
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
        lake.click()
        let more = app.buttons["history.moreHint"]
        XCTAssertTrue(more.waitForExistence(timeout: 5) && more.isHittable)
        more.click()
        let pinItem = app.menuItems["Pin"]
        XCTAssertTrue(pinItem.waitForExistence(timeout: 3))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(pinItem.waitForNonExistence(timeout: 3))
        let pin = app.buttons["history.pinHint"]
        XCTAssertEqual(pin.label, "Pin")
        pin.click()
        XCTAssertTrue(slot(app, 1, "alpine lake", pinned: true).waitForExistence(timeout: 5))
        XCTAssertEqual(pin.label, "Unpin")
        pin.click()
        XCTAssertTrue(lake.waitForExistence(timeout: 5))
        let frame = window.frame
        let originalX = divider.frame.midX
        let dragStart = divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        let target = window.coordinate(withNormalizedOffset: CGVector(
            dx: (originalX - frame.minX - 40) / frame.width,
            dy: (divider.frame.minY + divider.frame.height * 0.3 - frame.minY) / frame.height
        ))
        dragStart.click(forDuration: 0.2, thenDragTo: target)
        try waitUntil("The divider did not change the preview width") {
            (divider.frame.midX - window.frame.minX) < (originalX - frame.minX) - 15
        }
        XCTAssertEqual(window.frame.minX, frame.minX, accuracy: 2)
        XCTAssertEqual(window.frame.minY, frame.minY, accuracy: 2)
        XCTAssertEqual(window.frame.width, frame.width, accuracy: 2)
        XCTAssertEqual(window.frame.height, frame.height, accuracy: 2)
        let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1 - 2 / frame.width, dy: 1 - 2 / frame.height))
        corner.click(forDuration: 0.2, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.92)))
        try waitUntil("The lower corner should resize both axes") {
            window.frame.width < frame.width - 15 && window.frame.height < frame.height - 15
        }
        XCTAssertTrue(divider.exists && lake.exists)
        let edge = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.6))
        edge.withOffset(CGVector(dx: -1, dy: 0)).click(
            forDuration: 0.17, thenDragTo: edge.withOffset(CGVector(dx: -180, dy: 0)))
        try waitUntil("Side preview should reach its minimum width") { abs(window.frame.width - 612) <= 2 }
        let numbered = try control(app, "history.numberedShortcuts")
        XCTAssertTrue(numbered.isHittable && window.frame.contains(numbered.frame))
        XCTAssertFalse(app.buttons["history.togglePeek"].exists)
        XCTAssertLessThan(numbered.frame.maxX, try control(app, "history.itemCount").frame.minX)
        XCTAssertTrue(window.frame.contains(try control(app, "history.moreHint").frame))
        let remove = app.buttons["history.deleteHint"]
        XCTAssertTrue(pin.isHittable && remove.isHittable && more.isHittable)
        XCTAssertLessThanOrEqual(numbered.frame.maxX, pin.frame.minX)
        XCTAssertLessThanOrEqual(pin.frame.maxX, remove.frame.minX)
        XCTAssertLessThanOrEqual(remove.frame.maxX, try control(app, "history.itemCount").frame.minX)
        remove.click()
        // macOS may also expose the alert actions on the Touch Bar.
        let confirmation = app.sheets.element
        XCTAssertTrue(confirmation.waitForExistence(timeout: 4))
        let cancel = confirmation.buttons["Cancel"]
        let confirm = confirmation.buttons["Remove"]
        try waitUntil("Both removal choices should be available on the sheet") {
            cancel.exists && cancel.isHittable && cancel.isEnabled &&
                confirm.exists && confirm.isHittable && confirm.isEnabled
        }
        cancel.click()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 4))
        XCTAssertTrue(lake.exists && remove.isHittable)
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

    private func bringIntoView(_ item: XCUIElement, in app: XCUIApplication) throws {
        let surface = item.identifier.isEmpty
            ? app.descendants(matching: .any)["settings.page"]
            : app.scrollViews.containing(.any, identifier: item.identifier).firstMatch
        guard surface.waitForExistence(timeout: 3) else { throw Failure.missingControl }
        for _ in 0..<12 {
            let frame = surface.frame.insetBy(dx: 2, dy: 8)
            if frame.contains(item.frame) && item.isHittable { return }
            let direction: CGFloat = item.frame.midY > frame.midY ? -1 : 1
            surface.scroll(byDeltaX: 0, deltaY: direction * min(200, max(48, abs(item.frame.midY - frame.midY))))
        }
        try waitUntil("Bring the chosen control into its Settings viewport") { item.isHittable }
    }

    func testSettingsPeekExclusivity() throws {
        let app = try launch("settings-view", "dark")
        defer { finish(app) }
        app.assertSettingsPart("view.layout")
        let pane = try toggle(app, "Preview pane")
        let peek = try toggle(app, "Space peek")
        try bringIntoView(peek, in: app)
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
        let next = app.buttons["preview.pdf.next"]
        let previous = app.buttons["preview.pdf.previous"]
        let zoom = app.buttons["preview.pdf.zoomIn"]
        let fit = app.buttons["preview.pdf.fit"]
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
        let play = app.buttons.matching(NSPredicate(format: "identifier == 'preview.playback' AND label == 'Play'")).firstMatch
        let pause = app.buttons.matching(NSPredicate(format: "identifier == 'preview.playback' AND label == 'Pause'")).firstMatch
        let metadata = app.loadedPreview("preview.media.summary")
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        XCTAssertFalse(pause.exists)
        let scrubber = app.sliders["preview.scrubber"]
        scrubber.adjust(toNormalizedSliderPosition: 0.25)
        // The preview reads the player's time a few times a second, so a lost seek would return to the start.
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        XCTAssertEqual(scrubber.normalizedSliderPosition, 0.25, accuracy: 0.12)
        XCTAssertTrue(play.exists && !pause.exists, "Moving the slider doesn't start the video")
        let summary = metadata.label + " " + (metadata.value as? String ?? "")
        XCTAssertTrue(summary.contains("0:06") && !summary.contains("FPS"))
        app.buttons["preview.info"].click()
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
        let save = app.buttons["preview.editor.save"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["history.numberedShortcuts"].exists)
        XCTAssertFalse(app.buttons["history.captureSettings"].exists)
        for id in ["history.pinHint", "history.deleteHint", "history.moreHint"] {
            XCTAssertFalse(app.buttons[id].exists)
        }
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
        let saved = slot(app, 1, "z")
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        try waitUntil("The saved item should stay selected") { saved.isSelected }
        XCTAssertTrue(exactText(app, "z").waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "Trail notes").exists)
    }

    func testSavingAnEditInPeekKeepsTheItemAndSearch() throws {
        let app = try launch("peek", "light")
        defer { finish(app) }
        let lake = slot(app, 1, "alpine lake")
        let bend = slot(app, 2, "river bend")
        let trail = slot(app, 3, "meadow trail")
        let grove = slot(app, 4, "cedar grove")
        XCTAssertTrue(trail.waitForExistence(timeout: 10))
        trail.click()
        let more = app.buttons["preview.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.click()
        let edit = app.menuItems["Edit item…"]
        XCTAssertTrue(edit.waitForExistence(timeout: 4))
        edit.click()
        let editor = app.textViews["Edit stored text"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        editor.typeText("zulu marker")
        XCTAssertGreaterThan(editor.frame.height, 320, "The editor fills a tall panel")
        let save = app.buttons["preview.editor.save"]
        try waitUntil("Typing should enable Save") { save.isEnabled }
        save.click()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
        let saved = slot(app, 3, "zulu marker")
        XCTAssertTrue(saved.waitForExistence(timeout: 5))
        try waitUntil("The saved item should stay selected") { saved.isSelected }
        XCTAssertTrue(more.waitForExistence(timeout: 5), "Peek stays open")
        XCTAssertTrue(exactText(app, "zulu marker").waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "meadow trail").exists)
        XCTAssertTrue(lake.exists && bend.exists && grove.exists)
    }

    func testRemoveQuestionKeepsTheItemByDefault() throws {
        let app = try launch("history", "light")
        defer { finish(app) }
        let trail = slot(app, 3, "meadow trail")
        XCTAssertTrue(trail.waitForExistence(timeout: 10))
        trail.click()
        try waitUntil("A click selects the row") { trail.isSelected }
        for key in [XCUIKeyboardKey.return, .escape] {
            app.typeKey(.delete, modifierFlags: [])
            let sheet = app.sheets.element
            XCTAssertTrue(sheet.waitForExistence(timeout: 5))
            let named = sheet.staticTexts.matching(NSPredicate(
                format: "value CONTAINS %@ OR label CONTAINS %@", "meadow trail", "meadow trail")).firstMatch
            XCTAssertTrue(named.exists, "The question names the item")
            app.typeKey(key, modifierFlags: [])
            XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
            XCTAssertTrue(trail.exists)
            try waitUntil("The row stays selected") { trail.isSelected }
        }
    }

    func testMenuDeleteAsksOverTheOpenMenu() throws {
        let app = try launch("menu", "light")
        defer { finish(app) }
        let grove = slot(app, 4, "cedar grove")
        XCTAssertTrue(grove.waitForExistence(timeout: 10))
        let sheet = app.sheets.element
        func askToDelete() {
            grove.rightClick()
            let remove = app.menuItems["Delete"]
            XCTAssertTrue(remove.waitForExistence(timeout: 4))
            remove.click()
            XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        }
        askToDelete()
        sheet.buttons["Cancel"].click()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(grove.exists, "Cancel keeps the row and the menu open")
        askToDelete()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(grove.exists, "Escape answers the question, not the menu")
        askToDelete()
        sheet.buttons["Remove"].click()
        XCTAssertTrue(grove.waitForNonExistence(timeout: 5))
        XCTAssertTrue(slot(app, 1, "alpine lake").exists)
    }

    private func exactText(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "value == %@ OR label == %@", text, text)).firstMatch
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
        let shifted = slot(app, 3, "alpine lake")
        XCTAssertTrue(shifted.exists)
        let preserved = slot(app, 2, "river bend", pinned: true)
        XCTAssertTrue(preserved.exists)
        XCTAssertLessThan(preserved.frame.midY, moved.frame.midY)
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
        XCTAssertTrue(app.buttons["preview.proxy"].exists)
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
        XCTAssertFalse(app.buttons["history.numberedShortcuts"].exists)
        XCTAssertFalse(app.buttons["history.captureSettings"].exists)
        let first = slot(app, 1, "Protected item")
        let second = slot(app, 2, "Protected item", pinned: true)
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(second.exists && !row(app, "Field Notes").exists)
        XCTAssertFalse(app.buttons["history.pinHint"].exists)
        XCTAssertFalse(app.buttons["history.deleteHint"].exists)
        XCTAssertFalse(app.buttons["history.moreHint"].exists)
        first.click()
        let reveal = app.buttons["preview.reveal"]
        XCTAssertTrue(reveal.waitForExistence(timeout: 5))
        reveal.click()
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

        let numbered = app.buttons["history.numberedShortcuts"]
        XCTAssertTrue(numbered.waitForExistence(timeout: 5))
        XCTAssertTrue(numbered.isHittable && numbered.isEnabled)
        XCTAssertEqual(numbered.label, "Numbered paste shortcuts")
        XCTAssertTrue(displayed(numbered).contains("⌘1–9"))
        XCTAssertFalse(app.buttons["history.togglePeek"].exists)
        numbered.click()
        app.assertSettingsPart("keyboard.keys")
        XCTAssertTrue(app.windows["fixture.route.part.keyboard.keys"].waitForExistence(timeout: 5))
        XCTAssertTrue(try control(app, "keyboard.numbered").exists)
    }

    func testTerminalReplacementNeedsConfirmation() throws {
        let app = try launch("terminal-review", "dark")
        defer { finish(app) }
        let replace = app.buttons["transform.replace"]
        let confirm = app.buttons["transform.confirm"]
        XCTAssertTrue(replace.waitForExistence(timeout: 10))
        XCTAssertTrue(replace.isEnabled && !confirm.exists)
        replace.click()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["transform.use"].exists)
        app.buttons["transform.back"].click()
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        XCTAssertFalse(confirm.exists)
        app.buttons["transform.cancel"].click()
        XCTAssertTrue(replace.waitForNonExistence(timeout: 5))
        XCTAssertNotEqual(app.state, .notRunning)
    }

    private func showRecipeOptions(_ app: XCUIApplication) throws {
        let addPin = try control(app, "activity.transforms.add")
        app.assertSettingsPart("transforms.pinned")
        let options = app.buttons["settings.part.transforms.recipes"]
        try waitUntil("Transform settings should open on Pinned with Recipes & examples available") {
            addPin.isHittable && options.exists && options.isEnabled && options.isHittable
        }
        XCTAssertEqual(options.label.isEmpty ? options.title : options.label, "Recipes & examples")
        options.click()
        app.assertSettingsPart("transforms.recipes")
        let new = app.buttons["transforms.new"]
        try waitUntil("Recipes & examples should replace the pin library") {
            !addPin.exists && new.exists && new.isEnabled && new.isHittable
        }
    }

    func testUnavailableWorkerCannotSaveAnUntestedTransform() throws {
        let app = try launch("settings-transforms", "light")
        defer { finish(app) }
        try showRecipeOptions(app)
        let new = app.buttons["transforms.new"]
        XCTAssertTrue(new.waitForExistence(timeout: 10))
        new.click()
        let run = app.buttons["transform.editor.run"]
        let save = app.buttons["transform.editor.save"]
        XCTAssertTrue(run.waitForExistence(timeout: 5))
        XCTAssertTrue(save.exists && !save.isEnabled)
        run.click()
        // The standalone fixture does not bundle or authorize the product service.
        let status = app.descendants(matching: .any)["transform.editor.status"]
        let failure = app.descendants(matching: .any)["transform.editor.error"]
        try waitUntil("A missing worker must leave a failed result") {
            status.exists && (status.label + (status.value as? String ?? "")).contains("Failed")
        }
        XCTAssertTrue(failure.waitForExistence(timeout: 5))
        XCTAssertTrue(displayed(failure).contains("isolated transform service is unavailable"))
        XCTAssertTrue(displayed(failure).contains("signed CopyFrost.app"), "Name the bundle needed to run recipes")
        XCTAssertTrue(run.isEnabled && !save.isEnabled)
        app.buttons["transform.editor.cancel"].click()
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
        func checkFooter() throws {
            let controls = try ["history.selectHint", "history.deliveryHint", "history.togglePeek",
                                "history.numberedShortcuts", "history.pinHint", "history.moreHint"].map { try control(app, $0) }
            let bounds = window.frame
            XCTAssertTrue(displayed(controls[0]).contains("↑"))
            XCTAssertTrue(displayed(controls[0]).contains("↓"))
            XCTAssertTrue(displayed(controls[1]).contains("↩"))
            XCTAssertTrue(displayed(controls[4]).contains("⌘P"))
            XCTAssertTrue(displayed(controls[5]).contains("⌘."))
            XCTAssertTrue(app.buttons["history.pinHint"].isHittable && app.buttons["history.moreHint"].isHittable)
            XCTAssertFalse(app.buttons["history.deleteHint"].exists)
            for item in controls {
                XCTAssertTrue(bounds.contains(item.frame))
                XCTAssertGreaterThanOrEqual(item.frame.minY, bounds.maxY - 34)
            }
            for (left, right) in zip(controls, controls.dropFirst()) {
                XCTAssertLessThanOrEqual(left.frame.maxX, right.frame.minX)
            }
            XCTAssertTrue(app.buttons["history.numberedShortcuts"].isHittable)
        }
        try checkFooter()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(transform.waitForNonExistence(timeout: 5))
        let edge = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.6))
        edge.withOffset(CGVector(dx: -1, dy: 0)).click(
            forDuration: 0.17, thenDragTo: edge.withOffset(CGVector(dx: -230, dy: 0)))
        try waitUntil("List History should reach its minimum width") { abs(window.frame.width - 330) <= 2 }
        try checkFooter()

        let search = try control(app, "history.search")
        let numbered = app.buttons["history.numberedShortcuts"]
        let peek = app.buttons["history.togglePeek"]
        let actions = [numbered, app.buttons["history.pinHint"], app.buttons["history.moreHint"]]
        let restingFrames = actions.map(\.frame)
        search.click()
        search.typeText("cedar")
        XCTAssertTrue(slot(app, 1, "alpine lake", pinned: true).waitForNonExistence(timeout: 5))
        XCTAssertTrue(fourth.exists && fourth.isHittable)
        XCTAssertTrue(peek.waitForNonExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Peek"].exists)
        for (frame, button) in zip(restingFrames, actions) {
            XCTAssertTrue(button.isHittable && button.isEnabled)
            XCTAssertEqual(button.frame.midX, frame.midX, accuracy: 1)
            XCTAssertEqual(button.frame.midY, frame.midY, accuracy: 1)
        }
        numbered.click()
        app.assertSettingsPart("keyboard.keys")
        XCTAssertTrue(try control(app, "keyboard.numbered").exists)
    }

    func testPinnedRowsLeadHistoryAndKeepShortcutIdentity() throws {
        let app = try launch("history", "dark")
        defer { finish(app) }
        let first = slot(app, 1, "alpine lake")
        let second = slot(app, 2, "river bend", pinned: true)
        let older = row(app, "sunrise map")
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertTrue(second.exists)
        XCTAssertLessThan(second.frame.midY, first.frame.midY)
        XCTAssertTrue(older.exists && older.label.hasPrefix("Pinned,"))
        XCTAssertLessThan(second.frame.midY, older.frame.midY)
        XCTAssertLessThan(older.frame.midY, first.frame.midY)
    }

    func testPasteAndLocationStayAlignedForInactiveProxies() throws {
        let app = try launch("proxies", "light", arguments: ["--fixture-state", "after"])
        defer { finish(app) }
        XCTAssertTrue(row(app, "In Bin").waitForExistence(timeout: 10))
        XCTAssertTrue(row(app, "Deleted").exists)
        let buttons = app.buttons.allElementsBoundByIndex
        let paste = buttons.filter { $0.identifier == "menu.proxy.paste" }
        let folders = buttons.filter { ["menu.proxy.locate", "menu.proxy.finder"].contains($0.identifier) }
        XCTAssertEqual(paste.count, 4)
        XCTAssertEqual(paste.filter(\.isEnabled).count, 1)
        XCTAssertEqual(folders.count, 4)
        guard let x = paste.first?.frame.midX else { throw Failure.missingControl }
        for item in paste { XCTAssertEqual(item.frame.midX, x, accuracy: 2) }
        for item in folders { XCTAssertTrue(item.isEnabled && item.isHittable) }
    }

    func testSpaceOpensInlinePreviewFromEmptySearch() throws {
        let app = try launch("keyboard", "dark", arguments: ["--fixture-space-peek"])
        defer { finish(app) }
        let search = app.descendants(matching: .any)["history.search"]
        let first = slot(app, 1, "alpine lake")
        let second = slot(app, 2, "river bend")
        let more = app.buttons["preview.more"]
        XCTAssertTrue(search.waitForExistence(timeout: 10) && second.waitForExistence(timeout: 5))
        let initial = second.frame.midY - first.frame.midY
        search.click()
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "")
        XCTAssertGreaterThan(second.frame.midY - first.frame.midY, initial + 70)
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(more.waitForNonExistence(timeout: 5))
        search.click()
        search.typeText("alpine lake")
        XCTAssertEqual(search.value as? String, "alpine lake")
        XCTAssertTrue(first.exists && !more.exists)
    }

    func testTerminalReviewOffersOtherTransforms() throws {
        let app = try launch("terminal-review", "dark")
        defer { finish(app) }
        let replace = app.buttons["transform.replace"]
        XCTAssertTrue(replace.waitForExistence(timeout: 10))
        let choose = app.descendants(matching: .any)["transform.other"]
        XCTAssertTrue(choose.waitForExistence(timeout: 4))
        XCTAssertTrue(choose.isEnabled && choose.isHittable)
        XCTAssertLessThan(choose.frame.midX, replace.frame.midX)
    }

    func testPDFNavigationMatchesCompactDesignSize() throws {
        let app = try launch("pdf-preview", "dark")
        defer { finish(app) }
        let next = app.buttons["preview.pdf.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        for identifier in ["next", "previous", "fit", "zoomOut", "zoomIn"] {
            let item = app.buttons["preview.pdf." + identifier]
            XCTAssertTrue(item.exists)
            XCTAssertEqual(item.frame.height, 22, accuracy: 2)
            XCTAssertEqual(item.frame.width, 23, accuracy: 2)
            XCTAssertEqual(item.frame.midY, next.frame.midY, accuracy: 2)
        }
    }

    func testMaskedPreviewMoreAndNoFloatingPin() throws {
        let app = try launch("history", "light", arguments: ["--fixture-mask"])
        defer { finish(app) }
        let divider = app.descendants(matching: .any)["Resize preview"]
        XCTAssertTrue(divider.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["recording.masked"].exists)
        let more = app.descendants(matching: .any)["preview.more"]
        guard more.waitForExistence(timeout: 4), more.isHittable else {
            recordControls(app, context: "missing preview.more")
            throw Failure.missingControl
        }
        XCTAssertGreaterThan(more.frame.minX, divider.frame.maxX)
        let standalonePins = app.buttons.allElementsBoundByIndex.filter {
            $0.frame.midX > divider.frame.maxX && ["Pin", "Unpin"].contains($0.label)
        }
        XCTAssertTrue(standalonePins.isEmpty)
        more.click()
        XCTAssertTrue(app.menuItems["Unpin"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.menuItems["Edit item…"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }

    func testSpaceWithPeekDisabledDoesNotExpandASelectedRow() throws {
        // The runner retains this case name. List only disables click expansion but still accepts Space.
        let app = try launch("keyboard", "light")
        let lake = slot(app, 1, "alpine lake")
        let next = slot(app, 2, "river bend")
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        let delta = next.frame.midY - lake.frame.midY
        lake.click()
        XCTAssertFalse(app.buttons["preview.more"].waitForExistence(timeout: 1.5))
        XCTAssertFalse(app.descendants(matching: .any)["history.inlinePeek"].exists)
        XCTAssertEqual(next.frame.midY - lake.frame.midY, delta, accuracy: 3)
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(app.buttons["preview.more"].waitForExistence(timeout: 4))
        try waitUntil("Space should expand the selected row even in List only") {
            next.frame.midY - lake.frame.midY > delta + 70
        }
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(app.buttons["preview.more"].waitForNonExistence(timeout: 3))
        try waitUntil("Space should restore the list spacing") {
            abs(next.frame.midY - lake.frame.midY - delta) <= 3
        }
        XCTAssertTrue(lake.isHittable && next.isHittable)
        finish(app)
        try checkNumberedCopyFocus()
    }

    private func checkNumberedCopyFocus() throws {
        let app = try launch("keyboard", "light", arguments: [
            "--fixture-gallery", "--fixture-match", "manualCopy", "-AppleKeyboardUIMode", "2", "--debug-allow-screen-capture"
        ])
        defer { finish(app) }
        let lake = try control(app, "history.row.1")
        let next = try control(app, "history.row.2")
        let link = app.buttons["history.numberedShortcuts"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        XCTAssertEqual(link.label, "Numbered copy shortcuts")
        XCTAssertTrue(lake.isSelected)

        // macOS XCTest has no hasFocus. Sample only the synthetic link's Tab indicator.
        let window = try control(app, "history.window")
        func focused() throws -> Bool {
            guard Guest.isEnabled, app.state == .runningForeground, link.isHittable,
                  window.frame.contains(link.frame), CGDisplayBounds(CGMainDisplayID()).contains(link.frame)
            else { throw Failure.unauthorized }
            return colorSamples(in: link) { $0.blueComponent - $0.redComponent > 0.20 } > 20
        }
        func tabToLink() throws {
            try control(app, "history.search").click()
            XCTAssertFalse(try focused())
            for _ in 0..<24 {
                app.typeKey(.tab, modifierFlags: .shift)
                if try focused() { return }
            }
            XCTFail("Tab must visibly focus the numbered link")
        }
        let moves: [(XCUIKeyboardKey, XCUIElement)] = [(.downArrow, next), (.upArrow, lake)]
        for (key, destination) in moves {
            try tabToLink()
            app.typeKey(key, modifierFlags: [])
            try waitUntil("Arrows should move the selected row") { destination.isSelected }
            app.typeKey(" ", modifierFlags: [])
            XCTAssertTrue(app.buttons["preview.more"].waitForExistence(timeout: 4))
            XCTAssertTrue(destination.isSelected)
            XCTAssertFalse(try focused())
            app.typeKey(" ", modifierFlags: [])
            XCTAssertTrue(app.buttons["preview.more"].waitForNonExistence(timeout: 3))
        }
        try tabToLink()
        app.typeKey(" ", modifierFlags: [])
        app.assertSettingsPart("keyboard.keys")
    }

    func testSpaceDoesNotReplaceVisiblePreviewPane() throws {
        let app = try launch("history", "light")
        defer { finish(app) }
        let lake = slot(app, 1, "alpine lake")
        let split = app.descendants(matching: .any)["Resize preview"]
        XCTAssertTrue(lake.waitForExistence(timeout: 10))
        lake.click()
        XCTAssertTrue(split.waitForExistence(timeout: 5))
        let preview = app.buttons["preview.info"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        app.typeKey(" ", modifierFlags: [])
        XCTAssertFalse(split.waitForNonExistence(timeout: 1))
        XCTAssertGreaterThan(preview.frame.minX, split.frame.midX)
    }

    private func control(_ root: XCUIElement, _ id: String,
                         file: StaticString = #filePath, line: UInt = #line) throws -> XCUIElement {
        let item = root.descendants(matching: .any)[id]
        guard item.waitForExistence(timeout: 5) else {
            if let app = root as? XCUIApplication { recordControls(app, context: "missing " + id) }
            XCTFail("Missing \(id)", file: file, line: line)
            throw Failure.missingControl
        }
        return item
    }

    private func displayed(_ element: XCUIElement) -> String {
        element.label + " " + (element.value as? String ?? "")
    }

    func testPreviewToolbarAndSingleToneTransform() throws {
        for theme in ["light", "dark"] {
            let app = try launch("history", theme, arguments: ["--fixture-gallery", "--debug-allow-screen-capture"])
            defer { finish(app) }
            let paste = try control(app, "preview.paste")
            let plain = try control(app, "preview.plain")
            let transform = try control(app, "preview.transform")
            let title = try control(app, "preview.title")
            let info = try control(app, "preview.info")
            let edit = try control(app, "preview.edit")
            XCTAssertLessThan(title.frame.maxX, edit.frame.midX)
            XCTAssertLessThan(edit.frame.midX, info.frame.midX)
            XCTAssertEqual(info.frame.height, 26, accuracy: 2)
            XCTAssertEqual(info.frame.midY, edit.frame.midY, accuracy: 1)
            for item in [paste, plain, transform] {
                XCTAssertTrue(item.isEnabled && item.isHittable)
                XCTAssertEqual(item.frame.height, 28, accuracy: 2)
                XCTAssertEqual(item.frame.midY, paste.frame.midY, accuracy: 1)
            }
            XCTAssertEqual(plain.frame.minX - paste.frame.maxX, 7, accuracy: 2)
            XCTAssertEqual(transform.frame.minX - plain.frame.maxX, 7, accuracy: 2)
            // Measure only this synthetic button. Sample clear background above the glyphs.
            let bitmap = try XCTUnwrap(NSBitmapImageRep(data: transform.screenshot().pngRepresentation))
            let y = bitmap.pixelsHigh * 4 / 5
            let colors = try [0.20, 0.54, 0.88].map { fraction in
                try XCTUnwrap(bitmap.colorAt(x: Int(CGFloat(bitmap.pixelsWide) * fraction), y: y)?
                    .usingColorSpace(.sRGB))
            }
            for color in colors {
                XCTAssertGreaterThan(color.alphaComponent, 0.95)
                XCTAssertLessThan(abs(color.blueComponent - color.redComponent), 0.14,
                                  "A colored segment appeared behind Transform or its disclosure arrow")
                XCTAssertEqual(color.greenComponent, colors[0].greenComponent, accuracy: 0.12)
            }
            transform.click()
            let terminal = app.previewTransformPin("Restore terminal layout")
            app.typeKey(.escape, modifierFlags: [])
            XCTAssertTrue(terminal.waitForNonExistence(timeout: 3))
            info.click()
            let done = try control(app, "preview.info.done")
            XCTAssertTrue(done.isHittable)
            done.click()
            XCTAssertTrue(done.waitForNonExistence(timeout: 3))
        }
    }

    func testProxyPreviewDispatchAndLifetime() throws {
        let app = try launch("proxy-history", "dark", arguments: ["--fixture-gallery"])
        defer { finish(app) }
        let link = try control(app, "preview.proxy")
        let remaining = try control(app, "preview.retention")
        let paste = try control(app, "preview.paste")
        XCTAssertTrue(link.isHittable && link.isEnabled)
        XCTAssertEqual(link.label, "Go to Folder")
        XCTAssertTrue(displayed(remaining).contains("left"))
        XCTAssertLessThan(link.frame.midX, remaining.frame.midX)
        XCTAssertLessThan(link.frame.maxY, paste.frame.minY)
        link.click()
        XCTAssertTrue(app.descendants(matching: .any)["fixture.folder"].waitForExistence(timeout: 3))
    }

    func testMissingOriginalRemainsVisibleAndCanBeLocated() throws {
        for (status, title) in [("inBin", "Original in Bin"), ("deleted", "Original deleted"),
                                ("unavailable", "Original file unavailable")] {
            let app = try launch("proxy-history", "light",
                                 arguments: ["--fixture-gallery", "--fixture-original", status])
            defer { finish(app) }
            let locate = try control(app, "preview.locate")
            let clip = try control(app, "history.row.unnumbered")
            XCTAssertTrue(clip.label.contains("EveningSail.mp4"))
            XCTAssertLessThanOrEqual(clip.frame.height, 42,
                                     "Keep the filename and availability on two lines without an orphaned extension")
            XCTAssertTrue(app.staticTexts[title].exists)
            XCTAssertFalse(app.buttons["preview.paste"].exists)
            XCTAssertTrue(locate.isEnabled && locate.isHittable)
            XCTAssertFalse(app.buttons["preview.proxy"].exists, "One button finds a missing original")
            let retention = try control(app, "preview.retention")
            XCTAssertGreaterThan(retention.frame.minY, locate.frame.maxY, "The footer carries the expiry")
            checkPreviewAction(locate, width: 122)
            locate.click()
            XCTAssertTrue(app.descendants(matching: .any)["fixture.locate"].waitForExistence(timeout: 3))
        }
    }

    func testMarkdownViewerSwitchAndEditorControls() throws {
        let app = try launch("markdown-preview", "light", arguments: ["--fixture-gallery"])
        defer { finish(app) }
        let mode = try control(app, "preview.markdown.mode")
        let label = try control(app, "preview.markdown.label")
        let raw = app.descendants(matching: .any)["Raw"]
        let rendered = app.descendants(matching: .any)["Preview"]
        let edit = try control(app, "preview.edit")
        let retention = try control(app, "preview.retention")
        XCTAssertTrue(displayed(retention).contains("left"))
        XCTAssertLessThan(edit.frame.maxY, mode.frame.minY)
        XCTAssertLessThan(label.frame.maxX, mode.frame.minX)
        XCTAssertEqual(mode.frame.midY, label.frame.midY, accuracy: 3)
        XCTAssertTrue(raw.exists && rendered.exists && raw.isHittable)
        raw.click()
        let block = try control(app, "preview.source")
        XCTAssertGreaterThan(block.frame.minY, mode.frame.maxY)
        XCTAssertLessThan(block.frame.minX, raw.frame.minX)
        rendered.click()
        XCTAssertTrue(block.waitForNonExistence(timeout: 3))
        edit.click()
        let toolbar = try control(app, "preview.editor.mode")
        let undo = try control(app, "preview.editor.undo")
        let bold = try control(app, "preview.editor.bold")
        XCTAssertEqual(undo.frame.midY, bold.frame.midY, accuracy: 1)
        XCTAssertEqual(undo.frame.midY, toolbar.frame.midY, accuracy: 3)
        XCTAssertLessThan(undo.frame.maxX, bold.frame.minX)
        XCTAssertLessThan(bold.frame.maxX, toolbar.frame.minX)
        XCTAssertTrue(bold.isEnabled)
        rendered.click()
        try waitUntil("Markdown commands should be disabled while rendering") { !bold.isEnabled }
        raw.click()
        try waitUntil("Raw mode re-enables editing") { bold.isEnabled }
        try control(app, "preview.editor.cancel").click()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
    }

    func testCodeBlockInsetAndSelectionOnOpen() throws {
        let app = try launch("code-preview", "dark", arguments: ["--fixture-gallery"])
        defer { finish(app) }
        let block = try control(app, "preview.source")
        let split = try control(app, "Resize preview")
        let summary = try control(app, "preview.summary")
        let info = try control(app, "preview.info")
        XCTAssertGreaterThanOrEqual(block.frame.minX - split.frame.midX, 14)
        XCTAssertGreaterThanOrEqual(block.frame.minY - info.frame.maxY, 8)
        XCTAssertLessThan(block.frame.maxY, summary.frame.minY)
        XCTAssertFalse(app.descendants(matching: .any)["preview.markdown.mode"].exists)
        XCTAssertTrue(try control(app, "preview.transform").isHittable)
    }

    func testColorSwatchFormatRowsAndSelectedItemStayVisible() throws {
        let app = try launch("color-preview", "dark", arguments: ["--fixture-gallery"])
        defer { finish(app) }
        let swatch = try control(app, "preview.color.sample")
        var bottom = swatch.frame.maxY
        let formats = try ["HEX", "RGB", "HSL", "HSV", "CMYK"].map { try control(app, "preview.color." + $0) }
        for item in formats {
            XCTAssertTrue(item.isHittable && item.isEnabled)
            XCTAssertGreaterThanOrEqual(item.frame.minY, bottom - 0.5)
            XCTAssertEqual(item.frame.minX, swatch.frame.minX, accuracy: 3)
            XCTAssertEqual(item.frame.width, swatch.frame.width, accuracy: 4)
            bottom = item.frame.maxY
        }
        let selected = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'history.row.' AND label CONTAINS '#0A84FF'")
        ).firstMatch
        XCTAssertTrue(selected.waitForExistence(timeout: 3) && selected.isHittable)
        XCTAssertLessThan(selected.frame.midX, try control(app, "Resize preview").frame.midX)
        XCTAssertLessThan(bottom, try control(app, "preview.paste").frame.minY)
    }

    func testOtherTransformsChangesTheLiveReviewAndKeepsOriginal() throws {
        let app = try launch("terminal-review", "dark")
        defer { finish(app) }
        let title = try control(app, "transform.title")
        XCTAssertTrue(displayed(title).contains("Restore terminal layout"))
        func originalText() throws -> String {
            let frame = try control(app, "transform.original")
            let text = frame.staticTexts.firstMatch
            guard text.waitForExistence(timeout: 3) else { throw Failure.missingControl }
            let content = displayed(text)
            XCTAssertTrue(content.contains("Finished") && content.contains("Verified"))
            return content
        }
        let original = try originalText()
        let cancel = try control(app, "transform.cancel")
        try control(app, "transform.other").click()
        let alternate = app.menuItems["Trim & collapse whitespace"]
        XCTAssertTrue(alternate.waitForExistence(timeout: 3))
        alternate.click()
        try waitUntil("The new review must use the chosen transform") {
            title.exists && self.displayed(title).contains("Trim")
        }
        XCTAssertTrue(try originalText() == original, "The original input must survive changing transforms")
        XCTAssertFalse(app.descendants(matching: .any)["transform.width"].exists)
        XCTAssertTrue(cancel.isHittable)
        cancel.click()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 4))
    }

    func testColorReviewShowsApproximationDuringConfirmation() throws {
        let app = try launch("color-review", "light")
        defer { finish(app) }
        let note = try control(app, "transform.note")
        let replace = try control(app, "transform.replace")
        let use = try control(app, "transform.use")
        let choice = try control(app, "transform.other")
        XCTAssertTrue(displayed(note).contains("CMYK"))
        XCTAssertTrue(displayed(note).contains("profile"))
        XCTAssertLessThan(choice.frame.maxX, replace.frame.minX)
        XCTAssertEqual(replace.frame.midY, use.frame.midY, accuracy: 1)
        XCTAssertEqual(replace.frame.height, use.frame.height, accuracy: 1)
        replace.click()
        let confirm = try control(app, "transform.confirm")
        XCTAssertFalse(use.exists || choice.exists)
        XCTAssertTrue(displayed(note).contains("CMYK"))
        XCTAssertTrue(confirm.isHittable)
        try control(app, "transform.back").click()
        XCTAssertTrue(replace.waitForExistence(timeout: 3))
    }

    func testAcknowledgementsKeepTheDesignsLicenseCard() throws {
        let app = try launch("about", "dark")
        defer { finish(app) }
        let open = app.buttons["Acknowledgements"]
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.click()
        let window = app.windows["Acknowledgements"]
        let card = try control(window, "licenses.text")
        let subtitle = window.staticTexts
            .matching(NSPredicate(format: "value BEGINSWITH 'CopyFrost uses'")).firstMatch
        XCTAssertTrue(subtitle.exists)
        // The design's distance from the title to the subtitle, under the shorter macOS title bar.
        XCTAssertEqual(subtitle.frame.midY - window.frame.minY, 45.5, accuracy: 1.5)
        XCTAssertEqual(card.frame.minX - window.frame.minX, 21, accuracy: 1)
        XCTAssertEqual(card.frame.width, 581, accuracy: 1)
        XCTAssertEqual(card.frame.height, 303, accuracy: 1.5)
    }

    func testTransformReviewsLinkToTheirSettings() throws {
        for (scene, popup) in [("color-review", "transform.format"), ("terminal-review", "transform.width")] {
            let app = try launch(scene, "dark")
            let link = try control(app, "transform.settings")
            let picker = try control(app, popup)
            XCTAssertEqual(link.frame.midY, picker.frame.midY, accuracy: 2)
            XCTAssertLessThan(link.frame.maxX, picker.frame.minX)
            link.click()
            app.assertSettingsPart("transforms.format")
            finish(app)
        }
    }

    func testSettingsSidebarAndRecordingRequestAreIndependent() throws {
        let app = try launch("settings-general", "light")
        defer { finish(app) }
        let sections = ["general", "view", "activities", "filters", "transforms", "capture", "cleanup", "security",
                        "keyboard", "permissions", "telemetry", "logs"]
        let buttons = try sections.map { try control(app, "settings.section." + $0) }
            .sorted { $0.frame.minY < $1.frame.minY }
        XCTAssertEqual(buttons.map(\.identifier), sections.map { "settings.section." + $0 })
        let view = try XCTUnwrap(buttons.firstIndex { $0.identifier == "settings.section.view" })
        let capture = try XCTUnwrap(buttons.firstIndex { $0.identifier == "settings.section.capture" })
        let frames = buttons.map(\.frame)
        for (previous, next) in zip(frames, frames.dropFirst()) {
            XCTAssertEqual(previous.minX, next.minX, accuracy: 1)
            XCTAssertEqual(previous.width, next.width, accuracy: 1)
            XCTAssertEqual(previous.height, 36, accuracy: 2)
            XCTAssertEqual(next.minY - previous.maxY, 3, accuracy: 1)
        }
        XCTAssertTrue(buttons.last?.isHittable == true)
        buttons[view].click()
        app.assertSettingsPart("view.layout")
        XCTAssertTrue(try control(app, "view.preview-pane").exists)
        XCTAssertGreaterThan(capture, view)
        for _ in view..<capture { app.typeKey(.downArrow, modifierFlags: []) }
        app.assertSettingsPart("capture.limits")
        let limit = try control(app, "capture.limit")
        XCTAssertLessThan(buttons[capture].frame.maxX, limit.frame.minX)
        try control(app, "settings.section.permissions").click()
        app.assertSettingsPart("permissions.macos")
        let request = try control(app, "permissions.request.recording")
        let review = try control(app, "permissions.review.recording")
        let called = app.descendants(matching: .any)["fixture.recording"]
        XCTAssertFalse(called.exists)
        XCTAssertTrue(request.isEnabled && review.isEnabled)
        XCTAssertLessThan(request.frame.midX, review.frame.midX)
        try bringIntoView(request, in: app)
        request.click()
        XCTAssertTrue(called.waitForExistence(timeout: 3))
    }

    func testMaskedMenuKeepsPinOrderAndRestoresVisibleSlots() throws {
        let app = try launch("menu", "dark", arguments: ["--fixture-recording", "--fixture-mask"])
        defer { finish(app) }
        let second = slot(app, 2, "Protected item", pinned: true)
        let first = slot(app, 1, "Protected item")
        XCTAssertTrue(second.waitForExistence(timeout: 6) && first.exists)
        XCTAssertLessThan(second.frame.midY, first.frame.midY)
        XCTAssertFalse(row(app, "Field Notes").exists || row(app, "alpine lake").exists)
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(".", modifierFlags: .command)
        let unpin = app.menuItems["Unpin"]
        XCTAssertTrue(unpin.waitForExistence(timeout: 4))
        XCTAssertFalse(app.menuItems["Copy without pasting"].exists || app.menuItems["Copy original"].exists)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(unpin.waitForNonExistence(timeout: 3))
        let mask = try toggle(app, "Mask records")
        mask.click()
        let revealed = slot(app, 2, "river bend", pinned: true)
        XCTAssertTrue(revealed.waitForExistence(timeout: 5))
        XCTAssertLessThan(revealed.frame.midY, slot(app, 1, "alpine lake").frame.midY)
        XCTAssertTrue(app.descendants(matching: .any)["recording.warning"].exists)
    }

    func testMenuTransformOpensReviewAndMaskedRowsHideTransformChoices() throws {
        let app = try launch("menu", "dark")
        defer { finish(app) }
        let wand = app.descendants(matching: .any).matching(identifier: "menu.transform").firstMatch
        XCTAssertTrue(wand.waitForExistence(timeout: 7))
        let mask = try toggle(app, "Mask records")
        mask.click()
        XCTAssertTrue(wand.waitForNonExistence(timeout: 4))
        let maskedActions = app.descendants(matching: .any).matching(identifier: "menu.row.more")
        XCTAssertEqual(maskedActions.count, 5)
        mask.click()
        XCTAssertTrue(wand.waitForExistence(timeout: 5))
        XCTAssertEqual(wand.frame.width, 22, accuracy: 3)
        wand.click()
        let choice = app.menuItems["Restore terminal layout"]
        XCTAssertTrue(choice.waitForExistence(timeout: 4))
        choice.click()
        let title = try control(app, "transform.title")
        XCTAssertTrue(displayed(title).contains("Restore terminal layout"))
        let source = try control(app, "transform.original").staticTexts.firstMatch
        XCTAssertTrue(source.waitForExistence(timeout: 3))
        XCTAssertTrue(displayed(source).contains("river bend"))
        try control(app, "transform.cancel").click()
        XCTAssertTrue(title.waitForNonExistence(timeout: 4))
    }

    func testMixedProxyMenuKeepsFivePasteAndPinPositions() throws {
        let app = try launch("proxies", "light", arguments: ["--fixture-gallery", "--fixture-state", "after"])
        defer { finish(app) }
        XCTAssertTrue(row(app, "In Bin").waitForExistence(timeout: 10))
        let buttons = app.buttons.allElementsBoundByIndex
        let paste = buttons.filter { $0.label == "Paste" || $0.identifier == "menu.proxy.paste" }
        let folder = buttons.filter { ["menu.proxy.locate", "menu.proxy.finder"].contains($0.identifier) }
        XCTAssertEqual(paste.count, 5)
        XCTAssertEqual(folder.count, 4)
        XCTAssertEqual(paste.filter(\.isEnabled).count, 2)
        XCTAssertEqual(paste.filter { !$0.isEnabled }.count, 3)
        let column = try XCTUnwrap(paste.first?.frame.midX)
        for button in paste { XCTAssertEqual(button.frame.midX, column, accuracy: 2) }
        for item in folder { XCTAssertLessThan(item.frame.maxX, column) }
        let pin = buttons.filter { ["Pin", "Unpin"].contains($0.label) }
        XCTAssertEqual(pin.count, 5)
        let pinColumn = try XCTUnwrap(pin.first?.frame.midX)
        XCTAssertGreaterThan(pinColumn, column)
        for item in pin { XCTAssertEqual(item.frame.midX, pinColumn, accuracy: 2) }
    }

    private func containsPhoto(_ clip: XCUIElement) -> Bool {
        guard let bitmap = NSBitmapImageRep(data: clip.screenshot().pngRepresentation) else { return false }
        let unit = CGFloat(bitmap.pixelsWide) / max(clip.frame.width, 1)
        // Sample only the artwork, excluding the shortcut badge and the filename.
        let end = min(bitmap.pixelsWide, Int(50 * unit))
        var dark = 0, warm = 0
        for x in stride(from: Int(28 * unit), to: end, by: 2) {
            for y in stride(from: 0, to: bitmap.pixelsHigh, by: 2) {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if color.redComponent < 0.26 && color.blueComponent > color.redComponent + 0.06 { dark += 1 }
                if color.redComponent > 0.82 && color.greenComponent > 0.5 &&
                    color.greenComponent > color.blueComponent + 0.04 &&
                    color.blueComponent < color.redComponent - 0.16 { warm += 1 }
            }
        }
        return dark > 12 && warm > 7
    }

    func testFilteredThumbnailsAreRenderedAtAllThreeDensities() throws {
        for scene in ["image-compact", "image-preview", "image-rich"] {
            let app = try launch(scene, "light", arguments: ["--fixture-gallery", "--debug-allow-screen-capture"])
            defer { finish(app) }
            let image = try control(app, "history.row.4")
            let sibling = try control(app, "history.row.9")
            XCTAssertTrue(image.isHittable && sibling.isHittable)
            try waitUntil("Missing selected-row thumbnail in \(scene)") { containsPhoto(image) }
            try waitUntil("Missing second thumbnail in \(scene)") { containsPhoto(sibling) }
        }
    }

    private func photoPin(_ app: XCUIApplication, row: XCUIElement, label: String) throws -> XCUIElement {
        let bounds = row.frame
        let matches = app.buttons.matching(identifier: "history.row.pin").allElementsBoundByIndex.filter {
            $0.label == label && $0.frame.midY >= bounds.minY && $0.frame.midY <= bounds.maxY
        }
        XCTAssertEqual(matches.count, 1)
        let button = try XCTUnwrap(matches.first)
        XCTAssertTrue(button.isEnabled && button.isHittable)
        XCTAssertEqual(button.frame.width, 22, accuracy: 1)
        XCTAssertEqual(button.frame.height, 23, accuracy: 1)
        return button
    }

    private func checkOriginalPhotoPin(_ button: XCUIElement) throws {
        // The reference is a diagonal thumbtack without an enclosing circle. Inspect only
        // the synthetic control. The two opposite corner regions exclude the pin itself.
        let image = try XCTUnwrap(NSBitmapImageRep(data: button.screenshot().pngRepresentation))
        var amber = 0, ring = 0
        for y in 0..<image.pixelsHigh {
            for x in 0..<image.pixelsWide {
                let dx = (CGFloat(x) + 0.5) * 22 / CGFloat(image.pixelsWide) - 11
                let dy = (CGFloat(y) + 0.5) * 23 / CGFloat(image.pixelsHigh) - 11.5
                guard abs(dx) <= 8.5, abs(dy) <= 8.5,
                      let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      color.redComponent > 0.56, color.redComponent - color.greenComponent > 0.15,
                      color.greenComponent - color.blueComponent > 0.18 else { continue }
                amber += 1
                if dx * dy > 9, hypot(dx, dy) > 5.9 { ring += 1 }
            }
        }
        XCTAssertGreaterThan(amber, 12, "The selected photo must show a filled amber pin")
        XCTAssertLessThanOrEqual(ring, 1, "The pin must not be enclosed by a circular ring")
    }

    func testPinnedPhotoKeepsNumberAndSelectionAcrossRefresh() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("history", theme)
            defer { finish(app) }
            let photo = try control(app, "history.row.4")
            photo.click()
            let title = try control(app, "preview.title")
            try waitUntil("The photo must be selected") { self.displayed(title).contains("Evening sail") }
            let before = try photoPin(app, row: photo, label: "Pin").frame.midX
            app.typeKey("p", modifierFlags: .command)
            let first = try control(app, "history.row.1")
            let unpinned = try control(app, "history.row.2")
            try waitUntil("The pin must move after the first pin, before regular rows, with its shortcut intact") {
                photo.exists && photo.label.contains("Pinned,") && first.frame.midY < photo.frame.midY &&
                    photo.frame.midY < unpinned.frame.midY && self.displayed(title).contains("Evening sail")
            }
            let expiry = try control(app, "preview.retention")
            XCTAssertTrue(displayed(expiry).contains("Pinned"))
            let selected = try photoPin(app, row: photo, label: "Unpin")
            XCTAssertEqual(selected.frame.midX, before, accuracy: 1)
            try checkOriginalPhotoPin(selected)
            selected.click()
            try waitUntil("Unpin restores the original position and shortcut") {
                photo.exists && photo.label.hasPrefix("Item 4,") && !photo.label.contains("Pinned,") &&
                    unpinned.frame.midY < photo.frame.midY && self.displayed(title).contains("Evening sail")
            }
            XCTAssertEqual(try photoPin(app, row: photo, label: "Pin").frame.midX, before, accuracy: 1)
        }
    }

    func testKeyboardMenuTransformUsesTheSelectedRow() throws {
        for manual in [false, true] {
            let flags = manual ? ["--fixture-match", "manualCopy"] : []
            let menuApp = try launch("menu", manual ? "dark" : "light", arguments: ["--fixture-gallery"] + flags)
            let first = try control(menuApp, "menu.row.1")
            let title = manual ? "Copy original" : "Copy without pasting"
            let copy = menuApp.menuItems[title]
            first.rightClick()
            XCTAssertTrue(copy.waitForExistence(timeout: 4) && copy.isEnabled && copy.isHittable)
            menuApp.typeKey(.escape, modifierFlags: [])
            XCTAssertTrue(copy.waitForNonExistence(timeout: 3))
            first.click()
            menuApp.typeKey(".", modifierFlags: .command)
            XCTAssertTrue(menuApp.menuItems["Unpin"].waitForExistence(timeout: 4))
            XCTAssertTrue(copy.exists && copy.isEnabled && copy.isHittable, title)
            XCTAssertFalse(menuApp.menuItems[manual ? "Copy without pasting" : "Copy original"].exists)
            menuApp.typeKey("c", modifierFlags: [])
            menuApp.typeKey(.return, modifierFlags: [])
            XCTAssertTrue(menuApp.wait(for: .notRunning, timeout: 5), "The fixture exits on delivery.")
        }
        let app = try launch("menu", "dark")
        defer { finish(app) }
        let pinned = slot(app, 2, "river bend", pinned: true)
        XCTAssertTrue(pinned.waitForExistence(timeout: 7))
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(".", modifierFlags: .command)
        let menu = app.menuItems["Transform"]
        XCTAssertTrue(menu.waitForExistence(timeout: 4))
        menu.hover()
        let terminal = app.menuItems["Restore terminal layout"]
        XCTAssertTrue(terminal.waitForExistence(timeout: 4))
        terminal.click()
        let source = try control(app, "transform.original").staticTexts.firstMatch
        XCTAssertTrue(source.waitForExistence(timeout: 3))
        XCTAssertTrue(displayed(source).contains("river bend"))
        try control(app, "transform.cancel").click()
    }

    func testLockedHistoryHidesControlsAndExplainsCaptureSuspension() throws {
        let app = try launch("history", "light", arguments: ["--fixture-locked"])
        defer { finish(app) }
        let status = try control(app, "history.lock.status")
        let unlock = try control(app, "history.unlock")
        XCTAssertTrue(displayed(status).contains("Nothing is saved while locked."))
        XCTAssertTrue(unlock.isHittable && unlock.isEnabled)
        XCTAssertGreaterThanOrEqual(unlock.frame.height, 28)
        XCTAssertFalse(row(app, "alpine lake").exists)
        XCTAssertFalse(app.descendants(matching: .any)["history.search"].exists)
        XCTAssertFalse(app.buttons["preview.paste"].exists)
        XCTAssertFalse(app.buttons["history.captureSettings"].exists)
        XCTAssertFalse(app.buttons["history.numberedShortcuts"].exists)
    }

    func testLargeMenuCommandsRemainFullHeight() throws {
        let app = try launch("menu", "dark", arguments: ["--fixture-gallery"])
        defer { finish(app) }
        let pause = try control(app, "menu.action.pause.fill")
        let lock = try control(app, "menu.action.lock.fill")
        let settings = try control(app, "menu.action.gearshape")
        for item in [pause, lock, settings] {
            XCTAssertEqual(item.frame.height, 53, accuracy: 2)
            XCTAssertEqual(item.frame.width, pause.frame.width, accuracy: 2)
            XCTAssertTrue(item.isHittable)
        }
        XCTAssertLessThan(pause.frame.maxX, lock.frame.minX)
        XCTAssertLessThan(lock.frame.maxX, settings.frame.minX)
    }

    func testNoticesShareOneSummaryAndOpenReview() throws {
        for (state, count) in [("before", 2), ("after", 1)] {
            let app = try launch("notices", "dark", arguments: ["--fixture-gallery", "--fixture-state", state])
            defer { finish(app) }
            let title = try control(app, "notices.title")
            let summary = try control(app, "notices.summary")
            XCTAssertTrue(displayed(title).contains("Folder access needed"))
            XCTAssertTrue(displayed(summary).contains("\(count) unresolved alert"))
            XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "notices.summary").count, 1)
            XCTAssertLessThan(title.frame.maxY, summary.frame.midY)
            try control(app, "notices.review").click()
            let done = try control(app, "notices.done")
            XCTAssertTrue(done.isHittable)
            done.click()
            XCTAssertTrue(done.waitForNonExistence(timeout: 4))
            XCTAssertTrue(summary.exists)
        }
    }

    func testRecordingWarningLinksToPrivacySettingsWithoutLockingHistory() throws {
        let app = try launch("history", "dark", arguments: ["--fixture-recording"])
        defer { finish(app) }
        let warning = try control(app, "recording.warning")
        let settings = try control(app, "recording.settings")
        XCTAssertTrue(displayed(warning).contains("Screen recording detected"))
        XCTAssertTrue(slot(app, 1, "alpine lake").exists)
        XCTAssertFalse(app.descendants(matching: .any)["recording.masked"].exists)
        XCTAssertFalse(app.buttons["history.unlock"].exists)
        XCTAssertGreaterThan(settings.frame.minX, warning.frame.maxX)
        settings.click()
        XCTAssertTrue(app.descendants(matching: .any)["fixture.recording-settings"].waitForExistence(timeout: 3))
    }

    func testAudioWaveformStartsPausedAndClearsWithSelection() throws {
        let app = try launch("audio-preview", "light")
        defer { finish(app) }
        let envelope = app.loadedPreview("preview.audio.waveform")
        let play = try control(app, "preview.playback")
        XCTAssertEqual(play.label, "Play")
        XCTAssertLessThan(envelope.frame.maxY, play.frame.minY)
        XCTAssertEqual(envelope.frame.height, 32, accuracy: 2)
        XCTAssertFalse(try control(app, "preview.audio.restart").isEnabled)
        try control(app, "history.row.2").click()
        XCTAssertTrue(envelope.waitForNonExistence(timeout: 4))
        XCTAssertFalse(app.buttons["preview.audio.restart"].exists)
    }

    func testAboutShowsGPLNoticeAndLicenseButton() throws {
        let app = try launch("about", "light")
        defer { finish(app) }
        let license = try control(app, "about.license")
        let button = app.buttons["License"]
        XCTAssertTrue(button.exists && button.isHittable)
        XCTAssertTrue(displayed(license).contains("GNU GPL v3 or later"))
        XCTAssertLessThan(button.frame.maxY, license.frame.minY)
        XCTAssertLessThan(license.frame.maxY, app.windows.firstMatch.frame.maxY)
    }

    func testReboundSpacePeekRespectsSearchText() throws {
        let app = try launch("keyboard", "dark", arguments: ["--fixture-shift-peek"])
        defer { finish(app) }
        let search = try control(app, "history.search")
        search.click()
        app.typeKey(" ", modifierFlags: .shift)
        let more = try control(app, "preview.more")
        XCTAssertTrue(more.isHittable)
        app.typeKey(" ", modifierFlags: .shift)
        XCTAssertTrue(more.waitForNonExistence(timeout: 3))
        search.click()
        search.typeText("alpine")
        app.typeKey(" ", modifierFlags: .shift)
        search.typeText("lake")
        XCTAssertEqual(search.value as? String, "alpine lake")
        XCTAssertFalse(more.exists)
    }

    func testPasteOnClickOmitsRowPasteWhileKeepingLocationAndPin() throws {
        let app = try launch("proxies", "light", arguments: [
            "--fixture-gallery", "--fixture-state", "after", "--fixture-paste-click"
        ])
        defer { finish(app) }
        XCTAssertTrue(row(app, "In Bin").waitForExistence(timeout: 6))
        let items = app.buttons.allElementsBoundByIndex
        XCTAssertTrue(items.allSatisfy { $0.label != "Paste" && $0.identifier != "menu.proxy.paste" })
        let locations = items.filter { ["menu.proxy.locate", "menu.proxy.finder"].contains($0.identifier) }
        XCTAssertEqual(locations.count, 4)
        XCTAssertTrue(locations.allSatisfy { $0.isEnabled && $0.isHittable })
        XCTAssertEqual(items.filter { ["Pin", "Unpin"].contains($0.label) }.count, 5)
    }

    func testUnavailableProxyCanBeSelectedBeforeLocatingIt() throws {
        let app = try launch("proxy-history", "dark", arguments: ["--fixture-gallery", "--fixture-original", "deleted"])
        defer { finish(app) }
        let ordinary = try control(app, "history.row.1")
        ordinary.click()
        XCTAssertTrue(try control(app, "preview.paste").isHittable)
        XCTAssertTrue(app.buttons["history.numberedShortcuts"].isHittable)
        let deleted = row(app, "Deleted")
        deleted.click()
        let locate = try control(app, "preview.locate")
        XCTAssertTrue(locate.isHittable)
        XCTAssertFalse(app.buttons["history.numberedShortcuts"].exists)
        XCTAssertFalse(app.buttons["history.captureSettings"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["fixture.locate"].exists)
        XCTAssertFalse(try control(app, "history.proxy.paste").isEnabled)
        locate.click()
        XCTAssertTrue(app.descendants(matching: .any)["fixture.locate"].waitForExistence(timeout: 3))
    }

    func testCountdownUsesSingleUnitsAndProtectedPreviewHidesContents() throws {
        let app = try launch("expiration", "light", arguments: ["--fixture-gallery"])
        defer { finish(app) }
        let remaining = try control(app, "preview.retention")
        let correction = try control(app, "preview.correctSecret")
        XCTAssertTrue(displayed(remaining).contains("left 5 min"))
        XCTAssertFalse(displayed(remaining).contains("sec"))
        XCTAssertTrue(correction.isHittable)
        XCTAssertFalse(row(app, "Synthetic countdown").exists)
        XCTAssertFalse(app.descendants(matching: .any)["preview.transform"].exists)
        let reveal = try control(app, "preview.reveal")
        XCTAssertGreaterThan(reveal.frame.width, 68)
        XCTAssertEqual(reveal.frame.midY, correction.frame.midY, accuracy: 3)
        try control(app, "history.row.1").click()
        try waitUntil("A protected item must show its own remaining duration") {
            self.displayed(remaining).contains("left 29 days")
        }
        try control(app, "history.row.3").click()
        try waitUntil("A shorter deadline must use the major unit") {
            self.displayed(remaining).contains("left 2 hours")
        }
        XCTAssertTrue(correction.isHittable)
    }

    func testStripOverflowCuesCanScrollForwardAndBackWithoutRenumbering() throws {
        let app = try launch("media-strip", "dark",
                             arguments: ["--fixture-gallery", "--fixture-strip-rows", "2"])
        defer { finish(app) }
        let first = try control(app, "strip.row.1")
        let next = try control(app, "strip.next")
        let previous = app.buttons["strip.previous"]
        XCTAssertFalse(previous.exists)
        XCTAssertTrue(first.label.contains("Pinned,"))
        next.click()
        XCTAssertTrue(previous.waitForExistence(timeout: 4))
        try waitUntil("Scroll must expose another set of records") { !first.exists || !first.isHittable }
        previous.click()
        XCTAssertTrue(previous.waitForNonExistence(timeout: 5))
        XCTAssertTrue(first.exists && first.isHittable && first.label.contains("Pinned,"))
        XCTAssertTrue(try control(app, "strip.row.9").isHittable)
        XCTAssertFalse(app.descendants(matching: .any)["strip.row.10"].exists)
    }

    func testAuthenticationOnOpenMakesNoCaptureSuspensionClaim() throws {
        let app = try launch("history", "dark", arguments: ["--fixture-gate-only"])
        defer { finish(app) }
        let status = try control(app, "history.lock.status")
        XCTAssertTrue(displayed(status).contains("unlock history"))
        XCTAssertFalse(displayed(status).contains("suspended"))
        XCTAssertFalse(row(app, "alpine lake").exists)
        XCTAssertTrue(try control(app, "history.unlock").isHittable)
    }

    func testProtectedPreviewShowsNeverOrPinnedAndConcealsBothUnderMask() throws {
        let app = try launch("history", "dark")
        let filter = try control(app, "history.filter.credential")
        filter.click()
        let origin = try control(app, "preview.secret.origin")
        let retention = try control(app, "preview.retention")
        XCTAssertTrue(displayed(origin).contains("Detected automatically"))
        XCTAssertTrue(displayed(retention).contains("Never"))
        XCTAssertFalse(row(app, "synthetic covered record").exists)
        app.typeKey("p", modifierFlags: .command)
        try waitUntil("A protected pin has a visible label") {
            retention.exists && self.displayed(retention).contains("Pinned")
        }
        finish(app)
        // All six rows in this gallery are protected. The relaunch must cover a secret,
        // even before the user clicks a row or supplies another authentication decision.
        let covered = try launch("expiration", "light", arguments: ["--fixture-gallery", "--fixture-mask"])
        defer { finish(covered) }
        XCTAssertTrue(try control(covered, "recording.masked").exists)
        XCTAssertTrue(try control(covered, "preview.reveal").isHittable)
        XCTAssertFalse(covered.buttons["preview.paste"].exists)
        XCTAssertFalse(row(covered, "Synthetic countdown").exists)
        XCTAssertFalse(covered.descendants(matching: .any)["preview.secret.origin"].exists)
        XCTAssertFalse(covered.descendants(matching: .any)["preview.retention"].exists)
    }

    func testSettingsAtMinimumWidthKeepsLogsAndPermissionsInsideWindow() throws {
        let app = try launch("settings-logs", "light", arguments: ["--fixture-small-settings"])
        defer { finish(app) }
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        let frame = window.frame
        XCTAssertEqual(frame.width, 680, accuracy: 3)
        let search = try control(app, "logs.search")
        let source = try control(app, "logs.source")
        let level = try control(app, "logs.level")
        let export = try control(app, "logs.export")
        for item in [search, source, level, export] {
            XCTAssertTrue(frame.insetBy(dx: -1, dy: -1).contains(item.frame))
        }
        XCTAssertFalse(search.frame.intersects(source.frame))
        XCTAssertFalse(source.frame.intersects(level.frame))
        try control(app, "settings.section.permissions").click()
        app.assertSettingsPart("permissions.macos")
        let request = try control(app, "permissions.request.recording")
        let review = try control(app, "permissions.review.recording")
        XCTAssertTrue(frame.contains(request.frame) && frame.contains(review.frame))
        XCTAssertLessThan(request.frame.maxX, review.frame.minX)
        XCTAssertFalse(app.descendants(matching: .any)["fixture.recording"].exists)
    }

    func testRestrictedTerminalResultKeepsCancelButCannotPasteOrReplace() throws {
        let app = try launch("terminal-review", "light", arguments: ["--fixture-restricted-result"])
        defer { finish(app) }
        let failure = try control(app, "transform.error")
        XCTAssertTrue(displayed(failure).contains("cannot be used"))
        XCTAssertFalse(app.buttons["transform.replace"].exists)
        XCTAssertFalse(app.buttons["transform.use"].exists)
        XCTAssertFalse(app.buttons["transform.confirm"].exists)
        let cancel = try control(app, "transform.cancel")
        XCTAssertTrue(cancel.isHittable)
        cancel.click()
        XCTAssertTrue(failure.waitForNonExistence(timeout: 4))
        XCTAssertNotEqual(app.state, .notRunning, "Cancel must dismiss the review without invoking a delivery callback")
    }

    private func checkPreviewAction(_ item: XCUIElement, width: CGFloat,
                                    height: CGFloat = 28, file: StaticString = #filePath, line: UInt = #line) {
        // Accessibility can expose a newly inserted peek button one layout pass
        // before its frame. Wait for placement, then measure the actual size.
        do {
            try waitUntil("Preview action must finish layout", file: file, line: line) {
                !item.frame.isEmpty && item.isHittable
            }
        } catch { return } // waitUntil records the failure at the originating assertion.
        let frame = item.frame
        XCTAssertEqual(frame.width, width, accuracy: 1, file: file, line: line)
        XCTAssertEqual(frame.height, height, accuracy: 1, file: file, line: line)
    }

    func testActionsHaveFixedDimensionsAcrossContentAndInlinePeek() throws {
        for scene in ["history", "markdown-preview", "code-preview", "color-preview", "peek"] {
            let flags = scene == "peek" ? ["--fixture-gallery", "--fixture-space-peek"] : ["--fixture-gallery"]
            let app = try launch(scene, "dark", arguments: flags)
            defer { finish(app) }
            let paste = try control(app, "preview.paste")
            let plain = try control(app, "preview.plain")
            let transform = try control(app, "preview.transform")
            checkPreviewAction(paste, width: 80)
            checkPreviewAction(plain, width: 104)
            checkPreviewAction(transform, width: 120)
            XCTAssertLessThanOrEqual(paste.frame.maxX, plain.frame.minX)
            XCTAssertLessThanOrEqual(plain.frame.maxX, transform.frame.minX)
            if scene != "peek" {
                checkPreviewAction(try control(app, "preview.info"), width: 26, height: 26)
            }
        }
    }

    func testInlinePeekHasLabeledMoreWithoutEditAndInfoTools() throws {
        let app = try launch("peek", "light", arguments: ["--fixture-gallery", "--fixture-space-peek"])
        defer { finish(app) }
        let transform = try control(app, "preview.transform")
        // Peek is still opening when its buttons first exist.
        try waitUntil("Transform should be in reach") { transform.isHittable }
        XCTAssertFalse(app.buttons["preview.edit"].exists)
        XCTAssertFalse(app.buttons["preview.info"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["preview.header.more"].exists)
        let more = try control(app, "preview.more")
        XCTAssertTrue(more.label.contains("More"))
        checkPreviewAction(more, width: 76)
        XCTAssertLessThan(transform.frame.maxX, more.frame.minX)
        more.click()
        XCTAssertTrue(app.menuItems["Unpin"].waitForExistence(timeout: 3))
        app.typeKey(.escape, modifierFlags: [])
    }

    func testProtectedInfoAndRevealUseDifferentLocations() throws {
        let app = try launch("expiration", "light", arguments: ["--fixture-gallery"])
        defer { finish(app) }
        let title = try control(app, "preview.title")
        let correction = try control(app, "preview.correctSecret")
        let reveal = try control(app, "preview.reveal")
        let info = try control(app, "preview.info")
        XCTAssertLessThan(abs(info.frame.midY - title.frame.midY), 25)
        checkPreviewAction(info, width: 26, height: 26)
        XCTAssertEqual(reveal.frame.midY, correction.frame.midY, accuracy: 3)
        XCTAssertLessThan(reveal.frame.maxX, correction.frame.minX)
        XCTAssertTrue(reveal.label.contains("Reveal"))
        XCTAssertGreaterThan(reveal.frame.width, 68)
        info.click()
        let done = try control(app, "preview.info.done")
        XCTAssertTrue(done.isHittable)
        XCTAssertFalse(row(app, "Synthetic countdown item").exists)
        for key in ["type", "origin", "expiry"] {
            XCTAssertTrue(try control(app, "preview.info.protected." + key).exists)
        }
        XCTAssertFalse(app.descendants(matching: .any)["preview.media.summary"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["preview.transform"].exists)
        done.click()
        XCTAssertTrue(done.waitForNonExistence(timeout: 4))
        XCTAssertTrue(reveal.exists && reveal.isHittable)
    }

    func testPreviewProxyHasConsistentLargeTargetAndMissingFileHelp() throws {
        for status in ["available", "inBin", "deleted"] {
            let app = try launch("proxy-history", "dark", arguments: [
                "--fixture-gallery", "--fixture-original", status
            ])
            defer { finish(app) }
            if status == "available" {
                let proxy = try control(app, "preview.proxy")
                checkPreviewAction(proxy, width: 77, height: 26)
                XCTAssertEqual(proxy.label, "Go to Folder")
            } else {
                XCTAssertTrue(try control(app, "preview.locate").isHittable)
                XCTAssertFalse(app.buttons["preview.proxy"].exists)
            }
        }
    }

    func testAboutButtonsUseEqualFixedFrames() throws {
        let app = try launch("about", "light")
        defer { finish(app) }
        let website = app.buttons["Website"]
        XCTAssertTrue(website.waitForExistence(timeout: 5))
        let items = [website, app.buttons["Source"], app.buttons["License"]]
        for item in items {
            checkPreviewAction(item, width: 94)
            XCTAssertEqual(item.frame.midY, website.frame.midY, accuracy: 1)
        }
        for (lhs, rhs) in zip(items, items.dropFirst()) {
            XCTAssertEqual(rhs.frame.minX - lhs.frame.maxX, 8, accuracy: 1)
        }
        let footer = try control(app, "about.license")
        XCTAssertLessThan(items[2].frame.maxY, footer.frame.minY)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(footer.frame))
    }

    func testModePickerMatchesViewerEditorAndSettings() throws {
        // The design's editor switch is narrower than the reader's and the one in Settings.
        for (scene, identifier, width) in [("markdown-preview", "preview.markdown.mode", CGFloat(120)),
                                           ("code-editor", "preview.editor.mode", CGFloat(114)),
                                           ("settings-view", "view.markdown", CGFloat(120))] {
            let app = try galleryApp(scene, "light")
            defer { finish(app) }
            if scene == "settings-view" { app.selectSettingsPart("view.content") }
            let control = try control(app, identifier)
            if scene == "settings-view" { try bringIntoView(control, in: app) }
            checkPreviewAction(control, width: width, height: 27)
            let raw = control.buttons["Raw"]
            let preview = control.buttons["Preview"]
            XCTAssertTrue(raw.exists && preview.exists && raw.isHittable && preview.isHittable, scene)
            XCTAssertLessThan(raw.frame.midX, preview.frame.midX)
            preview.click()
            try waitUntil("Preview should become selected in \(scene)") {
                preview.isSelected || control.value as? String == "Preview"
            }
            raw.click()
            try waitUntil("Raw should become selected in \(scene)") {
                raw.isSelected || control.value as? String == "Raw"
            }
            XCTAssertTrue(control.isHittable)
            func focusInk() -> Int {
                self.colorSamples(in: control) { $0.blueComponent - $0.redComponent > 0.32 }
            }
            XCTAssertLessThan(focusInk(), 6, "Clicking Raw must not show a focus contour")
            app.typeKey(.rightArrow, modifierFlags: [])
            try waitUntil("Keyboard navigation keeps the mode picker accessible in \(scene)") {
                preview.isSelected || control.value as? String == "Preview"
            }
            try waitUntil("Keyboard focus remains visible") { focusInk() > 10 }
            preview.click()
            try waitUntil("Clicking Preview must clear the keyboard-only contour") { focusInk() < 6 }
        }
    }

    func testCaptureSettingsContainOnlyLiveProxyOptions() throws {
        do {
            let empty = try launch("empty", "light", arguments: ["--fixture-gallery"])
            defer { finish(empty) }
            XCTAssertTrue(try control(empty, "history.search").exists)
            let capture = empty.buttons["history.captureSettings"]
            XCTAssertTrue(capture.waitForExistence(timeout: 5))
            XCTAssertEqual(capture.label.isEmpty ? capture.title : capture.label, "Capture settings")
            XCTAssertTrue(capture.isHittable && capture.isEnabled)
            let count = try control(empty, "history.itemCount")
            XCTAssertTrue(displayed(count).contains("0 items"))
            XCTAssertLessThan(count.frame.maxX, capture.frame.minX)
            XCTAssertFalse(empty.buttons["history.numberedShortcuts"].exists)
            capture.click()
            empty.assertSettingsPart("capture.limits")
            XCTAssertTrue(empty.windows["fixture.route.part.capture.limits"].waitForExistence(timeout: 5))
            XCTAssertTrue(try control(empty, "capture.limit").exists)
        }
        let app = try launch("settings-capture", "light")
        defer { finish(app) }
        let limit = try control(app, "capture.limit")
        XCTAssertTrue(limit.exists)
        let proxies = app.buttons["settings.part.capture.proxies"]
        XCTAssertTrue(proxies.waitForExistence(timeout: 5))
        XCTAssertTrue(proxies.isEnabled && proxies.isHittable)
        app.assertSettingsPart("capture.limits")
        XCTAssertFalse(app.descendants(matching: .any)["capture.proxy.large"].exists)
        proxies.click()
        app.assertSettingsPart("capture.proxies")
        XCTAssertTrue(limit.waitForNonExistence(timeout: 3))
        XCTAssertTrue(try control(app, "capture.proxy.large").exists)
        XCTAssertTrue(try control(app, "capture.proxy.media").exists)
        for id in ["capture.proxy.sample", "capture.proxy.result", "capture.proxy.simulate"] {
            XCTAssertFalse(app.descendants(matching: .any)[id].exists)
        }
        XCTAssertFalse(app.buttons["Simulate copy"].exists)
        XCTAssertFalse(app.staticTexts["Sample file"].exists)
    }

    func testProxyMenuRendersPhotoAndMovieThumbnails() throws {
        for enabled in [true, false] {
            var arguments = ["--fixture-gallery", "--debug-allow-screen-capture"]
            if !enabled { arguments.append("--fixture-no-thumbnails") }
            let app = try launch("proxies", "light", arguments: arguments)
            defer { finish(app) }
            for index in [3, 4] {
                let clip = try control(app, "menu.row.\(index)")
                if enabled {
                    try waitUntil("A verified, available menu proxy needs its media thumbnail") { containsPhoto(clip) }
                } else {
                    XCTAssertFalse(containsPhoto(clip))
                }
            }
        }
    }

    /// Keep a window or sheet from this synthetic host only. The comparison exporter
    /// accepts the named proof attachments, never XCTest's automatic desktop diagnostics.
    private func comparison(_ name: String, _ app: XCUIApplication,
                            containing target: XCUIElement) throws {
        guard Guest.isEnabled, app.state != .notRunning,
              target.exists && target.isHittable else { throw Failure.missingControl }
        let point = CGPoint(x: target.frame.midX, y: target.frame.midY)
        let surfaces: [XCUIElement.ElementType] = [.sheet, .popover, .dialog, .window]
        for kind in surfaces {
            let query = app.descendants(matching: kind)
            for candidate in query.allElementsBoundByIndex {
                let frame = candidate.frame
                guard frame.width > 175, frame.height > 100, frame.contains(point),
                      frame.minX >= 0, frame.minY >= 0 else { continue }
                let shot = candidate.screenshot()
                guard frame == candidate.frame, target.exists, target.isHittable,
                      let image = NSBitmapImageRep(data: shot.pngRepresentation),
                      image.pixelsWide >= Int(frame.width), image.pixelsHigh >= Int(frame.height) else {
                    throw Failure.missingControl
                }
                let result = XCTAttachment(screenshot: shot)
                result.name = "CopyFrostReview-" + name
                result.lifetime = .keepAlways
                add(result)
                print("Fixture window", name, Int(frame.minX), Int(frame.minY), Int(frame.width),
                      Int(frame.height), image.pixelsWide, image.pixelsHigh, kind.rawValue)
                return
            }
        }
        recordControls(app, context: "missing comparison surface " + name)
        throw Failure.missingControl
    }

    private func galleryApp(_ scene: String, _ theme: String, extra: [String] = []) throws -> XCUIApplication {
        try launch(scene, theme, arguments: ["--fixture-gallery", "--debug-allow-screen-capture"] + extra)
    }

    private func checkTransformEditorBounds(_ app: XCUIApplication) throws {
        let heading = try control(app, "transform.editor.close")
        let name = try control(app, "transform.editor.name")
        let input = try control(app, "transform.editor.sample")
        let result = try control(app, "transform.editor.output")
        let footer = try control(app, "transform.editor.save")
        // The stacked sample and result can make the page scroll. Check the top first.
        app.scrollViews.containing(.any, identifier: "transform.editor.name").firstMatch
            .scroll(byDeltaX: 0, deltaY: 1000)
        // The labels need a full line between the fixed header and the name field.
        try waitUntil("The name label needs its own line at the top of the editor") {
            name.isHittable && name.frame.minY - heading.frame.maxY >= 39
        }
        try bringIntoView(result, in: app)
        let guidance = try control(app, "transform.editor.guidance")
        XCTAssertTrue(guidance.isHittable)
        XCTAssertLessThan(result.frame.maxY, guidance.frame.minY)
        XCTAssertLessThan(guidance.frame.maxY, footer.frame.minY)
        XCTAssertEqual(result.frame.height, 86, accuracy: 1)
        XCTAssertTrue(result.isHittable)
        XCTAssertLessThanOrEqual(input.frame.maxY, result.frame.minY)
        XCTAssertEqual(input.frame.width, result.frame.width, accuracy: 2)
    }

    func testCreateTransformSwitchToCodeAndReviewLimits() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("settings-transforms", theme)
            defer { finish(app) }
            let add = try control(app, "activity.transforms.add")
            XCTAssertTrue(add.isEnabled && add.isHittable)
            add.click()
            let cancel = try control(app, "transform.editor.cancel")
            let save = try control(app, "transform.editor.save")
            let run = try control(app, "transform.editor.run")
            XCTAssertTrue(run.isEnabled && !save.isEnabled)
            try comparison(theme + "-editor-steps", app, containing: cancel)
            let limits = try control(app, "transform.editor.limits")
            limits.click()
            let budget = app.descendants(matching: .any)["transform.editor.budget"]
            XCTAssertTrue(budget.waitForExistence(timeout: 3))
            try checkTransformEditorBounds(app)
            try comparison(theme + "-editor-limits", app, containing: cancel)
            try bringIntoView(limits, in: app)
            limits.click()
            XCTAssertTrue(budget.waitForNonExistence(timeout: 3))
            let code = try control(app, "transform.editor.method").buttons["Code"]
            XCTAssertTrue(code.exists && code.isHittable)
            code.click()
            try bringIntoView(run, in: app)
            XCTAssertFalse(save.isEnabled)
            try checkTransformEditorBounds(app)
            try comparison(theme + "-editor-code", app, containing: cancel)
            cancel.click()
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 3))
        }
    }

    func testColorTransformEditorAndServiceFailureRemainReviewable() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("settings-transforms", theme)
            defer { finish(app) }
            try showRecipeOptions(app)
            app.selectSettingsPart("transforms.format")
            let color = try control(app, "transforms.color.new")
            try bringIntoView(color, in: app)
            color.click()
            let cancel = try control(app, "transform.editor.cancel")
            let save = try control(app, "transform.editor.save")
            XCTAssertFalse(save.isEnabled)
            try comparison(theme + "-editor-color", app, containing: cancel)
            try control(app, "transform.editor.run").click()
            let error = try control(app, "transform.editor.error")
            XCTAssertTrue(error.isHittable && !save.isEnabled)
            XCTAssertTrue(displayed(error).contains("signed CopyFrost.app"))
            XCTAssertTrue(try control(app, "transform.editor.run").isEnabled)
            XCTAssertLessThan(error.frame.maxY, save.frame.minY)
            try checkTransformEditorBounds(app)
            try comparison(theme + "-editor-error", app, containing: cancel)
            cancel.click()
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 3))
        }
    }

    func testCustomSecretExpirationRejectsZeroAndSupportsWeeks() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("settings-security", theme)
            defer { finish(app) }
            app.selectSettingsPart("security.expiration")
            let menu = try control(app, "security.expiration.credential")
            try bringIntoView(menu, in: app)
            let previous = displayed(menu)
            menu.click()
            let custom = app.menuItems["Custom…"]
            XCTAssertTrue(custom.waitForExistence(timeout: 4))
            custom.click()
            let quantity = try control(app, "expiration.quantity")
            let apply = try control(app, "expiration.save")
            let units = try control(app, "expiration.unit")
            XCTAssertTrue(apply.isEnabled && units.isHittable)
            XCTAssertEqual(quantity.value as? String, "10")
            // Select the number in the popover directly, independently of the Edit menu.
            quantity.doubleClick()
            quantity.typeText("0")
            XCTAssertEqual(quantity.value as? String, "0")
            try waitUntil("A zero lifetime must not be accepted") { !apply.isEnabled }
            quantity.doubleClick()
            quantity.typeText("2")
            XCTAssertEqual(quantity.value as? String, "2")
            units.click()
            let weeks = app.menuItems["Weeks"]
            XCTAssertTrue(weeks.waitForExistence(timeout: 4))
            weeks.click()
            try waitUntil("Two weeks is valid") { apply.isEnabled }
            XCTAssertEqual(apply.label, "Save default")
            XCTAssertTrue(app.staticTexts["Secrets · New items only"].exists)
            try comparison(theme + "-expiration-custom", app, containing: apply)
            try control(app, "expiration.cancel").click()
            XCTAssertTrue(apply.waitForNonExistence(timeout: 4))
            XCTAssertEqual(displayed(menu), previous)
            menu.click()
            custom.click()
            XCTAssertTrue(quantity.waitForExistence(timeout: 5))
            XCTAssertEqual(quantity.value as? String, "10")
            quantity.doubleClick()
            quantity.typeText("2")
            units.click()
            weeks.click()
            apply.click()
            XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
            try waitUntil("Save default must update the Secrets setting") { self.displayed(menu).contains("2 weeks") }
        }
    }

    func testNumberedShortcutEditorShowsItsModifierControls() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("settings-keyboard", theme)
            defer { finish(app) }
            app.assertSettingsPart("keyboard.keys")
            let shortcut = try control(app, "keyboard.numbered")
            let current = displayed(shortcut)
            shortcut.click()
            let cancel = try control(app, "keyboard.editor.cancel")
            XCTAssertTrue(try control(app, "keyboard.editor.default").isHittable)
            XCTAssertTrue(try control(app, "keyboard.editor.save").isHittable)
            try comparison(theme + "-keyboard-binding", app, containing: cancel)
            cancel.click()
            XCTAssertTrue(cancel.waitForNonExistence(timeout: 4))
            XCTAssertEqual(displayed(shortcut), current)
        }

        let manual = try launch("paste-slots", "dark", arguments: ["--fixture-gallery", "--fixture-match", "manualCopy"])
        defer { finish(manual) }
        let link = try control(manual, "history.numberedShortcuts")
        XCTAssertEqual(link.label, "Numbered copy shortcuts")
        XCTAssertTrue(link.isHittable)
        link.click()
        manual.assertSettingsPart("keyboard.keys")
        let numbered = try control(manual, "keyboard.numbered")
        XCTAssertTrue(numbered.isEnabled)
        XCTAssertTrue(manual.staticTexts["Numbered copy"].exists)
        XCTAssertTrue(manual.staticTexts["Copy items 1–9"].exists)
        XCTAssertTrue(manual.staticTexts["Copy items 1–9 as text"].exists)
        XCTAssertEqual(numbered.label, "Change shortcut for Copy items 1–9")
        XCTAssertEqual(try control(manual, "keyboard.numberedPlain").label,
                       "Change shortcut for Copy items 1–9 as text")
        numbered.click()
        let cancel = try control(manual, "keyboard.editor.cancel")
        XCTAssertTrue(manual.sheets.firstMatch.staticTexts["Copy items 1–9"].exists)
        XCTAssertEqual(try control(manual, "keyboard.editor.recorder").label,
                       "Record shortcut for Copy items 1–9")
        cancel.click()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 4))
        manual.selectSettingsPart("keyboard.panel")
        let selected = try control(manual, "keyboard.paste")
        XCTAssertTrue(manual.staticTexts["Copy selected item"].exists)
        XCTAssertTrue(manual.staticTexts["Copy as text"].exists)
        XCTAssertEqual(selected.label, "Change shortcut for Copy selected item")
        XCTAssertEqual(try control(manual, "keyboard.plain").label, "Change shortcut for Copy as text")
        selected.click()
        let close = try control(manual, "keyboard.editor.cancel")
        XCTAssertTrue(manual.sheets.firstMatch.staticTexts["Copy selected item"].exists)
        XCTAssertEqual(try control(manual, "keyboard.editor.recorder").label,
                       "Record shortcut for Copy selected item")
        close.click()
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
    }

    func testReviewMediaDetailsInBothAppearances() throws {
        for (scene, slug) in [("image-preview", "image-info"), ("video-preview", "video-info"),
                              ("pdf-preview", "pdf-info"), ("expiration", "protected-info")] {
            for theme in ["light", "dark"] {
                let app = try galleryApp(scene, theme)
                defer { finish(app) }
                if scene != "expiration" {
                    _ = app.loadedPreview("preview.media.summary")
                }
                try control(app, "preview.info").click()
                let done = try control(app, "preview.info.done")
                if scene == "expiration" {
                    XCTAssertTrue(try control(app, "preview.info.protected.origin").exists)
                    XCTAssertFalse(row(app, "Synthetic countdown item").exists)
                }
                if scene != "expiration" {
                    let popover = app.popovers.firstMatch
                    // Capture only when the verified fields have arrived, including on slow first loads.
                    let format = try control(popover, "details.media")
                    XCTAssertTrue(format.isHittable && !displayed(format).isEmpty)
                    let pinned = popover.staticTexts["Pinned"]
                    let expiry = popover.staticTexts["Expiry"]
                    let captured = popover.staticTexts["Captured"]
                    XCTAssertTrue(captured.isHittable && pinned.isHittable && expiry.isHittable)
                    XCTAssertLessThan(captured.frame.maxY, pinned.frame.minY)
                    XCTAssertLessThan(pinned.frame.maxY, expiry.frame.minY)
                    XCTAssertLessThan(expiry.frame.maxY, done.frame.minY)
                }
                try comparison(theme + "-" + slug, app, containing: done)
                done.click()
                XCTAssertTrue(done.waitForNonExistence(timeout: 4))
            }
        }
    }

    func testTerminalReplacementDialogInBothAppearances() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("terminal-review", theme)
            defer { finish(app) }
            let replace = try control(app, "transform.replace")
            let note = try control(app, "transform.note")
            XCTAssertTrue(note.isHittable)
            XCTAssertLessThan(note.frame.maxY + 12, replace.frame.minY)
            replace.click()
            let confirm = try control(app, "transform.confirm")
            XCTAssertTrue(confirm.isEnabled)
            XCTAssertFalse(app.buttons["transform.use"].exists)
            XCTAssertTrue(note.isHittable && displayed(note).contains("Nothing will be pasted."))
            XCTAssertGreaterThan(note.frame.height, 22)
            XCTAssertLessThan(note.frame.maxY + 18, confirm.frame.minY)
            // The warning box spans the window, so its tint reaches past the end of the words.
            let screen = try XCTUnwrap(NSBitmapImageRep(data: XCUIScreen.main.screenshot().pngRepresentation))
            let scale = CGFloat(screen.pixelsWide) / (try XCTUnwrap(NSScreen.main)).frame.width
            func warmth(atX x: CGFloat) throws -> CGFloat {
                let color = try XCTUnwrap(screen.colorAt(x: Int(x * scale), y: Int(note.frame.midY * scale))?
                    .usingColorSpace(.sRGB))
                return color.redComponent - color.blueComponent
            }
            XCTAssertGreaterThan(try warmth(atX: confirm.frame.maxX - 7),
                                 try warmth(atX: confirm.frame.maxX + 6) + 0.05)
            try comparison(theme + "-terminal-confirm", app, containing: confirm)
            try control(app, "transform.back").click()
            XCTAssertTrue(try control(app, "transform.use").exists)
        }
    }

    func testRowButtonSettingsAreIndependentAndRestorable() throws {
        let app = try launch("settings-view", "light")
        defer { finish(app) }
        app.selectSettingsPart("view.rows")
        let menuAction = try control(app, "view.menu-action")
        let menuPaste = try control(app, "view.row-buttons.menu.paste")
        XCTAssertEqual(menuAction.value as? String, "Paste button")
        try bringIntoView(menuPaste, in: app)
        menuPaste.click()
        XCTAssertFalse(try isOn(menuPaste))
        try bringIntoView(menuAction, in: app)
        try waitUntil("Hidden delivery should leave a selection-only choice") {
            menuAction.value as? String == "Select on click"
        }
        let historyPin = try control(app, "view.row-buttons.history.pin")
        let menuPin = try control(app, "view.row-buttons.menu.pin")
        let menuTransform = try control(app, "view.row-buttons.menu.transform")
        let edit = try control(app, "view.row-buttons.history.edit")
        let transform = try control(app, "view.row-buttons.history.transform")
        let historyMore = try control(app, "view.row-buttons.history.more")
        let menuMore = try control(app, "view.row-buttons.menu.more")
        XCTAssertFalse(try isOn(historyMore))
        XCTAssertTrue(try isOn(menuMore))
        XCTAssertTrue(try isOn(historyPin))
        XCTAssertTrue(try isOn(menuPin))
        XCTAssertTrue(try isOn(menuTransform))
        XCTAssertFalse(try isOn(edit))
        XCTAssertFalse(try isOn(transform))
        try bringIntoView(historyPin, in: app)
        historyPin.click()
        XCTAssertFalse(try isOn(historyPin))
        XCTAssertTrue(try isOn(menuPin))
        try bringIntoView(edit, in: app)
        edit.click()
        transform.click()
        XCTAssertTrue(try isOn(edit))
        XCTAssertTrue(try isOn(transform))
        try bringIntoView(historyMore, in: app)
        historyMore.click()
        XCTAssertTrue(try isOn(historyMore))
        XCTAssertTrue(try isOn(menuMore))
        let restore = try control(app, "view.row-buttons.restore")
        try bringIntoView(restore, in: app)
        restore.click()
        XCTAssertTrue(try isOn(menuPaste))
        XCTAssertEqual(menuAction.value as? String, "Paste button")
        XCTAssertFalse(try isOn(edit))
        XCTAssertFalse(try isOn(transform))
        XCTAssertTrue(try isOn(historyPin))
        XCTAssertTrue(try isOn(menuTransform))
        XCTAssertFalse(try isOn(historyMore))
        XCTAssertTrue(try isOn(menuMore))
    }

    func testConfiguredRowButtonsStayIndependentAndSafeInMenuAndHistory() throws {
        let prefs = ["--fixture-gallery", "--fixture-row-buttons"]
        let history = try launch("history", "dark", arguments: prefs)
        XCTAssertTrue(try control(history, "history.row.1").exists)
        XCTAssertGreaterThan(history.buttons.matching(identifier: "history.row.paste").count, 0)
        XCTAssertGreaterThan(history.buttons.matching(identifier: "history.row.pin").count, 0)
        XCTAssertFalse(history.buttons["history.row.delete"].exists)
        XCTAssertFalse(history.buttons["history.row.moveToSecrets"].exists)
        XCTAssertTrue(try control(history, "preview.transform").isHittable)
        finish(history)
        let menu = try launch("menu", "dark", arguments: prefs)
        XCTAssertTrue(try control(menu, "menu.row.1").exists)
        XCTAssertEqual(menu.buttons.matching(identifier: "menu.row.delete").count, 5)
        XCTAssertEqual(menu.buttons.matching(identifier: "menu.row.paste").count, 5)
        XCTAssertFalse(menu.descendants(matching: .any)["menu.transform"].exists)
        XCTAssertFalse(menu.buttons["menu.row.pin"].exists)
        finish(menu)
        let masked = try launch("menu", "light", arguments: prefs + ["--fixture-mask"])
        defer { finish(masked) }
        XCTAssertTrue(try control(masked, "menu.maskRecords").exists)
        XCTAssertFalse(masked.descendants(matching: .any)["recording.masked"].exists)
        XCTAssertFalse(masked.buttons["menu.row.pin"].exists)
        XCTAssertFalse(masked.buttons["menu.row.moveToSecrets"].exists)
        XCTAssertFalse(masked.buttons["menu.row.edit"].exists)
        XCTAssertFalse(masked.descendants(matching: .any)["menu.transform"].exists)
        XCTAssertFalse(masked.buttons["menu.row.delete"].exists)
        XCTAssertEqual(masked.buttons.matching(identifier: "menu.row.reveal").count, 5)
        let more = masked.descendants(matching: .any).matching(identifier: "menu.row.more")
        XCTAssertEqual(more.count, 5)
        XCTAssertTrue(more.firstMatch.isHittable)
        XCTAssertFalse(row(masked, "Slack").exists)
    }

    func testInlineMoreCanShowDetailsAndEnterTheEditor() throws {
        let app = try launch("peek", "dark", arguments: ["--fixture-gallery", "--fixture-space-peek"])
        defer { finish(app) }
        let menu = try control(app, "preview.more")
        menu.click()
        let info = app.menuItems["Show item details"]
        XCTAssertTrue(info.waitForExistence(timeout: 3))
        info.click()
        let done = try control(app, "preview.info.done")
        done.click()
        XCTAssertTrue(done.waitForNonExistence(timeout: 4))
        XCTAssertTrue(menu.isHittable)
        menu.click()
        let edit = app.menuItems["Edit item…"]
        XCTAssertTrue(edit.waitForExistence(timeout: 3))
        edit.click()
        let cancel = try control(app, "preview.editor.cancel")
        XCTAssertTrue(cancel.isHittable)
        cancel.click()
        XCTAssertTrue(menu.waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["preview.info"].exists || app.buttons["preview.edit"].exists)
    }

    func testSearchPrefillAppendsAndExplicitSelectAllReplaces() throws {
        let app = try launch("history", "light", arguments: ["--fixture-filtered", "--fixture-gallery"])
        defer { finish(app) }
        let search = try control(app, "history.search")
        XCTAssertEqual(search.value as? String, "review")
        app.typeKey("s", modifierFlags: [])
        XCTAssertEqual((search.value as? String)?.count, 7)
        XCTAssertTrue(search.value as? String == "reviews")
        search.typeKey("a", modifierFlags: .command)
        search.typeText("review")
        XCTAssertEqual(search.value as? String, "review")
        try control(app, "history.clearSearch").click()
        XCTAssertEqual(search.value as? String, "")
        XCTAssertTrue(try control(app, "history.row.3").exists)
    }

    func testMaskedRevealStaysAtItsOriginalPositionOnHover() throws {
        for minimal in [true, false] {
            let arguments = minimal ? ["--fixture-mask", "--fixture-mask-pair"] : ["--fixture-mask"]
            let app = try launch("history", "dark", arguments: arguments)
            defer { finish(app) }
            let second = try control(app, "history.row.2")
            second.click()
            let first = try control(app, "history.row.1")
            let eyes = app.buttons.matching(identifier: "history.row.reveal")
            func eye() throws -> XCUIElement {
                let bounds = first.frame.insetBy(dx: 0, dy: -6)
                return try XCTUnwrap(eyes.allElementsBoundByIndex.first {
                    $0.frame.midY >= bounds.minY && $0.frame.midY <= bounds.maxY
                })
            }
            let before = try eye().frame
            first.hover()
            let after = try eye().frame
            XCTAssertEqual(before.midX, after.midX, accuracy: 1)
            XCTAssertEqual(before.midY, after.midY, accuracy: 1)
            let origin = first.coordinate(withNormalizedOffset: .zero)
            let anchor = first.frame.origin
            origin.withOffset(CGVector(dx: before.midX - anchor.x, dy: before.midY - anchor.y)).click()
            XCTAssertTrue(slot(app, 1, "alpine lake").waitForExistence(timeout: 5))
            XCTAssertTrue(slot(app, 2, "Protected item", pinned: true).exists)
        }
    }

    func testSearchedImageRetainsThumbnailAfterEditingAndClearingQuery() throws {
        let app = try launch("history", "light", arguments: [
            "--fixture-gallery", "--fixture-filtered", "--debug-allow-screen-capture"
        ])
        defer { finish(app) }
        let search = try control(app, "history.search")
        let sample = try control(app, "history.row.9")
        XCTAssertTrue(sample.isHittable)
        try waitUntil("Show the actual photo when its source app matches the initial query") {
            containsPhoto(sample)
        }
        search.typeKey("a", modifierFlags: .command)
        search.typeText("previ")
        let link = app.descendants(matching: .any)["history.row.2"]
        XCTAssertTrue(link.waitForNonExistence(timeout: 5))
        try waitUntil("A result that survives a search change should keep its preview") {
            sample.exists && containsPhoto(sample)
        }
        try control(app, "history.clearSearch").click()
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        let first = try control(app, "history.row.4")
        try waitUntil("Clearing the query restores unfiltered image thumbnails") {
            containsPhoto(first)
        }
    }

    func testDividerDragsStayInsideHistoryAtTopMiddleAndBottom() throws {
        let app = try launch("history", "light", arguments: ["--fixture-gallery"])
        defer { finish(app) }
        let window = try control(app, "history.window")
        let divider = app.descendants(matching: .any)["Resize preview"]
        XCTAssertTrue(divider.waitForExistence(timeout: 5))
        let preview = try control(app, "preview.title")
        let initial = window.frame
        XCTAssertGreaterThan(divider.frame.height, initial.height * 0.6)
        for (vertical, distance): (CGFloat, CGFloat) in [(0.06, -45), (0.50, 67), (0.94, -32)] {
            let start = divider.frame
            let localX = start.midX - initial.minX
            let title = preview.frame.minX - initial.minX
            let down = divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: vertical))
            let end = window.coordinate(withNormalizedOffset: .zero).withOffset(
                CGVector(dx: localX + distance, dy: start.minY + vertical * start.height - initial.minY + 2)
            )
            down.click(forDuration: 0.15, thenDragTo: end)
            let after = window.frame
            let offset = divider.frame.midX - after.minX - localX
            print("Fixture divider", Int(vertical * 100), Int(offset), "window",
                  Int(after.minX - initial.minX), Int(after.minY - initial.minY))
            XCTAssertEqual(offset, distance, accuracy: 5, "Dragging the preview border must change the split")
            XCTAssertEqual(preview.frame.minX - after.minX - title, offset, accuracy: 3)
            XCTAssertEqual(after.minX, initial.minX, accuracy: 1)
            XCTAssertEqual(after.minY, initial.minY, accuracy: 1)
            XCTAssertEqual(after.size, initial.size)
            XCTAssertTrue(window.frame.contains(divider.frame))
        }
    }

    func testOutsideHistoryEdgesResizeWithoutMovingOppositeEdges() throws {
        let app = try launch("history", "light", arguments: ["--fixture-gallery"])
        defer { finish(app) }
        let window = try control(app, "history.window")
        XCTAssertTrue(try control(app, "preview.title").isHittable)
        let original = window.frame
        let outer = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.6))
        outer.withOffset(CGVector(dx: -1, dy: 0)).click(
            forDuration: 0.17, thenDragTo: outer.withOffset(CGVector(dx: -51, dy: 0)))
        let narrower = window.frame
        XCTAssertEqual(original.width - narrower.width, 50, accuracy: 5)
        XCTAssertEqual(narrower.minX, original.minX, accuracy: 2)
        XCTAssertEqual(narrower.minY, original.minY, accuracy: 2)
        XCTAssertEqual(narrower.height, original.height, accuracy: 2)
        let bottom = window.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 1))
        bottom.withOffset(CGVector(dx: 0, dy: -1)).click(
            forDuration: 0.17, thenDragTo: bottom.withOffset(CGVector(dx: 0, dy: -41)))
        let smaller = window.frame
        XCTAssertEqual(narrower.height - smaller.height, 40, accuracy: 5)
        XCTAssertEqual(smaller.minX, original.minX, accuracy: 2)
        XCTAssertEqual(smaller.minY, original.minY, accuracy: 2)
        XCTAssertEqual(smaller.width, narrower.width, accuracy: 2)
        XCTAssertTrue(try control(app, "preview.paste").isHittable)
    }

    func testWhatsNewOpensFromStatusMenuInBothAppearances() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("menu", theme)
            defer { finish(app) }
            let updates = app.buttons["What’s New"]
            XCTAssertTrue(updates.waitForExistence(timeout: 5) && updates.isHittable)
            updates.click()
            let done = try control(app, "updates.continue")
            let version = try control(app, "updates.version")
            XCTAssertTrue(displayed(version).contains("0.1.0"))
            XCTAssertTrue(app.staticTexts["A wider preview"].exists)
            XCTAssertFalse(app.descendants(matching: .any)["updates.empty"].exists)
            try comparison(theme + "-updates-open", app, containing: done)
            done.click()
            XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        }
    }

    func testAboutCanReopenWhatsNewAndExplainMissingNotes() throws {
        for extra in ["--fixture-unversioned", "--fixture-missing-notes"] {
            let app = try launch("about", "light", arguments: [extra])
            defer { finish(app) }
            let updates = app.buttons["What’s New"]
            XCTAssertTrue(updates.waitForExistence(timeout: 5))
            for pass in 0..<2 {
                updates.click()
                let done = try control(app, "updates.continue")
                XCTAssertTrue(done.isHittable)
                if extra == "--fixture-unversioned" {
                    XCTAssertTrue(displayed(try control(app, "updates.version")).contains("0.1.0"))
                    XCTAssertTrue(app.staticTexts["A wider preview"].exists)
                    let automatic = try control(app, "updates.automatic")
                    if pass == 0 {
                        XCTAssertFalse(try isOn(automatic))
                        automatic.click()
                    }
                    XCTAssertTrue(try isOn(automatic))
                    XCTAssertTrue(try control(app, "fixture.updates.off").exists)
                    if pass == 1 {
                        automatic.click()
                        XCTAssertFalse(try isOn(automatic))
                        XCTAssertTrue(try control(app, "fixture.updates.on").exists)
                    }
                } else {
                    XCTAssertTrue(try control(app, "updates.empty").isHittable)
                    XCTAssertFalse(app.staticTexts["A wider preview"].exists)
                }
                done.click()
                XCTAssertTrue(done.waitForNonExistence(timeout: 5))
                XCTAssertTrue(updates.isHittable)
            }
        }
    }

    func testTransformSettingsUseTrailingSwitchesAndOpenHistory() throws {
        let app = try galleryApp("settings-transforms", "light")
        defer { finish(app) }
        try showRecipeOptions(app)
        app.selectSettingsPart("transforms.builtins")
        let history = try control(app, "transforms.history")
        try bringIntoView(history, in: app)
        let reset = try control(app, "transforms.reset")
        let last = try control(app, "transforms.enabled.builtin.urlDecode")
        let second = try control(app, "transforms.enabled.builtin.base64Decode")
        let color = try control(app, "transforms.enabled.builtin.colorFormat")
        XCTAssertTrue(color.isHittable)
        XCTAssertLessThan(second.frame.midY, last.frame.midY)
        XCTAssertLessThan(last.frame.midY, color.frame.midY)
        XCTAssertLessThan(color.frame.maxY, reset.frame.minY)
        XCTAssertTrue(reset.isHittable && history.isHittable && last.isHittable && second.isHittable)
        XCTAssertLessThan(reset.frame.maxX, history.frame.minX)
        XCTAssertEqual(reset.frame.midY, history.frame.midY, accuracy: 3)
        let label = app.staticTexts["URL decode"]
        XCTAssertTrue(label.isHittable)
        // The accessible name covers the 16 pt glyph, 9 pt gap and title together.
        XCTAssertEqual(label.frame.minX, reset.frame.minX + 12, accuracy: 4)
        XCTAssertTrue(hasLeadingGlyph(label), "The URL row must draw its icon before the label")
        XCTAssertLessThan(label.frame.maxX, last.frame.minX)
        XCTAssertEqual(label.frame.midY, last.frame.midY, accuracy: 3)
        XCTAssertEqual(second.frame.maxX, last.frame.maxX, accuracy: 2)
        XCTAssertEqual(last.frame.maxX, history.frame.maxX - 12, accuracy: 5)
        let wasOn = try isOn(last)
        last.click()
        XCTAssertNotEqual(try isOn(last), wasOn)
        reset.click()
        let cancel = try control(app, "transforms.reset.cancel")
        XCTAssertNotEqual(try isOn(last), wasOn)
        cancel.click()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 5))
        XCTAssertNotEqual(try isOn(last), wasOn)
        reset.click()
        let confirm = try control(app, "transforms.reset.confirm")
        confirm.click()
        XCTAssertTrue(confirm.waitForNonExistence(timeout: 5))
        XCTAssertEqual(try isOn(last), wasOn)
        history.click()
        XCTAssertTrue(try control(app, "fixture.history").exists)
    }

    func testPermissionAndCaptureAgreeAboutIgnoredApps() throws {
        let app = try launch("settings-permissions", "light", arguments: ["--fixture-gallery"])
        defer { finish(app) }
        app.selectSettingsPart("permissions.app")
        let edit = try control(app, "permissions.ignored")
        try bringIntoView(edit, in: app)
        XCTAssertTrue(app.staticTexts["7 apps"].exists)
        edit.click()
        app.assertSettingsPart("capture.excluded")
        let count = app.staticTexts["Ignored apps · 7"]
        XCTAssertTrue(count.waitForExistence(timeout: 4))
        try bringIntoView(count, in: app)
        XCTAssertTrue(count.isHittable)
    }

    private func hasLeadingGlyph(_ label: XCUIElement) -> Bool {
        guard let bitmap = NSBitmapImageRep(data: label.screenshot().pngRepresentation),
              label.frame.width > 40, bitmap.pixelsHigh > 6 else { return false }
        let scale = CGFloat(bitmap.pixelsWide) / label.frame.width
        // Text begins at x = 25. Measure only the 16 pt icon cell and its following gap.
        func span(_ start: Int, _ end: Int) -> CGFloat {
            var low: CGFloat = 1, high: CGFloat = 0
            for y in 1..<(bitmap.pixelsHigh - 1) {
                for x in Int(CGFloat(start) * scale)..<Int(CGFloat(end) * scale) {
                    if let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) {
                        let light = (pixel.redComponent + pixel.greenComponent + pixel.blueComponent) / 3
                        low = min(low, light)
                        high = max(high, light)
                    }
                }
            }
            return high - low
        }
        let glyph = span(0, 17)
        let gap = span(18, 22)
        print("Fixture transform icon contrast", glyph, "gap", gap)
        return glyph > 0.15 && gap < 0.09
    }

    private func colorSamples(in element: XCUIElement, inset: Int = 0,
                              matching matches: (NSColor) -> Bool) -> Int {
        guard let bitmap = NSBitmapImageRep(data: element.screenshot().pngRepresentation),
              bitmap.pixelsWide > 2 * inset, bitmap.pixelsHigh > 2 * inset else { return 0 }
        var count = 0
        for y in stride(from: inset, to: bitmap.pixelsHigh - inset, by: 2) {
            for x in stride(from: inset, to: bitmap.pixelsWide - inset, by: 2) {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      color.alphaComponent > 0.6 else { continue }
                if matches(color) { count += 1 }
            }
        }
        return count
    }

    func testResetActionUsesDangerInkWithoutResettingOnDisplay() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("settings-general", theme)
            defer { finish(app) }
            app.selectSettingsPart("general.reset")
            let reset = try control(app, "general.reset")
            try bringIntoView(reset, in: app)
            XCTAssertTrue(reset.isEnabled && reset.isHittable)
            XCTAssertGreaterThan(colorSamples(in: reset, inset: 3) { color in
                color.redComponent > 0.7 && color.redComponent > color.greenComponent + 0.25
                    && color.redComponent > color.blueComponent + 0.20
            }, 20)
            XCTAssertFalse(app.descendants(matching: .any)["fixture.reset"].exists)
            reset.click()
            XCTAssertTrue(app.descendants(matching: .any)["fixture.reset"].waitForExistence(timeout: 3))
        }
    }

    func testEveryExpirationMenuUsesOneFrameFromMinutesToNever() throws {
        let app = try launch("settings-security", "dark", arguments: ["--fixture-gallery"])
        defer { finish(app) }
        app.assertSettingsPart("security.recording")
        app.selectSettingsPart("security.expiration")
        let types = ["text", "link", "image", "code", "data", "credential", "personalInfo", "file", "color", "video", "music"]
        let first = try control(app, "security.expiration.text")
        for type in types {
            let selector = app.descendants(matching: .any)["security.expiration." + type]
            XCTAssertTrue(selector.exists)
            XCTAssertEqual(selector.frame.width, 125, accuracy: 1.5, type)
            XCTAssertEqual(selector.frame.height, 21, accuracy: 1.5, type)
            XCTAssertEqual(selector.frame.minX, first.frame.minX, accuracy: 1, type)
        }
        let secret = try control(app, "security.expiration.credential")
        try bringIntoView(secret, in: app)
        secret.click()
        app.menuItems["Never"].click()
        try waitUntil("A longer label must not move any selector") {
            self.displayed(secret).contains("Never") && abs(secret.frame.minX - first.frame.minX) <= 1
        }
        XCTAssertEqual(secret.frame.width, 125, accuracy: 1.5)
    }

    func testLogsKeepFixedActionsAtBothWindowWidths() throws {
        for flags in [[], ["--fixture-small-settings"]] as [[String]] {
            let app = try launch("settings-logs", "light", arguments: flags)
            defer { finish(app) }
            let export = try control(app, "logs.export")
            let clear = try control(app, "logs.clear")
            checkPreviewAction(export, width: 84, height: 23)
            checkPreviewAction(clear, width: 94, height: 23)
            XCTAssertEqual(clear.frame.midY, export.frame.midY, accuracy: 1)
            XCTAssertLessThan(export.frame.maxX, clear.frame.minX)
            XCTAssertTrue(app.windows.firstMatch.frame.contains(clear.frame))
        }
    }

    func testFullPreviewsHaveExactlyOneHeaderMoreAndPeekHasOneFooterMore() throws {
        for (scene, extra) in [("image-preview", []), ("pdf-preview", []), ("expiration", []),
                                ("history", ["--fixture-mask"]), ("markdown-preview", []),
                                ("proxy-history", ["--fixture-original", "deleted"]),
                                ("peek", ["--fixture-space-peek"])] as [(String, [String])] {
            let app = try launch(scene, "dark", arguments: ["--fixture-gallery"] + extra)
            defer { finish(app) }
            let controls = app.descendants(matching: .any).matching(identifier: "preview.more")
            XCTAssertTrue(controls.firstMatch.waitForExistence(timeout: 6))
            XCTAssertEqual(controls.count, 1, scene)
            let more = controls.firstMatch
            if scene == "peek" {
                checkPreviewAction(more, width: 76)
                let paste = try control(app, "preview.paste")
                XCTAssertEqual(paste.frame.midY, more.frame.midY, accuracy: 1)
            } else {
                checkPreviewAction(more, width: 26, height: 26)
                let header = try control(app, "preview.title")
                XCTAssertLessThan(abs(more.frame.midY - header.frame.midY), 20)
                XCTAssertGreaterThan(more.frame.midX, header.frame.maxX - 1)
            }
        }
    }

    func testHideAgainKeepsTheRevealFrameAndOnlyRevealsOnClick() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("expiration", theme, extra: ["--fixture-reveal-cycle"])
            defer { finish(app) }
            let eye = try control(app, "preview.reveal")
            let move = try control(app, "preview.correctSecret")
            XCTAssertTrue(eye.label.contains("Reveal"))
            checkPreviewAction(eye, width: 104)
            let width = eye.frame.width
            let x = eye.frame.minX
            let y = eye.frame.minY
            let reminder = app.staticTexts["preview.reveal.selection"]
            XCTAssertFalse(reminder.exists)
            eye.click()
            try waitUntil("The revealed item's control must say Hide again") { eye.label.contains("Hide again") }
            checkPreviewAction(eye, width: 104)
            XCTAssertEqual(eye.frame.width, width, accuracy: 1)
            XCTAssertEqual(eye.frame.minX, x, accuracy: 1)
            XCTAssertGreaterThanOrEqual(move.frame.minX - eye.frame.maxX, 7)
            XCTAssertEqual(eye.frame.minY, y, accuracy: 1)
            XCTAssertTrue(reminder.waitForExistence(timeout: 3))
            XCTAssertTrue(displayed(reminder).contains("Hidden again"))
            XCTAssertLessThan(reminder.frame.maxY, eye.frame.minY)
            let secret = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@",
                                     "Synthetic countdown item", "Synthetic countdown item")
            XCTAssertFalse(app.descendants(matching: .any).matching(secret).firstMatch.exists,
                           "VoiceOver must not read a revealed secret")
            try comparison(theme + "-secret-visible", app, containing: eye)
            eye.click()
            try waitUntil("Re-conceal the selected sample") { eye.label.contains("Reveal") }
            XCTAssertTrue(reminder.waitForNonExistence(timeout: 3))
            eye.click()
            XCTAssertTrue(reminder.waitForExistence(timeout: 3))
            try control(app, "history.row.2").click()
            XCTAssertTrue(reminder.waitForNonExistence(timeout: 3))
            XCTAssertFalse(row(app, "Synthetic countdown item").exists)
        }
    }

    func testStatusMenuCommandsAlignWithRecentRecords() throws {
        for flags in [[], ["--fixture-mask", "--fixture-recording"]] as [[String]] {
            let app = try launch("menu", "light", arguments: ["--fixture-gallery"] + flags)
            defer { finish(app) }
            let first = try control(app, "menu.row.1")
            let more = app.descendants(matching: .any).matching(identifier: "menu.row.more")
            let trailing = flags.isEmpty ? app.buttons.matching(identifier: "menu.row.delete").firstMatch : more.firstMatch
            XCTAssertTrue(trailing.exists)
            let history = app.buttons["Open history…"]
            let about = app.buttons["About CopyFrost"]
            XCTAssertFalse(app.buttons["Logs…"].exists)
            let setup = app.buttons["Set Up CopyFrost…"]
            let news = app.buttons["What’s New"]
            let quit = app.buttons["Quit CopyFrost"]
            let commands = [history, news, setup, about, quit]
            for command in commands {
                XCTAssertTrue(command.isHittable)
                XCTAssertEqual(command.frame.minX, first.frame.minX, accuracy: 2)
                XCTAssertEqual(command.frame.maxX, trailing.frame.maxX, accuracy: 2)
            }
            for (above, below) in zip(commands, commands.dropFirst()) {
                XCTAssertLessThanOrEqual(above.frame.maxY, below.frame.minY)
            }
            let capture = try control(app, "menu.visualMedia")
            XCTAssertEqual(capture.frame.maxX, trailing.frame.maxX, accuracy: 3)
            if !flags.isEmpty {
                let mask = try control(app, "menu.maskRecords")
                XCTAssertEqual(mask.frame.maxX, capture.frame.maxX, accuracy: 2)
            }
        }
    }

    func testImageAndVideoSwitchesAndFolderListsStayIndependent() throws {
        let app = try launch("settings-capture", "light")
        defer { finish(app) }
        app.selectSettingsPart("capture.media")
        let images = try control(app, "capture.visualMedia")
        let videos = try control(app, "capture.videos")
        let watch = try control(app, "capture.watch")
        let watchVideos = try control(app, "capture.watch.videos")
        let audio = try control(app, "capture.audio")
        XCTAssertTrue(displayed(images).contains("Save copied images"))
        XCTAssertTrue(displayed(videos).contains("Save copied videos"))
        XCTAssertTrue(try isOn(images))
        XCTAssertTrue(try isOn(videos))
        XCTAssertTrue(try isOn(audio))
        XCTAssertFalse(try isOn(watch))
        XCTAssertFalse(try isOn(watchVideos))
        try bringIntoView(images, in: app)
        images.click()
        XCTAssertFalse(try isOn(images))
        XCTAssertTrue(try isOn(videos))
        XCTAssertTrue(try isOn(audio))
        try bringIntoView(watch, in: app)
        watch.click()
        let add = app.buttons["capture.folders.images.add"]
        let addVideo = app.buttons["capture.folders.videos.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertEqual(add.label, "Add folder for images")
        XCTAssertTrue(try isOn(watch))
        XCTAssertFalse(try isOn(watchVideos))
        XCTAssertFalse(addVideo.exists)
        XCTAssertFalse(try isOn(images))
        try bringIntoView(watchVideos, in: app)
        watchVideos.click()
        XCTAssertTrue(addVideo.waitForExistence(timeout: 5))
        XCTAssertEqual(addVideo.label, "Add folder for videos")
        XCTAssertTrue(try isOn(watch))
        XCTAssertTrue(add.exists)
        try bringIntoView(watch, in: app)
        watch.click()
        XCTAssertTrue(add.waitForNonExistence(timeout: 3))
        XCTAssertTrue(try isOn(watchVideos))
        XCTAssertTrue(addVideo.exists)
        XCTAssertTrue(try isOn(videos))
        XCTAssertTrue(try isOn(audio))
        for removed in ["capture.enableBoth", "capture.includeVideos"] {
            XCTAssertFalse(app.descendants(matching: .any)[removed].exists, removed)
        }
    }

    func testTransformMethodFollowsPreviewSegmentsAndHighlightsEditing() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("settings-transforms", theme)
            defer { finish(app) }
            let add = try control(app, "activity.transforms.add")
            XCTAssertTrue(add.isEnabled && add.isHittable)
            add.click()
            let mode = try control(app, "transform.editor.method")
            checkPreviewAction(mode, width: 114, height: 27)
            let steps = mode.buttons["Steps"]
            let code = mode.buttons["Code"]
            XCTAssertTrue(steps.isHittable && code.isHittable)
            XCTAssertEqual(steps.frame.height, 23, accuracy: 1)
            XCTAssertEqual(code.frame.height, 23, accuracy: 1)
            XCTAssertTrue(try control(app, "transform.editor.step.0").isHittable)
            code.click()
            let source = try control(app, "transform.editor.source")
            func coloredSource() -> Bool {
                self.colorSamples(in: source, inset: 9) { color in
                    let rgb = [color.redComponent, color.greenComponent, color.blueComponent]
                    return (rgb.max() ?? 0) - (rgb.min() ?? 0) > 0.18
                } > 12
            }
            try waitUntil("Code selection should be reflected by the shared control") {
                mode.value as? String == "Code" || code.isSelected
            }
            checkPreviewAction(mode, width: 114, height: 27)
            try waitUntil("Code should color the source editor") { coloredSource() }
            source.click()
            app.typeKey("a", modifierFlags: .command)
            let input = "def transform(text):\n    return text"
            source.typeText(input)
            try waitUntil("The highlighter must not modify the source") { source.value as? String == input }
            try waitUntil("Newly typed keywords should be colored") { coloredSource() }
            steps.click()
            code.click()
            XCTAssertTrue(source.value as? String == input)
            try control(app, "transform.editor.cancel").click()
        }
    }

    func testNumberedPasteUsesAKeycapAndFourEqualModifierButtons() throws {
        let app = try launch("settings-keyboard", "dark")
        defer { finish(app) }
        app.assertSettingsPart("keyboard.keys")
        try control(app, "keyboard.numbered").click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertEqual(sheet.frame.width, 386, accuracy: 2)
        XCTAssertEqual(sheet.frame.height, 300, accuracy: 8)
        let flags = ["⌃", "⌥", "⇧", "⌘"].map { app.descendants(matching: .any)["keyboard.editor.modifier." + $0] }
        for item in flags { checkPreviewAction(item, width: 38, height: 32) }
        for (a, b) in zip(flags, flags.dropFirst()) {
            XCTAssertEqual(b.frame.minX - a.frame.maxX, 6, accuracy: 2)
        }
        let slots = try control(app, "keyboard.editor.slots")
        XCTAssertGreaterThan(slots.frame.minX - flags[3].frame.maxX, 45)
        let save = try control(app, "keyboard.editor.save")
        let cancel = try control(app, "keyboard.editor.cancel")
        checkPreviewAction(save, width: 51)
        checkPreviewAction(cancel, width: 64)
        XCTAssertEqual(sheet.frame.maxX - save.frame.maxX, 21, accuracy: 3)
        flags[1].click()
        try control(app, "keyboard.editor.default").click()
        XCTAssertTrue(save.isEnabled)
        cancel.click()
    }

    func testSettingsSearchFindsOptionsAndClearsWithoutChangingThem() throws {
        let app = try galleryApp("settings-general", "light")
        defer { finish(app) }
        let search = app.descendants(matching: .any)["settings.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 4))
        app.typeKey("f", modifierFlags: .command)
        app.typeText("TTL")
        try waitUntil("Find searches Settings without opening History") { search.value as? String == "TTL" }
        app.typeKey(.return, modifierFlags: [])
        app.assertSettingsPart("security.expiration")
        let secrets = try control(app, "security.expiration.credential")
        try waitUntil("Expiration search should display the matching settings group") { secrets.isHittable }
        XCTAssertTrue(displayed(secrets).contains("10 minutes"))
        app.typeKey("f", modifierFlags: .command)
        app.typeText("no such setting zzz")
        let empty = app.descendants(matching: .any)["settings.search.empty"]
        XCTAssertTrue(empty.waitForExistence(timeout: 3))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(empty.waitForNonExistence(timeout: 3))
        XCTAssertEqual(search.value as? String, "")
        app.assertSettingsPart("security.expiration")
        XCTAssertTrue(displayed(secrets).contains("10 minutes"))
    }

    func testAnimationHintsReplayWithoutChangingCapturePreferences() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("settings-general", theme)
            defer { finish(app) }
            app.selectSettingsPart("general.startup")
            let animation = try control(app, "general.animate")
            let wasOn = try isOn(animation)
            let preview = app.descendants(matching: .any)["general.animation.preview"]
            XCTAssertTrue(preview.waitForExistence(timeout: 3))
            try bringIntoView(preview, in: app)
            preview.click()
            for name in ["capture", "paste", "copy", "pin", "unpin", "delete", "lock", "unlock", "pause", "resume", "warning"] {
                let example = app.descendants(matching: .any)["animation.example." + name]
                XCTAssertTrue(example.waitForExistence(timeout: 4), name)
            }
            try control(app, "animation.example.pin").click()
            let clickTime = Date()
            let close = try control(app, "animation.close")
            let sample = try control(app, "animation.preview")
            try waitUntil("The enlarged example must retain the blue pin after the 520 ms replay") {
                guard Date().timeIntervalSince(clickTime) > 0.6 else { return false }
                return self.colorSamples(in: sample, inset: 3) {
                    $0.blueComponent - $0.redComponent > 0.20 &&
                        $0.greenComponent - $0.redComponent > 0.09
                } > 45
            }
            try comparison(theme + "-animation-hints", app, containing: close)
            close.click()
            XCTAssertEqual(try isOn(animation), wasOn)
        }
    }

    func testPasteOnClickOptionCaptionInGeneralAndPermissions() throws {
        let app = try launch("settings-general", "dark")
        defer { finish(app) }
        app.selectSettingsPart("general.delivery")
        let delivery = try control(app, "general.delivery.paste")
        XCTAssertTrue(displayed(delivery).contains("Paste into active app"))
        try control(app, "settings.section.permissions").click()
        app.selectSettingsPart("permissions.app")
        let paste = try toggle(app, "Paste into active app")
        XCTAssertTrue(try isOn(paste))
        XCTAssertFalse(app.descendants(matching: .any)["Auto-paste"].exists)
    }

    func testFourRowStripUsesOnlyOccupiedRowsAndShrinksAfterDeletion() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("media-strip", theme, extra: [
                "--fixture-strip-rows", "4", "--fixture-strip-count", "10"
            ])
            defer { finish(app) }
            let window = try control(app, "history.window")
            let row = try control(app, "strip.row.9")
            XCTAssertEqual(window.frame.width, 984, accuracy: 1)
            try waitUntil("Ten clips should occupy exactly two rows") { abs(window.frame.height - 295) < 1 }
            let top = window.frame.minY
            let last = try control(app, "strip.row.unnumbered")
            XCTAssertGreaterThan(last.frame.minY, row.frame.maxY)
            last.rightClick()
            let remove = app.menuItems["Delete"]
            XCTAssertTrue(remove.waitForExistence(timeout: 4))
            remove.click()
            let confirm = app.sheets.element.buttons["Remove"]
            XCTAssertTrue(confirm.waitForExistence(timeout: 4))
            confirm.click()
            try waitUntil("A four-row maximum should shrink to one occupied row") {
                abs(window.frame.height - 174) < 1 && row.isHittable
            }
            XCTAssertEqual(window.frame.minY, top, accuracy: 1)
            XCTAssertFalse(app.buttons["strip.next"].exists)
            let layout = try control(app, "strip.layout")
            try comparison(theme + "-strip-sparse", app, containing: layout)
            layout.click()
            let two = try control(app, "strip.rows.2")
            XCTAssertTrue(two.isEnabled && two.isHittable)
            two.click()
            XCTAssertTrue(two.waitForNonExistence(timeout: 4))
            XCTAssertEqual(window.frame.height, 174, accuracy: 1)
            XCTAssertTrue(row.isHittable && !app.buttons["strip.next"].exists)
            try control(app, "strip.openHistory").click()
            XCTAssertTrue(try control(app, "history.search").isHittable)
        }
    }

    func testViewFontAndSizePreviewCanBeResetWithoutChangingOtherChoices() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("settings-view", theme)
            defer { finish(app) }
            app.selectSettingsPart("view.font")
            let font = try control(app, "view.font")
            let size = try control(app, "view.font.size")
            let sample = try control(app, "view.font.sample")
            let reset = try control(app, "view.font.reset")
            let original = sample.frame.height
            XCTAssertEqual(font.frame.width, size.frame.width, accuracy: 1)
            try bringIntoView(font, in: app)
            font.click()
            let serif = app.menuItems["Serif"]
            XCTAssertTrue(serif.waitForExistence(timeout: 3))
            serif.click()
            try bringIntoView(size, in: app)
            size.click()
            let large = app.menuItems["20 pt"]
            XCTAssertTrue(large.waitForExistence(timeout: 3))
            large.click()
            try waitUntil("The live font sample must grow") { sample.frame.height > original + 4 }
            try bringIntoView(reset, in: app)
            XCTAssertTrue(font.isHittable && size.isHittable)
            XCTAssertTrue(displayed(font).contains("Serif") && displayed(size).contains("20"))
            try comparison(theme + "-font-large", app, containing: reset)
            reset.click()
            try waitUntil("Reset font restores system text and the starting size") {
                abs(sample.frame.height - original) < 1 && self.displayed(font).contains("System") &&
                    self.displayed(size).contains("13")
            }
            XCTAssertFalse(app.descendants(matching: .any)["fixture.reset"].exists)
            try control(app, "settings.section.general").click()
            app.assertSettingsPart("general.setup")
            try control(app, "settings.section.view").click()
            app.assertSettingsPart("view.font")
            XCTAssertTrue(font.waitForExistence(timeout: 3))
            app.selectSettingsPart("view.layout")
            XCTAssertTrue(try isOn(try control(app, "view.preview-pane")))
        }
    }

    func testSettingsSearchLinksToRowClickAndNavigatesUsingTheKeyboard() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("settings-general", theme, extra: ["--fixture-small-settings"])
            defer { finish(app) }
            let query = try control(app, "settings.search")
            query.click()
            query.typeText("paste on click")
            let first = try control(app, "settings.result.view.stripPaste")
            let second = try control(app, "settings.result.view.actions")
            XCTAssertTrue(first.isSelected && second.isHittable)
            app.typeKey(.downArrow, modifierFlags: [])
            try waitUntil("Down arrow changes the highlighted search result") { second.isSelected }
            app.typeKey(.upArrow, modifierFlags: [])
            try waitUntil("Up arrow restores row options") { first.isSelected }
            try comparison(theme + "-settings-search", app, containing: first)
            second.click()
            app.assertSettingsPart("view.rows")
            let menu = try control(app, "view.menu-action")
            let history = try control(app, "view.history-action")
            XCTAssertTrue(menu.isHittable && history.isHittable)
            XCTAssertEqual(query.value as? String, "")
            app.typeKey("f", modifierFlags: .command)
            app.typeText("font")
            app.typeKey(.return, modifierFlags: [])
            app.assertSettingsPart("view.font")
            let family = try control(app, "view.font")
            try waitUntil("A second search opens the font settings within View") {
                family.isHittable && !menu.exists && !history.exists
            }
            app.typeKey("f", modifierFlags: .command)
            app.typeText("secret")
            try control(app, "settings.search.clear").click()
            XCTAssertEqual(query.value as? String, "")
            app.assertSettingsPart("view.font")
            XCTAssertTrue(family.exists)
        }
    }

    func testEarlierImageOnlyChoicesKeepVideosOffUntilChosen() throws {
        for theme in ["light", "dark"] {
            let app = try galleryApp("settings-capture", theme, extra: ["--fixture-legacy-media"])
            defer { finish(app) }
            app.selectSettingsPart("capture.media")
            let images = try control(app, "capture.visualMedia")
            let videos = try control(app, "capture.videos")
            let watching = try control(app, "capture.watch")
            let watchingVideos = try control(app, "capture.watch.videos")
            try bringIntoView(images, in: app)
            XCTAssertTrue(try isOn(images))
            XCTAssertTrue(try isOn(watching))
            XCTAssertFalse(try isOn(videos))
            XCTAssertFalse(try isOn(watchingVideos))
            XCTAssertTrue(displayed(images).contains("Save copied images"))
            XCTAssertTrue(displayed(watching).contains("Watch folders for images"))
            XCTAssertFalse(displayed(images).contains("videos"))
            let selected = app.staticTexts["Desktop"]
            let remove = app.buttons["Stop watching Desktop for images"]
            let addFolder = app.buttons["capture.folders.images.add"]
            let addVideoFolder = app.buttons["capture.folders.videos.add"]
            XCTAssertTrue(selected.waitForExistence(timeout: 3) && remove.exists && addFolder.exists)
            XCTAssertEqual(app.staticTexts.matching(identifier: "Desktop").count, 1)
            XCTAssertFalse(addVideoFolder.exists)
            try bringIntoView(remove, in: app)
            XCTAssertTrue(remove.isHittable && selected.isHittable)
            try comparison(theme + "-capture-legacy", app, containing: remove)
            try bringIntoView(watchingVideos, in: app)
            watchingVideos.click()
            XCTAssertTrue(addVideoFolder.waitForExistence(timeout: 4))
            XCTAssertEqual(addVideoFolder.label, "Add folder for videos")
            XCTAssertEqual(app.staticTexts.matching(identifier: "Desktop").count, 1)
            XCTAssertFalse(app.buttons["Stop watching Desktop for videos"].exists)
            XCTAssertFalse(try isOn(videos))
            try bringIntoView(addVideoFolder, in: app)
            try comparison(theme + "-capture-folders", app, containing: addVideoFolder)
            try bringIntoView(remove, in: app)
            remove.click()
            XCTAssertTrue(remove.waitForNonExistence(timeout: 3))
            XCTAssertTrue(app.staticTexts["No folders selected"].waitForExistence(timeout: 3))
            XCTAssertEqual(app.staticTexts.matching(identifier: "No folders selected").count, 2)
            XCTAssertTrue(addFolder.exists && addVideoFolder.exists)
            XCTAssertTrue(try isOn(images))
            XCTAssertTrue(try isOn(watching))
            XCTAssertTrue(try isOn(watchingVideos))
        }
    }

    func testLargeContentFontPreservesHistoryMenuAndStripControls() throws {
        for scene in ["history", "menu", "media-strip"] {
            let themes = scene == "history" ? ["light", "dark"] : ["dark"]
            for theme in themes {
                let app = try galleryApp(scene, theme, extra: ["--fixture-large-content"])
                defer { finish(app) }
                if scene == "history" {
                    let paste = try control(app, "preview.paste")
                    let first = try control(app, "history.row.1")
                    XCTAssertTrue(first.isHittable)
                    checkPreviewAction(paste, width: 80)
                    try comparison(theme + "-font-history", app, containing: paste)
                } else if scene == "menu" {
                    let first = try control(app, "menu.row.1")
                    let last = try control(app, "menu.row.5")
                    XCTAssertTrue(first.isHittable && last.isHittable)
                    XCTAssertLessThan(first.frame.maxY, last.frame.minY)
                    XCTAssertTrue(app.buttons["Open history…"].isHittable)
                } else {
                    let first = try control(app, "strip.row.1")
                    let next = try control(app, "strip.row.2")
                    XCTAssertLessThan(first.frame.maxX, next.frame.minX)
                    XCTAssertTrue(first.isHittable && next.isHittable)
                    XCTAssertTrue(try control(app, "strip.openHistory").isHittable)
                }
            }
        }
    }
}
