// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import XCTest

@MainActor
final class CopyFrostLibraryTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingHost }

    private func launch(_ scene: String, _ flags: [String] = []) throws -> XCUIApplication {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw Failure.unauthorized }
        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning || app.wait(for: .notRunning, timeout: 3),
              NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID).isEmpty else {
            throw Failure.alreadyRunning
        }
        app.launchEnvironment[Guest.variable] = Guest.name
        app.launchArguments = Guest.fixtureArguments(scene, "system") + flags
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

    private func replace(_ field: XCUIElement, with query: String) {
        field.click()
        // The isolated app has no Edit menu. Use the field editor’s own movement keys.
        if let prior = field.value as? String, !prior.isEmpty, prior != field.placeholderValue {
            field.typeKey(.rightArrow, modifierFlags: .command)
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: prior.count))
            waitUntil("Clear \(field.identifier)") { (field.value as? String ?? "").isEmpty }
        }
        if !query.isEmpty { field.typeText(query) }
        waitUntil("Update \(field.identifier) to the requested sample") { (field.value as? String ?? "") == query }
    }

    private func hasTitle(_ item: XCUIElement, _ title: String) -> Bool {
        item.label == title || item.title == title
    }

    func testActivityPreviewAndLibraryReflow() throws {
        let app = try launch("settings-activities", ["-AppleLanguages", "(zz)"])
        let window = app.windows.firstMatch
        let basic = control(window, "activity.card.basic")
        let code = control(window, "activity.card.code")
        func checkCards(_ first: String, _ second: String) {
            waitUntil("Activity cards distinguish the preview from saved choices") {
                basic.exists && code.exists && basic.value as? String == first && code.value as? String == second
            }
        }
        XCTAssertTrue(hasTitle(code, "Preview Code"))
        checkCards("Previewing, applied to both lists", "Not applied")
        for library in ["filters", "transforms"] {
            XCTAssertFalse(window.buttons["activity.\(library).add"].exists, "Activity sets adds no entries")
        }
        code.click()
        checkCards("Applied to both lists", "Previewing, not applied")
        control(window, "activity.apply.transforms").click()
        checkCards("Applied to filters only", "Previewing, applied to transforms only")
        basic.click()
        checkCards("Previewing, applied to filters only", "Applied to transforms only")
        code.click()
        checkCards("Applied to filters only", "Previewing, applied to transforms only")
        basic.click()
        checkCards("Previewing, applied to filters only", "Applied to transforms only")

        for width: CGFloat in [908, 820, 800, 821] {
            if width != 908 {
                let grip = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1))
                    .withOffset(CGVector(dx: -2, dy: -2))
                grip.click(forDuration: 0.2, thenDragTo: grip.withOffset(CGVector(dx: width - window.frame.width, dy: 0)))
            }
            waitUntil("Settings should resize to \(width)") { abs(window.frame.width - width) < 0.5 }
            control(window, "settings.section.activities").click()
            checkCards("Previewing, applied to filters only", "Applied to transforms only")
            XCTAssertGreaterThan(basic.frame.width, 0)
            if width <= 820 {
                XCTAssertEqual(basic.frame.midY, code.frame.midY, accuracy: 1)
                XCTAssertLessThan(basic.frame.midX, code.frame.minX)
            } else {
                XCTAssertEqual(basic.frame.minX, code.frame.minX, accuracy: 1)
                XCTAssertLessThan(basic.frame.midY, code.frame.midY)
            }
            for section in ["filters", "transforms"] {
                control(window, "settings.section." + section).click()
                let prefix = "activity." + section + "."
                let search = control(window, prefix + "search")
                let count = control(window, prefix + "count")
                XCTAssertGreaterThan(count.frame.width, 0)
                XCTAssertEqual(count.frame.midY - search.frame.midY > 200, width <= 820, section)
                if width > 820 { XCTAssertLessThan(search.frame.maxX, count.frame.minX) }
                XCTAssertTrue(control(window, prefix + "add").isEnabled)
                let preview = control(window, prefix + "preview")
                XCTAssertTrue(preview.isEnabled && hasTitle(preview, "Preview in History"))
            }
        }
    }

    func testFilterSearchEditorAndConfirmedPresetRestore() throws {
        let app = try launch("settings-filters")
        let window = app.windows.firstMatch
        let search = control(window, "activity.filters.search")
        replace(search, with: "sTaTuS")
        for id in ["recent", "pinned", "missing"] {
            XCTAssertTrue(control(window, "activity.filters.example." + id).isEnabled)
        }
        XCTAssertFalse(window.buttons["activity.filters.example.proxies"].exists)
        replace(search, with: "Last hour")
        XCTAssertTrue(hasTitle(control(window, "activity.filters.example.recent"), "Preview Last hour in History"))
        XCTAssertTrue(window.buttons["activity.filters.example.pinned"].waitForNonExistence(timeout: 3))

        let reset = control(window, "activity.filters.basic")
        XCTAssertTrue(hasTitle(reset, "Use Basic") && !reset.isEnabled)
        let menu = control(window, "activity.filters.set")
        XCTAssertTrue(hasTitle(menu, "Active filter set"))
        menu.click()
        let code = app.menuItems["Code"]
        let custom = app.menuItems["Custom"]
        XCTAssertTrue(code.waitForExistence(timeout: 3))
        XCTAssertTrue(custom.exists && custom.isEnabled, "Custom is offered before a list exists")
        code.click()
        let codeRow = control(window, "activity.filters.row.code")
        let json = control(window, "activity.filters.row.json")
        let data = control(window, "activity.filters.row.data")
        func ranks(_ codeRank: Int, _ jsonRank: Int, _ dataRank: Int) -> Bool {
            hasTitle(codeRow, "Code, \(codeRank) of 7") && hasTitle(json, "JSON, \(jsonRank) of 7") &&
                hasTitle(data, "Data, \(dataRank) of 7")
        }
        waitUntil("Code starts in its own order") { ranks(1, 2, 3) }
        XCTAssertFalse(window.buttons["activity.filters.up.code"].exists)
        XCTAssertFalse(window.buttons["activity.filters.down.code"].exists)
        XCTAssertTrue(control(window, "activity.filters.unpin.code").isEnabled)

        codeRow.click()
        app.typeKey(.upArrow, modifierFlags: [])
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
        XCTAssertTrue(ranks(1, 2, 3) && hasTitle(reset, "Use Basic"), "Up at the top saves nothing")
        app.typeKey(.downArrow, modifierFlags: [])
        waitUntil("Down moves the focused row and saves Custom") {
            ranks(2, 1, 3) && self.hasTitle(reset, "Restore Code")
        }
        app.typeKey(.downArrow, modifierFlags: [])
        waitUntil("Focus stays on the moved row") { ranks(3, 1, 2) }
        app.typeKey(.downArrow, modifierFlags: .shift)
        app.typeKey(.upArrow, modifierFlags: [])
        waitUntil("A modified arrow moves nothing") { ranks(2, 1, 3) }

        json.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
            .click(forDuration: 0.2, thenDragTo: data.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8)))
        waitUntil("A row dropped on the lower half lands below") {
            ranks(1, 3, 2) && data.frame.midY < json.frame.midY
        }

        for choice in ["Cancel", "Restore"] {
            reset.click()
            let prompt = app.staticTexts["Use Code?"]
            XCTAssertTrue(prompt.waitForExistence(timeout: 3))
            let confirmation = try XCTUnwrap([app.alerts, app.sheets, app.dialogs, app.windows]
                .flatMap { $0.containing(.staticText, identifier: "Use Code?").allElementsBoundByIndex }
                .first { !$0.buttons["activity.filters.basic"].exists && $0.buttons["Restore"].exists })
            let cancel = confirmation.buttons["Cancel"]
            let restore = confirmation.buttons["Restore"]
            waitUntil("Both Code confirmation actions are available") {
                cancel.exists && cancel.isEnabled && cancel.isHittable &&
                    restore.exists && restore.isEnabled && restore.isHittable
            }
            XCTAssertTrue(ranks(1, 3, 2))
            (choice == "Cancel" ? cancel : restore).click()
            XCTAssertTrue(prompt.waitForNonExistence(timeout: 3))
            if choice == "Cancel" {
                XCTAssertTrue(ranks(1, 3, 2) && hasTitle(reset, "Restore Code"))
            }
        }
        waitUntil("Restore returns to Code in its original order") {
            ranks(1, 2, 3) && self.hasTitle(reset, "Use Basic") && json.frame.midY < data.frame.midY
        }
        menu.click()
        XCTAssertTrue(custom.waitForExistence(timeout: 3))
        custom.click()
        waitUntil("Custom still has the saved order") { ranks(1, 3, 2) }

        let (editor, edit) = saveReviewFilter(in: window)
        let id = String(edit.identifier.dropFirst("activity.filters.edit.".count))
        let pin = control(window, "activity.filters.pin." + id)
        XCTAssertTrue(pin.isEnabled && hasTitle(pin, "Unpin Review"))
        edit.click()
        XCTAssertTrue(editor.waitForExistence(timeout: 3))
        XCTAssertEqual(control(editor, "filter.editor.name").value as? String, "Review")
        let cancel = control(editor, "filter.editor.cancel")
        cancel.click()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 3))
        replace(search, with: "synthetic-condition")
        XCTAssertTrue(window.staticTexts["No matching filters"].waitForExistence(timeout: 3))
        XCTAssertTrue(window.staticTexts["Try a different search or category."].exists)
        XCTAssertFalse(window.buttons["activity.filters.example." + id].exists)
        control(window, "activity.filters.preview").click()
        XCTAssertTrue(app.windows["fixture.history"].waitForExistence(timeout: 3))
    }

    func testRemovingAFilterAsksAfterTheEditorCloses() throws {
        let app = try launch("settings-filters")
        let window = app.windows.firstMatch
        let (editor, edit) = saveReviewFilter(in: window)
        let question = app.sheets.containing(.staticText, identifier: "Remove this filter?").firstMatch
        func ask() {
            edit.click()
            XCTAssertTrue(editor.waitForExistence(timeout: 3))
            control(editor, "filter.editor.remove").click()
            XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
            XCTAssertTrue(question.waitForExistence(timeout: 5))
        }

        for key in [XCUIKeyboardKey.return, .escape] {
            ask()
            app.typeKey(key, modifierFlags: [])
            XCTAssertTrue(question.waitForNonExistence(timeout: 3))
            XCTAssertTrue(edit.waitForExistence(timeout: 3))
        }
        ask()
        question.buttons["Remove"].click()
        XCTAssertTrue(question.waitForNonExistence(timeout: 3))
        XCTAssertTrue(edit.waitForNonExistence(timeout: 3))
    }

    /// Saves the filter "Review" and leaves the list searched to it.
    private func saveReviewFilter(in window: XCUIElement) -> (editor: XCUIElement, edit: XCUIElement) {
        control(window, "activity.filters.add").click()
        let editor = window.sheets.containing(.button, identifier: "filter.editor.cancel").element
        XCTAssertTrue(editor.waitForExistence(timeout: 3))
        replace(control(editor, "filter.editor.name"), with: "Review")
        replace(control(editor, "filter.editor.value.0"), with: "synthetic-condition")
        let save = control(editor, "filter.editor.save")
        XCTAssertFalse(save.isEnabled)
        control(editor, "filter.editor.run").click()
        waitUntil("Testing enables Save & pin") { save.isEnabled }
        save.click()
        XCTAssertTrue(save.waitForNonExistence(timeout: 3))
        replace(control(window, "activity.filters.search"), with: "Custom")
        let edits = NSPredicate(format: "identifier BEGINSWITH 'activity.filters.edit.user-'")
        let edit = window.buttons.matching(edits).firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 3))
        return (editor, edit)
    }

    func testStepRowsAreAddedChangedMovedAndRemoved() throws {
        let app = try launch("settings-transforms")
        let window = app.windows.firstMatch
        control(window, "activity.transforms.add").click()
        let editor = window.sheets.containing(.button, identifier: "transform.editor.cancel").element
        XCTAssertTrue(editor.waitForExistence(timeout: 3))
        func steps() -> [String] {
            (0..<4).map { editor.descendants(matching: .any)["transform.editor.step.\($0)"] }
                .filter(\.exists).compactMap { $0.value as? String }
        }
        XCTAssertEqual(control(editor, "transform.editor.name").value as? String, "Tidy heading")
        XCTAssertEqual(steps(), ["Trim spaces", "Uppercase"])
        XCTAssertFalse(control(editor, "transform.editor.up.0").isEnabled)
        control(editor, "transform.editor.up.1").click()
        waitUntil("The second step moves up") { steps() == ["Uppercase", "Trim spaces"] }
        control(editor, "transform.editor.add").click()
        waitUntil("A new step trims spaces") { steps() == ["Uppercase", "Trim spaces", "Trim spaces"] }
        control(editor, "transform.editor.step.2").click()
        let prefix = app.menuItems["Add prefix"]
        XCTAssertTrue(prefix.waitForExistence(timeout: 3))
        prefix.click()
        let value = control(editor, "transform.editor.value.2")
        replace(value, with: "> ")
        XCTAssertEqual(value.value as? String, "> ")
        control(editor, "transform.editor.remove.0").click()
        waitUntil("The first step is removed") { steps() == ["Trim spaces", "Add prefix"] }
        control(editor, "transform.editor.remove.0").click()
        waitUntil("The last step stays") {
            steps() == ["Add prefix"] && !self.control(editor, "transform.editor.remove.0").isEnabled
        }
        control(editor, "transform.editor.limits").click()
        control(editor, "transform.editor.showText").click()
        let source = control(editor, "transform.editor.source")
        XCTAssertEqual(source.value as? String, "prefix(\"> \")")
        control(editor, "transform.editor.showSteps").click()
        waitUntil("The text shows as steps again") { steps() == ["Add prefix"] }
        control(editor, "transform.editor.cancel").click()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 3))
    }

    func testAddRulePromptWaitsForAnAppAndCancels() throws {
        let app = try launch("settings-transforms")
        let window = app.windows.firstMatch
        control(window, "settings.part.transforms.rules").click()
        let add = control(window, "transforms.rule.add")
        waitUntil("A rule can be added") { add.isEnabled && add.isHittable }
        XCTAssertFalse(window.textFields["transforms.sourceApp"].exists)
        add.click()
        let cancel = control(app, "transforms.rule.cancel")
        XCTAssertTrue(app.staticTexts["Add a transform rule"].exists)
        XCTAssertTrue(control(app, "transforms.rule.choose").isEnabled)
        XCTAssertTrue(control(app, "transforms.rule.transform").exists)
        XCTAssertFalse(control(app, "transforms.rule.save").isEnabled, "No app is chosen")
        cancel.click()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 3))
        XCTAssertTrue(add.isEnabled)
    }

    func testSavedRecipeRowsAndBuiltInExample() throws {
        let app = try launch("settings-transforms", ["--fixture-library", "-AppleLanguages", "(zz)"])
        let window = app.windows.firstMatch
        let search = control(window, "activity.transforms.search")
        let menu = control(window, "activity.transforms.set")
        XCTAssertTrue(hasTitle(menu, "Active transform set"))
        menu.click()
        let writing = app.menuItems["Writing"]
        XCTAssertTrue(writing.waitForExistence(timeout: 3))
        XCTAssertTrue(app.menuItems["Custom"].exists && app.menuItems["Custom"].isEnabled)
        writing.click()
        let trimRow = control(window, "activity.transforms.row.trim")
        waitUntil("Writing starts with Trim") { self.hasTitle(trimRow, "Trim & collapse whitespace, 1 of 6") }
        XCTAssertFalse(window.buttons["activity.transforms.up.trim"].exists)
        XCTAssertFalse(window.buttons["activity.transforms.down.trim"].exists)
        trimRow.click()
        app.typeKey(.downArrow, modifierFlags: [])
        let reset = control(window, "activity.transforms.basic")
        waitUntil("Custom remembers Writing") {
            self.hasTitle(trimRow, "Trim & collapse whitespace, 2 of 6") &&
                reset.isEnabled && self.hasTitle(reset, "Restore Writing")
        }
        replace(search, with: "synthetic-nothing")
        XCTAssertTrue(window.staticTexts["No matching transforms"].waitForExistence(timeout: 3))
        XCTAssertTrue(window.staticTexts["Try a different search or category."].exists)
        replace(search, with: "Code & d?ta")
        for id in ["pretty", "minify"] {
            XCTAssertTrue(control(window, "activity.transforms.example." + id).isEnabled)
        }
        XCTAssertFalse(window.buttons["activity.transforms.example.trim"].exists)
        replace(search, with: "Trim & collapse whitespace")
        let trim = control(window, "activity.transforms.example.trim")
        XCTAssertTrue(hasTitle(trim, "Test example for Trim & collapse whitespace"))
        trim.click()
        let done = control(app, "activity.transforms.sample.done")
        XCTAssertFalse(app.descendants(matching: .any)["transform.editor.name"].exists)
        done.click()
        XCTAssertTrue(done.waitForNonExistence(timeout: 3))

        for (name, id, method, source) in [
            ("Review title", "551152D8-F7AD-435D-BCA0-65136D38EE79", "Steps", "Lowercase"),
            ("Review code", "3259AA63-E4A9-45FC-AA0A-5E147CE9336F", "Code", "def transform(text): return text")
        ] {
            replace(search, with: name)
            let row = control(window, "activity.transforms.example.recipe." + id)
            XCTAssertTrue(row.isEnabled && hasTitle(row, "Open " + name + " in the test editor"))
            let edit = control(window, "activity.transforms.edit.recipe." + id)
            XCTAssertTrue(edit.isEnabled && hasTitle(edit, "Edit " + name))
            for button in [edit, row] {
                waitUntil("The saved \(method) recipe is available in the library") { button.isHittable }
                button.click()
                let editor = window.sheets.containing(.button, identifier: "transform.editor.cancel").element
                XCTAssertTrue(editor.waitForExistence(timeout: 3))
                XCTAssertEqual(control(editor, "transform.editor.name").value as? String, name)
                let mode = control(editor, "transform.editor.method")
                XCTAssertTrue(mode.value as? String == method || mode.buttons[method].isSelected)
                // A Steps recipe opens as rows, code in the text box.
                let input = control(editor, method == "Steps" ? "transform.editor.step.0" : "transform.editor.source")
                waitUntil("The \(method) editor shows the saved source") {
                    input.isHittable && input.value as? String == source
                }
                let status = control(editor, "transform.editor.status")
                // The result sits below the sample, so a tall recipe can start it out of view.
                if !editor.frame.contains(status.frame) {
                    editor.scrollViews.containing(.any, identifier: "transform.editor.status").firstMatch
                        .scroll(byDeltaX: 0, deltaY: -1000)
                }
                waitUntil("The saved \(method) recipe opens untested") {
                    let text = [status.label, status.title, status.value as? String ?? ""]
                    return !status.frame.isEmpty && editor.frame.contains(status.frame) &&
                        (text.contains("Not tested") || text.contains("Result · Not tested"))
                }
                let run = control(editor, "transform.editor.run")
                XCTAssertTrue(run.isEnabled && run.isHittable && hasTitle(run, "Run test"))
                let save = control(editor, "transform.editor.save")
                XCTAssertTrue(!save.isEnabled && hasTitle(save, "Save changes"))
                XCTAssertFalse(done.exists)
                let cancel = control(editor, "transform.editor.cancel")
                XCTAssertTrue(cancel.isEnabled && cancel.isHittable && hasTitle(cancel, "Cancel"))
                cancel.click()
                XCTAssertTrue(cancel.waitForNonExistence(timeout: 3))
                XCTAssertTrue(editor.waitForNonExistence(timeout: 3))
            }
        }
    }
}
#endif
