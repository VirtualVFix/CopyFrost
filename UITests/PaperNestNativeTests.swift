// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import XCTest

@MainActor
extension XCUIApplication {
    private func settingsPartButton(_ part: String, file: StaticString, line: UInt) -> XCUIElement {
        let button = buttons.matching(identifier: "settings.part." + part).element
        XCTAssertTrue(button.waitForExistence(timeout: 5), "Missing Settings button \(part)", file: file, line: line)
        XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 5), part, file: file, line: line)
        return button
    }

    func selectSettingsPart(_ part: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = settingsPartButton(part, file: file, line: line)
        XCTAssertTrue(button.isEnabled, part, file: file, line: line)
        button.click()
        assertSettingsPart(part, file: file, line: line)
    }

    // Search, deep links and section restoration must reach the pane without an extra click.
    func assertSettingsPart(_ part: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = settingsPartButton(part, file: file, line: line)
        XCTAssertTrue(button.wait(for: \.isSelected, toEqual: true, timeout: 5), part, file: file, line: line)
        let section = part.prefix { $0 != "." }
        XCTAssertTrue(buttons["settings.section.\(section)"].isSelected, part, file: file, line: line)
    }

    /// Media is decoded after the preview toolbar is mounted. Wait for the
    /// chosen content, including AVFoundation preparation on a cold guest.
    func loadedPreview(_ identifier: String, appearance: String? = nil,
                       file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let marker = descendants(matching: .any).matching(identifier: identifier).firstMatch
        if identifier == "preview.audio.waveform" {
            // Cold AVFoundation preparation and waveform publication are distinct steps.
            // Keep the waveform assertion even when the playback controls are already visible.
            let playback = buttons["preview.playback"]
            guard playback.exists || playback.waitForExistence(timeout: 60) else {
                let loading = progressIndicators["Loading preview"].firstMatch.exists
                let failed = staticTexts["Preview unavailable"].firstMatch.exists
                XCTFail("Audio preparation timed out in \(appearance ?? "current"). Loading \(loading). Unavailable \(failed).",
                        file: file, line: line)
                return marker
            }
        }
        guard marker.exists || marker.waitForExistence(timeout: 25) else {
            // Keep the failure diagnostic limited to the fixture and control presence.
            let expected = ["preview.media.summary", "preview.playback", "preview.audio.waveform",
                            "preview.info", "preview.proxy", "preview.summary"]
            let present = expected.filter { descendants(matching: .any).matching(identifier: $0).firstMatch.exists }
            let unavailable = staticTexts["Preview unavailable"].firstMatch.exists
            let loading = progressIndicators["Loading preview"].firstMatch.exists
                || staticTexts["Loading preview…"].firstMatch.exists
            let tone = appearance ?? "current"
            XCTFail("Preview did not load \(identifier) in \(tone). Present \(present). Loading \(loading). Unavailable \(unavailable).",
                    file: file, line: line)
            return marker
        }
        return marker
    }

    /// The submenu duplicates the pin titles. Only direct children above its disclosure are pins.
    func previewTransformPin(_ title: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let items = menus.containing(.menuItem, identifier: "All transforms…").children(matching: .menuItem)
        let all = items["All transforms…"]
        let pin = items[title]
        XCTAssertTrue(all.waitForExistence(timeout: 4) && all.isHittable, file: file, line: line)
        XCTAssertTrue(pin.waitForExistence(timeout: 4) && pin.isHittable && pin.isEnabled, file: file, line: line)
        XCTAssertLessThan(pin.frame.midY, all.frame.midY, file: file, line: line)
        return pin
    }
}

