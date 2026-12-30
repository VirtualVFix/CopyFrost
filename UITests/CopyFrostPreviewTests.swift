// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import UniformTypeIdentifiers
import XCTest

@MainActor
final class CopyFrostPreviewTests: XCTestCase {
    private enum Failure: Error { case unauthorized, alreadyRunning, missingHost }

    private func launch(_ scene: String, _ arguments: [String] = [],
                        appearance: String = "light") throws -> XCUIApplication {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw Failure.unauthorized }
        let app = XCUIApplication(bundleIdentifier: Guest.hostID)
        guard app.state == .notRunning || app.wait(for: .notRunning, timeout: 3),
              NSRunningApplication.runningApplications(withBundleIdentifier: Guest.hostID).isEmpty else {
            throw Failure.alreadyRunning
        }
        app.launchEnvironment[Guest.variable] = Guest.name
        app.launchArguments = Guest.fixtureArguments(scene, appearance) + ["--fixture-gallery"] + arguments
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

    private func control(_ root: XCUIElement, _ id: String,
                         file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let matches = root.descendants(matching: .any).matching(identifier: id)
        let item = matches.firstMatch
        XCTAssertTrue(item.exists || item.waitForExistence(timeout: 6), id, file: file, line: line)
        XCTAssertEqual(matches.count, 1, id, file: file, line: line)
        return item
    }

    private func displayed(_ element: XCUIElement) -> String {
        element.label + " " + element.title + " " + (element.value as? String ?? "")
    }

    private func checkHistoryFrame(_ app: XCUIApplication, width: CGFloat, scene: String,
                                   file: StaticString = #filePath, line: UInt = #line) {
        let window = control(app, "history.window", file: file, line: line)
        XCTAssertEqual(window.frame.size, CGSize(width: width, height: 560), scene, file: file, line: line)
        if width == 720 {
            let divider = app.descendants(matching: .any)["Resize preview"]
            XCTAssertTrue(divider.waitForExistence(timeout: 4), scene, file: file, line: line)
            XCTAssertEqual(divider.frame.midX - window.frame.minX, 0.45 * width, accuracy: 2,
                           scene, file: file, line: line)
        }
    }

    private func checkHeader(_ app: XCUIApplication) -> XCUIElement {
        let info = control(app, "preview.info")
        let more = control(app, "preview.more")
        let save = control(app, "preview.save")
        XCTAssertEqual(save.elementType, .button)
        XCTAssertEqual(save.label.isEmpty ? save.title : save.label, "Save to File…")
        XCTAssertEqual(more.label, "More item actions")
        for button in [save, info, more] {
            XCTAssertTrue(button.isEnabled && button.isHittable)
            XCTAssertEqual(button.frame.width, 26, accuracy: 1)
            XCTAssertEqual(button.frame.height, 26, accuracy: 1)
            XCTAssertEqual(button.frame.midY, info.frame.midY, accuracy: 1)
        }
        XCTAssertLessThan(save.frame.maxX, info.frame.minX)
        XCTAssertLessThan(info.frame.maxX, more.frame.minX)
        XCTAssertLessThan(more.frame.maxY, control(app, "preview.paste").frame.minY)
        return save
    }

    func testHistorySaveBetweenEditAndInfo() throws {
        let app = try launch("history")
        _ = app.loadedPreview("preview.summary")
        checkHistoryFrame(app, width: 720, scene: "history")
        let edit = control(app, "preview.edit")
        let info = control(app, "preview.info")
        info.click()
        let save = control(app, "preview.info.save")
        XCTAssertTrue(save.isEnabled && save.isHittable)
        XCTAssertFalse(app.descendants(matching: .any)["fixture.save.requested.1"].exists)
        // The isolated host signals an authorized export request without presenting a system panel.
        save.click()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        let first = app.descendants(matching: .any)["fixture.save.requested.1"]
        XCTAssertTrue(first.waitForExistence(timeout: 6))
        let header = checkHeader(app)
        XCTAssertLessThan(edit.frame.maxX, header.frame.minX)
        XCTAssertEqual(edit.frame.midY, header.frame.midY, accuracy: 1)
        XCTAssertTrue(first.exists)
        XCTAssertFalse(app.descendants(matching: .any)["fixture.save.requested.2"].exists)
        header.click()
        XCTAssertTrue(app.descendants(matching: .any)["fixture.save.requested.2"].waitForExistence(timeout: 6))
        XCTAssertFalse(first.exists)
        XCTAssertTrue(info.isHittable && edit.isHittable)
        XCTAssertFalse(app.sheets.firstMatch.exists)
    }

    private func checkTextTransform(_ app: XCUIApplication) {
        let transform = control(app, "preview.transform")
        XCTAssertTrue(transform.isEnabled && transform.isHittable)
        transform.click()
        let trim = app.previewTransformPin("Trim & collapse whitespace")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(trim.waitForNonExistence(timeout: 4))
    }

    func testHistoryTextMenusAndEditorExclusion() throws {
        let app = try launch("history")
        _ = app.loadedPreview("preview.summary")
        checkTextTransform(app)
        let more = control(app, "preview.more")
        more.click()
        let save = app.menuItems["Save to File…"]
        XCTAssertTrue(save.waitForExistence(timeout: 4) && save.isEnabled)
        app.menuItems["Edit item…"].click()
        let cancel = control(app, "preview.editor.cancel")
        for id in ["preview.save", "preview.more", "preview.info", "preview.transform"] {
            XCTAssertFalse(app.descendants(matching: .any)[id].exists, id)
        }
        cancel.click()
        XCTAssertTrue(more.waitForExistence(timeout: 4))
    }

