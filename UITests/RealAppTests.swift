// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import XCTest

/// The app's own data on the guest: its history, settings and key. Every test starts without them and leaves none.
@MainActor
private enum RealApp {
    static let bundleID = "ai.copyfrost.CopyFrost"

    enum Failure: Error { case unauthorized, notBuilt, alreadyRunning, leftovers(String), missingControl(String) }

    /// The app Xcode just built, next to the test runner. An app installed elsewhere is never opened.
    static func url() throws -> URL {
        var folder = Bundle(for: RealAppTests.self).bundleURL
        while folder.pathComponents.count > 1 {
            folder.deleteLastPathComponent()
            let app = folder.appendingPathComponent("CopyFrost.app")
            if Bundle(url: app)?.bundleIdentifier == bundleID { return app }
        }
        throw Failure.notBuilt
    }

    private static var home: URL {
        URL(fileURLWithPath: getpwuid(getuid()).flatMap { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory())
    }

    private static var files: [URL] {
        ["Application Support/CopyFrost", "Preferences/\(bundleID).plist", "Caches/\(bundleID)",
         "HTTPStorages/\(bundleID)", "Saved Application State/\(bundleID).savedState"]
            .map { home.appendingPathComponent("Library/" + $0) }
    }

    private static let keys = ["ai.copyfrost.MasterKey", "ai.copyfrost.MasterKey.wrapped"]
        .flatMap { [$0, $0 + ".dpMigrated"] }

    /// Read by the system's tool: UserDefaults of this process can keep an old answer.
    static func preference(_ key: String) throws -> String? {
        let process = Process(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = ["read", bundleID, key]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @discardableResult
    private static func run(_ tool: String, _ arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    static func erase() throws {
        guard Guest.isEnabled else { throw Failure.unauthorized }
        guard NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty else {
            throw Failure.alreadyRunning
        }
        try run("/usr/bin/defaults", ["delete", bundleID])
        for file in files where FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
        for key in keys {
            // Each call removes one item. A key left behind belongs to another build, and macOS would ask for a password.
            for _ in 0..<4 where try run("/usr/bin/security", ["delete-generic-password", "-s", key]) != 0 { break }
            guard try run("/usr/bin/security", ["find-generic-password", "-s", key]) != 0 else {
                throw Failure.leftovers(key)
            }
        }
        if let left = files.first(where: { FileManager.default.fileExists(atPath: $0.path) }) {
            throw Failure.leftovers(left.lastPathComponent)
        }
    }
}

/// What only the running app can show. The other UI tests drive a separate host without the app's delegate, menu bar
/// or modal dialogs.
@MainActor
final class RealAppTests: XCTestCase {
    /// Keyboard navigation is a system setting, so every launch states it: 0 is the macOS default, 2 is on.
    private func launch(keyboard: Int = 0) throws -> XCUIApplication {
        continueAfterFailure = false
        guard Guest.isEnabled else { throw RealApp.Failure.unauthorized }
        let app = XCUIApplication(url: try RealApp.url())
        guard app.state == .notRunning || app.wait(for: .notRunning, timeout: 3) else {
            throw RealApp.Failure.alreadyRunning
        }
        try RealApp.erase()
        // An argument outranks saved defaults, so ending setup can't leave a login item that starts the app in the guest.
        app.launchArguments = ["-AppleKeyboardUIMode", "\(keyboard)", "--debug-allow-screen-capture",
                               "-ai.copyfrost.loginItemOffer", "NO"]
        addTeardownBlock { @MainActor in
            if app.state != .notRunning {
                app.terminate()
                XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
            }
            NSPasteboard.general.clearContents()
            try RealApp.erase()
        }
        app.launch()
        XCTAssertTrue(app.windows["Set Up CopyFrost"].waitForExistence(timeout: 20))
        return app
    }

    private func launchPastSetup(keyboard: Int = 0) throws -> XCUIApplication {
        let app = try launch(keyboard: keyboard)
        try control(app.windows["Set Up CopyFrost"].buttons["Skip setup"]).click()
        XCTAssertTrue(app.windows["Set Up CopyFrost"].waitForNonExistence(timeout: 5))
        return app
    }

    @discardableResult
    private func control(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) throws -> XCUIElement {
        guard element.waitForExistence(timeout: 8) else {
            XCTFail("Missing \(element)", file: file, line: line)
            throw RealApp.Failure.missingControl(element.description)
        }
        return element
    }

    private func element(_ root: XCUIElement, _ id: String) -> XCUIElement {
        root.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func waitUntil(_ message: String, timeout: TimeInterval = 6, file: StaticString = #filePath,
                           line: UInt = #line, _ ready: () -> Bool) {
        let deadline = Date(timeIntervalSinceNow: timeout)
        while !ready() {
            guard Date() < deadline else { return XCTFail(message, file: file, line: line) }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        }
    }

    private func capture(_ name: String, _ screenshot: XCUIScreenshot = XCUIScreen.main.screenshot()) {
        guard ProcessInfo.processInfo.environment["COPYFROST_NATIVE_REVIEW"] == "1" else { return }
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "CopyFrost-real-" + name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// macOS shows the app's menus only while a normal window is open. With History alone, the menu bar stays Finder's.
    private func menu(_ app: XCUIApplication, _ menu: String, _ item: String) throws {
        let title = app.menuBars.menuBarItems[menu]
        try control(title).click()
        try control(title.menuItems[item]).click()
    }

    private func statusMenu(_ app: XCUIApplication) throws -> XCUIElement {
        try control(app.descendants(matching: .statusItem).firstMatch).click()
        return try control(app.popovers.firstMatch)
    }

    private func history(_ app: XCUIApplication) -> XCUIElement { element(app, "history.window") }

    private func openHistory(_ app: XCUIApplication) throws -> XCUIElement {
        try control(try statusMenu(app).buttons["Open history…"]).click()
        return try control(history(app))
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        XCTAssertTrue(NSPasteboard.general.setString(text, forType: .string))
    }

    // MARK: - Menu bar

    private func checkMenus(_ app: XCUIApplication, _ state: String, file: StaticString = #filePath, line: UInt = #line) {
        let wanted = ["CopyFrost", "File", "Edit", "View", "Window", "Help"]
        var titles: [String] = []
        func read() -> [String] {
            app.menuBars.firstMatch.menuBarItems.allElementsBoundByIndex.map(\.title).filter { $0 != "Apple" && !$0.isEmpty }
        }
        let deadline = Date(timeIntervalSinceNow: 3)
        repeat { titles = read() } while titles != wanted && Date() < deadline
        XCTAssertEqual(titles, wanted, state, file: file, line: line)
    }

    /// Every step goes through the menu's own shortcuts, so a missing Edit menu shows in the text.
    private func checkEditing(_ app: XCUIApplication, _ field: XCUIElement, _ place: String) throws {
        try control(field).click()
        field.typeText("snowdrop")
        app.typeKey("a", modifierFlags: .command)
        app.typeKey("x", modifierFlags: .command)
        waitUntil("\(place): Cmd-A and Cmd-X empty the field") { field.value as? String == "" }
        XCTAssertEqual(NSPasteboard.general.string(forType: .string), "snowdrop", place)
        app.typeKey("v", modifierFlags: .command)
        app.typeKey("v", modifierFlags: .command)
        waitUntil("\(place): Cmd-V pastes") { field.value as? String == "snowdropsnowdrop" }
        app.typeKey("z", modifierFlags: .command)
        waitUntil("\(place): Cmd-Z takes the last change back") { field.value as? String != "snowdropsnowdrop" }
        app.typeKey("a", modifierFlags: .command)
        app.typeKey(.delete, modifierFlags: [])
        waitUntil("\(place): the field is empty again") { field.value as? String == "" }
    }

    func testEveryMenuStaysInTheMenuBar() throws {
        let app = try launch()
        continueAfterFailure = true
        checkMenus(app, "Setup on the first launch")
        try control(app.windows["Set Up CopyFrost"].buttons["Skip setup"]).click()
        checkMenus(app, "Setup closed")

        app.typeKey(",", modifierFlags: .command)
        let settings = element(app, "settings.search")
        try control(settings)
        checkMenus(app, "Settings")
        capture("menu-bar-settings")
        try checkEditing(app, settings, "Settings")
        try menu(app, "CopyFrost", "About CopyFrost")
        let about = app.windows["About CopyFrost"]
        try control(about)
        checkMenus(app, "About")
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(about.waitForNonExistence(timeout: 5), "Cmd-W closes About")

        XCUIApplication(bundleIdentifier: "com.apple.finder").activate()
        app.activate()
        checkMenus(app, "Back from Finder")
        settings.click()
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(settings.waitForNonExistence(timeout: 5), "Cmd-W closes Settings")
        checkMenus(app, "Settings closed")

        let panel = try openHistory(app)
        checkMenus(app, "History")
        try checkEditing(app, element(panel, "history.search"), "History")
    }

    // MARK: - Lock behind a dialog

    private func lockWithTheMouse(_ app: XCUIApplication, over dialog: XCUIElement, _ name: String) throws {
        continueAfterFailure = true
        let popover = try statusMenu(app)
        let lock = try control(popover.buttons["menu.action.lock.fill"])
        capture(name + "-menu")
        for button in popover.buttons.allElementsBoundByIndex where button.identifier != "menu.action.lock.fill" {
            XCTAssertFalse(button.isEnabled, "\(name): \(button.identifier) \(button.label) works behind the dialog")
        }
        lock.click()
        XCTAssertTrue(dialog.waitForNonExistence(timeout: 5), "\(name): Lock leaves the dialog open")
        try checkLocked(app, name)
    }

    private func checkLocked(_ app: XCUIApplication, _ name: String) throws {
        let status = element(try statusMenu(app), "menu.status")
        XCTAssertEqual(try control(status).value as? String ?? status.label, "CopyFrost · Locked", name)
        capture(name + "-locked")
    }

    func testLockWorksWithTheMouseBehindAQuestion() throws {
        let app = try launchPastSetup()
        copy("Zq7vT2mK9xW4rB8nL1cY6pD3sF5hJ0gQfakeFAKE")
        let panel = try openHistory(app)
        let row = try control(element(panel, "history.row.1"))
        row.rightClick()
        try control(app.menuItems["Move out of Secrets…"].firstMatch).click()
        let question = app.dialogs.containing(.button, identifier: "Move…").firstMatch
        try control(question)
        try lockWithTheMouse(app, over: question, "question")
    }

    /// History with one record whose original file is gone, and the button that locates it.
    private func missingOriginal(_ app: XCUIApplication) throws -> (panel: XCUIElement, locate: XCUIElement) {
        // A repetitive name: a path with random-looking text is kept as a secret, which can't be located again.
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("seeds-seeds-seeds.png")
        let dot = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        try XCTUnwrap(dot.representation(using: .png, properties: [:])).write(to: file)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        NSPasteboard.general.clearContents()
        XCTAssertTrue(NSPasteboard.general.writeObjects([file as NSURL]))
        let panel = try openHistory(app)
        try control(element(panel, "history.row.1"))
        try FileManager.default.removeItem(at: file)
        // The app looks at its originals every five seconds.
        let locate = panel.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Locate original'")).firstMatch
        XCTAssertTrue(locate.waitForExistence(timeout: 20), "The missing original can be located")
        return (panel, locate)
    }

    func testLockWorksWithTheMouseBehindAFilePanel() throws {
        let app = try launchPastSetup()
        try missingOriginal(app).locate.click()
        let picker = app.dialogs.containing(.button, identifier: "Use Original").firstMatch
        try control(picker)
        try lockWithTheMouse(app, over: picker, "picker")
    }

    /// The status menu would close this question before its Lock command runs. The shortcut locks while it is open.
    func testTheLockShortcutLocksBehindASaveQuestion() throws {
        let app = try launchPastSetup()
        let panel = try missingOriginal(app).panel
        app.typeKey("s", modifierFlags: [.command, .shift])
        let question = app.dialogs.containing(.button, identifier: "Locate original…").firstMatch
        try control(question)
        capture("save-question")
        continueAfterFailure = true
        app.typeKey("l", modifierFlags: [.control, .option, .command])
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "Lock leaves the question open")
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5), "Lock leaves History open")
        try checkLocked(app, "save-question")
    }

    /// Opening the status menu ends the save panel of a record, so its commands are live again.
    func testLockWorksWithTheMouseAfterTheMenuClosesASavePanel() throws {
        let app = try launchPastSetup()
        copy("A synthetic note about snowdrops")
        let panel = try openHistory(app)
        let row = try control(element(panel, "history.row.1"))
        row.rightClick()
        try control(app.menuItems["Save to File…"].firstMatch).click()
        let save = app.dialogs.containing(.button, identifier: "Save").firstMatch
        try control(save)
        let popover = try statusMenu(app)
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        let pause = popover.buttons["menu.action.pause.fill"]
        waitUntil("The menu works again") { pause.isEnabled }
        try control(popover.buttons["menu.action.lock.fill"]).click()
        try checkLocked(app, "save")
    }

    // MARK: - Windows

    /// The usable part of the screen in the top-left coordinates of XCUITest.
    private var visible: CGRect {
        let screen = NSScreen.screens[0], frame = screen.visibleFrame
        return CGRect(x: frame.minX, y: screen.frame.maxY - frame.maxY, width: frame.width, height: frame.height)
    }

    private func checkPlace(_ window: XCUIElement, _ name: String) throws {
        let frame = try control(window).frame
        print("RealApp window", name, frame, "visible", visible)
        capture("place-" + name, window.screenshot())
        XCTAssertTrue(visible.contains(frame), "\(name) at \(frame) leaves \(visible)")
        XCTAssertEqual(frame.midX, visible.midX, accuracy: 2, "\(name) is not centered")
    }

    func testWindowsOpenInTheMiddleAndOnScreen() throws {
        let app = try launch()
        continueAfterFailure = true
        try checkPlace(app.windows["Set Up CopyFrost"], "setup")
        try control(app.windows["Set Up CopyFrost"].buttons["Skip setup"]).click()
        try control(try statusMenu(app).buttons["About CopyFrost"]).click()
        let about = app.windows["About CopyFrost"]
        try checkPlace(about, "about")
        try control(about.buttons["License"]).click()
        let licenses = app.windows["Acknowledgements"]
        try checkPlace(licenses, "acknowledgements")
        XCTAssertTrue(licenses.buttons["Done"].isHittable)
        licenses.buttons["Done"].click()
        XCTAssertTrue(licenses.waitForNonExistence(timeout: 5))
        try control(about.buttons["License"]).click()
        try checkPlace(licenses, "acknowledgements-again")
        licenses.buttons["Done"].click()
        try control(about.buttons["What’s New"]).click()
        try checkPlace(app.windows["What’s New in CopyFrost"], "whats-new")
    }

    func testHistoryNeverShowsWindowButtons() throws {
        let app = try launchPastSetup()
        copy("A synthetic note about snowdrops")
        continueAfterFailure = true
        let panel = try openHistory(app)
        func check(_ state: String) {
            for id in [XCUIIdentifierCloseWindow, XCUIIdentifierMinimizeWindow, XCUIIdentifierZoomWindow] {
                XCTAssertFalse(panel.buttons[id].exists, "\(state): \(id)")
            }
        }
        check("First open")
        app.typeKey(",", modifierFlags: .command)
        try control(element(app, "settings.search"))
        try menu(app, "Window", "Quick Strip")
        waitUntil("Quick strip") { self.element(panel, "history.search").exists == false }
        check("Quick strip")
        try menu(app, "Window", "Full History")
        try control(element(panel, "history.search"))
        check("Back from Quick strip")
        capture("history-buttons", panel.screenshot())
        try menu(app, "Window", "Restore History Size")
        check("Restored size")
        element(panel, "history.search").click()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
        _ = try openHistory(app)
        check("Opened again")
    }

    // MARK: - Language

    private var running: [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: RealApp.bundleID).filter { !$0.isTerminated }
    }

    /// Presses Restart Now and returns the copy that took over, which XCUITest didn't launch itself.
    private func restart(_ app: XCUIApplication, twice: Bool = false) throws -> XCUIApplication {
        let old = try XCTUnwrap(running.first?.processIdentifier)
        let button = try control(element(app, "general.restart"))
        if twice { button.doubleClick() } else { button.click() }
        waitUntil("Another copy takes over", timeout: 20) {
            let now = self.running.map(\.processIdentifier)
            return !now.isEmpty && !now.contains(old)
        }
        // The second click must not leave a second copy, which could start later than the first.
        var most = running.count
        let deadline = Date(timeIntervalSinceNow: twice ? 5 : 0)
        while Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
            most = max(most, running.count)
        }
        XCTAssertEqual(most, 1, "Never more than one copy")
        let new = XCUIApplication(bundleIdentifier: RealApp.bundleID)
        // Settings comes back by itself, without a click or an activation from here.
        XCTAssertTrue(element(new, "settings.search").waitForExistence(timeout: 20), "Settings is open again")
        XCTAssertTrue(element(new, "settings.part.general.setup").wait(for: \.isSelected, toEqual: true, timeout: 5),
                      "Settings is open on Setup & files")
        XCTAssertEqual(running.count, 1, "Exactly one copy runs")
        XCTAssertNotEqual(running.first?.processIdentifier, old)
        return new
    }

    private func openLanguages(_ app: XCUIApplication) throws {
        try control(element(app, "general.language")).click()
        try control(app.menuItems["Deutsch"])
    }

    func testANewLanguageIsInUseAfterRestartNow() throws {
        let app = try launchPastSetup()
        // Teardowns run last first: every copy ends before the data is erased.
        addTeardownBlock { @MainActor in
            self.running.forEach { $0.forceTerminate() }
            self.waitUntil("No copy is left") { self.running.isEmpty }
        }
        app.typeKey(",", modifierFlags: .command)
        try openLanguages(app)
        try control(app.menuItems["Deutsch"]).click()

        let german = try restart(app, twice: true)
        let section = try control(element(german, "settings.section.general"))
        XCTAssertEqual(section.label, "Allgemein")
        XCTAssertEqual(try RealApp.preference("AppleLanguages")?.filter { !$0.isWhitespace }, "(de)")

        try openLanguages(german)
        // XCUITest can't click a menu item of a copy it didn't launch, only the place where it is.
        try control(german.menuItems["Wie macOS"]).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        let english = try restart(german)
        XCTAssertEqual(try control(element(english, "settings.section.general")).label, "General")
        XCTAssertNil(try RealApp.preference("AppleLanguages"))
    }

    // MARK: - Settings, setup and notices

    func testAPauseStaysAnnouncedInTheMenuUntilResume() throws {
        let app = try launchPastSetup()
        // The popover may close after a command, so each step opens it when it isn't there.
        func popover() throws -> XCUIElement {
            app.popovers.firstMatch.waitForExistence(timeout: 1) ? app.popovers.firstMatch : try statusMenu(app)
        }
        func resume() throws -> XCUIElement { try popover().buttons["menu.pauseAlert.resume"] }
        XCTAssertFalse(try resume().exists)
        try control(popover().buttons["menu.action.pause.fill"]).click()
        try control(resume())
        capture("paused-menu", try popover().screenshot())
        copy("A synthetic note that a pause keeps out")
        try control(resume()).click()
        try control(popover().buttons["menu.action.pause.fill"])
        XCTAssertFalse(try resume().exists, "Resume from the alert ends the pause and the alert")
        XCTAssertFalse(element(try popover(), "menu.status").label.contains("Paused"))
    }

    /// Without it the first update looks like another new install and its notes never show.
    func testANewInstallStoresItsVersionWhileSetupIsOpen() throws {
        _ = try launch()
        let version = Bundle(url: try RealApp.url())?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        waitUntil("The version is stored") { (try? RealApp.preference("ai.copyfrost.lastSeenVersion.v1")) == version }
        XCTAssertNotNil(version)
    }

    func testAFreshInstallDoesNotAskForRecordingAccess() throws {
        let app = try launchPastSetup()
        let popover = try statusMenu(app)
        try control(popover.buttons["menu.action.gearshape"])
        capture("fresh-status-menu", popover.screenshot())
        XCTAssertFalse(popover.buttons["notices.review"].exists, "A fresh install has nothing to review")
        app.typeKey(.space, modifierFlags: [])
        XCTAssertFalse(app.windows["Set Up CopyFrost"].waitForExistence(timeout: 1), "Space presses the first button")
        XCTAssertTrue(popover.exists)
    }

    func testAClickInTheSettingsSidebarMovesTheHighlight() throws { try checkSidebar(keyboard: 0) }

    func testAClickInTheSettingsSidebarMovesTheKeyboardFocus() throws { try checkSidebar(keyboard: 2) }

    private func checkSidebar(keyboard: Int) throws {
        let app = try launchPastSetup(keyboard: keyboard)
        try control(try statusMenu(app).buttons["menu.action.gearshape"]).click()
        let rows = try ["general", "filters", "security"].map { try control(element(app, "settings.section." + $0)) }
        XCTAssertTrue(rows[0].isSelected)
        continueAfterFailure = true
        for clicked in rows.dropFirst() {
            clicked.click()
            waitUntil("\(clicked.identifier) opens") { clicked.isSelected }
            clicked.hover()
            capture("sidebar-\(keyboard)-" + clicked.identifier.replacingOccurrences(of: ".", with: "-"), app.windows.firstMatch.screenshot())
            // The highlight fills the row, so its right end tells it from a plain one.
            let plain = try rowColor(element(app, "settings.section.view"))
            for row in rows where row != clicked {
                XCTAssertEqual(try rowColor(row), plain, "\(row.identifier) stays highlighted after a click on \(clicked.identifier)")
            }
            app.typeKey(.space, modifierFlags: [])
            XCTAssertTrue(clicked.isSelected, "Space leaves \(clicked.identifier)")
            print("RealApp after space", rows.map { "\($0.identifier) \($0.exists && $0.isSelected)" },
                  "search:", element(app, "settings.search").value ?? "")
        }
        app.typeKey(.downArrow, modifierFlags: [])
        waitUntil("The arrows go on from the clicked section") {
            self.element(app, "settings.section.keyboard").isSelected
        }
    }

    private func rowColor(_ row: XCUIElement) throws -> [Int] {
        let image = try XCTUnwrap(NSBitmapImageRep(data: row.screenshot().pngRepresentation))
        let color = try XCTUnwrap(image.colorAt(x: image.pixelsWide - 14, y: image.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        return [color.redComponent, color.greenComponent, color.blueComponent].map { Int(($0 * 85).rounded()) }
    }

    func testSetupReportsOnlyTheCurrentStepAsSelected() throws {
        let app = try launch()
        let guide = app.windows["Set Up CopyFrost"]
        try control(element(guide, "setup.step.4")).click()
        let steps = (1...7).map { element(guide, "setup.step.\($0)") }
        waitUntil("Step 4 opens") { steps[3].label.hasPrefix("Current step") }
        XCTAssertEqual(steps.map(\.isSelected), [false, false, false, true, false, false, false])
        XCTAssertEqual(steps.map { $0.value as? String ?? "" }, ["Finished", "Finished", "Finished", "", "", "", ""])
    }
}
#endif
