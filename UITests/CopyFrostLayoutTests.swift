// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import XCTest

@MainActor
final class CopyFrostLayoutTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingHost }

    private func launch(_ scene: String, _ arguments: [String] = []) throws -> XCUIApplication {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw Failure.unauthorized }
        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning || app.wait(for: .notRunning, timeout: 3),
              NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID).isEmpty else {
            throw Failure.alreadyRunning
        }
        app.launchEnvironment[Guest.variable] = Guest.name
        app.launchArguments = Guest.fixtureArguments(scene, "light") + arguments
        app.launch()
        let hosts = NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID)
        guard hosts.count == 1, let host = hosts.first else { throw Failure.missingHost }
        addTeardownBlock { @MainActor in
            guard !host.isTerminated, app.state != .notRunning else { return }
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        return app
    }

    private func control(_ root: XCUIElement, _ id: String,
                         file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let item = root.descendants(matching: .any)[id]
        XCTAssertTrue(item.exists || item.waitForExistence(timeout: 5), id, file: file, line: line)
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

    private func displayed(_ item: XCUIElement) -> String {
        item.label + " " + item.title + " " + (item.value as? String ?? "")
    }

    private func choose(_ title: String, in picker: XCUIElement, app: XCUIApplication) {
        XCTAssertTrue(picker.isEnabled && picker.isHittable)
        picker.click()
        let choice = app.menuItems[title]
        XCTAssertTrue(choice.waitForExistence(timeout: 3) && choice.isEnabled)
        choice.click()
        waitUntil("Picker should show \(title)") { self.displayed(picker).contains(title) }
    }

    private func reveal(_ items: [XCUIElement], in options: XCUIElement) {
        let scroll = options.scrollViews.firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 3))
        let deadline = ContinuousClock.now.advanced(by: .seconds(12))
        let targets = items.flatMap { element -> [XCUIElement] in
            guard element.identifier == "view.appearance" else { return [element] }
            return ["System", "Light", "Dark"].map { element.descendants(matching: .any)[$0] }
        }
        repeat {
            let frame = scroll.frame
            let group = items.reduce(CGRect.null) { $0.union($1.frame) }
            if frame.contains(group), targets.allSatisfy({ $0.exists && $0.isHittable }) { return }
            if group.isEmpty || !frame.contains(group) {
                let offset = group.isEmpty ? -150 : max(-180, min(180, frame.midY - group.midY))
                scroll.scroll(byDeltaX: 0, deltaY: offset)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.06))
        } while ContinuousClock.now < deadline
        let geometry = items.map { "\($0.identifier) \($0.frame)" }.joined(separator: ", ")
        let visible = targets.map { $0.exists && $0.isHittable }
        XCTFail("Layout viewport \(scroll.frame) should contain \(geometry). Reachable controls \(visible).")
    }

    func testViewOptionsCentersIconsAboveLabelsInEqualTiles() throws {
        let app = try launch("peek", ["--fixture-gallery", "--fixture-list-only", "--debug-allow-screen-capture"])
        control(app, "history.viewOptions").click()
        let options = control(app, "history.viewOptions.controls")
        let tiles = ["view.preview-pane", "view.space-peek", "view.list-only", "view.quick-strip"].map {
            control(options, $0)
        }
        reveal(tiles, in: options)
        let first = tiles[0].frame
        XCTAssertEqual(first.height, 68, accuracy: 2)
        XCTAssertGreaterThan(first.width, 145)
        for (index, tile) in tiles.enumerated() {
            XCTAssertEqual(tile.frame.width, first.width, accuracy: 1)
            XCTAssertEqual(tile.frame.height, first.height, accuracy: 1)
            XCTAssertEqual(tile.frame.minX, first.minX + CGFloat(index % 2) * (first.width + 6), accuracy: 2)
            XCTAssertEqual(tile.frame.minY, first.minY + CGFloat(index / 2) * (first.height + 6), accuracy: 2)
        }

        // The AX label combines the symbol and title. Measure ink in both halves of an unselected tile.
        let tile = tiles[0]
        guard Guest.isEnabled, app.state == .runningForeground, tile.isHittable,
              CGDisplayBounds(CGMainDisplayID()).contains(first), options.frame.contains(first) else {
            return XCTFail("Layout tile is outside the fixture")
        }
        let pixels = try XCTUnwrap(NSBitmapImageRep(data: tile.screenshot().pngRepresentation))
        XCTAssertEqual(tile.frame, first)
        let width = pixels.pixelsWide
        let height = pixels.pixelsHigh
        let background = try XCTUnwrap(pixels.colorAt(x: width / 10, y: height / 5)?.usingColorSpace(.sRGB))
        for band in [height / 10 ..< height * 2 / 5, height * 3 / 5 ..< height * 9 / 10] {
            var left = width
            var right = -1
            for y in band {
                for x in width / 20 ..< width * 19 / 20 {
                    guard let color = pixels.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                          abs(color.greenComponent - background.greenComponent) > 0.22 else { continue }
                    left = min(left, x)
                    right = max(right, x)
                }
            }
            XCTAssertGreaterThan(right - left, width / 16)
            XCTAssertEqual(CGFloat(left + right) / 2, CGFloat(width) / 2, accuracy: CGFloat(width) * 0.06)
        }
    }

    func testViewOptionsAlignsDensityTypeFontAndAppearance() throws {
        let app = try launch("history", ["--fixture-gallery"])
        control(app, "history.viewOptions").click()
        let options = control(app, "history.viewOptions.controls")
        let scroll = options.scrollViews.firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 3))
        let firstTile = control(options, "view.preview-pane")
        let appearance = control(options, "view.appearance")
        let viewport = scroll.frame
        for item in [firstTile, appearance] {
            let frame = item.frame
            XCTAssertTrue(!frame.isEmpty && viewport.contains(frame),
                          "On open, \(viewport) should contain \(item.identifier) \(frame)")
        }
        XCTAssertTrue(firstTile.isHittable)
        for title in ["System", "Light", "Dark"] {
            let choice = control(appearance, title)
            XCTAssertTrue(choice.isEnabled && choice.isHittable, title)
        }

        let density = control(options, "view.density")
        let type = control(options, "view.typeIndicator")
        reveal([density, type], in: options)
        choose("Rich", in: density, app: app)
        choose("None", in: type, app: app)
        XCTAssertEqual(density.frame.width, 141, accuracy: 5)
        XCTAssertEqual(density.frame.minX, type.frame.minX, accuracy: 2)
        XCTAssertEqual(density.frame.maxX, type.frame.maxX, accuracy: 2)
        XCTAssertLessThan(density.frame.maxY, type.frame.minY)

        let family = control(options, "view.font")
        let size = control(options, "view.fontSize")
        reveal([family, size, appearance], in: options)
        choose("Serif", in: family, app: app)
        choose("20 pt", in: size, app: app)
        XCTAssertLessThan(family.frame.maxX, size.frame.minX)
        XCTAssertEqual(family.frame.midY, size.frame.midY, accuracy: 2)
        XCTAssertEqual(family.frame.minX, appearance.frame.minX, accuracy: 2)
        XCTAssertEqual(size.frame.maxX, appearance.frame.maxX, accuracy: 2)
        XCTAssertLessThan(size.frame.maxY, appearance.frame.minY)
        for title in ["System", "Light", "Dark"] {
            XCTAssertTrue(appearance.descendants(matching: .any)[title].isHittable, title)
        }
        control(app, "history.viewOptions.done").click()
        XCTAssertTrue(options.waitForNonExistence(timeout: 4))
        XCTAssertTrue(control(app, "history.row.1").isHittable)
    }

    func testViewOptionsDensityAndSizeAtNormalWidth() throws { try checkSizes(minimum: false) }
    func testViewOptionsDensityAndSizeAtMinimumWidth() throws { try checkSizes(minimum: true) }

    private func checkSizes(minimum: Bool) throws {
        let app = try launch("peek", ["--fixture-gallery", "--fixture-list-only"])
        let window = control(app, "history.window")
        let first = control(app, "history.row.1")
        let second = control(app, "history.row.2")
        if minimum {
            let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1))
            corner.withOffset(CGVector(dx: -2, dy: -2)).click(
                forDuration: 0.2, thenDragTo: corner.withOffset(CGVector(dx: -250, dy: -300)))
        }
        waitUntil("History should settle at the requested dimensions") {
            abs(window.frame.width - (minimum ? 330 : 520)) <= 2 &&
                abs(window.frame.height - (minimum ? 420 : 560)) <= 2
        }
        control(app, "history.viewOptions").click()
        let options = control(app, "history.viewOptions.controls")
        let density = control(options, "view.density")
        let size = control(options, "view.fontSize")
        var previousPitch = [Int: CGFloat]()
        for name in ["Compact", "Comfortable", "Rich"] {
            reveal([density], in: options)
            choose(name, in: density, app: app)
            reveal([size], in: options)
            for points in 11...20 {
                choose("\(points) pt", in: size, app: app)
                XCTAssertTrue(displayed(density).contains(name))
                // AX reports the tappable contents, excluding the row's vertical padding.
                let previous = previousPitch[points] ?? 0
                waitUntil("\(name), \(points) pt should increase the distance between row centers") {
                    second.frame.midY - first.frame.midY > previous + 4
                }
                previousPitch[points] = second.frame.midY - first.frame.midY
                XCTAssertTrue(window.frame.contains(first.frame) && window.frame.contains(second.frame))
                XCTAssertLessThanOrEqual(first.frame.maxY, second.frame.minY, "\(name), \(points) pt")
            }
        }
        control(app, "history.viewOptions.done").click()
        XCTAssertTrue(options.waitForNonExistence(timeout: 4))
        XCTAssertTrue(first.isHittable && second.isHittable)
    }

    private func openStrip(_ app: XCUIApplication) {
        control(app, "history.viewOptions").click()
        let options = control(app, "history.viewOptions.controls")
        control(options, "view.quick-strip").click()
        // The card list can mount while the layout popover is still dismissing.
        // Wait for that transition before targeting a card in the resized panel.
        XCTAssertTrue(options.waitForNonExistence(timeout: 5))
        let first = control(app, "strip.row.1")
        waitUntil("Quick strip should receive clicks after closing View options") {
            first.isHittable && first.isEnabled
        }
    }

    func testStripReturnUsesSelectedSlot() throws {
        let app = try launch("paste-slots")
        openStrip(app)
        let row = control(app, "strip.row.3")
        row.click()
        waitUntil("A click selects without delivering") { row.isSelected }
        XCTAssertFalse(app.descendants(matching: .any)["fixture.paste.3"].exists)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(control(app, "fixture.paste.3").exists)
        XCTAssertTrue(row.isSelected)
    }

    /// The header action names the selected card's delivery. Showing it delivers nothing.
    @discardableResult
    private func checkUseAction(_ app: XCUIApplication, verb: String) -> XCUIElement {
        let first = control(app, "strip.row.1")
        XCTAssertTrue(first.isSelected)
        let use = control(app, "strip.useSelection")
        XCTAssertEqual(use.elementType, .button)
        XCTAssertEqual(use.label, "\(verb) selected item")
        XCTAssertTrue(use.isEnabled && use.isHittable)
        XCTAssertTrue(control(app, "strip.togglePeek").isHittable)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'fixture.paste.'")).firstMatch.exists)
        return use
    }

    func testStripPasteHintIsPassive() throws {
        let app = try launch("paste-slots")
        openStrip(app)
        let first = control(app, "strip.row.1")
        first.click()
        let use = checkUseAction(app, verb: "Paste")
        // Slots 2 and 12 are pinned ahead of slot 1 in this fixture.
        let next = control(app, "strip.row.3")
        app.typeKey(.rightArrow, modifierFlags: [])
        waitUntil("Right arrow moves past the selected card without delivering") { next.isSelected && !first.isSelected }
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'fixture.paste.'")).firstMatch.exists)
        // Only an explicit click on the action delivers, and it delivers the selected card.
        use.click()
        XCTAssertTrue(app.descendants(matching: .any)["fixture.paste.3"].waitForExistence(timeout: 4))
        XCTAssertTrue(next.isSelected)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        try checkRowAndMoreDelivery(manual: false)
    }

    func testStripCopyHintFollowsManualDelivery() throws {
        let gallery = try launch("media-strip", ["--fixture-gallery", "--fixture-match", "manualCopy"])
        checkUseAction(gallery, verb: "Copy")
        gallery.terminate()
        XCTAssertTrue(gallery.wait(for: .notRunning, timeout: 5))

        // Only paste-slots acknowledges a delivery request without touching the clipboard.
        let app = try launch("paste-slots", ["--fixture-gallery", "--fixture-match", "manualCopy"])
        let selected = control(app, "history.row.1")
        waitUntil("Manual copy should target slot 1") { selected.isSelected }
        openStrip(app)
        let hint = control(app, "strip.useSelection")
        XCTAssertTrue(displayed(hint).contains("Copy"))
        let copy = option(app, "strip.pasteOnClick")
        XCTAssertEqual(copy.label.isEmpty ? copy.title : copy.label, "Copy on click")
        XCTAssertFalse(checked(copy))
        copy.click()
        XCTAssertTrue(copy.waitForNonExistence(timeout: 4))
        XCTAssertTrue(hint.exists, "The explicit action stays next to Copy on click")
        let second = control(app, "strip.row.2")
        second.click()
        XCTAssertTrue(app.descendants(matching: .any)["fixture.paste.2"].waitForExistence(timeout: 4))
        XCTAssertTrue(second.isSelected)
        let enabled = option(app, "strip.pasteOnClick")
        XCTAssertTrue(checked(enabled))
        enabled.click()
        XCTAssertTrue(hint.waitForExistence(timeout: 4))
        XCTAssertTrue(displayed(hint).contains("Copy"))
        let first = control(app, "strip.row.1")
        first.click()
        XCTAssertTrue(first.isSelected && app.descendants(matching: .any)["fixture.paste.2"].exists)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        try checkRowAndMoreDelivery(manual: true)
    }

    private func checkRowAndMoreDelivery(manual: Bool) throws {
        let flags = manual ? ["--fixture-match", "manualCopy"] : []
        let app = try launch("paste-slots", ["--fixture-gallery"] + flags)
        let verb = manual ? "Copy" : "Paste"
        let first = control(app, "history.row.1")
        first.click()
        waitUntil("The inline action should belong to slot 1") {
            first.isSelected && app.buttons.matching(identifier: "history.row.paste").count == 1
        }
        let inline = control(app, "history.row.paste")
        XCTAssertEqual(inline.label.isEmpty ? inline.title : inline.label, verb)
        XCTAssertTrue(inline.isEnabled && inline.isHittable)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'fixture.paste.'")).firstMatch.exists)
        inline.click()
        XCTAssertTrue(app.descendants(matching: .any)["fixture.paste.1"].waitForExistence(timeout: 4))
        XCTAssertTrue(first.isSelected)

        // Scope Copy and Paste to the item menu, away from the system Edit menu.
        func useItemMenu(slot: Int) {
            let items = app.menus.containing(.menuItem, identifier: "Save to File…").children(matching: .menuItem)
            let action = items[verb]
            XCTAssertTrue(action.waitForExistence(timeout: 4) && action.isEnabled && action.isHittable)
            XCTAssertFalse(items[manual ? "Paste" : "Copy"].exists)
            if manual {
                XCTAssertTrue(items["Copy as text"].exists)
                XCTAssertFalse(items["Paste as text"].exists || items["Paste with transform"].exists)
            } else {
                XCTAssertTrue(items["Paste as text"].isEnabled && items["Copy without pasting"].isEnabled)
            }
            let result = app.descendants(matching: .any)["fixture.paste.\(slot)"]
            XCTAssertFalse(result.exists)
            action.click()
            XCTAssertTrue(result.waitForExistence(timeout: 4))
        }

        let third = control(app, "history.row.3")
        third.click()
        waitUntil("Selecting slot 3 should leave the last request unchanged") {
            third.isSelected && app.descendants(matching: .any)["fixture.paste.1"].exists
        }
        third.rightClick()
        useItemMenu(slot: 3)
        XCTAssertTrue(third.isSelected)

        openStrip(app)
        let fourth = control(app, "strip.row.4")
        let prior = app.descendants(matching: .any)["fixture.paste.3"]
        waitUntil("The previous delivery and the fourth card should survive the layout change") {
            prior.exists && prior.frame.contains(fourth.frame) && fourth.isHittable && fourth.isEnabled
        }
        fourth.click()
        waitUntil("Selecting slot 4 should leave the last request unchanged") {
            fourth.isSelected && app.descendants(matching: .any)["fixture.paste.3"].exists
        }
        control(app, "strip.togglePeek").click()
        let peek = control(app, "strip.peek")
        let primary = control(peek, "preview.paste")
        let plain = control(peek, "preview.plain")
        XCTAssertEqual(primary.label.isEmpty ? primary.title : primary.label, verb)
        XCTAssertEqual(plain.label.isEmpty ? plain.title : plain.label, verb + " as text")
        control(peek, "preview.more").click()
        useItemMenu(slot: 4)
        XCTAssertTrue(fourth.isSelected && peek.exists)
    }

    private func option(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        let layout = control(app, "strip.layout")
        waitUntil("Quick strip layout must be ready to open \(id)") {
            layout.exists && layout.isHittable && layout.isEnabled
        }
        layout.click()
        let choice = control(app, id)
        // The popover can enter the accessibility tree before its opening animation
        // has finished. Presence alone does not make the target clickable.
        waitUntil("Quick strip option \(id) must be visible and enabled") {
            choice.exists && choice.isHittable && choice.isEnabled
        }
        return choice
    }

    private func selectOption(_ app: XCUIApplication, _ id: String) {
        let choice = option(app, id)
        choice.click()
        XCTAssertTrue(choice.waitForNonExistence(timeout: 4), id)
    }

    private func checked(_ item: XCUIElement) -> Bool {
        if item.isSelected { return true }
        if let number = item.value as? NSNumber { return number.boolValue }
        return ["On", "1", "Selected"].contains(item.value as? String ?? "")
    }

    func testStripRowLimitsChangeHeightAndOverflow() throws {
        let app = try launch("media-strip", ["--fixture-gallery", "--fixture-strip-count", "30"])
        let window = control(app, "history.window")
        let first = control(app, "strip.row.1")
        let size = first.frame.size
        let next = app.buttons["strip.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 4) && next.isHittable)
        XCTAssertEqual(window.frame.height, 174, accuracy: 1)
        for (limit, height) in [(2, 322), (3, 443), (4, 537), (1, 174)] {
            selectOption(app, "strip.rows.\(limit)")
            waitUntil("Row limit \(limit) should use the available rows and show overflow only when needed") {
                abs(window.frame.height - CGFloat(height)) <= 1 && first.isHittable &&
                    (limit == 4 ? !next.exists : next.exists && next.isHittable)
            }
            XCTAssertEqual(first.frame.size, size)
            XCTAssertTrue(first.isSelected)
        }
    }

    func testStripScrollsASelectedCardClearOfTheArrowsAndTheFade() throws {
        let app = try launch("media-strip", ["--fixture-gallery", "--fixture-strip-count", "30"])
        continueAfterFailure = true
        let window = control(app, "history.window")
        XCTAssertTrue(control(app, "strip.row.1").isSelected)
        let selected = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'strip.row.' AND selected == true")).firstMatch
        // The element covers a card's content, 9 points inside its border.
        func card() -> CGRect { selected.frame.insetBy(dx: -9, dy: -9) }
        func press(_ key: XCUIKeyboardKey, times: Int) {
            for _ in 0..<times { app.typeKey(key, modifierFlags: []) }
        }
        func expectClear(_ message: String, _ clear: (CGRect, CGRect) -> Bool) {
            waitUntil(message) { clear(card(), window.frame) }
            for arrow in [app.buttons["strip.previous"], app.buttons["strip.next"]] where arrow.exists {
                XCTAssertFalse(card().intersects(arrow.frame), message + ": " + arrow.identifier)
            }
        }
        // The fade ends 48 points inside the window at each side.
        press(.rightArrow, times: 14)
        expectClear("Scrolling right keeps the card clear") { $0.midX > $1.midX && $0.maxX <= $1.maxX - 47.5 }
        press(.leftArrow, times: 9)
        expectClear("Scrolling left keeps the card clear") { $0.midX < $1.midX && $0.minX >= $1.minX + 47.5 }
        // A new row limit moves the selection into view without a change of selection.
        press(.rightArrow, times: 15)
        selectOption(app, "strip.rows.2")
        // The rows fade from 43 to 74 points under the top of the window and over the last 31 points of the bank.
        expectClear("The new rows keep the card clear") {
            abs($1.height - 322) <= 1 && $0.minY >= $1.minY + 73.5 && $0.maxY <= $1.maxY - 39.5
        }
        press(.upArrow, times: 1)
        expectClear("Scrolling up keeps the card clear") {
            $0.minY >= $1.minY + 73.5 && $0.maxY <= $1.maxY - 39.5
        }
    }

    func testStripIconAndPasteOptionsWorkAcrossRowLimits() throws {
        let app = try launch("paste-slots")
        openStrip(app)
        let hint = control(app, "strip.useSelection")
        let first = control(app, "strip.row.1")
        let second = control(app, "strip.row.2")
        first.click()
        XCTAssertTrue(first.isSelected)
        XCTAssertFalse(app.descendants(matching: .any)["fixture.paste.1"].exists)
        selectOption(app, "strip.showIcons")
        selectOption(app, "strip.rows.2")
        let icons = option(app, "strip.showIcons")
        let paste = control(app, "strip.pasteOnClick")
        XCTAssertFalse(checked(icons))
        XCTAssertTrue(checked(control(app, "strip.rows.2")))
        XCTAssertFalse(checked(control(app, "strip.rows.1")))
        XCTAssertTrue(paste.isHittable && paste.isEnabled)
        XCTAssertEqual(paste.label.isEmpty ? paste.title : paste.label, "Paste on click")
        XCTAssertFalse(checked(paste))
        paste.click()
        XCTAssertTrue(paste.waitForNonExistence(timeout: 4))
        XCTAssertTrue(hint.exists, "The explicit action stays next to Paste on click")
        second.click()
        XCTAssertTrue(control(app, "fixture.paste.2").exists)
        selectOption(app, "strip.rows.1")
        selectOption(app, "strip.pasteOnClick")
        XCTAssertTrue(hint.waitForExistence(timeout: 4))
        first.click()
        XCTAssertTrue(first.isSelected && app.descendants(matching: .any)["fixture.paste.2"].exists)
        selectOption(app, "strip.showIcons")
        let restored = option(app, "strip.showIcons")
        XCTAssertTrue(checked(restored))
        XCTAssertTrue(checked(control(app, "strip.rows.1")))
        XCTAssertFalse(checked(control(app, "strip.rows.2")))
        let settings = control(app, "strip.openSettings")
        XCTAssertTrue(settings.isEnabled && settings.isHittable)
        XCTAssertFalse(app.descendants(matching: .any)["fixture.strip.settings"].exists)
        XCTAssertFalse(app.buttons["settings.section.view"].exists)
        settings.click()
        XCTAssertTrue(settings.waitForNonExistence(timeout: 4))
        let origin = app.descendants(matching: .any)["fixture.strip.settings"]
        XCTAssertTrue(origin.waitForExistence(timeout: 4))
        XCTAssertTrue(origin.descendants(matching: .any)["strip.layout"].exists)
        app.assertSettingsPart("view.strip")
        let window = app.windows.containing(.any, identifier: "settings.page").element
        let rows = control(window, "view.strip.rows")
        XCTAssertNotEqual(window.identifier, origin.identifier)
        let page = control(window, "settings.page")
        waitUntil("Quick strip settings should reveal Row limit without scrolling") {
            rows.isEnabled && rows.isHittable && window.frame.contains(rows.frame) && page.frame.contains(rows.frame)
        }
    }

    func testStripOpensWithoutHeaderFocusRings() throws {
        try checkHeader([])
    }

    func testIconlessStripOpensWithoutHeaderFocusRings() throws {
        try checkHeader(["--fixture-no-icons"])
    }

    private func checkHeader(_ flags: [String]) throws {
        let app = try launch("media-strip", ["--fixture-gallery", "--debug-allow-screen-capture"] + flags)
        let window = control(app, "history.window")
        let controls = ["strip.layout", "strip.togglePeek", "strip.useSelection", "strip.openHistory"].map {
            ($0, control(window, $0))
        }
        guard window.identifier == "history.window" else {
            return XCTFail("Expected the fixture panel identifier history.window")
        }
        // XCTest can expose the floating PanelWindow (NSPanel) as a dialog on macOS.
        let role = window.elementType
        guard role == .window || role == .dialog else {
            return XCTFail("Expected history.window to be a window or dialog, got role \(role.rawValue)")
        }
        let frame = window.frame
        let display = CGDisplayBounds(CGMainDisplayID())
        guard display.contains(frame) else {
            return XCTFail("Quick strip frame \(frame) is outside the main display \(display)")
        }
        guard abs(frame.height - 174) <= 1 else {
            return XCTFail("Expected a one-row Quick strip height of 174 ± 1 pt, got \(frame.height)")
        }
        for (id, item) in controls {
            guard item.identifier == id else { return XCTFail("Expected header control identifier \(id)") }
            let bounds = item.frame
            guard !bounds.isEmpty, frame.contains(bounds) else {
                return XCTFail("Expected a nonempty \(id) frame inside \(frame), got \(bounds)")
            }
        }
        guard Guest.isEnabled else { return XCTFail("Header capture requires the synthetic test guest") }
        guard app.state == .runningForeground else {
            return XCTFail("The Quick strip fixture must be in the foreground for header capture")
        }

        // A focus ring extends outside the AX frame. Inspect only the synthetic window's header.
        let image = try XCTUnwrap(NSBitmapImageRep(data: window.screenshot().pngRepresentation))
        XCTAssertEqual(window.frame, frame)
        let scale = CGFloat(image.pixelsWide) / frame.width
        XCTAssertEqual(CGFloat(image.pixelsHigh), frame.height * scale, accuracy: 2)
        var linkInk = 0
        for (id, item) in controls {
            let rect = item.frame.offsetBy(dx: -frame.minX, dy: -frame.minY)
                .insetBy(dx: 0, dy: -5).applying(CGAffineTransform(scaleX: scale, y: scale)).integral
            XCTAssertGreaterThanOrEqual(rect.minY, 0)
            XCTAssertLessThan(rect.maxY, 45 * scale)
            for y in Int(rect.minY)..<Int(rect.maxY) {
                var blue = 0
                for x in Int(rect.minX)..<Int(rect.maxX) {
                    guard let c = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                          c.blueComponent - c.redComponent > 0.20,
                          c.blueComponent - c.greenComponent > 0.10 else { continue }
                    blue += 1
                }
                if id == "strip.openHistory" { linkInk += blue }
                XCTAssertLessThan(CGFloat(blue), rect.width * 0.7, "Unexpected focus ring on \(id)")
            }
        }
        XCTAssertLessThan(linkInk, 6, "Full history is regular text until the pointer is over it")
    }

    // macOS XCTest omits hasFocus. Compare the same button's tint as Tab moves through the strip.
    private func tabToPin(_ app: XCUIApplication, on card: XCUIElement) throws {
        let frame = card.frame
        let pins = app.buttons.matching(identifier: "Pin").allElementsBoundByIndex.filter {
            $0.frame.midX >= frame.minX && $0.frame.midX <= frame.maxX && $0.frame.minY >= frame.maxY
        }
        XCTAssertEqual(pins.count, 1)
        let pin = try XCTUnwrap(pins.first)
        let window = control(app, "history.window")
        func tint() throws -> CGFloat {
            guard Guest.isEnabled, app.state == .runningForeground, pin.isHittable,
                  window.frame.contains(pin.frame), CGDisplayBounds(CGMainDisplayID()).contains(pin.frame) else {
                throw Failure.missingHost
            }
            let image = try XCTUnwrap(NSBitmapImageRep(data: pin.screenshot().pngRepresentation))
            var total: CGFloat = 0
            for y in 0..<image.pixelsHigh {
                for x in 0..<image.pixelsWide {
                    let color = try XCTUnwrap(image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                    total += color.blueComponent - color.redComponent
                }
            }
            return total / CGFloat(image.pixelsWide * image.pixelsHigh)
        }
        let baseline = try tint()
        for _ in 0..<16 {
            app.typeKey(.tab, modifierFlags: [])
            if try tint() > baseline + 0.06 { return }
        }
        XCTFail("Tab did not visibly focus Pin on the selected card")
    }

    func testIconlessStripKeepsKeyboardSelectionAfterOptionsClose() throws {
        let app = try launch("media-strip", ["--fixture-gallery", "--fixture-no-icons", "--debug-allow-screen-capture"])
        let window = control(app, "history.window")
        let first = control(app, "strip.row.1")
        let second = control(app, "strip.row.2")
        let layout = control(app, "strip.layout")
        XCTAssertTrue(first.isSelected && layout.isHittable)
        app.typeKey(.rightArrow, modifierFlags: [])
        waitUntil("Right arrow moves to the next card") { second.isSelected && !first.isSelected }
        let one = option(app, "strip.rows.1")
        XCTAssertTrue(checked(one))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(one.waitForNonExistence(timeout: 4))
        XCTAssertTrue(window.exists, "Escape should close only Quick strip options")
        XCTAssertTrue(second.exists && second.isSelected && second.isHittable)
        XCTAssertTrue(layout.isHittable && layout.isEnabled)
        XCTAssertEqual(layout.value as? String, "One row")
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(one.waitForExistence(timeout: 4), "Space should reopen the focused row selector")
        XCTAssertFalse(app.descendants(matching: .any)["strip.peek"].exists)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(one.waitForNonExistence(timeout: 4))
        app.typeKey(.leftArrow, modifierFlags: [])
        waitUntil("Left arrow returns to the first card") { first.isSelected && !second.isSelected }
        app.typeKey(" ", modifierFlags: [])
        let peek = control(app, "strip.peek")
        XCTAssertFalse(one.exists)
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(peek.waitForNonExistence(timeout: 4))

        let third = control(app, "strip.row.3")
        let photo = control(app, "strip.row.4")
        third.click()
        XCTAssertTrue(third.isSelected && !third.label.contains("Pinned,"))
        // Selection alone keeps More away. Park the pointer on the header first.
        let more = app.descendants(matching: .any).matching(identifier: "strip.row.more")
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).hover()
        XCTAssertTrue(more.firstMatch.waitForNonExistence(timeout: 4))
        app.typeKey(".", modifierFlags: .command)
        let command = app.menuItems["Copy without pasting"]
        XCTAssertTrue(command.waitForExistence(timeout: 4), "Command-period still opens the selected card's menu")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(command.waitForNonExistence(timeout: 4))
        try tabToPin(app, on: third)
        XCTAssertTrue(third.isSelected && !peek.exists)
        waitUntil("Keyboard focus inside the card shows its More button") {
            more.count == 1 && abs(more.firstMatch.frame.midX - third.frame.midX) < third.frame.width / 2
        }
        app.typeKey(.rightArrow, modifierFlags: [])
        waitUntil("Right arrow should leave the focused card") { photo.isSelected && !third.isSelected }
        XCTAssertTrue(more.firstMatch.waitForNonExistence(timeout: 4), "More leaves with the focus")
        photo.hover()
        waitUntil("The pointer shows More in the card's title area") {
            more.count == 1 && more.firstMatch.isHittable && abs(more.firstMatch.frame.midX - photo.frame.midX) < photo.frame.width / 2
        }
        more.firstMatch.click()
        XCTAssertTrue(command.waitForExistence(timeout: 4), "More opens the menu of the hovered card")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(command.waitForNonExistence(timeout: 4))
        app.typeKey(" ", modifierFlags: [])
        _ = app.loadedPreview("preview.peek.poster")
        XCTAssertTrue(control(peek, "preview.transform").isHittable)
        XCTAssertTrue(photo.isSelected && first.label.contains("Pinned,"))
        XCTAssertFalse(third.label.contains("Pinned,") || photo.label.contains("Pinned,"))

        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(peek.waitForNonExistence(timeout: 4))
        let two = option(app, "strip.rows.2")
        let icons = control(app, "strip.showIcons")
        let options = control(app, "strip.options")
        XCTAssertTrue(checked(one) && !checked(two) && !checked(icons))
        // macOS XCTest omits hasFocus. Sample all commands in one frame with the pointer on the opener.
        let choices = [one, two, control(app, "strip.rows.3"), control(app, "strip.rows.4"),
                       icons, control(app, "strip.pasteOnClick"), control(app, "strip.automaticPeek"),
                       control(app, "strip.openSettings")]
        let frame = options.frame
        let rows = choices.map { $0.frame }
        guard choices.allSatisfy({ $0.isHittable }), rows.allSatisfy({ !$0.isEmpty && frame.contains($0) }),
              !frame.contains(CGPoint(x: layout.frame.midX, y: layout.frame.midY)) else {
            throw Failure.missingHost
        }
        func tints() throws -> [CGFloat] {
            guard Guest.isEnabled, app.state == .runningForeground, options.exists, options.frame == frame,
                  CGDisplayBounds(CGMainDisplayID()).contains(frame) else { throw Failure.missingHost }
            let image = try XCTUnwrap(NSBitmapImageRep(data: options.screenshot().pngRepresentation))
            return try rows.map { row in
                // The space before the checkmark stays clear for every title.
                let x = (row.minX + row.width * 0.8 - frame.minX) / frame.width
                let y = (row.midY - frame.minY) / frame.height
                let color = try XCTUnwrap(image.colorAt(x: Int(CGFloat(image.pixelsWide) * x),
                                                         y: Int(CGFloat(image.pixelsHigh) * y))?.usingColorSpace(.sRGB))
                return color.blueComponent - color.redComponent
            }
        }
        func focusedIndices() throws -> [Int] {
            let fills = try tints()
            return fills.indices.filter { fills[$0] > 0.4 }
        }
        let initial = try focusedIndices()
        XCTAssertLessThanOrEqual(initial.count, 1)
        var index = initial.first
        func move(_ key: XCUIKeyboardKey, to expected: Int) {
            app.typeKey(key, modifierFlags: [])
            waitUntil("Expected keyboard focus on \(choices[expected].identifier) after \(key)") {
                (try? focusedIndices()) == [expected]
            }
            index = expected
        }
        for _ in choices.indices {
            if index == 0 { break }
            move(.downArrow, to: ((index ?? -1) + 1) % choices.count)
        }
        move(.downArrow, to: 1)
        move(.upArrow, to: 0)
        move(.downArrow, to: 1)
        XCTAssertTrue(checked(one) && !checked(two) && !checked(icons))
        XCTAssertTrue(photo.isSelected && !peek.exists, "Option navigation must leave the strip selection alone")
        let idle = try tints()[4]
        icons.hover()
        waitUntil("Hover should give the icons command separate pointer feedback") {
            guard let hover = try? tints()[4] else { return false }
            return hover > idle + 0.04
        }
        XCTAssertEqual(try focusedIndices(), [1])
        XCTAssertLessThan(try tints()[4], 0.35)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(options.waitForNonExistence(timeout: 4))
        waitUntil("Return should apply the keyboard row limit") { layout.value as? String == "Up to 2 rows" }
        XCTAssertTrue(window.exists && photo.isSelected && !peek.exists)
        let reopened = option(app, "strip.showIcons")
        XCTAssertTrue(checked(two) && !checked(one) && !checked(reopened))
        reopened.click()
        XCTAssertTrue(reopened.waitForNonExistence(timeout: 4))
        XCTAssertTrue(checked(option(app, "strip.showIcons")) && checked(two))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(options.waitForNonExistence(timeout: 4))
        XCTAssertTrue(photo.isSelected)
    }

    func testPlaySitsInTheCenterOfVideoAndAudioPictures() throws {
        // This strip has both kinds of card in view.
        let app = try launch("media-strip", ["--fixture-gallery", "--fixture-match", "stripProxies"])
        let cards = app.buttons.matching(NSPredicate(format: "identifier MATCHES 'strip[.]row[.]([0-9]|unnumbered)'"))
        for title in ["Play video preview", "Open music player"] {
            let play = app.buttons[title].firstMatch
            XCTAssertTrue(play.waitForExistence(timeout: 8), title)
            let button = play.frame
            let card = cards.allElementsBoundByIndex.map(\.frame).first {
                $0.contains(CGPoint(x: button.midX, y: button.minY))
            }
            guard let card else { XCTFail("\(title) belongs to no card"); continue }
            // The picture fills the top 69 points of a card. The metadata row stays below it.
            XCTAssertEqual(button.midX, card.midX, accuracy: 1, title)
            XCTAssertEqual(button.midY, card.minY + 34.5, accuracy: 1, title)
        }
    }

    func testStripSpacePeekShowsActionsBelowCardsAndCollapses() throws {
        let app = try launch("media-strip", ["--fixture-gallery"])
        let window = control(app, "history.window")
        let first = control(app, "strip.row.1")
        let hint = control(app, "strip.togglePeek")
        let initial = window.frame.size
        XCTAssertTrue(first.isSelected && first.isHittable)
        XCTAssertEqual(hint.value as? String, "Collapsed")
        XCTAssertFalse(app.descendants(matching: .any)["strip.peek"].exists)
        app.typeKey(" ", modifierFlags: [])
        let peek = control(app, "strip.peek")
        _ = control(peek, "preview.link")
        waitUntil("Peek should expand inside the strip below the cards") {
            abs(window.frame.height - initial.height - peek.frame.height - 9) <= 2 &&
                window.frame.contains(peek.frame) && peek.frame.height < 270 &&
                peek.frame.minY > first.frame.maxY && hint.value as? String == "Expanded"
        }
        let noteHeight = peek.frame.height
        let actions = ["preview.paste", "preview.plain", "preview.transform", "preview.more"].map {
            control(peek, $0)
        }
        for item in actions {
            XCTAssertTrue(item.isEnabled && item.isHittable && peek.frame.contains(item.frame), item.identifier)
        }
        for (left, right) in zip(actions, actions.dropFirst()) {
            XCTAssertLessThan(left.frame.maxX, right.frame.minX)
            XCTAssertEqual(left.frame.midY, right.frame.midY, accuracy: 2)
        }
        XCTAssertEqual(actions[0].frame.minX - peek.frame.minX, 19, accuracy: 2)
        XCTAssertEqual(actions[3].label, "More")
        actions[2].click()
        XCTAssertTrue(app.menuItems["All transforms…"].waitForExistence(timeout: 4))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.menuItems["All transforms…"].waitForNonExistence(timeout: 4))
        XCTAssertTrue(peek.exists && first.isSelected)
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(peek.waitForNonExistence(timeout: 4))
        waitUntil("Collapsing keeps the selected card at the original size") {
            window.frame.size == initial && first.isSelected && first.isHittable
        }
        let short = control(app, "strip.row.5")
        short.click()
        XCTAssertTrue(short.isSelected)
        app.typeKey(" ", modifierFlags: [])
        let reading = control(peek, "preview.peek.reading")
        XCTAssertTrue(displayed(reading).contains("We’ll meet at"))
        let paste = control(peek, "preview.paste")
        waitUntil("The shorter text should shrink both the peek and the panel") {
            peek.frame.height < noteHeight && window.frame.contains(peek.frame) &&
                abs(window.frame.height - initial.height - peek.frame.height - 9) <= 2
        }
        XCTAssertEqual(reading.frame.minY - peek.frame.minY, 12, accuracy: 3)
        // Eight points, the line above the actions and the action row's own inset.
        XCTAssertEqual(paste.frame.minY - reading.frame.maxY, 20, accuracy: 3)
        XCTAssertEqual(peek.frame.maxY - paste.frame.maxY, 11, accuracy: 2)
        XCTAssertFalse(peek.descendants(matching: .any)["preview.summary"].exists)
        XCTAssertFalse(peek.descendants(matching: .any)["preview.media.summary"].exists)
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(peek.waitForNonExistence(timeout: 4))
        waitUntil("The short peek should collapse fully") { window.frame.size == initial && short.isSelected }
    }

    func testMenuCaptureMediaNamesSurvivePauseAndResume() throws {
        let app = try launch("menu")
        let master = control(app, "menu.visualMedia")
        let summary = control(app, "menu.mediaSettings")
        XCTAssertTrue(master.isEnabled && master.isHittable)
        XCTAssertEqual(master.label, "Capture media")
        let names = "Images · Videos · Audio"
        XCTAssertEqual(summary.label, names)
        master.click()
        waitUntil("Pause keeps all chosen kinds visible") { summary.label == "Off · " + names }
        master.click()
        waitUntil("Resume restores all chosen kinds") { summary.label == names && summary.isHittable }
    }
}
#endif