    func testDiscardQuestionKeepsTheDraftOnReturnAndEscape() throws {
        let app = try launch("text-editor")
        let editor = app.textViews["Edit stored text"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        let draft = "Synthetic kept draft"
        editor.click()
        app.typeKey("a", modifierFlags: .command)
        editor.typeText(draft)
        XCTAssertTrue(control(app, "preview.editor.save").wait(for: \.isEnabled, toEqual: true, timeout: 4))
        XCTAssertEqual(editor.value as? String, draft)

        let cancel = control(app, "preview.editor.cancel")
        let sheet = app.sheets.firstMatch
        let question = sheet.staticTexts["Discard your changes?"]
        for key in [XCUIKeyboardKey.return, .escape] {
            cancel.click()
            XCTAssertTrue(question.waitForExistence(timeout: 4))
            XCTAssertTrue(sheet.buttons["Keep editing"].exists && sheet.buttons["Discard changes"].exists)
            app.typeKey(key, modifierFlags: [])
            XCTAssertTrue(sheet.waitForNonExistence(timeout: 4))
            XCTAssertEqual(editor.value as? String, draft)
        }
        cancel.click()
        XCTAssertTrue(question.waitForExistence(timeout: 4))
        sheet.buttons["Discard changes"].click()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 5))
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 4))
    }

    private func checkNotePeek(_ app: XCUIApplication, in peek: XCUIElement) {
        // The linked note uses a selectable text field with a link overlay.
        let phrase = "Reviews welcome before EOD."
        let note = peek.descendants(matching: .any).matching(NSPredicate(
            format: "value CONTAINS %@ OR label CONTAINS %@ OR title CONTAINS %@", phrase, phrase, phrase
        )).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 6))
        XCTAssertTrue(displayed(note).contains("rate-limiter retry storm"))
        XCTAssertTrue(control(peek, "preview.link").isHittable)
        for id in ["preview.summary", "preview.media.summary", "preview.peek.poster", "preview.peek.caption"] {
            XCTAssertFalse(peek.descendants(matching: .any)[id].exists, id)
        }
        let paste = control(peek, "preview.paste")
        XCTAssertEqual(note.frame.minY - peek.frame.minY, 12, accuracy: 3)
        XCTAssertLessThanOrEqual(note.frame.height, 173)
        XCTAssertEqual(paste.frame.minY - note.frame.maxY, Self.actionGap, accuracy: 3)
        // A pinned note has no label after its actions.
        XCTAssertFalse(peek.descendants(matching: .any)["preview.retention"].exists)
        checkPeekActions(app, in: peek)
    }

    private func checkImagePeek(_ app: XCUIApplication, in peek: XCUIElement, captioned: Bool) {
        _ = app.loadedPreview("preview.media.summary")
        let poster = control(peek, "preview.peek.poster")
        let summary = control(peek, "preview.media.summary")
        let paste = control(peek, "preview.paste")
        XCTAssertTrue(displayed(summary).contains("960 × 540 px"))
        XCTAssertEqual(poster.frame.minY - peek.frame.minY, 12, accuracy: 2)
        let strip = peek.identifier == "strip.peek"
        XCTAssertEqual(poster.frame.height, 218, accuracy: 2)
        XCTAssertTrue(peek.frame.contains(poster.frame))
        var bottom = poster.frame.maxY
        if captioned {
            let caption = control(peek, "preview.peek.caption")
            XCTAssertTrue(displayed(caption).contains("Evening sail over the bay.") && caption.isHittable)
            XCTAssertEqual(caption.frame.minY, bottom + 6, accuracy: 3)
            bottom = caption.frame.maxY
        } else {
            XCTAssertFalse(peek.descendants(matching: .any)["preview.peek.caption"].exists)
            XCTAssertFalse(peek.descendants(matching: .any)["preview.plain"].exists)
        }
        XCTAssertEqual(summary.frame.minY, bottom + (captioned ? 0 : 6), accuracy: 4)
        // The size and the pin or deadline after it are one centered line.
        let line = summary.frame.union(control(peek, "preview.retention").frame)
        XCTAssertEqual(line.midX, poster.frame.midX, accuracy: 3)
        XCTAssertEqual(paste.frame.minY - summary.frame.maxY, Self.actionGap, accuracy: 4)
        XCTAssertEqual(peek.frame.maxY - paste.frame.maxY, 11, accuracy: 2)
        XCTAssertLessThanOrEqual(peek.frame.height, 340)
    }

    private func checkPeekActions(_ app: XCUIApplication, in peek: XCUIElement) {
        let transform = control(peek, "preview.transform")
        let paste = control(peek, "preview.paste")
        let plain = control(peek, "preview.plain")
        let more = control(app, "preview.more")
        XCTAssertTrue(paste.isEnabled && paste.isHittable && plain.isEnabled)
        checkTextTransform(app)
        for id in ["preview.save", "preview.edit", "preview.info", "preview.title"] {
            XCTAssertFalse(app.descendants(matching: .any)[id].exists, id)
        }
        XCTAssertEqual(more.label, "More")
        XCTAssertEqual(more.frame.width, 76, accuracy: 1)
        XCTAssertEqual(paste.frame.minX - peek.frame.minX, 19, accuracy: 3)
        XCTAssertEqual(peek.frame.maxY - more.frame.maxY, 11, accuracy: 2)
        for (left, right) in [(paste, plain), (plain, transform), (transform, more)] {
            XCTAssertEqual(left.frame.midY, right.frame.midY, accuracy: 1)
            XCTAssertEqual(right.frame.minX - left.frame.maxX, 7, accuracy: 1)
            XCTAssertTrue(peek.frame.contains(right.frame) && right.isHittable)
        }
        more.click()
        let save = app.menuItems["Save to File…"]
        XCTAssertTrue(save.waitForExistence(timeout: 4) && save.isEnabled)
        app.menuItems["Show item details"].click()
        XCTAssertTrue(control(app, "preview.info.save").isEnabled)
        control(app, "preview.info.done").click()
        XCTAssertTrue(peek.exists && more.isHittable)
    }

    func testRowMenuShowDetailsOpensTheDetailsPopover() throws {
        for (scene, arguments) in [("history", [String]()), ("peek", ["--fixture-list-only"])] {
            let app = try launch(scene, arguments)
            control(app, "history.row.2").rightClick()
            let item = app.menuItems["Show details"].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 4), scene)
            item.click()
            let done = control(app, "preview.info.done")
            XCTAssertTrue(done.isHittable && app.staticTexts["Item details"].exists, scene)
            done.click()
            XCTAssertTrue(done.waitForNonExistence(timeout: 4), scene)
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
    }

    func testHistorySpacePeekActions() throws {
        let app = try launch("peek", ["--fixture-space-peek"])
        XCTAssertTrue(control(app, "history.row.1").isSelected)
        checkHistoryFrame(app, width: 520, scene: "Space peek")
        checkNotePeek(app, in: control(app, "history.inlinePeek"))
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        try checkFocusedTransform(strip: false)
        try checkFocusedLink(strip: false)
    }

    func testQuickStripSpacePeekActions() throws {
        let app = try launch("media-strip", ["--fixture-match", "stripPeek"])
        let photo = control(app, "strip.row.4")
        let peek = control(app, "strip.peek")
        XCTAssertTrue(photo.isSelected && photo.isHittable)
        checkImagePeek(app, in: peek, captioned: true)
        let photoHeight = peek.frame.height
        checkPeekActions(app, in: peek)
        review(app, actions: imageActions, choose: "Image dimensions", result: "960 × 540", includesText: true)
        XCTAssertTrue(photo.isSelected)
        control(app, "strip.togglePeek").click()
        XCTAssertTrue(peek.waitForNonExistence(timeout: 4))
        let note = control(app, "strip.row.1")
        note.click()
        XCTAssertTrue(note.isSelected && !photo.isSelected)
        control(app, "strip.togglePeek").click()
        checkNotePeek(app, in: control(app, "strip.peek"))
        XCTAssertLessThan(peek.frame.height, photoHeight)
        control(app, "strip.togglePeek").click()
        XCTAssertTrue(app.descendants(matching: .any)["strip.peek"].waitForNonExistence(timeout: 4))
        XCTAssertFalse(app.descendants(matching: .any)["preview.more"].exists)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        try checkFocusedTransform(strip: true)
        try checkFocusedLink(strip: true)
    }

    private func checkFocusedTransform(strip: Bool) throws {
        let app = try launch("paste-slots", ["-AppleKeyboardUIMode", "2", "--debug-allow-screen-capture"])
        // Keep both matching rows. Slot 4 retains its original number.
        let first = control(app, "history.row.1")
        let search = control(app, "history.search")
        search.click()
        search.typeText("cedar")
        XCTAssertTrue(first.waitForNonExistence(timeout: 5))
        _ = control(app, "history.row.4")
        if strip {
            control(app, "history.viewOptions").click()
            control(app, "view.quick-strip").click()
            XCTAssertTrue(app.descendants(matching: .any)["history.viewOptions.controls"].waitForNonExistence(timeout: 4))
        }
        let row = control(app, strip ? "strip.row.4" : "history.row.4")
        if !strip { checkHistoryFrame(app, width: 520, scene: "List-only Transform") }
        row.click()
        XCTAssertTrue(row.wait(for: \.isSelected, toEqual: true, timeout: 4))
        let delivery = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'fixture.paste.'")).firstMatch
        XCTAssertFalse(delivery.exists)
        app.typeKey(" ", modifierFlags: [])
        let peek = control(app, strip ? "strip.peek" : "history.inlinePeek")
        let transform = control(peek, "preview.transform")
        XCTAssertTrue(displayed(control(peek, "preview.peek.reading")).contains("cedar grove"))
        XCTAssertTrue(transform.wait(for: \.isHittable, toEqual: true, timeout: 4) && transform.isEnabled)

        // Start with a different key in each case so both regressions surface on a fail-fast run.
        for (index, useReturn) in [strip, !strip].enumerated() {
            try tabToButton(app, in: peek, button: transform, id: "preview.transform", entering: index == 0)
            XCTAssertTrue(row.isSelected && peek.exists && !delivery.exists)
            let menu = app.menuItems["All transforms…"]
            XCTAssertFalse(menu.exists)
            if useReturn { app.typeKey(.return, modifierFlags: []) }
            else { app.typeKey(" ", modifierFlags: []) }
            let opened = menu.waitForExistence(timeout: 4)
            XCTAssertFalse(delivery.exists, "Transform must not request ordinary paste")
            XCTAssertTrue(peek.exists && row.isSelected, "Transform must keep slot 4 expanded")
            XCTAssertTrue(opened, "Focused Transform should open its menu")
            _ = app.previewTransformPin("Trim & collapse whitespace")
            app.typeKey(.escape, modifierFlags: [])
            XCTAssertTrue(menu.waitForNonExistence(timeout: 4))
            XCTAssertTrue(peek.exists && row.isSelected && transform.isHittable)
            XCTAssertFalse(delivery.exists)
        }
        // Prove the same fixture reports a deliberate ordinary delivery without a clipboard.
        control(peek, "preview.paste").click()
        XCTAssertTrue(app.descendants(matching: .any)["fixture.paste.4"].waitForExistence(timeout: 4))
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }

    private func checkFocusedLink(strip: Bool) throws {
        let flags = strip ? ["--fixture-strip-count", "7"] : ["--fixture-list-only"]
        let app = try launch(strip ? "media-strip" : "peek",
                             ["-AppleKeyboardUIMode", "2", "--debug-allow-screen-capture"] + flags)
        if !strip {
            // Keep the whole peek visible when the review sheet returns focus.
            let second = control(app, "history.row.2")
            checkHistoryFrame(app, width: 520, scene: "list-only")
            let search = control(app, "history.search")
            search.click()
            search.typeText("storm")
            XCTAssertTrue(second.waitForNonExistence(timeout: 5))
        }
        let row = control(app, strip ? "strip.row.1" : "history.row.1")
        row.click()
        XCTAssertTrue(row.wait(for: \.isSelected, toEqual: true, timeout: 4))
        app.typeKey(" ", modifierFlags: [])
        let peek = control(app, strip ? "strip.peek" : "history.inlinePeek")
        let link = control(peek, "preview.link")
        let address = "https://example.org/review/42"
        XCTAssertTrue(link.wait(for: \.isHittable, toEqual: true, timeout: 4))
        XCTAssertTrue(link.isEnabled && displayed(link).contains(address))
        let panel = app.descendants(matching: .any)["history.window"]
        let sheet = panel.sheets.containing(.button, identifier: "fixture.link.cancel").firstMatch
        let delivery = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'fixture.paste.'")).firstMatch

        func checkReview() {
            // These gallery scenes terminate on any delivery request.
            let opened = sheet.waitForExistence(timeout: 4)
            XCTAssertEqual(app.state, .runningForeground)
            XCTAssertTrue(panel.exists && peek.exists && row.isSelected)
            XCTAssertFalse(delivery.exists)
            XCTAssertTrue(opened, "The focused link should open the local review")
            let destination = control(sheet, "preview.link.destination")
            XCTAssertTrue(destination.label == address || destination.value as? String == address)
            control(sheet, "fixture.link.cancel").click()
            XCTAssertTrue(sheet.waitForNonExistence(timeout: 4))
            XCTAssertFalse(app.descendants(matching: .any)["fixture.link.confirmed"].exists || delivery.exists)
            XCTAssertTrue(link.wait(for: \.isHittable, toEqual: true, timeout: 4))
            XCTAssertTrue(panel.exists && row.isSelected && peek.exists)
        }

        for (index, useReturn) in [strip, !strip].enumerated() {
            try tabToButton(app, in: peek, button: link, id: "preview.link", entering: index == 0)
            XCTAssertTrue(row.isSelected && peek.exists && !sheet.exists && !delivery.exists)
            if useReturn { app.typeKey(.return, modifierFlags: []) }
            else { app.typeKey(" ", modifierFlags: []) }
            checkReview()
        }
        link.click()
        checkReview()
    }

    // macOS XCTest lacks hasFocus. The native ring can extend outside the button's AX frame.
    private func tabToButton(_ app: XCUIApplication, in peek: XCUIElement, button: XCUIElement,
                             id: String, entering: Bool) throws {
        XCTAssertTrue(button.identifier == id)
        let panel = app.descendants(matching: .any)["history.window"]
        let plain = peek.descendants(matching: .any)["preview.plain"].firstMatch
        var trace: [String] = []
        func diagnostics() -> String {
            "Rings \(trace) window \(panel.frame) peek \(peek.frame) \(id) \(button.frame)"
        }

        func ring(_ image: NSBitmapImageRep, frame: CGRect, target: CGRect, link: Bool) -> Bool {
            let scale = CGAffineTransform(scaleX: CGFloat(image.pixelsWide) / frame.width,
                                          y: CGFloat(image.pixelsHigh) / frame.height)
            let rect = target.offsetBy(dx: -frame.minX, dy: -frame.minY).insetBy(dx: 10, dy: -5).applying(scale)
            for y in Int(rect.minY)..<Int(rect.maxY) {
                // The link already has a blue underline. Only its top edge proves focus.
                if link && CGFloat(y) > rect.midY { continue }
                if min(CGFloat(y) - rect.minY, rect.maxY - CGFloat(y)) > 8 * scale.d { continue }
                var blue = 0
                for x in Int(rect.minX)..<Int(rect.maxX) {
                    guard let c = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                          c.blueComponent - c.redComponent > 0.20,
                          c.blueComponent - c.greenComponent > 0.10 else { continue }
                    blue += 1
                }
                if CGFloat(blue) > rect.width * 0.7 { return true }
            }
            return false
        }
        func focused() throws -> Bool {
            guard Guest.isEnabled, app.state == .runningForeground else { throw Failure.missingHost }
            let window = panel.frame
            let frame = peek.frame
            let target = button.frame
            let screen = CGDisplayBounds(CGMainDisplayID())
            let geometry = "window \(window) peek \(frame) \(id) \(target)"
            guard button.isHittable, window.contains(frame), screen.contains(frame),
                  !target.isEmpty, target.width > 20, frame.contains(target.insetBy(dx: 0, dy: -5)) else {
                XCTFail("Cannot sample focus safely. \(geometry) screen \(screen)")
                throw Failure.missingHost
            }
            let image = try XCTUnwrap(NSBitmapImageRep(data: peek.screenshot().pngRepresentation))
            let hit = ring(image, frame: frame, target: target, link: id == "preview.link")
            // Paste has a solid blue fill, so it cannot identify focus.
            var visible = hit ? id : "unknown"
            if !hit, plain.exists {
                let peer = plain.frame
                if !peer.isEmpty, peer.width > 20, frame.contains(peer.insetBy(dx: 0, dy: -5)),
                   ring(image, frame: frame, target: peer, link: false) {
                    visible = "preview.plain"
                }
            }
            trace.append(visible)
            return hit
        }
        // Closing a menu or sheet can restore focus. Require a fresh Tab transition.
        let restored = try focused()
        if entering { XCTAssertFalse(restored, diagnostics()) }
        let reverse = restored && id == "preview.link"
        if restored {
            // Move inward from either end so the return trip stays inside the peek.
            app.typeKey(.tab, modifierFlags: reverse ? [] : .shift)
            XCTAssertFalse(try focused(), diagnostics())
        }
        // Only a lost menu or sheet responder needs a native window traversal.
        let entrySteps = id == "preview.link" ? 1 : 3
        let limit = entering ? entrySteps : (restored ? 1 : 32)
        for step in 1...limit {
            app.typeKey(.tab, modifierFlags: reverse ? .shift : [])
            let hit = try focused()
            if entering, step == 2 { XCTAssertEqual(trace.last, "preview.plain", diagnostics()) }
            if hit {
                if entering { XCTAssertEqual(step, entrySteps, diagnostics()) }
                return
            }
        }
        XCTFail("Tab did not visibly focus \(id). \(diagnostics())")
    }

    private func checkMediaHeader(_ scene: String, arguments: [String] = []) throws {
        let args = scene == "editable-file" ? ["--fixture-state", "after"] : []
        let app = try launch(scene, args + arguments)
        _ = app.loadedPreview("preview.media.summary")
        checkHistoryFrame(app, width: 720, scene: scene)
        if scene == "proxy-history" { XCTAssertEqual(control(app, "preview.proxy").label, "Go to Folder") }
        if scene == "editable-file" { XCTAssertTrue(control(app, "preview.edit").isEnabled) }
        let save = checkHeader(app)
        save.click()
        XCTAssertTrue(control(app, "fixture.save.requested.1").exists)
        XCTAssertFalse(app.sheets.firstMatch.exists)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }

    func testCompactImageSaveHeader() throws {
        try checkMediaHeader("image-compact")
    }

    func testVideoSaveHeader() throws {
        try checkMediaHeader("video-preview")
    }

    func testOtherMediaAndVerifiedProxySaveHeaders() throws {
        for scene in ["image-preview", "image-rich", "audio-preview", "pdf-preview", "proxy-history", "editable-file"] {
            try checkMediaHeader(scene)
        }
        try checkMediaHeader("image-preview", arguments: ["--fixture-no-thumbnails"])

        let app = try launch("code-preview")
        _ = app.loadedPreview("preview.source")
        checkHistoryFrame(app, width: 720, scene: "code-preview")
        _ = checkHeader(app)
    }

    /// The space from Peek content to its actions, around the line every Peek draws there.
    private static let actionGap: CGFloat = 20
    private let imageActions = ["Image dimensions", "Image as Markdown", "File name only"]
    private let audioActions = ["Duration as timecode", "Media summary", "File name only"]

    private func checkPictureSize(_ app: XCUIApplication) {
        let summary = app.loadedPreview("preview.media.summary")
        let dimensions = control(app, "preview.media.dimensions")
        XCTAssertEqual(displayed(dimensions).trimmingCharacters(in: .whitespaces), "960 × 540 px")
        XCTAssertFalse(displayed(summary).contains(" px"))
        XCTAssertLessThanOrEqual(dimensions.frame.maxY, summary.frame.minY)
    }

    private func review(_ app: XCUIApplication, actions: [String], choose title: String, result: String,
                        includesText: Bool = false) {
        let transform = control(app, "preview.transform")
        XCTAssertTrue(transform.isEnabled && transform.isHittable)
        transform.click()
        let menu = app.menus.containing(.menuItem, identifier: "Switch set…").children(matching: .menuItem)
        XCTAssertTrue(menu["Switch set…"].waitForExistence(timeout: 4))
        let all = menu["All transforms…"]
        if all.exists {
            all.hover()
            XCTAssertTrue(app.menuItems[title].firstMatch.waitForExistence(timeout: 4))
        }
        for name in actions {
            let item = app.menuItems[name].firstMatch
            XCTAssertTrue(item.exists && item.isEnabled && item.isHittable, name)
        }
        // Duration as timecode also accepts text. Only the media review actions are exclusive here.
        let candidates = includesText ? ["Media summary", "Save frame as PNG…"] :
            imageActions + audioActions + ["Save frame as PNG…", "Trim & collapse whitespace",
                                           "Restore terminal layout", "JSON pretty-print"]
        for name in Set(candidates).subtracting(actions) {
            XCTAssertFalse(app.menuItems[name].firstMatch.exists, name)
        }
        app.menuItems[title].firstMatch.click()
        let cancel = control(app, "activity.media.cancel")
        let use = control(app, "activity.media.use")
        let output = app.descendants(matching: .any).matching(identifier: "activity.media.result").firstMatch
        let deadline = ContinuousClock.now.advanced(by: .seconds(25))
        while !use.isEnabled && ContinuousClock.now < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        XCTAssertTrue(use.isEnabled && output.exists)
        XCTAssertTrue(displayed(output).contains(result) ||
                      output.staticTexts.allElementsBoundByIndex.contains { displayed($0).contains(result) }, title)
        cancel.click()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 4))
        XCTAssertTrue(transform.isHittable)
    }

    func testBasicCompactImageReviewsDimensions() throws {
        let app = try launch("image-compact")
        checkPictureSize(app)
        XCTAssertTrue(control(app, "history.row.4").isSelected)
        review(app, actions: imageActions, choose: "Image dimensions", result: "960 × 540")
    }

    func testCaptionedImageRetainsTextActions() throws {
        let app = try launch("history", ["--fixture-match", "mixed"])
        _ = app.loadedPreview("preview.media.summary")
        XCTAssertTrue(control(app, "preview.plain").isEnabled)
        checkTextTransform(app)
        _ = checkHeader(app)
    }

    func testBasicVideoReviewsMediaSummary() throws {
        let app = try launch("video-preview")
        let summary = displayed(app.loadedPreview("preview.media.summary"))
        XCTAssertTrue(summary.contains("0:06"))
        XCTAssertFalse(summary.contains("FPS") || summary.contains(" px"), "Item details lists these")
        XCTAssertTrue(control(app, "preview.playback").isEnabled)
        review(app, actions: audioActions + ["Save frame as PNG…"], choose: "Media summary", result: "960 × 540")
    }

    func testMediaSetKeepsVideoPinOrder() throws {
        let app = try launch("history", ["--fixture-match", "setMedia"])
        _ = app.loadedPreview("preview.playback")
        XCTAssertTrue(displayed(app.loadedPreview("preview.media.summary")).contains("MP4"))
        control(app, "preview.transform").click()
        let menu = app.menus.containing(.menuItem, identifier: "Switch set…").children(matching: .menuItem)
        XCTAssertTrue(menu["Switch set…"].waitForExistence(timeout: 4))
        var previous = -CGFloat.infinity
        for name in ["Media summary", "Duration as timecode", "File name only", "Save frame as PNG…"] {
            let pin = menu[name]
            XCTAssertTrue(pin.exists && pin.isHittable && pin.isEnabled, name)
            XCTAssertGreaterThan(pin.frame.midY, previous, name)
            previous = pin.frame.midY
        }
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(menu["Switch set…"].waitForNonExistence(timeout: 4))
    }

    func testBasicAudioReviewsDuration() throws {
        let app = try launch("audio-preview")
        XCTAssertTrue(displayed(app.loadedPreview("preview.media.summary")).contains("0:08"))
        review(app, actions: audioActions, choose: "Duration as timecode", result: "00:00:08")
        XCTAssertEqual(app.loadedPreview("preview.audio.waveform").frame.height, 32, accuracy: 2)
    }

    func testBasicPDFReviewsOnlyFileName() throws {
        let app = try launch("pdf-preview")
        XCTAssertTrue(displayed(app.loadedPreview("preview.media.summary")).contains("2 pages"))
        review(app, actions: ["File name only"], choose: "File name only", result: "Brief.pdf")
    }

    func testBasicImageProxyReviewsVerifiedName() throws {
        let app = try launch("proxy-history")
        _ = app.loadedPreview("preview.media.summary")
        XCTAssertEqual(control(app, "preview.proxy").label, "Go to Folder")
        review(app, actions: imageActions, choose: "File name only", result: "EveningSail.jpg")
    }

    func testHistoryImagePeekReviewsDimensions() throws {
        let app = try launch("peek", ["--fixture-state", "after"])
        let peek = control(app, "history.inlinePeek")
        checkHistoryFrame(app, width: 520, scene: "image peek")
        XCTAssertTrue(control(app, "history.row.4").isSelected)
        checkImagePeek(app, in: peek, captioned: false)
        XCTAssertEqual(control(app, "preview.more").label, "More")
        XCTAssertFalse(app.buttons["preview.save"].exists)
        review(app, actions: imageActions, choose: "Image dimensions", result: "960 × 540")
    }

    func testTallPictureStaysInsideTheHistoryPeek() throws {
        let app = try launch("peek", ["--fixture-state", "after", "--fixture-tall-photo", "--debug-allow-screen-capture"])
        let peek = control(app, "history.inlinePeek")
        _ = app.loadedPreview("preview.media.summary")
        let poster = control(peek, "preview.peek.poster")
        XCTAssertTrue(displayed(control(peek, "preview.media.summary")).contains("300 × 1200 px"))
        XCTAssertEqual(poster.frame.height, 218, accuracy: 2)
        XCTAssertTrue(peek.frame.contains(poster.frame))
        let panel = control(app, "history.window")
        let shot = panel.screenshot()
        let image = try XCTUnwrap(NSBitmapImageRep(data: shot.pngRepresentation))
        let scale = CGFloat(image.pixelsHigh) / panel.frame.height
        let x = Int((poster.frame.midX - panel.frame.minX) * scale)
        let drawn = (0..<image.pixelsHigh).filter { y in
            guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
            return color.redComponent > 0.75 && color.greenComponent < 0.35 && color.blueComponent > 0.5
        }
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "CopyFrostReview-light-tall-picture-peek"
        attachment.lifetime = .keepAlways
        add(attachment)
        let top = CGFloat(try XCTUnwrap(drawn.first)) / scale + panel.frame.minY
        let bottom = CGFloat(try XCTUnwrap(drawn.last)) / scale + panel.frame.minY
        XCTAssertGreaterThanOrEqual(top, poster.frame.minY - 1)
        XCTAssertLessThanOrEqual(bottom, poster.frame.maxY + 1)
    }

    /// Rendered Markdown draws its own lines for the inline code boxes. Search marks must survive that.
    func testRenderedMarkdownKeepsSearchMarksInProseAndInlineCode() throws {
        // Without the override the screenshot shows the desktop behind the window.
        let app = try launch("markdown-preview", ["--debug-allow-screen-capture"])
        let window = control(app, "history.window")
        let search = control(app, "history.search")
        search.click()
        // "edition" is bold prose. "proof" is only in the inline code of the same note.
        for (name, word) in [("prose", "edition"), ("code", "proof")] {
            search.typeKey("a", modifierFlags: .command)
            search.typeText(word)
            _ = control(app, "preview.markdown.mode")
            var marked = 0
            var shot = window.screenshot()
            for _ in 0..<25 where marked < 100 {
                Thread.sleep(forTimeInterval: 0.2)
                shot = window.screenshot()
                marked = try markPixels(shot)
            }
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = "CopyFrostReview-light-markdown-search-\(name)"
            attachment.lifetime = .keepAlways
            add(attachment)
            XCTAssertGreaterThanOrEqual(marked, 100, "no search mark behind \(word)")
        }
        search.typeKey("a", modifierFlags: .command)
        search.typeKey(.delete, modifierFlags: [])
        Thread.sleep(forTimeInterval: 1)
        XCTAssertLessThan(try markPixels(window.screenshot()), 20, "the count must come from search marks")
    }

    /// Pixels of the pale mark behind a match, counted in the preview's text area of a light window.
    private func markPixels(_ shot: XCUIScreenshot) throws -> Int {
        let image = try XCTUnwrap(NSBitmapImageRep(data: shot.pngRepresentation))
        var count = 0
        for y in (image.pixelsHigh / 4)..<(image.pixelsHigh * 3 / 4) {
            for x in (image.pixelsWide / 2)..<image.pixelsWide {
                guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if color.redComponent > 0.9, color.greenComponent > 0.8, color.greenComponent < 0.95,
                   color.redComponent - color.blueComponent > 0.1 { count += 1 }
            }
        }
        return count
    }

    /// The fixture's recorder appears six seconds after a menu opens, and the app's own detector has to notice it.
    /// It stays until F13, because one lookup can take ten seconds in the test Mac.
    func testOpenMenusCloseWhenARecordingStarts() throws {
        func check(_ app: XCUIApplication, _ name: String, _ title: String, returning anchor: String,
                   open: () -> Void) {
            open()
            let item = app.menuItems[title].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 4), "\(name) must open")
            XCTAssertTrue(item.waitForNonExistence(timeout: 12), "\(name) must not outlive the mask")
            let back = app.descendants(matching: .any).matching(identifier: anchor).firstMatch
            XCTAssertTrue(back.waitForNonExistence(timeout: 4), "\(name): History is masked")
            XCTAssertFalse(back.waitForExistence(timeout: 2), "\(name): the mask must hold")
            app.typeKey(.F13, modifierFlags: [])
            XCTAssertTrue(back.waitForExistence(timeout: 15) && back.wait(for: \.isHittable, toEqual: true, timeout: 4), name)
        }
        let app = try launch("history", ["--fixture-record-menus"])
        let filters = "history.filterSet"
        let row = control(app, "history.row.2")
        check(app, "The filter set menu", "All filters", returning: filters) {
            control(app, filters).click()
        }
        check(app, "The context menu", "Move to Secrets…", returning: filters) { row.rightClick() }
        check(app, "The keyboard menu", "Move to Secrets…", returning: filters) {
            row.click()
            app.typeKey(".", modifierFlags: .command)
        }
        check(app, "The Transform menu", "All transforms…", returning: filters) {
            row.click()
            control(app, "preview.transform").click()
        }
        check(app, "The preview's More menu", "Save to File…", returning: filters) {
            row.click()
            control(app, "preview.more").click()
        }
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        let strip = try launch("media-strip", ["--fixture-record-menus"])
        let card = control(strip, "strip.row.2")
        check(strip, "The strip's More menu", "Move to Secrets…", returning: "strip.row.more") {
            card.click()
            strip.descendants(matching: .any).matching(identifier: "strip.row.more").firstMatch.click()
        }
    }

    private func selectedFilter(_ app: XCUIApplication) -> String {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'history.filter.' AND selected == 1"))
            .firstMatch.identifier
    }

    func testClicksPastEitherEndOfTheFiltersChooseNothing() throws {
        let app = try launch("peek", ["--fixture-list-only"])
        let panel = control(app, "history.window")
        XCTAssertEqual(selectedFilter(app), "history.filter.all")
        // Nothing is scrolled, so no room is kept for the earlier arrow.
        XCTAssertFalse(app.descendants(matching: .any)["history.filters.previous"].exists)
        XCTAssertEqual(control(app, "history.filter.all").frame.minX - control(app, "history.filterSet").frame.maxX,
                       7, accuracy: 1.5)
        var chosen = "history.filter.all"
        func page(_ id: String) {
            let arrow = control(app, id)
            let point = panel.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: arrow.frame.midX - panel.frame.minX, dy: arrow.frame.midY - panel.frame.minY))
            var clicks = 0
            while app.descendants(matching: .any)[id].exists && clicks < 8 {
                point.click()
                clicks += 1
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
            }
            XCTAssertFalse(app.descendants(matching: .any)[id].exists, "\(id) ends after \(clicks) clicks")
            for _ in 0..<2 {
                point.click()
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
            }
            XCTAssertEqual(selectedFilter(app), chosen, "\(id): a click past the end must not choose a filter")
        }
        page("history.filters.next")
        // Another filter is chosen at the far end, so a click that fell through to All would show.
        let chips = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'history.filter.'"))
            .allElementsBoundByIndex.filter(\.isHittable)
        guard let far = chips.max(by: { $0.frame.midX < $1.frame.midX }) else { return XCTFail("No filter chip") }
        chosen = far.identifier
        far.click()
        XCTAssertEqual(selectedFilter(app), chosen)
        XCTAssertNotEqual(chosen, "history.filter.all")
        page("history.filters.previous")
        XCTAssertTrue(control(app, "history.filter.all").isHittable)
    }

    func testQuickStripImagePeekReviewsDimensions() throws {
        let app = try launch("media-strip")
        let image = control(app, "strip.row.4")
        image.click()
        XCTAssertTrue(image.isSelected)
        control(app, "strip.togglePeek").click()
        let peek = control(app, "strip.peek")
        // The expanding peek lays out its action row after the image is ready.
        checkImagePeek(app, in: peek, captioned: false)
        let transform = control(peek, "preview.transform")
        XCTAssertTrue(transform.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(transform.isEnabled && peek.frame.contains(transform.frame))
        XCTAssertEqual(control(app, "preview.more").label, "More")
        XCTAssertFalse(app.buttons["preview.save"].exists)
        review(app, actions: imageActions, choose: "Image dimensions", result: "960 × 540")
    }

    private func checkDetails(_ app: XCUIApplication, fields: [(String, String)], checkImageLayout: Bool = false) {
        control(app, "preview.info").click()
        let done = control(app, "preview.info.done")
        let popup = app.popovers.firstMatch
        let labels = popup.staticTexts
        XCTAssertTrue(control(popup, "details.media").isHittable)
        XCTAssertTrue(labels["Captured"].waitForExistence(timeout: 5))
        // The title, Done and even Size can precede the verified media fields.
        for (name, value) in fields {
            let label = labels[name].firstMatch
            let content = name == "Format" ? control(popup, "details.media")
                : labels.matching(NSPredicate(format: "label == %@ OR value == %@ OR title == %@",
                                              value, value, value)).firstMatch
            XCTAssertTrue(label.waitForExistence(timeout: 25), name)
            XCTAssertTrue(content.waitForExistence(timeout: 5), name)
            if name == "Format" {
                XCTAssertTrue([content.label, content.title, content.value as? String ?? ""].contains(value),
                              "The synthetic image format should be \(value), found \(displayed(content))")
            }
            XCTAssertTrue(label.isHittable && content.isHittable, name)
            XCTAssertLessThan(label.frame.maxX, content.frame.minX, name)
            XCTAssertEqual(label.frame.midY, content.frame.midY, accuracy: 2, name)
        }
        let save = control(popup, "preview.info.save")
        XCTAssertTrue(save.isEnabled)
        if checkImageLayout {
            checkImageDetailsLayout(popup, save: save, done: done)
        }
        done.click()
        XCTAssertTrue(done.waitForNonExistence(timeout: 4))
    }

    private func checkImageDetailsLayout(_ popup: XCUIElement, save: XCUIElement, done: XCUIElement) {
        let title = popup.staticTexts["Item details"]
        let type = popup.staticTexts["Type"]
        let format = control(popup, "details.media")
        let expiry = popup.staticTexts["Expiry"]
        let bounds = popup.frame
        for item in [title, type, format, expiry, save, done] {
            XCTAssertTrue(item.isHittable && !item.frame.isEmpty && bounds.contains(item.frame), item.identifier)
        }
        XCTAssertTrue(done.isEnabled)
        XCTAssertEqual(save.label.isEmpty ? save.title : save.label, "Save to File…")
        XCTAssertEqual(done.label.isEmpty ? done.title : done.label, "Done")

        // Allow for AppKit chrome and the JPEG fixture's shorter metadata list.
        XCTAssertEqual(bounds.width, 334, accuracy: 36)
        XCTAssertEqual(bounds.height, 483, accuracy: 90)
        XCTAssertEqual(title.frame.midX, bounds.midX, accuracy: 10)
        // The decorative 42-point icon above the title is hidden from accessibility.
        XCTAssertGreaterThanOrEqual(title.frame.minY - bounds.minY, 50)
        XCTAssertLessThan(title.frame.maxY, type.frame.minY)
        XCTAssertLessThan(type.frame.maxY, format.frame.minY)
        XCTAssertLessThan(format.frame.maxY, expiry.frame.minY)

        let left = save.frame, right = done.frame
        XCTAssertLessThan(expiry.frame.maxY, min(left.minY, right.minY))
        XCTAssertEqual(left.midY, right.midY, accuracy: 2)
        XCTAssertEqual(right.minX - left.maxX, 8, accuracy: 5)
        XCTAssertEqual(left.width, right.width, accuracy: 4)
        for button in [left, right] {
            XCTAssertEqual(button.width, 142.5, accuracy: 16)
            XCTAssertEqual(button.height, 30, accuracy: 4)
        }
        XCTAssertEqual(right.height, left.height, accuracy: 2)
        XCTAssertEqual((left.minX + right.maxX) / 2, bounds.midX, accuracy: 10)
    }

    func testImageDetailsUseVerifiedPixelsAndSize() throws {
        let size = ByteCountFormatter.string(fromByteCount: 89_489, countStyle: .file)
        let format = (UTType.jpeg.preferredFilenameExtension ?? "jpg").uppercased()
        XCTAssertTrue(["JPG", "JPEG"].contains(format))
        for appearance in ["light", "dark"] {
            let app = try launch("image-preview", appearance: appearance)
            let summary = app.loadedPreview("preview.media.summary")
            XCTAssertTrue(displayed(summary).contains(size))
            checkPictureSize(app)
            checkDetails(app, fields: [("Dimensions", "960 × 540 px"), ("Format", format),
                                       ("Size", size + " (\(89_489.formatted()) B)")], checkImageLayout: true)
            XCTAssertFalse(app.descendants(matching: .any)["fixture.save.requested.1"].exists)
            control(app, "preview.info").click()
            let save = control(app, "preview.info.save")
            save.click()
            XCTAssertTrue(save.waitForNonExistence(timeout: 5))
            XCTAssertTrue(control(app, "fixture.save.requested.1").exists)
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
        }
    }

    func testAvailableProxyDetailsUseOriginalBytes() throws {
        let app = try launch("proxy-history", ["--fixture-match", "filterProxies"])
        _ = app.loadedPreview("preview.media.summary")
        XCTAssertEqual(control(app, "preview.proxy").label, "Go to Folder")
        let size = ByteCountFormatter.string(fromByteCount: 89_489, countStyle: .file)
        checkDetails(app, fields: [("Dimensions", "960 × 540 px"), ("Original", "Evening sail.jpg"),
                                    ("Storage", "Proxy"), ("Original size", size + " (\(89_489.formatted()) B)")])
    }

    func testVideoAudioPDFAndFileDetails() throws {
        for (scene, button, label, summary, fields) in [
            ("video-preview", "preview.video.poster", "Play video", "0:06",
             [("Resolution", "960 × 540 px"), ("Duration", "6.0 s")]),
            ("audio-preview", "preview.playback", "Play", "0:08",
             [("Sample rate", "8000 Hz"), ("Channels", "Mono"), ("Duration", "8.0 s")]),
            ("pdf-preview", "preview.pdf.next", "Next page", "2 pages",
             [("Pages", "2 pages"), ("Format", "PDF")]),
            ("editable-file", "preview.edit", "Edit file", "MD",
             [("Original", "Studio brief.md"), ("Storage", "File reference")])
        ] {
            try XCTContext.runActivity(named: scene) { _ in
                let args = scene == "editable-file" ? ["--fixture-state", "after"] : []
                let app = try launch(scene, args)
                // Info mounts before preparation. The audio waveform is optional even after playback is ready.
                let ready = app.buttons[button]
                guard ready.waitForExistence(timeout: scene == "audio-preview" ? 60 : 25) else {
                    let markers = ["Loading preview…", "Loading preview", "Opening document…", "Preview unavailable",
                                   "Too large to preview", "preview.info", "preview.media.summary", "preview.playback",
                                   "preview.audio.waveform", "preview.markdown.mode", "preview.pdf.position"]
                    let present = markers.filter { app.descendants(matching: .any)[$0].firstMatch.exists }
                    XCTFail("\(scene) did not show \(button). Present \(present)")
                    return
                }
                XCTAssertTrue(ready.isHittable || ready.wait(for: \.isHittable, toEqual: true, timeout: 5), scene)
                XCTAssertTrue(ready.isEnabled, "\(scene) \(button)")
                XCTAssertEqual(ready.label.isEmpty ? ready.title : ready.label, label, scene)
                let metadata = app.loadedPreview("preview.media.summary", appearance: "\(scene) light")
                XCTAssertTrue(displayed(metadata).contains(summary), "\(scene) expected \(summary)")
                checkDetails(app, fields: fields)
                app.terminate()
                XCTAssertTrue(app.wait(for: .notRunning, timeout: 5), scene)
            }
        }
    }

    private func checkRestricted(_ app: XCUIApplication) {
        for id in ["preview.save", "preview.info.save", "preview.transform", "preview.edit"] {
            let action = app.descendants(matching: .any)[id]
            XCTAssertFalse(action.exists && action.isEnabled, id)
        }
    }

    private func checkMissing(_ status: String, heading: String, format: String) throws {
        let app = try launch("proxy-history", ["--fixture-match", status])
        XCTAssertTrue(app.staticTexts[heading].waitForExistence(timeout: 8))
        let locate = control(app, "preview.locate")
        XCTAssertTrue(locate.isEnabled && locate.isHittable)
        XCTAssertFalse(app.buttons["preview.paste"].exists)
        checkRestricted(app)
        let summaries = app.staticTexts.matching(NSPredicate(
            format: "identifier IN %@", ["preview.media.summary", "preview.summary"] as NSArray
        ))
        let summary = summaries.firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 5), status)
        XCTAssertTrue(displayed(summary).uppercased().contains(format), status)
        XCTAssertGreaterThan(summary.frame.minY, locate.frame.maxY)
        XCTAssertFalse(displayed(summary).contains(" px") || displayed(summary).contains(" pages"))
        XCTAssertFalse(app.buttons["preview.proxy"].exists, "Locate is the one recovery button")
        locate.click()
        XCTAssertTrue(app.descendants(matching: .any)["fixture.locate"].waitForExistence(timeout: 4))
    }

    func testBinProxyKeepsPDFMetadataAndRecovery() throws {
        try checkMissing("inBin", heading: "Original in Bin", format: "PDF")
    }

    func testDeletedProxyKeepsImageMetadataAndRecovery() throws {
        try checkMissing("deleted", heading: "Original deleted", format: "JPG")
    }

    func testUnavailableProxyKeepsPDFMetadataAndRecovery() throws {
        try checkMissing("unavailable", heading: "Original file unavailable", format: "PDF")
    }

    func testMaskedPreviewKeepsActionsAndMetadataPrivate() throws {
        let app = try launch("history", ["--fixture-mask"])
        XCTAssertTrue(control(app, "preview.reveal").isHittable)
        checkRestricted(app)
        for id in ["preview.info", "details.media", "preview.media.summary", "preview.summary", "preview.retention"] {
            XCTAssertFalse(app.descendants(matching: .any)[id].exists, id)
        }
        control(app, "preview.more").click()
        XCTAssertTrue(app.menuItems["Unpin"].waitForExistence(timeout: 4))
        for title in ["Save to File…", "Transform", "Paste with transform", "Copy with transform"] {
            XCTAssertFalse(app.menuItems[title].exists, title)
        }
        app.typeKey(.escape, modifierFlags: [])
    }

    func testProtectedDetailsExcludeSaveUntilReveal() throws {
        let app = try launch("expiration", ["--fixture-reveal-cycle"])
        let reveal = control(app, "preview.reveal")
        control(app, "preview.info").click()
        XCTAssertTrue(control(app, "preview.info.protected.origin").exists)
        checkRestricted(app)
        let popup = app.popovers.firstMatch
        XCTAssertTrue(popup.exists)
        XCTAssertFalse(popup.descendants(matching: .any)["preview.info.save"].exists)
        XCTAssertFalse(popup.descendants(matching: .any)["details.media"].exists)
        for field in ["Source", "Original", "Format", "Formats", "Dimensions", "Size", "Captured"] {
            XCTAssertFalse(popup.staticTexts[field].exists, field)
        }
        control(app, "preview.info.done").click()
        XCTAssertFalse(control(app, "preview.save").isEnabled, "Save waits for Reveal")
        reveal.click()
        _ = control(app, "preview.reveal.selection")
        XCTAssertTrue(control(app, "preview.save").isEnabled)
        XCTAssertFalse(app.descendants(matching: .any)["preview.transform"].exists)
        reveal.click()
        XCTAssertTrue(app.staticTexts["preview.reveal.selection"].waitForNonExistence(timeout: 4))
        checkRestricted(app)
    }

    func testLockedHistoryHasNoPreview() throws {
        let app = try launch("history", ["--fixture-locked"])
        XCTAssertTrue(control(app, "history.unlock").isHittable)
        XCTAssertTrue(control(app, "history.lock.status").exists)
        XCTAssertFalse(app.descendants(matching: .any)["details.media"].exists)
        XCTAssertEqual(app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH 'preview.'")
        ).count, 0)
    }
}
#endif
