// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import XCTest

@MainActor
final class CopyFrostTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingHost, missingControl, invalidSwitch, unsafeCapture }
    private let presets = ["fox", "paws", "clipboard"]
    private let actions = ["capture", "pin", "paste", "copy", "unpin", "delete",
                           "lock", "unlock", "pause", "resume", "warning"]
    private var review: Bool { ProcessInfo.processInfo.environment["COPYFROST_NATIVE_REVIEW"] == "1" }
    private var system: Bool { ProcessInfo.processInfo.environment["COPYFROST_UI_SYSTEM"] == "1" }

    private func launch(_ scene: String, _ appearance: String, arguments: [String] = []) throws -> XCUIApplication {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw Failure.unauthorized }
        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning || app.wait(for: .notRunning, timeout: 3),
              NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID).isEmpty else {
            throw Failure.alreadyRunning
        }
        app.launchEnvironment[Guest.variable] = Guest.name
        app.launchArguments = Guest.fixtureArguments(scene, appearance) + arguments
        if review { app.launchArguments.append("--debug-allow-screen-capture") }
        app.launch()
        let hosts = NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID)
        guard hosts.count == 1, let owned = hosts.first else { throw Failure.missingHost }
        addTeardownBlock { @MainActor in
            guard !owned.isTerminated, app.state != .notRunning else { return }
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        return app
    }

    private func checkSymbolButtons(in root: XCUIElement, scope: String) {
        for preset in presets {
            let id = "\(scope).symbol.\(preset)"
            XCTAssertTrue(root.buttons.matching(identifier: id).firstMatch.waitForExistence(timeout: 4), id)
        }
    }

    func testProtectedMenuAfterAuthenticationKeepsPreviewsHiddenWithoutClaimingCaptureIsPaused() throws {
        let app = try launch("menu", "dark", arguments: ["--fixture-menu-auth"])
        let open = app.buttons["Open History…"]
        XCTAssertTrue(open.waitForExistence(timeout: 6))
        XCTAssertTrue(open.isEnabled && open.isHittable)
        XCTAssertTrue(app.staticTexts["Menu previews locked"].exists)
        XCTAssertTrue(app.staticTexts["Open History to authenticate and view saved items."].exists)
        XCTAssertFalse(app.staticTexts["History is locked"].exists)
        XCTAssertFalse(app.staticTexts["Nothing is saved while locked."].exists)
        XCTAssertFalse(app.descendants(matching: .any)["menu.row.1"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["menu.row.paste"].exists)
    }

    func testAboutShowsCopyFrostName() throws {
        let app = try launch("about", "light")
        let about = app.windows.firstMatch
        XCTAssertTrue(about.buttons["License"].waitForExistence(timeout: 6))
        XCTAssertTrue(about.staticTexts["CopyFrost"].waitForExistence(timeout: 4))
    }

    func testGeneralOffersThreeMenuBarSymbols() throws {
        let app = try launch("settings-general", "light")
        XCTAssertTrue(try control(app, "general.setup").exists)
        app.assertSettingsPart("general.setup")
        XCTAssertFalse(app.buttons["general.symbol.fox"].exists)
        app.selectSettingsPart("general.startup")
        let preview = app.descendants(matching: .any)["general.animation.preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 6))
        checkSymbolButtons(in: app, scope: "general")
    }

    func testSetupLayoutOffersThreeMenuBarSymbols() throws {
        let app = try launch("history", "light", arguments: ["--paper-flow", "setup"])
        let guide = app.windows.matching(identifier: "fixture.guide.setup.first").firstMatch
        let layout = guide.descendants(matching: .any)["setup.step.4"]
        XCTAssertTrue(layout.waitForExistence(timeout: 6))
        XCTAssertTrue(layout.isHittable)
        layout.click()
        XCTAssertTrue(guide.staticTexts["How should History look?"].waitForExistence(timeout: 6))
        checkSymbolButtons(in: guide, scope: "setup")
    }

    private func control(_ root: XCUIElement, _ id: String,
                         file: StaticString = #filePath, line: UInt = #line) throws -> XCUIElement {
        let item = root.descendants(matching: .any)[id]
        guard item.waitForExistence(timeout: 6) else {
            XCTFail("Missing fixture control \(id)", file: file, line: line)
            throw Failure.missingControl
        }
        return item
    }

    private func waitUntil(_ message: String, file: StaticString = #filePath, line: UInt = #line,
                           _ ready: () -> Bool) throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        repeat {
            if ready() { return }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        } while ContinuousClock.now < deadline
        XCTFail(message, file: file, line: line)
        throw Failure.missingControl
    }

    private func isOn(_ item: XCUIElement) throws -> Bool {
        if let value = item.value as? NSNumber { return value.boolValue }
        if let value = item.value as? String, ["0", "1"].contains(value) { return value == "1" }
        throw Failure.invalidSwitch
    }

    private func displayed(_ item: XCUIElement) -> String {
        item.label + " " + item.title + " " + (item.value as? String ?? "")
    }

    private func reveal(_ items: [XCUIElement], in page: XCUIElement) throws {
        try waitUntil("All requested controls must fit together in the scroll view") {
            let frame = page.frame
            let group = items.reduce(CGRect.null) { $0.union($1.frame) }
            guard !frame.isEmpty && !group.isEmpty else { return false }
            if frame.contains(group), items.allSatisfy({ $0.isHittable }) { return true }
            page.scroll(byDeltaX: 0, deltaY: min(180, max(-180, frame.midY - group.midY)))
            return false
        }
    }

    private func attach(_ app: XCUIApplication, _ surface: XCUIElement, anchor: XCUIElement,
                        theme: String, slug: String) throws {
        guard review else { return }
        let frame = surface.frame
        let display = CGDisplayBounds(CGMainDisplayID())
        func valid() -> Bool {
            Guest.isEnabled && app.state == .runningForeground && surface.exists &&
                surface.frame == frame && display.contains(frame) && frame.contains(anchor.frame) &&
                anchor.isHittable && surface.descendants(matching: .any)[anchor.identifier].exists
        }
        let permitted: [XCUIElement.ElementType] = [.window, .popover, .dialog, .sheet]
        guard permitted.contains(surface.elementType), frame.width > 175, frame.height > 100,
              !anchor.identifier.isEmpty, valid() else {
            // Geometry and roles from the isolated fixture only, never titles or content.
            XCTFail("No stable surface for \(slug) · role \(surface.elementType.rawValue) " +
                    "frame \(frame) · on-screen \(display.contains(frame)) · " +
                    "anchor \(anchor.frame) · hittable \(anchor.isHittable) · " +
                    "child \(surface.descendants(matching: .any)[anchor.identifier].exists)")
            throw Failure.unsafeCapture
        }
        let shot = surface.screenshot()
        guard valid(), let image = NSBitmapImageRep(data: shot.pngRepresentation),
              [1, 2].contains(where: { scale in
                  abs(image.pixelsWide - Int(frame.width) * scale) <= 2 &&
                  abs(image.pixelsHigh - Int(frame.height) * scale) <= 2
              }) else { throw Failure.unsafeCapture }
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "CopyFrost-\(theme)-" + (system ? "system-" : "") + slug
        attachment.lifetime = .keepAlways
        add(attachment)

        // Sample the plate across the surface so a single colored icon cannot decide the theme.
        var light = 0
        var total = 0
        for y in stride(from: 10, to: image.pixelsHigh, by: 19) {
            for x in stride(from: 10, to: image.pixelsWide, by: 19) {
                guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      color.alphaComponent > 0.8 else { continue }
                total += 1
                if color.greenComponent > 0.55 { light += 1 }
            }
        }
        XCTAssertGreaterThan(total, 50)
        XCTAssertEqual(light * 2 > total, theme == "light", slug)
    }

    private func checkPicker(_ root: XCUIElement, scope: String) throws -> [XCUIElement] {
        let buttons = root.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", scope + ".symbol."))
        let choices = try presets.map { try control(root, "\(scope).symbol.\($0)") }
        XCTAssertEqual(buttons.count, presets.count)
        XCTAssertTrue(root.staticTexts["Menu bar icon set"].waitForExistence(timeout: 4))
        for (item, preset) in zip(choices, presets) {
            XCTAssertTrue(item.isEnabled && displayed(item).contains(preset.capitalized), preset)
        }
        return choices
    }

    private func checkSelection(_ choices: [XCUIElement], _ preset: String) throws {
        try waitUntil("Only \(preset) should be selected") {
            let selected = choices.filter { $0.isSelected }
            return selected.count == 1 && selected.first?.identifier.hasSuffix("." + preset) == true
        }
    }

    private func exercisePicker(_ app: XCUIApplication, window: XCUIElement, scope: String,
                                theme: String) throws {
        let choices = try checkPicker(app, scope: scope)
        let page = try control(app, scope == "setup" ? "setup.options" : "settings.page")
        let preview = try control(app, scope + ".animation.preview")
        try reveal(choices + [preview], in: page)
        try checkSelection(choices, "fox")
        for (index, item) in choices.enumerated() {
            for other in choices.prefix(index) { XCTAssertFalse(item.frame.intersects(other.frame)) }
            XCTAssertFalse(item.frame.intersects(preview.frame))
        }

        for (preset, item) in zip(presets, choices) {
            item.click()
            try checkSelection(choices, preset)
            let slug = scope + "-" + preset
            try attach(app, window, anchor: item, theme: theme, slug: slug)
            XCTAssertTrue(preview.isHittable)
            preview.click()
            try exerciseExamples(app, theme: theme, preset: preset, slug: slug)
            try checkSelection(choices, preset)
        }
    }

    private func exerciseExamples(_ app: XCUIApplication, theme: String, preset: String, slug: String) throws {
        let close = try control(app, "animation.close")
        // AppKit can expose a popover as its own window. Never substitute its parent.
        let popover = app.popovers.firstMatch
        let popup = popover.exists ? popover : app.windows.containing(.any, identifier: "animation.close").firstMatch
        XCTAssertTrue(popup.waitForExistence(timeout: 5))
        XCTAssertLessThan(popup.frame.width, 680, "The preview attachment must exclude the parent window")
        let sample = try control(popup, "animation.preview")
        let examples = popup.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'animation.example.'"))
        XCTAssertEqual(examples.count, actions.count)
        for action in actions {
            let button = try control(popup, "animation.example." + action)
            XCTAssertTrue(button.isEnabled && button.isHittable && popup.frame.contains(button.frame))
            XCTAssertEqual(button.label.isEmpty ? button.title : button.label,
                           "Preview " + action.capitalized + " with " + preset.capitalized)
            button.click()
            try waitUntil("The \(preset) example must report \(action)") {
                button.isSelected && self.displayed(sample).contains(action.capitalized)
            }
            if action == "capture" || action == "pin" {
                // Inspect the held mark after both the 350 ms and 520 ms replay durations.
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.65))
                XCTAssertTrue(button.isSelected && popup.frame.contains(sample.frame))
                try attach(app, popup, anchor: close, theme: theme, slug: slug + "-" + action)
                if review { try checkMark(app, popup: popup, sample: sample, preset: preset, action: action) }
            }
        }
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(close.waitForNonExistence(timeout: 4))
    }

    private func checkMark(_ app: XCUIApplication, popup: XCUIElement, sample: XCUIElement,
                           preset: String, action: String) throws {
        let frame = sample.frame
        guard review, Guest.isEnabled, app.state == .runningForeground, popup.frame.contains(frame),
              CGDisplayBounds(CGMainDisplayID()).contains(frame), frame.height >= 80,
              let image = NSBitmapImageRep(data: sample.screenshot().pngRepresentation),
              sample.exists, sample.frame == frame, app.state == .runningForeground else { throw Failure.unsafeCapture }
        // The large player occupies the leading square in animation.preview.
        let side = min(image.pixelsWide, image.pixelsHigh)
        var left = side
        var right = -1
        var columns: Set<Int> = []
        for y in 0..<side {
            for x in 0..<side {
                guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let r = color.redComponent, g = color.greenComponent, b = color.blueComponent
                // The blue of a selected card can shine through the popover. The pin is far brighter.
                let matches = action == "capture" ? g > r + 0.18 && g > b + 0.1 : b > 0.45 && b > r + 0.20 && g > r + 0.09
                if matches {
                    left = min(left, x)
                    right = max(right, x)
                    columns.insert(4 * x / side)
                }
            }
        }
        XCTAssertGreaterThan(right - left, 3, "Missing retained \(preset) \(action) mark")
        let center = Double(left + right) / (2 * Double(side))
        if preset == "paws" {
            XCTAssertEqual(center, 0.5, accuracy: 0.12)
            if action == "capture" {
                XCTAssertEqual(columns, [0, 1, 2, 3], "Green capture feedback must span the four toes")
            } else {
                XCTAssertLessThan(right - left, side / 3, "The pin must fit inside the pad")
            }
        } else if preset == "fox" && action == "capture" {
            XCTAssertEqual(center, 0.50, accuracy: 0.05)
        } else {
            XCTAssertGreaterThan(center, 0.59)
        }
    }

    func testGeneralSymbolsAndExamplesLight() throws { try exerciseGeneral("light") }
    func testGeneralSymbolsAndExamplesDark() throws { try exerciseGeneral("dark") }
    func testSetupSymbolsAndExamplesLight() throws { try exerciseSetup("light") }
    func testSetupSymbolsAndExamplesDark() throws { try exerciseSetup("dark") }

    private func exerciseGeneral(_ theme: String) throws {
        let app = try launch("settings-capture", theme)
        let window = app.windows.firstMatch
        XCTAssertFalse(app.descendants(matching: .any)["capture.enabled"].exists)
        try control(app, "settings.section.general").click()
        app.selectSettingsPart("general.startup")
        let animate = try control(app, "general.animate")
        let page = try control(app, "settings.page")
        try reveal([animate], in: page)
        let text = try control(app, "general.animation.text")
        try reveal([animate, text], in: page)
        XCTAssertTrue(try isOn(animate))
        XCTAssertTrue(try isOn(text))
        text.click()
        XCTAssertFalse(try isOn(text))

        try exercisePicker(app, window: window, scope: "general", theme: theme)
        try reveal([animate, text], in: page)
        XCTAssertTrue(try isOn(animate))
        XCTAssertFalse(try isOn(text))
        try control(app, "settings.section.capture").click()
        XCTAssertTrue(try control(app, "capture.cleanup").exists)
        try control(app, "settings.section.general").click()
        app.assertSettingsPart("general.startup")
        try checkSelection(checkPicker(app, scope: "general"), "clipboard")
    }

    func testChangingSymbolLeavesAnimationDisabled() throws {
        let app = try launch("settings-general", "light")
        app.selectSettingsPart("general.startup")
        let page = try control(app, "settings.page")
        let animate = try control(app, "general.animate")
        try reveal([animate], in: page)
        XCTAssertTrue(try isOn(animate))
        animate.click()
        XCTAssertFalse(try isOn(animate))
        let choices = try checkPicker(app, scope: "general")
        try reveal(choices, in: page)
        choices[1].click()
        try checkSelection(choices, "paws")
        XCTAssertFalse(try isOn(animate))
    }

    private func exerciseSetup(_ theme: String) throws {
        let app = try launch("history", theme, arguments: ["--paper-flow", "setup"])
        let guide = app.windows.matching(identifier: "fixture.guide.setup.first").firstMatch
        try control(guide, "setup.step.5").click()
        XCTAssertFalse(guide.descendants(matching: .any)["setup.capture.consent"].exists)
        XCTAssertTrue(guide.staticTexts["Automatic history"].waitForExistence(timeout: 5))
        try control(guide, "setup.back").click()
        XCTAssertTrue(guide.staticTexts["How should History look?"].waitForExistence(timeout: 5))
        try exercisePicker(app, window: guide, scope: "setup", theme: theme)
        try control(guide, "setup.continue").click()
        XCTAssertTrue(guide.staticTexts["Automatic history"].waitForExistence(timeout: 5))
        try control(guide, "setup.back").click()
        try checkSelection(checkPicker(guide, scope: "setup"), "clipboard")
        try control(guide, "setup.step.7").click()
        let summary = try control(guide, "setup.review.symbol")
        XCTAssertTrue(displayed(summary).contains("Clipboard"))
        let appearance = system ? "System" : theme.capitalized
        XCTAssertTrue(displayed(try control(guide, "setup.review.layout")).contains("Side preview"))
        XCTAssertTrue(displayed(try control(guide, "setup.review.appearance")).contains(appearance))
        try control(guide, "setup.skip").click()
        XCTAssertTrue(try control(app, "fixture.guide.skipped.basic.side").exists)
        try control(app, "fixture.guide.resume").click()
        let resumed = try control(app, "fixture.guide.setup.resumed")
        try control(resumed, "setup.step.4").click()
        try checkSelection(checkPicker(resumed, scope: "setup"), "clipboard")
        try control(resumed, "setup.step.7").click()
        XCTAssertTrue(displayed(try control(resumed, "setup.review.symbol")).contains("Clipboard"))
        try control(resumed, "setup.continue").click()
        XCTAssertTrue(try control(app, "fixture.guide.finished.basic.side").exists)
    }

    func testCompactSymbolSearchLight() throws { try exerciseSearch("light") }
    func testCompactSymbolSearchDark() throws { try exerciseSearch("dark") }

    private func exerciseSearch(_ theme: String) throws {
        let app = try launch("settings-view", theme, arguments: ["--fixture-small-settings"])
        let window = app.windows.firstMatch
        let field = try control(app, "settings.search")
        XCTAssertEqual(window.frame.width, 680, accuracy: 3)
        app.typeKey("f", modifierFlags: .command)
        app.typeText("menu bar symbol")
        let result = app.buttons.matching(identifier: "settings.result.general.symbol").firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        try waitUntil("The symbol result should be ready for Return") { result.isSelected && result.isHittable }
        try attach(app, window, anchor: result, theme: theme, slug: "symbol-search")
        app.typeKey(.return, modifierFlags: [])
        app.assertSettingsPart("general.startup")
        let choices = try checkPicker(app, scope: "general")
        try waitUntil("Keyboard search must reveal all three choices without manual scrolling") {
            field.value as? String == "" && choices.allSatisfy { $0.isHittable && window.frame.contains($0.frame) }
        }
        try checkSelection(choices, "fox")
        choices[1].click()
        try checkSelection(choices, "paws")
        try attach(app, window, anchor: choices[1], theme: theme, slug: "symbol-search-result")
        app.typeKey("f", modifierFlags: .command)
        app.typeText("menu bar symbol")
        XCTAssertTrue(result.waitForExistence(timeout: 4))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(result.waitForNonExistence(timeout: 4))
        app.assertSettingsPart("general.startup")
        try checkSelection(choices, "paws")
    }

    func testCompactLayoutKeepsSymbolChoicesAboveFooter() throws {
        let app = try launch("history", "dark", arguments: ["--paper-flow", "setup", "--paper-guide-compact"])
        let guide = try control(app, "fixture.guide.setup.first")
        XCTAssertEqual(guide.frame.width, 792, accuracy: 1)
        try control(guide, "setup.step.3").click()
        XCTAssertTrue(guide.staticTexts["Pin your favorite transforms"].waitForExistence(timeout: 5))
        app.typeKey(.return, modifierFlags: [])
        let choices = try checkPicker(guide, scope: "setup")
        let preview = try control(guide, "setup.animation.preview")
        let next = try control(guide, "setup.continue")
        let footer = next.frame
        try reveal(choices + [preview], in: control(guide, "setup.options"))
        for item in choices + [preview] {
            XCTAssertLessThan(item.frame.maxY, footer.minY)
        }
        choices[1].click()
        try checkSelection(choices, "paws")
        XCTAssertEqual(footer, next.frame)
        next.click()
        XCTAssertTrue(guide.staticTexts["Automatic history"].waitForExistence(timeout: 5))
        try control(guide, "setup.back").click()
        try checkSelection(checkPicker(guide, scope: "setup"), "paws")
    }

    func testPopulatedHistoryLight() throws { try exerciseHistory("light") }
    func testPopulatedHistoryDark() throws { try exerciseHistory("dark") }
    func testEmptyHistoryLight() throws { try exerciseEmptyHistory("light") }
    func testEmptyHistoryDark() throws { try exerciseEmptyHistory("dark") }

    private func checkSearchHeader(_ search: XCUIElement, in window: XCUIElement) {
        XCTAssertTrue(search.isHittable && window.frame.contains(search.frame))
        XCTAssertEqual(search.label, "Search history")
        // Leave space for the magnifier and padding only.
        XCTAssertLessThan(search.frame.minX - window.frame.minX, 60)
    }

    private func exerciseHistory(_ theme: String) throws {
        let app = try launch("history", theme, arguments: ["--fixture-gallery"])
        let search = try control(app, "history.search")
        let window = try control(app, "history.window")
        let first = try control(app, "history.row.1")
        let preview = try control(app, "preview.title")
        let divider = app.descendants(matching: .any)["Resize preview"]
        XCTAssertTrue(divider.waitForExistence(timeout: 5))
        try waitUntil("A selected record and its side preview should share the window") {
            first.isSelected && first.isHittable && preview.isHittable && preview.frame.minX > divider.frame.midX
        }
        checkSearchHeader(search, in: window)
        try attach(app, window, anchor: search, theme: theme, slug: "history")

        let initial = window.frame
        let edge = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.6))
        edge.withOffset(CGVector(dx: -1, dy: 0)).click(
            forDuration: 0.17, thenDragTo: edge.withOffset(CGVector(dx: -51, dy: 0)))
        try waitUntil("Narrowing History must preserve the selected row, search and side preview") {
            window.frame.width < initial.width - 35 && first.isSelected &&
                [search, first, preview].allSatisfy { $0.isHittable && window.frame.contains($0.frame) }
        }
        XCTAssertEqual(window.frame.minX, initial.minX, accuracy: 2)
        search.click()
        search.typeText("review")
        let clear = try control(app, "history.clearSearch")
        try waitUntil("Search must keep the matching fixture row and preview") {
            search.value as? String == "review" && first.isSelected && preview.isHittable &&
                !app.descendants(matching: .any)["history.row.3"].exists
        }
        try attach(app, window, anchor: clear, theme: theme, slug: "history-search")
        clear.click()
        XCTAssertTrue(try control(app, "history.row.3").exists)
        XCTAssertEqual(search.value as? String, "")
    }

    private func exerciseEmptyHistory(_ theme: String) throws {
        let app = try launch("empty", theme, arguments: ["--fixture-gallery"])
        let search = try control(app, "history.search")
        let window = try control(app, "history.window")
        let empty = app.staticTexts["No history yet"]
        let placeholder = app.staticTexts["Your first saved item will appear here."]
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        XCTAssertTrue(placeholder.waitForExistence(timeout: 5))
        let divider = app.descendants(matching: .any)["Resize preview"]
        XCTAssertTrue(divider.exists)
        XCTAssertLessThan(empty.frame.midX, divider.frame.midX)
        XCTAssertGreaterThan(placeholder.frame.midX, divider.frame.midX)
        XCTAssertFalse(window.descendants(matching: .any)["history.row.1"].exists)
        XCTAssertFalse(window.descendants(matching: .any)["preview.paste"].exists)
        checkSearchHeader(search, in: window)
        try attach(app, window, anchor: search, theme: theme, slug: "history-empty")
    }

    func testAboutLayoutLight() throws { try exerciseAbout("light") }
    func testAboutLayoutDark() throws { try exerciseAbout("dark") }

    private func exerciseAbout(_ theme: String) throws {
        let app = try launch("about", theme)
        let window = app.windows["About CopyFrost"]
        let setup = try control(window, "about.setup")
        let settings = try control(window, "about.settings")
        let license = try control(window, "about.license")
        XCTAssertEqual(window.frame.width, 396, accuracy: 1)
        XCTAssertEqual(setup.label.isEmpty ? setup.title : setup.label, "Set Up CopyFrost…")
        XCTAssertEqual(settings.label.isEmpty ? settings.title : settings.label, "Settings…")
        XCTAssertTrue(displayed(license).contains("GNU GPL v3 or later"))
        for title in ["CopyFrost", "Version 0.9.1 (build 2)", "Private clipboard history for your Mac.",
                      "Saved content is encrypted on this Mac. Keychain protects the encryption key."] {
            let item = window.staticTexts[title]
            XCTAssertTrue(item.exists, title)
            XCTAssertTrue(window.frame.contains(item.frame), title)
        }
        XCTAssertFalse(window.staticTexts.matching(NSPredicate(
            format: "label CONTAINS 'Copy Once' OR value CONTAINS 'Copy Once'"
        )).firstMatch.exists)
        let news = window.buttons["What’s New"]
        let thanks = window.buttons["Acknowledgements"]
        let privacy = window.buttons["Privacy Policy"]
        let resources = [window.buttons["Website"], window.buttons["Source"], window.buttons["License"]]
        for item in resources + [news, thanks, privacy, setup, settings] {
            XCTAssertTrue(item.isEnabled && item.isHittable && window.frame.contains(item.frame))
        }
        XCTAssertLessThan(resources[0].frame.maxY, news.frame.minY)
        XCTAssertLessThan(news.frame.maxX, thanks.frame.minX)
        XCTAssertLessThan(thanks.frame.maxX, privacy.frame.minX)
        XCTAssertEqual(thanks.frame.midY, privacy.frame.midY, accuracy: 1)
        XCTAssertLessThan(thanks.frame.maxY, setup.frame.minY)
        XCTAssertLessThan(setup.frame.maxX, settings.frame.minX)
        XCTAssertLessThan(settings.frame.maxY, license.frame.minY)
        try attach(app, window, anchor: setup, theme: theme, slug: "about")
        if theme == "light" {
            setup.click()
            XCTAssertTrue(try control(app, "setup.continue").isHittable)
        } else {
            settings.click()
            XCTAssertTrue(try control(app, "settings.search").isHittable)
        }
    }
}
#endif
