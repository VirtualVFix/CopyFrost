// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class FileSavedPanelTests: XCTestCase {
    private final class Calls { var again = 0; var closed = 0 }

    private let destination = URL(fileURLWithPath: "/tmp/Synthetic Folder/Studio notes.txt")

    override func setUp() async throws {
        _ = NSApplication.shared
        ScreenCaptureExclusion.configure(for: AppSettings.default.recordingMode)
    }

    private func show(_ panel: FileSavedPanel, _ calls: Calls, on parent: NSWindow? = nil) async -> NSWindow {
        let window = panel.show(FileSavedSummary(destination: destination, protected: false), on: parent,
                                again: { calls.again += 1 }, closed: { _ in calls.closed += 1 })
        for _ in 0..<10 {
            window.contentView?.layoutSubtreeIfNeeded()
            try? await Task.sleep(for: .milliseconds(20))
        }
        return window
    }

    private func press(_ code: UInt16, _ characters: String, in window: NSWindow) throws {
        let event = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false,
            keyCode: code
        ))
        XCTAssertTrue(window.performKeyEquivalent(with: event), "key \(code)")
    }

    func testThePanelNamesTheFileAndItsFolder() {
        let summary = FileSavedSummary(destination: destination, protected: false)
        XCTAssertEqual(summary.name, "Studio notes.txt")
        XCTAssertEqual(summary.note, "Saved in Synthetic Folder. The History record stays in place.")
    }

    func testAProtectedRecordIsNotNamed() {
        let summary = FileSavedSummary(destination: destination, protected: true)
        XCTAssertEqual(summary.name, "Protected copy")
        XCTAssertEqual(summary.note, "Saved in Synthetic Folder. The History record stays in place.")
    }

    func testThePanelHasTheStudiosSize() async throws {
        let panel = FileSavedPanel()
        defer { panel.close() }
        let window = await show(panel, Calls())
        let size = try XCTUnwrap(window.contentViewController).view.fittingSize
        XCTAssertEqual(size.width, 496, accuracy: 0.5)
        XCTAssertEqual(size.height, 322, accuracy: 2)
    }

    func testThePanelIsLeftOutOfRecordings() async {
        let panel = FileSavedPanel()
        defer { panel.close() }
        let window = await show(panel, Calls())
        XCTAssertTrue(panel.isOpen)
        XCTAssertEqual(window.sharingType, .none)
    }

    func testReturnAndEscapeCloseThePanelWithoutSavingAgain() async throws {
        for (code, characters) in [(UInt16(36), "\r"), (UInt16(53), "\u{1b}")] {
            let panel = FileSavedPanel()
            let calls = Calls()
            let window = await show(panel, calls)
            try press(code, characters, in: window)
            _ = await reachedTestGate { !panel.isOpen }
            XCTAssertFalse(window.isVisible, "key \(code)")
            XCTAssertEqual(calls.again, 0)
            XCTAssertEqual(calls.closed, 1)
        }
    }

    /// A lock closes it through `close()`.
    func testClosingEndsTheSheetAndRunsNothingElse() async {
        let parent = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 600, height: 500),
                              styleMask: [.titled], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false
        parent.makeKeyAndOrderFront(nil)
        defer { parent.close() }
        let panel = FileSavedPanel()
        let calls = Calls()
        let window = await show(panel, calls, on: parent)
        XCTAssertTrue(window.sheetParent === parent)

        panel.close()
        panel.close()

        XCTAssertFalse(panel.isOpen)
        XCTAssertNil(parent.attachedSheet)
        XCTAssertNil(window.contentViewController, "the name leaves with the view")
        XCTAssertEqual(calls.closed, 1)
        XCTAssertEqual(calls.again, 0)
    }
}
#endif