@MainActor
final class PaperNestNativeTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingControl, timeout, invalidSwitch }
    private var captureRequested: Bool { ProcessInfo.processInfo.environment["COPYFROST_NATIVE_REVIEW"] == "1" }

    private func launch(_ scene: String, _ appearance: String = "light",
                        extra: [String] = []) throws -> XCUIApplication {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw Failure.unauthorized }
        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning || app.wait(for: .notRunning, timeout: 3) else { throw Failure.alreadyRunning }
        app.launchEnvironment[Guest.variable] = Guest.name
        app.launchArguments = Guest.fixtureArguments(scene, appearance) + extra
        if captureRequested && scene != "expiration" && !extra.contains("--debug-allow-screen-capture") {
            app.launchArguments.append("--debug-allow-screen-capture")
        }
        app.launch()
        addTeardownBlock { @MainActor in
            if app.state != .notRunning {
                app.terminate()
                XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
            }
        }
        return app
    }

    private func capture(_ name: String, _ app: XCUIApplication, containing item: XCUIElement) throws {
        guard captureRequested else { return }
        XCTAssertTrue(item.isHittable)
        // A popover's window has an empty margin of 13 points for its shadow. It may reach past the screen edge.
        let screen = CGDisplayBounds(CGMainDisplayID()).insetBy(dx: -13, dy: -13)
        var frames: [CGRect] = []
        for kind in [XCUIElement.ElementType.sheet, .dialog, .popover, .window] {
            for surface in app.descendants(matching: kind).allElementsBoundByIndex {
                let frame = surface.frame
                frames.append(frame)
                guard frame.width > 175, frame.height > 100, frame.contains(item.frame),
                      screen.contains(frame) else { continue }
                let shot = surface.screenshot()
                XCTAssertEqual(surface.frame, frame)
                XCTAssertTrue(item.exists && item.isHittable)
                let attachment = XCTAttachment(screenshot: shot)
                attachment.name = "PaperNest-" + name
                attachment.lifetime = .keepAlways
                add(attachment)
                return
            }
        }
        XCTFail("No fixture surface encloses the requested control \(item.frame): \(frames)")
        throw Failure.missingControl
    }

    // A media popover can extend past its parent window. Taking a screenshot
    // of History in that case would silently truncate the Done button.
    private func captureDetails(_ name: String, _ app: XCUIApplication, popup: XCUIElement,
                                save: XCUIElement, done: XCUIElement) throws {
        let pinned = popup.staticTexts["Pinned"]
        let expiry = popup.staticTexts["Expiry"]
        try waitFor("All detail fields and actions should fit in the popover") {
            guard popup.exists, pinned.isHittable, expiry.isHittable else { return false }
            let frame = popup.frame
            let screen = CGDisplayBounds(CGMainDisplayID())
            return [pinned, expiry, save, done].allSatisfy {
                frame.contains($0.frame) && screen.contains($0.frame)
            } && expiry.frame.maxY < done.frame.minY
        }
        guard captureRequested else { return }
        guard Guest.isEnabled && app.state == .runningForeground else { throw Failure.unauthorized }
        let frame = popup.frame
        // At the edge of the display AppKit's outer shadow can be clipped.
        // The 334-point details surface must fit even when AppKit clips its outer shadow.
        let contentWidth: CGFloat = 334
        XCTAssertTrue((contentWidth...(contentWidth + 36)).contains(frame.width))
        let margin = max(0, (frame.width - contentWidth) / 2)
        XCTAssertTrue(CGDisplayBounds(CGMainDisplayID()).contains(frame.insetBy(dx: margin, dy: margin)))
        let shot = popup.screenshot()
        let pixels = try XCTUnwrap(NSBitmapImageRep(data: shot.pngRepresentation))
        let scale = CGFloat(pixels.pixelsHigh) / frame.height
        XCTAssertGreaterThanOrEqual(scale, 1)
        XCTAssertGreaterThanOrEqual(CGFloat(pixels.pixelsWide) / scale, contentWidth)
        XCTAssertLessThanOrEqual(CGFloat(pixels.pixelsWide) / scale, frame.width + 1)
        XCTAssertEqual(popup.frame, frame)
        XCTAssertTrue(save.isHittable && done.isHittable && app.state == .runningForeground)
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "PaperNest-" + name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func control(_ root: XCUIElement, _ id: String,
                         file: StaticString = #filePath, line: UInt = #line) throws -> XCUIElement {
        let item = root.descendants(matching: .any)[id]
        guard item.waitForExistence(timeout: 5) else {
            XCTFail("Missing fixture control \(id)", file: file, line: line)
            throw Failure.missingControl
        }
        return item
    }

    private func waitFor(_ message: String, file: StaticString = #filePath, line: UInt = #line,
                         _ condition: () throws -> Bool) throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        repeat {
            if try condition() { return }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        } while ContinuousClock.now < deadline
        XCTFail(message, file: file, line: line)
        throw Failure.timeout
    }

    private func text(_ item: XCUIElement) -> String {
        item.label + " " + (item.value as? String ?? "")
    }

    private func isOn(_ item: XCUIElement) throws -> Bool {
        if let number = item.value as? NSNumber { return number.boolValue }
        if let value = item.value as? String, ["0", "1"].contains(value) { return value == "1" }
        throw Failure.invalidSwitch
    }

    private func pin(_ app: XCUIApplication, beside row: XCUIElement, label: String) throws -> XCUIElement {
        let buttons = app.buttons.matching(identifier: "menu.row.pin")
        let matches = buttons.allElementsBoundByIndex.filter {
            $0.label == label && abs($0.frame.midY - row.frame.midY) <= 3
        }
        XCTAssertEqual(matches.count, 1)
        let button = try XCTUnwrap(matches.first)
        XCTAssertTrue(button.isEnabled && button.isHittable)
        XCTAssertGreaterThan(button.frame.minX, row.frame.maxX)
        return button
    }

    // Sample only the synthetic button's interior. Exclude its tinted border and background.
    private func amberInk(_ button: XCUIElement) throws -> CGFloat? {
        let pixels = try XCTUnwrap(NSBitmapImageRep(data: button.screenshot().pngRepresentation))
        var tones: [CGFloat] = []
        var ink: [CGPoint] = []
        for y in pixels.pixelsHigh / 5 ..< pixels.pixelsHigh * 4 / 5 {
            for x in pixels.pixelsWide / 5 ..< pixels.pixelsWide * 4 / 5 {
                guard let rgb = pixels.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      rgb.redComponent > 0.58, rgb.redComponent - rgb.greenComponent > 0.15,
                      rgb.greenComponent - rgb.blueComponent > 0.22 else { continue }
                ink.append(CGPoint(x: x, y: y))
                tones.append(rgb.greenComponent / rgb.redComponent)
            }
        }
        guard tones.count >= 4 else { return nil }
        // The narrow end of the tilted pin extends left of the head. An upright pin fails this check.
        let left = try XCTUnwrap(ink.map(\.x).min())
        let right = try XCTUnwrap(ink.map(\.x).max())
        let band = (right - left) / 4
        let tip = ink.filter { $0.x <= left + band }
        let head = ink.filter { $0.x >= right - band }
        func centerY(_ points: [CGPoint]) -> CGFloat {
            points.reduce(0) { $0 + $1.y } / CGFloat(points.count)
        }
        XCTAssertGreaterThan(abs(centerY(tip) - centerY(head)), CGFloat(pixels.pixelsHigh) * 0.1)
        return tones.sorted()[tones.count / 2]
    }

    func testMenuPinKeepsAmberColumnAndShortcutWhenMovingInAndOutOfPinnedFirst() throws {
        for theme in ["light", "dark"] {
            let app = try launch("menu", theme, extra: ["--fixture-gallery", "--debug-allow-screen-capture"])
            let first = try control(app, "menu.row.1")
            let regular = try control(app, "menu.row.2")
            let photo = try control(app, "menu.row.4")
            XCTAssertTrue(first.label.hasPrefix("Item 1, Pinned,"))
            XCTAssertLessThan(regular.frame.midY, photo.frame.midY)
            let reference = try pin(app, beside: first, label: "Unpin")
            let amber = try XCTUnwrap(amberInk(reference))
            let before = try pin(app, beside: photo, label: "Pin")
            let column = before.frame.midX
            XCTAssertEqual(column, reference.frame.midX, accuracy: 1)
            XCTAssertNil(try amberInk(before))
            try capture(theme + "-menu-ordinary", app, containing: before)
            before.click()
            try waitFor("Slot four should follow the first pin and precede the regular rows") {
                photo.exists && photo.label.hasPrefix("Item 4, Pinned,") &&
                    first.frame.midY < photo.frame.midY && photo.frame.midY < regular.frame.midY
            }
            let after = try pin(app, beside: photo, label: "Unpin")
            XCTAssertEqual(after.frame.midX, column, accuracy: 1)
            XCTAssertEqual(try XCTUnwrap(amberInk(after)), amber, accuracy: 0.08)
            try capture(theme + "-menu-pinned-first", app, containing: after)
            after.click()
            try waitFor("Unpin should restore the fourth shortcut to its original group") {
                photo.exists && photo.label.hasPrefix("Item 4,") && !photo.label.contains("Pinned,") &&
                    regular.frame.midY < photo.frame.midY
            }
            let restored = try pin(app, beside: photo, label: "Pin")
            XCTAssertEqual(restored.frame.midX, column, accuracy: 1)
            XCTAssertNil(try amberInk(restored))
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
    }

    func testSettingsSearchRevealsActualViewAndRecipeControls() throws {
        for theme in ["dark", "light"] {
            let app = try launch("settings-general", theme, extra: ["--fixture-small-settings"])
            let field = try control(app, "settings.search")
            func navigate(_ phrase: String, _ route: String, _ part: String, _ destination: String) throws {
                field.click()
                app.typeKey("a", modifierFlags: .command)
                field.typeText(phrase)
                let result = try control(app, "settings.result." + route)
                try waitFor("Expected the requested settings destination") { result.isHittable }
                if route == "view.peek" {
                    try capture(theme + "-settings-wildcards", app, containing: result)
                }
                result.click()
                app.assertSettingsPart(part)
                let anchor = try control(app, destination)
                let interactive = anchor.elementType == .radioGroup ? anchor.radioButtons.firstMatch : anchor
                try waitFor("Settings search should bring \(destination) into view") {
                    interactive.exists && interactive.isHittable && field.value as? String == ""
                }
            }
            try navigate("app appearance", "view.appearance", "view.layout", "view.appearance")
            try navigate("icon appearance", "view.icon", "view.layout", "view.iconAppearance")
            try navigate("space p*", "view.peek", "view.content", "view.content.space-peek")
            try navigate("Use proxies for all media", "capture.proxy", "capture.proxies", "capture.proxy.media")
            try navigate("terminal copies", "transforms.terminal", "transforms.format", "transforms.terminal.auto")
            XCTAssertFalse(app.buttons["activity.transforms.add"].exists)
            try navigate("Custom transforms", "transforms.selection", "transforms.pinned", "activity.transforms.add")
            XCTAssertFalse(app.descendants(matching: .any)["transforms.terminal.auto"].exists)
            try navigate("rules by source app", "transforms.rules", "transforms.rules", "transforms.rule.add")
            try navigate("pinned transforms", "transforms.pinned", "transforms.pinned", "activity.transforms.add")
            let preview = try control(app, "activity.transforms.preview")
            try waitFor("The pinned list should expose its History preview") { preview.isHittable }
            preview.click()
            let all = app.menuItems["All transforms…"].firstMatch
            XCTAssertTrue(all.waitForExistence(timeout: 8) && all.isEnabled)
            XCTAssertTrue(app.menuItems["Switch set…"].firstMatch.isEnabled)
            app.typeKey(.escape, modifierFlags: [])
            XCTAssertTrue(all.waitForNonExistence(timeout: 4))
            XCTAssertTrue(try control(app, "preview.transform").isHittable)
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
    }

    func testEditingAQuickStripCardStaysInItsPeek() throws {
        for peek in [false, true] {
            var flags = ["--fixture-gallery", "--fixture-strip-count", "15"]
            if peek { flags.append("--fixture-space-peek") }
            let app = try launch("media-strip", "dark", extra: flags)
            let first = try control(app, "strip.row.1")
            let layout = try control(app, "strip.layout")
            XCTAssertTrue(first.isHittable)
            first.click()
            let hint = try control(app, "strip.togglePeek")
            hint.click()
            let preview = try control(app, "strip.peek")
            try control(preview, "preview.more").click()
            let edit = app.menuItems["Edit item…"]
            XCTAssertTrue(edit.waitForExistence(timeout: 4) && edit.isEnabled)
            edit.click()
            let entry = app.textViews["Edit stored text"]
            XCTAssertTrue(entry.waitForExistence(timeout: 6))
            try waitFor("The editor should open under the card") {
                layout.exists && preview.exists && entry.frame.minY > first.frame.maxY && preview.frame.contains(entry.frame)
            }
            try control(app, "preview.editor.cancel").click()
            try waitFor("Cancel should restore the selected card and its Quick strip peek") {
                !entry.exists && layout.exists && first.exists && first.isSelected &&
                    preview.exists && preview.frame.minY > first.frame.maxY
            }
            try checkPeek(hint, shortcut: "Space", expanded: true)
            hint.click()
            XCTAssertTrue(preview.waitForNonExistence(timeout: 3))

            first.rightClick()
            XCTAssertTrue(edit.waitForExistence(timeout: 4) && edit.isEnabled)
            edit.click()
            XCTAssertTrue(entry.waitForExistence(timeout: 6))
            let save = try control(app, "preview.editor.save")
            try waitFor("The new editor must remain open and editable") {
                entry.isHittable && layout.exists && !save.isEnabled
            }
            entry.click()
            app.typeKey("a", modifierFlags: .command)
            entry.typeText("Edited note")
            try waitFor("Editing should enable Save") { save.isEnabled }
            save.click()
            try waitFor("Saving should keep the card in the strip") {
                layout.exists && layout.isHittable && !entry.exists && first.exists && first.isHittable
            }
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
    }

    /// A foreground app can still be building its gallery. Wait for the owned
    /// panel first and verify the actual selectable slot before sending input.
    private func firstGalleryRow(_ app: XCUIApplication, file: StaticString = #filePath,
                                 line: UInt = #line) throws -> XCUIElement {
        let panel = app.descendants(matching: .any).matching(identifier: "history.window").element
        guard panel.exists || panel.waitForExistence(timeout: 30),
              panel.elementType == .dialog || panel.elementType == .window else {
            XCTFail("The gallery did not present its History panel", file: file, line: line)
            throw Failure.missingControl
        }
        let row = panel.descendants(matching: .any).matching(identifier: "history.row.1").element
        guard row.exists || row.waitForExistence(timeout: 15),
              row.isHittable || row.wait(for: \.isHittable, toEqual: true, timeout: 5) else {
            XCTFail("The first History slot did not become available in the gallery", file: file, line: line)
            throw Failure.missingControl
        }
        return row
    }

    func testMaskedPreviewDeliveryRemainsDisabledAfterRevealing() throws {
        for theme in ["dark", "light"] { try checkMaskedPreview(theme) }
    }

    private func checkMaskedPreview(_ theme: String) throws {
        let app = try launch("history", theme, extra: ["--fixture-gallery", "--fixture-mask"])
        let first = try firstGalleryRow(app)
        first.click()
        let eye = try control(app, "preview.reveal")
        XCTAssertFalse(app.buttons["preview.paste"].exists)
        XCTAssertFalse(app.buttons["preview.plain"].exists)
        eye.click()
        let delivery = try control(app, "preview.paste")
        try waitFor("The current example may be read but cannot be sent during masking") {
            eye.label.contains("Hide item") && !delivery.isEnabled && !app.buttons["preview.plain"].exists
        }
        try capture(theme + "-revealed-one", app, containing: eye)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(eye.isHittable && !delivery.isEnabled)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }

    func testHistoryLayoutOffersTallChoicesAndWrapsFiltersOnlyWhenRequested() throws {
        for theme in ["dark", "light"] {
            let app = try launch("peek", theme, extra: ["--fixture-gallery", "--fixture-list-only"])
            let first = try control(app, "history.row.1")
            let initial = first.frame.minY
            let layout = try control(app, "history.viewOptions")
            layout.click()
            let done = app.buttons["history.viewOptions.done"]
            if !done.waitForExistence(timeout: 3) {
                XCTFail("Layout popovers \(app.popovers.count), windows \(app.windows.count), owner visible \(layout.exists), Done by name \(app.buttons["Done"].exists), groups \(app.descendants(matching: .any).matching(identifier: "history.viewOptions.controls").count)")
                throw Failure.missingControl
            }
            let heights = try ["view.preview-pane", "view.space-peek", "view.list-only", "view.quick-strip"].map {
                try control(app, $0).frame.height
            }
            XCTAssertGreaterThanOrEqual(heights.min() ?? 0, 60)
            XCTAssertLessThanOrEqual((heights.max() ?? 0) - (heights.min() ?? 0), 1)
            let wrap = try control(app, "view.wrap-filters")
            XCTAssertFalse(try isOn(wrap))
            try capture(theme + "-history-layout", app, containing: done)
            try waitFor("Wrap filters should be enabled in the layout controls") { wrap.isHittable }
            wrap.click()
            try waitFor("Wrap filters should reflect its selection") { try self.isOn(wrap) }
            done.click()
            try waitFor("Additional filter rows move the first item down") {
                !done.exists && first.frame.minY > initial + 12
            }
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
    }

    func testTransformReviewsKeepOriginalAboveResultAndConfirmReplacement() throws {
        for theme in ["dark", "light"] {
            for scene in ["json-review", "text-review", "color-review", "terminal-review"] {
                let app = try launch(scene, theme, extra: ["--fixture-gallery"])
                let original = try control(app, "transform.original")
                let output = try control(app, "transform.result")
                let replace = try control(app, "transform.replace")
                try waitFor("Both compared blocks and the action should be on screen") {
                    replace.isHittable && replace.isEnabled && output.frame.height > 8 && original.frame.height > 8
                }
                XCTAssertLessThanOrEqual(original.frame.maxY, output.frame.minY)
                XCTAssertEqual(original.frame.minX, output.frame.minX, accuracy: 3)
                XCTAssertTrue(text(try control(app, "transform.original.label")).contains("Original · Text"))
                if scene == "text-review" {
                    replace.click()
                    let confirm = try control(app, "transform.confirm")
                    XCTAssertFalse(app.buttons["transform.use"].exists)
                    try capture(theme + "-text-confirm", app, containing: confirm)
                    try control(app, "transform.back").click()
                    XCTAssertTrue(replace.waitForExistence(timeout: 3))
                }
                app.terminate()
                XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
            }
        }
    }

    func testItemDetailsShowsSaveForTextAudioAndAnAvailableImageProxy() throws {
        for theme in ["light", "dark"] {
            for (scene, topic) in [("history", "note-info"), ("audio-preview", "audio-info"),
                                   ("proxy-history", "reference-info")] {
                var arguments = ["--fixture-gallery"]
                if scene == "proxy-history" { arguments += ["--fixture-match", "filterProxies"] }
                let app = try launch(scene, theme, extra: arguments)
                // The toolbar is mounted before a media read finishes. Wait for the
                // intended row's content before resolving the reusable Info button.
                let anchor: String = switch scene {
                case "audio-preview": "preview.audio.waveform"
                case "proxy-history": "preview.proxy"
                default: "preview.summary"
                }
                _ = app.loadedPreview(anchor, appearance: theme)
                let info = app.buttons["preview.info"].firstMatch
                XCTAssertTrue(info.waitForExistence(timeout: 6))
                try waitFor("An available \(topic) item should open details") { info.isEnabled && info.isHittable }
                info.click()
                let done = try control(app, "preview.info.done")
                let save = try control(app, "preview.info.save")
                try waitFor("Save and Done should both be reachable without resizing") {
                    save.isHittable && save.isEnabled && done.isHittable && done.isEnabled
                }
                let popup = app.popovers.firstMatch
                if scene != "history" {
                    XCTAssertTrue(try control(popup, "details.media").isHittable)
                    let field = scene == "audio-preview" ? "Duration" : "Dimensions"
                    XCTAssertTrue(popup.staticTexts[field].firstMatch.waitForExistence(timeout: 5))
                }
                try captureDetails(theme + "-" + topic, app, popup: popup, save: save, done: done)
                done.click()
                XCTAssertTrue(save.waitForNonExistence(timeout: 4))
                XCTAssertTrue(info.isHittable)
                app.terminate()
                XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
            }
        }
    }

    func testActivityMenuSwitchesSetsAndOffersCustomBeforeAListExists() throws {
        let app = try launch("history", "dark", extra: ["--fixture-gallery"])
        let picker = try control(app, "history.filterSet")
        let first = try control(app, "history.row.1")
        XCTAssertTrue(picker.isHittable && first.isHittable)
        for name in ["AI & prompts", "Documents", "Basic", "Custom"] {
            picker.click()
            let choices = app.menus.containing(.menuItem, identifier: "All filters").children(matching: .menuItem)
            let choice = choices[name]
            XCTAssertTrue(choice.waitForExistence(timeout: 4) && choice.isEnabled)
            XCTAssertTrue(choices["Custom"].exists)
            XCTAssertTrue(choices["Custom"].isEnabled)
            choice.click()
            try waitFor("The chosen activity should reopen History with its filters") {
                self.text(picker).contains(name) && picker.isHittable && first.exists && first.isHittable
            }
        }
        XCTAssertFalse(app.windows["CopyFrost Settings"].exists)
    }

    func testMaskingOffRestoresTheFilterRowWithAllFiltersAtItsEnd() throws {
        let app = try launch("history", "dark", extra: ["--fixture-mask"])
        XCTAssertTrue(try control(app, "recording.masked").exists)
        XCTAssertFalse(app.descendants(matching: .any)["history.allFilters"].exists)
        try control(app, "recording.maskingOff").click()
        let all = try control(app, "history.allFilters")
        let picker = try control(app, "history.filterSet")
        try waitFor("Masking off should bring back the filter row") {
            all.isHittable && !app.descendants(matching: .any)["recording.masked"].exists
        }
        XCTAssertGreaterThan(all.frame.minX, picker.frame.maxX)
        all.click()
        // The list draws its rows on demand, so look for this one.
        try control(app, "chooser.filters.search").click()
        app.typeText("transcripts")
        XCTAssertTrue(try control(app, "chooser.filters.use.transcript").isHittable)
        app.typeKey(.escape, modifierFlags: [])
    }

    func testFourRowsSelectTheLastDataCardWithoutGivingItANumber() throws {
        let app = try launch("media-strip", "dark", extra: [
            "--fixture-gallery", "--fixture-strip-rows", "4", "--fixture-match", "fourth"
        ])
        let layout = try control(app, "strip.layout")
        let window = try control(app, "history.window")
        let previous = try control(app, "strip.previous")
        let cards = app.descendants(matching: .any).matching(identifier: "strip.row.unnumbered")
        let last = cards.matching(NSPredicate(format: "label CONTAINS %@", "54")).firstMatch
        try waitFor("Show the unnumbered last card in the lower part of the strip") {
            last.exists && last.isHittable && last.isSelected && window.frame.contains(last.frame)
                && previous.isHittable && layout.isHittable
        }
        XCTAssertFalse(app.buttons["strip.next"].exists)
        XCTAssertLessThanOrEqual(window.frame.height, 564)
    }

    func testMaskedStatusMenuDisablesPasteAndKeepsSetupAndUpdates() throws {
        let app = try launch("menu", "dark", extra: ["--fixture-mask"])
        let first = try control(app, "menu.row.1")
        let mask = try control(app, "menu.maskRecords")
        XCTAssertTrue(try isOn(mask))
        XCTAssertTrue(first.label.contains("Protected item"))
        let paste = app.buttons.matching(identifier: "menu.row.paste")
        XCTAssertEqual(paste.count, 5)
        XCTAssertTrue(paste.allElementsBoundByIndex.allSatisfy { !$0.isEnabled })
        let status = try control(app, "menu.status")
        XCTAssertTrue(text(status).contains("Masked"))
        XCTAssertFalse(app.buttons["Logs…"].exists)
        let news = app.buttons["What’s New"]
        let setup = app.buttons["Set Up CopyFrost…"]
        XCTAssertTrue(news.isHittable && setup.isHittable)
        XCTAssertLessThan(news.frame.midY, setup.frame.midY)
        XCTAssertLessThan(setup.frame.midY, app.buttons["About CopyFrost"].frame.midY)
        app.typeKey("1", modifierFlags: .command)
        XCTAssertTrue(mask.isHittable && first.label.contains("Protected item"))
        mask.click()
        try waitFor("Turning off masking should restore the ordinary paste controls") {
            paste.count == 5 && paste.allElementsBoundByIndex.allSatisfy { $0.isEnabled }
        }
        XCTAssertFalse(text(status).contains("Masked"))
    }

    func testStatusMenuOpensCleanupWithoutDiscardingTheSelection() throws {
        let app = try launch("menu", extra: ["--fixture-history-full"])
        XCTAssertTrue(try control(app, "menu.row.1").isHittable)
        XCTAssertTrue(text(try control(app, "menu.status")).contains("History full"))
        let cleanup = app.buttons["Clean Up History…"]
        XCTAssertTrue(cleanup.isEnabled && cleanup.isHittable)
        try capture("menu-history-full", app, containing: cleanup)
        cleanup.click()
        let review = try control(app, "cleanup.review")
        XCTAssertTrue(try control(app, "settings.section.cleanup").isSelected)
        XCTAssertTrue(try control(app, "cleanup.selectAll").exists)
        XCTAssertFalse(app.buttons["cleanup.delete"].exists)
        try control(app, "settings.section.general").click()
        XCTAssertTrue(review.waitForNonExistence(timeout: 3))
    }

    func testMaskedFullMenuKeepsCleanupDisabled() throws {
        let app = try launch("menu", "dark", extra: ["--fixture-history-full", "--fixture-mask"])
        // The switch says that records are masked, so the menu adds no notice.
        XCTAssertTrue(try isOn(control(app, "menu.maskRecords")))
        XCTAssertFalse(app.descendants(matching: .any)["recording.masked"].exists)
        let cleanup = app.buttons["Clean Up History…"]
        XCTAssertTrue(cleanup.exists && !cleanup.isEnabled)
        try control(app, "menu.maskRecords").click()
        try waitFor("Cleanup should be available when masking ends") { cleanup.isEnabled }
    }

    func testFinishSetupFromMenuOpensTheActualGuideAndCanClose() throws {
        let app = try launch("menu", "dark", extra: ["--fixture-setup-skipped"])
        let finish = app.buttons["Continue setup"]
        XCTAssertTrue(finish.waitForExistence(timeout: 5) && finish.isHittable)
        XCTAssertTrue(app.buttons["Set Up CopyFrost…"].isHittable)
        finish.click()
        let next = try control(app, "setup.continue")
        XCTAssertTrue(next.isEnabled && next.isHittable)
        try control(app, "setup.skip").click()
        XCTAssertTrue(next.waitForNonExistence(timeout: 3))
    }

    private func checkPeek(_ button: XCUIElement, shortcut: String, expanded: Bool,
                           file: StaticString = #filePath, line: UInt = #line) throws {
        try waitFor("Peek should announce its current state", file: file, line: line) {
            button.exists && button.isHittable && button.label == "Peek" &&
                button.value as? String == (expanded ? "Expanded" : "Collapsed")
        }
        // The keycap is drawn separately from the combined AX label. Check its footprint
        // as well as dispatching the assigned key in each scene.
        let strip = button.identifier == "strip.togglePeek"
        let key = (shortcut as NSString).size(withAttributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: strip ? 11.5 : 11, weight: .medium)
        ])
        let caption = ("Peek" as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: strip ? 11.5 : 11)])
        XCTAssertEqual(button.frame.width, key.width + (strip ? 8 + 4 : 6 + 3) + caption.width, accuracy: 3,
                       file: file, line: line)
    }

    func testListOnlySpaceAndClickablePeekShareExpansionWithoutSendingTheRow() throws {
        let app = try launch("keyboard")
        let first = try control(app, "history.row.1")
        let second = try control(app, "history.row.2")
        first.click()
        let gap = second.frame.midY - first.frame.midY
        let more = app.buttons["preview.more"]
        XCTAssertFalse(more.exists)
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(more.waitForExistence(timeout: 4))
        XCTAssertGreaterThan(second.frame.midY - first.frame.midY, gap + 70)
        let peek = try control(app, "history.togglePeek")
        try checkPeek(peek, shortcut: "Space", expanded: true)
        peek.click()
        XCTAssertTrue(more.waitForNonExistence(timeout: 3))
        try checkPeek(peek, shortcut: "Space", expanded: false)
        peek.click()
        XCTAssertTrue(more.waitForExistence(timeout: 3))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(more.waitForNonExistence(timeout: 3))
        try checkPeek(peek, shortcut: "Space", expanded: false)
        XCTAssertTrue(first.isHittable && second.isHittable)
    }

    func testArrowNavigationTransfersInlinePeekAndReboundSpaceKeepsItsLabel() throws {
        let app = try launch("keyboard", "dark", extra: ["--fixture-shift-peek"])
        let first = try control(app, "history.row.1")
        let second = try control(app, "history.row.2")
        let third = try control(app, "history.row.3")
        let gap = third.frame.midY - second.frame.midY
        let peek = try control(app, "history.togglePeek")
        try checkPeek(peek, shortcut: "⇧Space", expanded: false)
        app.typeKey(.downArrow, modifierFlags: [])
        try waitFor("Down should expand only the second row") {
            second.isSelected && abs(second.frame.midY - first.frame.midY - gap) < 6 &&
                third.frame.midY - second.frame.midY > gap + 70
        }
        XCTAssertEqual(app.buttons.matching(identifier: "preview.more").count, 1)
        try checkPeek(peek, shortcut: "⇧Space", expanded: true)
        try capture("history-keyboard-peek", app, containing: peek)
        app.typeKey(" ", modifierFlags: .shift)
        XCTAssertTrue(app.buttons["preview.more"].waitForNonExistence(timeout: 3))
        try checkPeek(peek, shortcut: "⇧Space", expanded: false)
        XCTAssertTrue(second.isSelected && peek.isHittable)
    }

    func testStripWrapUsesFixedCardPitchAndKeepsLayoutChoices() throws {
        let app = try launch("media-strip", extra: ["--fixture-gallery", "--fixture-strip-count", "10"])
        let layout = try control(app, "strip.layout")
        let first = try control(app, "strip.row.1")
        let second = try control(app, "strip.row.2")
        let pitch = second.frame.midX - first.frame.midX
        XCTAssertEqual(pitch, 107, accuracy: 1)
        layout.click()
        let two = try control(app, "strip.rows.2")
        XCTAssertTrue(two.isEnabled && two.isHittable)
        two.click()
        XCTAssertTrue(two.waitForNonExistence(timeout: 4))
        let last = try control(app, "strip.row.unnumbered")
        try waitFor("The tenth card should wrap under the first") {
            last.isHittable && abs(last.frame.midY - first.frame.midY - 121) < 2
        }
        XCTAssertEqual(second.frame.midX - first.frame.midX, pitch, accuracy: 1)
        XCTAssertEqual(last.frame.midX, first.frame.midX, accuracy: 1)
        try capture("strip-wrapped", app, containing: layout)
        layout.click()
        let one = try control(app, "strip.rows.1")
        XCTAssertTrue(try control(app, "strip.showIcons").isHittable)
        XCTAssertTrue(try control(app, "strip.pasteOnClick").isHittable)
        one.click()
        XCTAssertTrue(one.waitForNonExistence(timeout: 4))
        XCTAssertTrue(try control(app, "strip.next").isHittable)
        XCTAssertTrue(first.label.hasPrefix("Item 1,"))
        layout.click()
        let settings = try control(app, "strip.openSettings")
        XCTAssertTrue(settings.isEnabled && settings.isHittable)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(settings.waitForNonExistence(timeout: 4))
        XCTAssertTrue(first.isSelected && layout.isHittable)
    }

    func testOneRowStripMenuKeepsRowsIconsAndDeliveryChoicesTogether() throws {
        for theme in ["light", "dark"] {
            let app = try launch("media-strip", theme, extra: [
                "--fixture-gallery", "--fixture-strip-rows", "1", "--fixture-strip-count", "26"
            ])
            let first = try control(app, "strip.row.1")
            let layout = try control(app, "strip.layout")
            XCTAssertTrue(first.isHittable && layout.isHittable)
            let size = first.frame.size
            let window = try control(app, "history.window")
            let height = window.frame.height
            XCTAssertEqual(height, 174, accuracy: 1)
            layout.click()
            let settings = try control(app, "strip.openSettings")
            let popover = app.popovers.containing(.any, identifier: "strip.openSettings").firstMatch
            let popup = popover.exists ? popover : app.windows.containing(.any, identifier: "strip.openSettings").firstMatch
            XCTAssertTrue(popup.waitForExistence(timeout: 4))
            let ids = ["strip.rows.1", "strip.rows.2", "strip.rows.3", "strip.rows.4",
                       "strip.showIcons", "strip.pasteOnClick", "strip.automaticPeek", "strip.openSettings"]
            let titles = ["One row", "Up to 2 rows", "Up to 3 rows", "Up to 4 rows",
                          "Show item icons", "Paste on click", "Automatic Peek", "Quick strip settings…"]
            let items = try ids.map { try control(popup, $0) }
            try waitFor("All strip choices should fit together in the popover") {
                settings.isHittable && items.allSatisfy { $0.isHittable && popup.frame.contains($0.frame) }
            }
            let frame = popup.frame
            XCTAssertTrue((220...265).contains(frame.width))
            XCTAssertTrue(popup.staticTexts["Quick strip"].isHittable)
            var y = frame.minY
            for (item, title) in zip(items, titles) {
                XCTAssertTrue(item.isEnabled, title)
                XCTAssertEqual(item.label.isEmpty ? item.title : item.label, title)
                XCTAssertGreaterThanOrEqual(item.frame.minY, y, title)
                XCTAssertGreaterThanOrEqual(item.frame.height, 22, title)
                y = item.frame.maxY
            }
            if captureRequested {
                guard Guest.isEnabled, app.state == .runningForeground,
                      CGDisplayBounds(CGMainDisplayID()).contains(frame.insetBy(dx: 2, dy: 2)),
                      frame.width > 135, frame.height > 125 else { throw Failure.missingControl }
                let shot = popup.screenshot()
                XCTAssertEqual(frame, popup.frame)
                XCTAssertTrue(items[0].isHittable && settings.isHittable)
                let attachment = XCTAttachment(screenshot: shot)
                attachment.name = "PaperNest-" + theme + "-strip-options"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
            items[1].click()
            XCTAssertTrue(popup.waitForNonExistence(timeout: 4))
            try waitFor("Switching the row limit should wrap without resizing cards") {
                window.frame.height > height + 100 && app.buttons["strip.next"].isHittable &&
                    first.isHittable && first.frame.size == size
            }
            XCTAssertEqual(window.frame.height, 322, accuracy: 1)
            XCTAssertEqual(layout.value as? String, "Up to 2 rows")
            layout.click()
            let link = try control(app, "strip.openSettings")
            XCTAssertTrue(link.isHittable && link.isEnabled)
            link.click()
            XCTAssertTrue(link.waitForNonExistence(timeout: 4))
            let strip = app.descendants(matching: .any).matching(identifier: "fixture.strip.settings").element
            XCTAssertTrue(strip.exists || strip.waitForExistence(timeout: 4))
            XCTAssertTrue(strip.elementType == .dialog || strip.elementType == .window)
            XCTAssertTrue(strip.buttons["strip.layout"].exists)
            app.assertSettingsPart("view.strip")
            let rows = try control(app, "view.strip.rows")
            XCTAssertTrue(rows.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertTrue(rows.value as? String == "Up to 2 rows" || rows.title == "Up to 2 rows")
            let destination = app.windows["fixture.route.view.rows"]
            XCTAssertTrue(destination.exists || destination.waitForExistence(timeout: 5))
            XCTAssertNotEqual(destination.identifier, strip.identifier)
            XCTAssertTrue(destination.descendants(matching: .any)["view.strip.rows"].exists)
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
    }

    func testTwoRowStripShowsPartialThirdRowAndScrollCueUntilAllCardsFit() throws {
        for theme in ["light", "dark"] {
            let app = try launch("media-strip", theme, extra: [
                "--fixture-gallery", "--fixture-strip-rows", "2", "--fixture-strip-count", "26"
            ])
            let window = try control(app, "history.window")
            let layout = try control(app, "strip.layout")
            let first = try control(app, "strip.row.1")
            let second = try control(app, "strip.row.2")
            let viewport = window.scrollViews.firstMatch
            let next = app.buttons["strip.next"]
            let previous = app.buttons["strip.previous"]
            func card(containing sample: String) -> XCUIElement {
                app.descendants(matching: .any).matching(NSPredicate(
                    format: "identifier == %@ AND label CONTAINS %@", "strip.row.unnumbered", sample
                )).firstMatch
            }
            // Nine columns at 984 points. Track the same two synthetic cards through the scroll.
            let middle = card(containing: "Check the revised agenda.")
            let last = card(containing: "Edition 26.")
            try waitFor("Two full rows and a 27-point overflow cue should be visible") {
                abs(window.frame.height - 322) <= 1 && viewport.exists && first.isHittable &&
                    middle.exists && middle.isHittable && last.exists && next.exists && next.isHittable
            }
            XCTAssertEqual(window.frame.width, 984, accuracy: 1)
            XCTAssertFalse(previous.exists)
            XCTAssertEqual(next.label, "More items")
            XCTAssertEqual(next.frame.midX, viewport.frame.midX, accuracy: 2)
            XCTAssertGreaterThan(next.frame.midY, middle.frame.maxY)
            let bounds = viewport.frame
            let middleFrame = middle.frame
            let firstFrame = first.frame
            let visible = bounds.intersection(last.frame)
            XCTAssertTrue(bounds.contains(firstFrame) && bounds.contains(middleFrame))
            XCTAssertEqual(last.frame.minY - middleFrame.minY, 121, accuracy: 1)
            XCTAssertGreaterThan(visible.height, 0)
            XCTAssertLessThanOrEqual(visible.height, 27)
            XCTAssertLessThan(visible.height, firstFrame.height)
            // The accessibility element covers the card body. Adjacent origins include the 7-point gap.
            XCTAssertEqual(second.frame.minX - firstFrame.minX - 7, 100, accuracy: 1)
            XCTAssertEqual(middleFrame.minY - firstFrame.minY - 7, 114, accuracy: 1)
            try capture(theme + "-strip-two-row-overflow", app, containing: next)

            next.click()
            try waitFor("More items should scroll the last card fully into view") {
                previous.exists && previous.isHittable && !next.exists && last.isHittable &&
                    bounds.contains(last.frame) && middle.frame.minY < middleFrame.minY - 80
            }
            XCTAssertEqual(previous.label, "Earlier items")
            XCTAssertEqual(middle.frame.minX, middleFrame.minX, accuracy: 1)
            XCTAssertEqual(middle.frame.height, middleFrame.height, accuracy: 1)
            let lastFrame = last.frame
            XCTAssertGreaterThan(lastFrame.height, visible.height)
            previous.click()
            try waitFor("Earlier items should restore the original overflow position") {
                !previous.exists && next.exists && next.isHittable && first.isHittable &&
                    abs(middle.frame.minY - middleFrame.minY) <= 1
            }
            XCTAssertEqual(bounds.intersection(last.frame).height, visible.height, accuracy: 1)

            layout.click()
            let four = try control(app, "strip.rows.4")
            XCTAssertTrue(four.isHittable && four.isEnabled)
            four.click()
            XCTAssertTrue(four.waitForNonExistence(timeout: 4))
            try waitFor("Three occupied rows should fit without either scroll cue") {
                abs(window.frame.height - 416) <= 1 && !next.exists && !previous.exists &&
                    first.isHittable && last.isHittable && viewport.frame.contains(last.frame)
            }
            XCTAssertEqual(window.frame.width, 984, accuracy: 1)
            XCTAssertEqual(second.frame.minX - first.frame.minX - 7, 100, accuracy: 1)
            XCTAssertEqual(middle.frame.minY - first.frame.minY - 7, 114, accuracy: 1)
            XCTAssertEqual(last.frame.minY - middle.frame.minY - 7, 114, accuracy: 1)
            XCTAssertEqual(first.frame.size, firstFrame.size)
            XCTAssertEqual(last.frame.size, lastFrame.size)
            try capture(theme + "-strip-three-rows-fit", app, containing: layout)
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
    }

    func testStripPeekUsesAssignedKeyAndCollapsesWithoutLeavingTheStrip() throws {
        let app = try launch("media-strip", "dark", extra: ["--fixture-gallery", "--fixture-shift-peek"])
        let layout = try control(app, "strip.layout")
        let card = try control(app, "strip.row.1")
        XCTAssertTrue(card.isHittable && layout.isHittable)
        let hint = try control(app, "strip.togglePeek")
        try checkPeek(hint, shortcut: "⇧Space", expanded: false)
        app.typeKey(" ", modifierFlags: .shift)
        try checkPeek(hint, shortcut: "⇧Space", expanded: true)
        let preview = try control(app, "strip.peek")
        XCTAssertGreaterThan(preview.frame.minY, card.frame.maxY)
        try capture("strip-keyboard-peek", app, containing: hint)
        hint.click()
        XCTAssertTrue(preview.waitForNonExistence(timeout: 3))
        try checkPeek(hint, shortcut: "⇧Space", expanded: false)
        XCTAssertTrue(card.isHittable && layout.isHittable)
        XCTAssertFalse(app.descendants(matching: .any)["history.search"].exists)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))

        let strip = try launch("media-strip", "dark", extra: ["--fixture-gallery", "--fixture-match", "stripStatus"])
        for (status, heading, summary) in [
            ("In Bin", "Original in Bin", "File · Studio brief.pdf"),
            ("Deleted", "Original deleted", "Image · Evening sail.jpg"),
            ("Unavailable", "Original file unavailable", "Video · Sunset sail.mp4")
        ] {
            let proxy = strip.descendants(matching: .any).matching(NSPredicate(
                format: "identifier == %@ AND label CONTAINS %@", "strip.row.unnumbered", status
            )).firstMatch
            XCTAssertTrue(proxy.waitForExistence(timeout: 5) && proxy.isHittable)
            proxy.rightClick()
            let details = strip.menuItems["Show details"]
            XCTAssertTrue(details.waitForExistence(timeout: 3) && details.isEnabled)
            details.click()
            let peek = try control(strip, "strip.peek")
            let locate = try control(peek, "preview.locate")
            let metadata = try control(peek, "preview.media.summary")
            try waitFor("Show details should expand the selected proxy in place") {
                proxy.isSelected && peek.frame.minY > proxy.frame.maxY && locate.isHittable &&
                    metadata.frame.minY > locate.frame.maxY && peek.frame.contains(metadata.frame)
            }
            XCTAssertTrue(peek.staticTexts[heading].exists)
            XCTAssertTrue(text(metadata).contains(summary))
            XCTAssertTrue(locate.isEnabled)
            for id in ["preview.paste", "preview.save", "preview.edit", "preview.transform", "strip.useSelection"] {
                XCTAssertFalse(strip.descendants(matching: .any)[id].exists, id)
            }
            XCTAssertFalse(strip.descendants(matching: .any)["fixture.locate"].exists)
            try capture("strip-" + status, strip, containing: locate)
            if status == "Unavailable" {
                locate.click()
                XCTAssertTrue(strip.descendants(matching: .any)["fixture.locate"].waitForExistence(timeout: 3))
            }
            strip.typeKey(.escape, modifierFlags: [])
            XCTAssertTrue(peek.waitForNonExistence(timeout: 3))
            XCTAssertTrue(proxy.isHittable && proxy.isSelected)
        }
    }

    private func scrollTo(_ item: XCUIElement, in app: XCUIApplication) throws {
        let surface = app.scrollViews.containing(.any, identifier: item.identifier).firstMatch
        XCTAssertTrue(surface.waitForExistence(timeout: 3))
        try waitFor("Settings control should scroll into view") {
            let bounds = surface.frame.insetBy(dx: 2, dy: 6)
            if bounds.contains(item.frame) && item.isHittable { return true }
            let offset = bounds.midY - item.frame.midY
            surface.scroll(byDeltaX: 0, deltaY: max(-180, min(180, offset)))
            return false
        }
    }

    func testKeyboardCanRebindPeekWithoutEnablingClickToPeek() throws {
        let app = try launch("settings-keyboard")
        app.selectSettingsPart("keyboard.panel")
        let shortcut = try control(app, "keyboard.peek")
        try scrollTo(shortcut, in: app)
        XCTAssertEqual(shortcut.value as? String, "Space")
        shortcut.click()
        let shift = try control(app, "keyboard.editor.modifier.⇧")
        shift.click()
        let save = try control(app, "keyboard.editor.save")
        XCTAssertTrue(save.isEnabled)
        save.click()
        try waitFor("The saved Peek shortcut should include Shift") { shortcut.value as? String == "⇧Space" }
        let available = "Use this shortcut in List only, Space peek or Quick strip."
        let side = "Side preview shows the selected item. Switch to List only or Quick strip to peek."
        XCTAssertTrue(app.staticTexts[available].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH %@ OR label CONTAINS %@", "Enable Space peek in View", "then enable Space peek"
        )).firstMatch.exists)
        try control(app, "settings.section.view").click()
        app.assertSettingsPart("view.layout")
        XCTAssertTrue(try isOn(control(app, "view.list-only")))
        XCTAssertFalse(try isOn(control(app, "view.space-peek")))

        func checkLayout(_ id: String, note: String) throws {
            let choice = try control(app, id)
            try scrollTo(choice, in: app)
            choice.click()
            XCTAssertTrue(try isOn(choice))
            try control(app, "settings.section.keyboard").click()
            app.assertSettingsPart("keyboard.panel")
            try scrollTo(shortcut, in: app)
            XCTAssertEqual(shortcut.value as? String, "⇧Space")
            XCTAssertTrue(app.staticTexts[note].waitForExistence(timeout: 5), id)
            try control(app, "settings.section.view").click()
            app.assertSettingsPart("view.layout")
        }
        try checkLayout("view.space-peek", note: available)
        try checkLayout("view.preview-pane", note: side)
        try checkLayout("view.quick-strip", note: available)
        // The strip layout shows its own click switches. History's returns with a list layout.
        try checkLayout("view.list-only", note: available)
        let click = try control(app, "view.layout.paste")
        try scrollTo(click, in: app)
        XCTAssertFalse(try isOn(click))
        click.click()
        try checkLayout("view.list-only", note: available)
        XCTAssertTrue(try isOn(click))
        XCTAssertFalse(try isOn(control(app, "view.space-peek")))

        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        let manual = try launch("settings-keyboard", "dark", extra: [
            "--fixture-gallery", "--fixture-match", "manualCopy", "--fixture-paste-click"
        ])
        manual.selectSettingsPart("keyboard.panel")
        try scrollTo(control(manual, "keyboard.peek"), in: manual)
        XCTAssertTrue(manual.staticTexts[available].waitForExistence(timeout: 5))
        try control(manual, "settings.section.view").click()
        let copy = try control(manual, "view.layout.paste")
        XCTAssertTrue(try isOn(copy))
        XCTAssertEqual(copy.label.isEmpty ? copy.title : copy.label, "Copy on click")
        XCTAssertTrue(try isOn(control(manual, "view.list-only")))
    }

    func testEmbeddedURLReviewsTheExactDestinationAndCancelPreservesSelection() throws {
        let app = try launch("history", "dark", extra: ["--fixture-gallery"])
        let first = try firstGalleryRow(app)
        first.click()
        XCTAssertTrue(try control(app, "preview.edit").isHittable)
        XCTAssertFalse(app.descendants(matching: .any)["history.togglePeek"].exists)
        let address = "https://example.org/review/42"
        let link = try control(app, "preview.link")
        XCTAssertTrue(link.isHittable && text(link).contains(address))
        first.rightClick()
        XCTAssertTrue(app.menuItems["Unpin"].waitForExistence(timeout: 3))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.menuItems["Unpin"].waitForNonExistence(timeout: 3))
        try cancelLinkReview(app, link: link, address: address)
        XCTAssertTrue(first.isSelected && link.isHittable)
    }

    func testLinkExpirationReviewsTwoWeeksAndAppliesOnlyToTheSelectedItem() throws {
        for theme in ["light", "dark"] {
            let app = try launch("link-preview", theme, extra: ["--fixture-gallery"])
            let row = try control(app, "history.row.2")
            let link = try control(app, "preview.link")
            XCTAssertTrue(row.isSelected && link.isHittable)
            for commit in [false, true] {
                row.rightClick()
                let expiration = app.menuItems["Set expiration"]
                XCTAssertTrue(expiration.waitForExistence(timeout: 5) && expiration.isEnabled)
                expiration.hover()
                let custom = app.menuItems["Custom…"]
                XCTAssertTrue(custom.waitForExistence(timeout: 4) && custom.isHittable)
                XCTAssertTrue(app.menuItems["Never"].exists)
                custom.click()
                let amount = try control(app, "expiration.quantity")
                let unit = try control(app, "expiration.unit")
                let apply = try control(app, "expiration.save")
                let cancel = try control(app, "expiration.cancel")
                XCTAssertEqual(amount.value as? String, "2")
                XCTAssertTrue(text(unit).contains("Weeks") || unit.title == "Weeks")
                XCTAssertTrue(app.staticTexts["Selected item"].exists)
                XCTAssertEqual(apply.label, "Apply")
                XCTAssertTrue(apply.isEnabled && apply.isHittable && cancel.isHittable)
                if commit {
                    apply.click()
                    XCTAssertTrue(app.descendants(matching: .any)["fixture.expiration.verified"].waitForExistence(timeout: 6))
                } else {
                    try capture(theme + "-item-expiration", app, containing: apply)
                    cancel.click()
                }
                XCTAssertTrue(apply.waitForNonExistence(timeout: 5))
                XCTAssertEqual(app.descendants(matching: .any)["fixture.expiration.verified"].exists, commit)
                XCTAssertTrue(row.isSelected && link.isHittable)
            }
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
    }

    func testStandaloneLinkOpensLocalReviewAndCancelKeepsTheLinkSelected() throws {
        let app = try launch("link-preview", extra: ["--fixture-gallery"])
        let row = try control(app, "history.row.2")
        let link = try control(app, "preview.link")
        let address = "https://example.org/review/42"
        XCTAssertTrue(row.isSelected && link.isHittable && text(link).contains(address))
        try cancelLinkReview(app, link: link, address: address)
        XCTAssertTrue(row.isSelected && link.isHittable)
    }

    private func reviewSheet(_ app: XCUIApplication, prefix: String, confirmID: String, title: String) throws
        -> (sheet: XCUIElement, cancel: XCUIElement, confirm: XCUIElement) {
        let panel = try control(app, "history.window")
        let cancelID = prefix + ".cancel"
        let sheet = panel.sheets.containing(.button, identifier: cancelID).firstMatch
        let cancel = sheet.buttons[cancelID]
        let confirm = sheet.buttons[prefix + "." + confirmID]
        try waitFor("Both actions in the History review sheet should be ready") {
            sheet.exists && cancel.exists && confirm.exists &&
                cancel.isEnabled && cancel.isHittable && confirm.isEnabled && confirm.isHittable
        }
        XCTAssertEqual(sheet.buttons["Cancel"].identifier, cancel.identifier)
        XCTAssertEqual(sheet.buttons[title].identifier, confirm.identifier)
        return (sheet, cancel, confirm)
    }

    private func cancelLinkReview(_ app: XCUIApplication, link: XCUIElement, address: String) throws {
        try waitFor("The selected URL should accept a click") { link.exists && link.isEnabled && link.isHittable }
        link.click()
        let review = try reviewSheet(app, prefix: "fixture.link", confirmID: "open", title: "Open link")
        XCTAssertTrue(review.sheet.staticTexts["Open link?"].exists)
        let destination = review.sheet.descendants(matching: .any)["preview.link.destination"]
        XCTAssertTrue(destination.exists)
        XCTAssertTrue(destination.label == address || destination.value as? String == address)
        review.cancel.click()
        XCTAssertTrue(review.sheet.waitForNonExistence(timeout: 3))
        XCTAssertTrue(destination.waitForNonExistence(timeout: 3))
        XCTAssertFalse(app.descendants(matching: .any)["fixture.link.confirmed"].exists)
        try waitFor("Cancel should return to the same URL") { link.exists && link.isHittable }
    }

    private func checkTransformMenu(_ app: XCUIApplication) throws {
        let transform = try control(app, "preview.transform")
        XCTAssertTrue(transform.isEnabled && transform.isHittable)
        transform.click()
        let trim = app.previewTransformPin("Trim & collapse whitespace")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(trim.waitForNonExistence(timeout: 3))
    }

    func testMarkdownPreviewAndRawKeepTransformAvailableWithoutEditing() throws {
        let app = try launch("markdown-preview", extra: ["--fixture-gallery"])
        let mode = try control(app, "preview.markdown.mode")
        let raw = mode.buttons["Raw"]
        let preview = mode.buttons["Preview"]
        XCTAssertTrue(preview.isSelected || mode.value as? String == "Preview",
                      "Preview selected \(preview.isSelected), Raw selected \(raw.isSelected), "
                          + "switch value \(String(describing: mode.value))")
        XCTAssertTrue(app.staticTexts["Studio notes"].waitForExistence(timeout: 4))
        try checkTransformMenu(app)
        raw.click()
        let source = try control(app, "preview.source")
        XCTAssertTrue(raw.isSelected || mode.value as? String == "Raw")
        try checkTransformMenu(app)
        preview.click()
        XCTAssertTrue(source.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Studio notes"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["preview.editor.save"].exists)
    }

    func testEditableMarkdownAndPhotoProxyOfferCompatibleTransforms() throws {
        let app = try launch("editable-file", "dark", extra: ["--fixture-gallery", "--fixture-state", "after"])
        XCTAssertTrue(try control(app, "preview.markdown.mode").isHittable)
        let photo = try control(app, "history.row.1")
        photo.click()
        XCTAssertTrue(try control(app, "preview.proxy").isHittable)
        let media = try control(app, "preview.transform")
        XCTAssertTrue(media.isHittable && media.isEnabled)
        media.click()
        let dimensions = app.menuItems["Image dimensions"].firstMatch
        XCTAssertTrue(dimensions.waitForExistence(timeout: 4) && dimensions.isEnabled)
        XCTAssertFalse(app.menuItems["Trim & collapse whitespace"].firstMatch.exists)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(dimensions.waitForNonExistence(timeout: 4))
        let document = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'history.row.' AND label CONTAINS %@", "Studio brief.md")
        ).firstMatch
        XCTAssertTrue(document.waitForExistence(timeout: 4) && document.isHittable)
        document.click()
        let mode = try control(app, "preview.markdown.mode")
        XCTAssertTrue(try control(app, "preview.edit").isEnabled)
        try checkTransformMenu(app)
        mode.buttons["Raw"].click()
        XCTAssertTrue(try control(app, "preview.source").exists)
        try checkTransformMenu(app)
        XCTAssertTrue(document.isSelected)
        try control(app, "preview.transform").click()
        let trim = app.previewTransformPin("Trim & collapse whitespace")
        trim.click()
        let original = try control(app, "transform.original").staticTexts.firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 3))
        XCTAssertTrue(text(original).contains("Review the   first draft."))
        let result = try control(app, "transform.result").staticTexts.firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 3))
        XCTAssertTrue(text(result).contains("Review the first draft."))
        XCTAssertFalse(app.buttons["transform.replace"].exists)
        let cancel = try control(app, "transform.cancel")
        try capture("editable-file-transform", app, containing: cancel)
        cancel.click()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 3))
        XCTAssertTrue(document.isSelected && mode.isHittable)
    }

    func testRevealedManualSecretCanReviewCorrectionAndCancelWithoutMoving() throws {
        for theme in ["light", "dark"] { try checkSecretCorrection(theme) }
    }

    private func checkSecretCorrection(_ theme: String) throws {
        var flags = ["--fixture-gallery", "--fixture-reveal-cycle"]
        if captureRequested { flags.append("--debug-allow-screen-capture") }
        let app = try launch("expiration", theme, extra: flags)
        let manual = try control(app, "history.row.1")
        manual.click()
        XCTAssertTrue(manual.label.contains("Protected item"))
        let reveal = try control(app, "preview.reveal")
        XCTAssertTrue(reveal.label.contains("Reveal"))
        reveal.click()
        XCTAssertTrue(try control(app, "preview.reveal.selection").exists)
        XCTAssertTrue(reveal.label.contains("Hide again"))
        XCTAssertFalse(app.descendants(matching: .any)["preview.transform"].exists)
        let move = try control(app, "preview.correctSecret")
        XCTAssertTrue(move.isEnabled && move.isHittable)
        move.click()
        let review = try reviewSheet(app, prefix: "fixture.correction", confirmID: "move", title: "Move…")
        let destination = review.sheet.descendants(matching: .any)["Move to category"]
        XCTAssertTrue(destination.exists && destination.isHittable)
        XCTAssertTrue(text(destination).contains("Text") && text(destination).contains("Original"))
        try capture(theme + "-correct-secret", app, containing: review.cancel)
        review.cancel.click()
        XCTAssertTrue(review.sheet.waitForNonExistence(timeout: 3))
        XCTAssertTrue(destination.waitForNonExistence(timeout: 3))
        try waitFor("Cancel should return to the same protected item") {
            manual.isHittable && manual.isSelected && manual.label.contains("Protected item")
        }
        try control(app, "history.row.2").click()
        XCTAssertTrue(app.descendants(matching: .any)["preview.reveal.selection"].waitForNonExistence(timeout: 3))
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }

    func testConfirmedFixtureCorrectionRestoresOnlyTheRevealedManualItem() throws {
        let app = try launch("expiration", "dark", extra: ["--fixture-gallery", "--fixture-reveal-cycle"])
        let manual = try control(app, "history.row.1")
        manual.click()
        try control(app, "preview.reveal").click()
        XCTAssertTrue(try control(app, "preview.reveal.selection").exists)
        try control(app, "preview.correctSecret").click()
        let review = try reviewSheet(app, prefix: "fixture.correction", confirmID: "move", title: "Move…")
        let destination = review.sheet.descendants(matching: .any)["Move to category"]
        XCTAssertTrue(destination.exists && destination.isHittable)
        XCTAssertTrue(text(destination).contains("Text") && text(destination).contains("Original"))
        review.confirm.click()
        XCTAssertTrue(review.sheet.waitForNonExistence(timeout: 3))
        try waitFor("Only the chosen item should return to Text") {
            manual.exists && manual.isSelected && manual.label.contains("Synthetic countdown item 0") &&
                !manual.label.contains("Protected item")
        }
        XCTAssertTrue(try control(app, "history.row.2").label.contains("Protected item"))
        XCTAssertTrue(try control(app, "preview.transform").isEnabled)
        XCTAssertFalse(app.buttons["preview.correctSecret"].exists)
    }

    func testMenuMasterOpensCaptureWithAudioAndImageChoicesPreserved() throws {
        let app = try launch("menu", "dark")
        let master = try control(app, "menu.visualMedia")
        XCTAssertTrue(try isOn(master))
        XCTAssertEqual(master.label, "Capture media")
        let summary = try control(app, "menu.mediaSettings")
        XCTAssertTrue(summary.isEnabled && summary.isHittable)
        XCTAssertLessThan(summary.frame.maxX, master.frame.minX)
        XCTAssertEqual(summary.label, "Images · Videos · Audio")
        master.click()
        try waitFor("The menu should stay open and list paused sources") {
            try !self.isOn(master) && summary.label == "Off · Images · Videos · Audio"
        }
        try capture("menu-media-off", app, containing: master)
        summary.click()
        app.assertSettingsPart("capture.media")
        let settings = try control(app, "capture.media")
        try waitFor("Capture settings should open at the media master") { settings.isHittable }
        XCTAssertFalse(try isOn(settings))
        let destination = app.windows["fixture.route.capture.mediaGate"]
        XCTAssertTrue(destination.descendants(matching: .any)["capture.media"].exists)
        let images = try control(app, "capture.visualMedia")
        let videos = try control(app, "capture.videos")
        let audio = try control(app, "capture.audio")
        let watch = try control(app, "capture.watch")
        let watchVideos = try control(app, "capture.watch.videos")
        XCTAssertTrue(try isOn(images))
        XCTAssertTrue(try isOn(videos))
        XCTAssertTrue(try isOn(audio))
        XCTAssertFalse(try isOn(watch))
        XCTAssertFalse(try isOn(watchVideos))
        try capture("settings-media-off", app, containing: settings)
        settings.click()
        try waitFor("Settings should resume the master") { try self.isOn(settings) }
        XCTAssertTrue(try isOn(images))
        XCTAssertTrue(try isOn(videos))
        XCTAssertTrue(try isOn(audio))
        XCTAssertFalse(try isOn(watch))
        XCTAssertFalse(try isOn(watchVideos))
    }

    func testPausedCaptureMenuRestoresOnlyLegacySources() throws {
        let app = try launch("capture-menu", extra: ["--fixture-legacy-media", "--fixture-state", "after"])
        let master = try control(app, "menu.visualMedia")
        let summary = try control(app, "menu.mediaSettings")
        let selection = "Images · Audio · Image folders"
        XCTAssertTrue(summary.isEnabled && summary.isHittable)
        XCTAssertLessThan(summary.frame.maxX, master.frame.minX)
        XCTAssertFalse(try isOn(master))
        XCTAssertEqual(summary.label, "Off · " + selection)
        master.click()
        try waitFor("Resume should keep videos and video folders off") {
            try self.isOn(master) && summary.label == selection
        }
        summary.click()
        app.assertSettingsPart("capture.media")
        let settings = try control(app, "capture.media")
        try waitFor("The resumed master should be visible in Capture") {
            try settings.isHittable && self.isOn(settings)
        }
        XCTAssertFalse(app.descendants(matching: .any)["capture.enableBoth"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["capture.includeVideos"].exists)
        XCTAssertTrue(try isOn(control(app, "capture.visualMedia")))
        XCTAssertFalse(try isOn(control(app, "capture.videos")))
        XCTAssertTrue(try isOn(control(app, "capture.watch")))
        XCTAssertFalse(try isOn(control(app, "capture.watch.videos")))
        XCTAssertTrue(try isOn(control(app, "capture.audio")))
        let destination = app.windows["fixture.route.capture.mediaGate"]
        XCTAssertTrue(destination.descendants(matching: .any)["capture.media"].exists)
    }

    func testAllMediaProxyDefaultIsIndependentOfLargeFilesAndCaptureMaster() throws {
        let app = try launch("settings-capture")
        app.selectSettingsPart("capture.proxies")
        let large = try control(app, "capture.proxy.large")
        let media = try control(app, "capture.proxy.media")
        XCTAssertTrue(try isOn(large))
        XCTAssertTrue(text(media).contains("All media"))
        try scrollTo(media, in: app)
        media.click()
        let off = app.menuItems["Off"]
        XCTAssertTrue(off.waitForExistence(timeout: 3))
        off.click()
        try waitFor("The explicit proxy opt-out should be visible") { self.text(media).contains("Off") }
        XCTAssertTrue(try isOn(large))
        app.selectSettingsPart("capture.media")
        XCTAssertTrue(media.waitForNonExistence(timeout: 3))
        let master = try control(app, "capture.media")
        try scrollTo(master, in: app)
        XCTAssertTrue(try isOn(master))
        master.click()
        try waitFor("The capture master should turn off") { try !self.isOn(master) }
        app.selectSettingsPart("capture.proxies")
        XCTAssertTrue(media.waitForExistence(timeout: 5))
        try scrollTo(media, in: app)
        XCTAssertTrue(text(media).contains("Off"))
        XCTAssertTrue(try isOn(large))
    }

    #if DEBUG
    private func checkDebugEditor(_ app: XCUIApplication, prefix: String, standard: String,
                                  appearance: String? = nil) throws {
        let method = try control(app, prefix + ".method")
        let normal = method.buttons[standard]
        let code = method.buttons["Code"]
        let run = try control(app, prefix + ".run")
        let save = try control(app, prefix + ".save")
        try waitFor("Both methods and Run test should be actionable") {
            normal.isHittable && code.isHittable && run.isHittable && run.isEnabled
        }
        XCTAssertTrue(normal.isSelected || method.value as? String == standard)
        if let appearance { try capture(appearance + "-filter-rules", app, containing: run) }
        code.click()
        try waitFor("Code mode should become selected") { code.isSelected || method.value as? String == "Code" }
        let badge = try control(app, prefix + ".debug")
        XCTAssertTrue(text(badge).contains("Debug"))
        let sourceID = prefix == "filter.editor" ? "filter.editor.code" : "transform.editor.source"
        let source = try control(app, sourceID)
        try waitFor("The code editor should be visible after changing methods") { source.isHittable }
        XCTAssertTrue(run.isEnabled && !save.isEnabled)
        if prefix == "filter.editor" {
            run.click()
            let result = try control(app, "filter.editor.result")
            try waitFor("The supplied TODO example should match the synthetic sample") {
                result.label == "Match" || result.value as? String == "Match"
            }
            XCTAssertFalse(save.isEnabled)
            if let appearance { try capture(appearance + "-filter-code", app, containing: run) }
        } else {
            // These are built-in sample drafts. An unsigned guest can inspect and edit
            // them without making claims about the signed service's execution.
            for (link, line) in [("typeError", "return 42"), ("limitError", "range(1001)"), ("restore", "title.upper()")] {
                try control(app, "transform.editor." + link).click()
                try waitFor("Each example should show its own code") {
                    (source.value as? String)?.contains(line) == true && run.isEnabled
                }
                XCTAssertTrue(source.isHittable && !save.isEnabled)
                XCTAssertTrue(badge.isHittable)
                XCTAssertTrue(code.isSelected || method.value as? String == "Code")
            }
        }
        normal.click()
        try waitFor("The regular method must remain selectable") {
            normal.isSelected || method.value as? String == standard
        }
        XCTAssertTrue(run.isEnabled)
        if prefix == "filter.editor" {
            XCTAssertTrue(source.waitForNonExistence(timeout: 3))
            XCTAssertTrue(try control(app, "filter.editor.add").isHittable)
            XCTAssertFalse(save.isEnabled)
        }
        try control(app, prefix + ".cancel").click()
        XCTAssertTrue(method.waitForNonExistence(timeout: 3))
    }

    func testDebugTransformEditorLabelsCodeAndReturnsToSteps() throws {
        let app = try launch("settings-transforms", "dark")
        let add = try control(app, "activity.transforms.add")
        XCTAssertTrue(add.isHittable && add.isEnabled)
        add.click()
        try checkDebugEditor(app, prefix: "transform.editor", standard: "Steps")
        try waitFor("Cancel should return to the pinned transform library") { add.isHittable }
    }

    func testDebugFilterEditorLabelsCodeAndReturnsToRules() throws {
        let app = try launch("settings-transforms")
        XCTAssertTrue(try control(app, "activity.transforms.add").isHittable)
        try control(app, "settings.section.filters").click()
        let add = try control(app, "activity.filters.add")
        XCTAssertTrue(add.isHittable && add.isEnabled)
        add.click()
        try checkDebugEditor(app, prefix: "filter.editor", standard: "Rules")
        try waitFor("Cancel should return to the filter library") { add.isHittable }
    }

    func testFilterExampleShowsDebugResultAndCannotSaveCode() throws {
        for theme in ["light", "dark"] {
            let app = try launch("filter-editor", theme)
            try checkDebugEditor(app, prefix: "filter.editor", standard: "Rules", appearance: theme)
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
    }
    #endif
}
