// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import os
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class PreviewKeyboardTests: XCTestCase {
    func testPeekTabEntersOnceAndReturnsBothBoundariesToNativeNavigation() {
        let row = UUID()
        let stops = (0..<3).map { _ in PeekTabStop(row: row, id: UUID(), focus: {}) }
        func next(_ current: UUID?, entering: Bool = false, shift: Bool = false) -> UUID? {
            PeekTabStop.destination(in: stops, row: row, current: current, entering: entering,
                                    backwards: shift)?.id
        }
        XCTAssertNil(next(nil))
        XCTAssertNil(next(nil, entering: true, shift: true))
        XCTAssertEqual(next(nil, entering: true), stops[0].id)
        XCTAssertEqual(next(stops[0].id), stops[1].id)
        XCTAssertEqual(next(stops[1].id), stops[2].id)
        XCTAssertEqual(next(stops[2].id, shift: true), stops[1].id)
        XCTAssertNil(next(stops[0].id, shift: true))
        XCTAssertNil(next(stops[2].id))
        XCTAssertNil(next(UUID()))
        XCTAssertNil(PeekTabStop.destination(in: stops, row: UUID(), current: nil, entering: true, backwards: false))
    }

    func testMarkdownKeyboardSelectionOwnsActivationUntilResignation() throws {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 80),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        var rendered = false
        let selection = Binding(get: { rendered }, set: { rendered = $0 })
        let owner = OSAllocatedUnfairLock(initialState: Optional<StripKeyboardFocus>.none)
        let acquired = XCTestExpectation(description: "Markdown claimed Preview keys")
        let released = XCTestExpectation(description: "Markdown released Preview keys")
        let host = NSHostingView(rootView: MarkdownModeBar(preview: selection)
            .environment(\.layoutDirection, .leftToRight)
            .onPreferenceChange(StripKeyboardFocus.self) { value in
                let wasFocused = owner.withLock { previous in
                    defer { previous = value }
                    return previous?.isPreview == true
                }
                if value?.isPreview == true { acquired.fulfill() }
                else if wasFocused { released.fulfill() }
            })
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        func target(in view: NSView) -> NSView? {
            for child in view.subviews {
                if let field = target(in: child) { return field }
                if child.acceptsFirstResponder && child.focusRingType == .none { return child }
            }
            return nil
        }
        let field = try XCTUnwrap(target(in: host))
        XCTAssertTrue(window.makeFirstResponder(field))
        func press(_ code: UInt16, _ characters: String, repeating: Bool = false) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: repeating, keyCode: code))
            field.keyDown(with: event)
        }
        func command(_ key: UInt16) -> PanelKeyCommand? {
            let focus = owner.withLock { $0 }
            return PanelKeyCommand.resolve(key: key, characters: nil, flags: [], mode: .strip,
                                           editing: false, locked: false, stripControlFocused: focus != nil,
                                           previewControlFocused: focus?.isPreview == true)
        }
        XCTAssertEqual(command(36), .paste(index: nil, plain: false))
        XCTAssertEqual(command(49), .peek)
        try press(124, "\u{F703}")
        XCTAssertTrue(rendered, "Right arrow must still select Preview")
        host.layoutSubtreeIfNeeded()
        wait(for: [acquired], timeout: 1)
        XCTAssertNil(command(49))
        XCTAssertNil(command(36))
        XCTAssertNil(command(76))
        XCTAssertEqual(command(124), .navigate(1))
        try press(49, " ")
        XCTAssertFalse(rendered)
        try press(49, " ", repeating: true)
        XCTAssertFalse(rendered)
        try press(36, "\r")
        XCTAssertTrue(rendered)
        try press(76, "\u{3}")
        XCTAssertFalse(rendered)
        let focus = try XCTUnwrap(owner.withLock { $0 })
        focus.resign()
        host.layoutSubtreeIfNeeded()
        wait(for: [released], timeout: 1)
        XCTAssertFalse(window.firstResponder === field)
        XCTAssertEqual(command(49), .peek)
        XCTAssertEqual(command(36), .paste(index: nil, plain: false))
    }

    func testFocusedMuteAndLinkHandlersRunOnceAndLeaveTextShortcutsAlone() throws {
        let model = MediaPreviewModel()
        var requests: [String] = []
        let address = "https://example.invalid/a%2Fb"
        let links = try XCTUnwrap(PreviewEmbeddedLinks(source: "See https://example.invalid/first then \(address)",
                                                      search: "example", open: { requests.append($0) }))
        for repeating in [false, true] {
            XCTAssertTrue(PreviewControlFocus.handle(.space, modifiers: [], enabled: true, focused: true,
                                                     repeating: repeating, activate: model.toggleMute))
            XCTAssertTrue(PreviewControlFocus.handle(.return, modifiers: [], enabled: true, focused: true,
                                                     repeating: repeating) { links.activate(1) })
        }
        XCTAssertTrue(model.muted)
        XCTAssertNil(model.player)
        XCTAssertEqual(requests, [address])
        for key in [KeyEquivalent("c"), "a", "f", .leftArrow, .rightArrow, .tab] {
            for modifiers in [EventModifiers(), .command, .shift] {
                XCTAssertFalse(PreviewControlFocus.handle(key, modifiers: modifiers, enabled: true,
                                                          focused: true, repeating: false) {
                    XCTFail("Text and navigation keys must pass through")
                })
            }
        }
    }

    func testTabbedPreviewOwnsActivationInSidePaneAndBothPeeks() {
        let surfaces: [(PanelDisplayMode, Bool)] = [(.full, false), (.full, true), (.strip, true)]
        for (mode, peek) in surfaces {
            func command(_ key: UInt16, _ flags: NSEvent.ModifierFlags = [], locked: Bool = false) -> PanelKeyCommand? {
                PanelKeyCommand.resolve(key: key, characters: nil, flags: flags, mode: mode,
                                        editing: false, locked: locked, peekEnabled: peek,
                                        previewControlFocused: true)
            }
            XCTAssertNil(command(36))
            XCTAssertNil(command(76, .numericPad))
            XCTAssertNil(command(49))
            XCTAssertEqual(command(36, .option), .paste(index: nil, plain: true))
            XCTAssertEqual(command(36, [.command, .option]), .repeatTransform)
            XCTAssertEqual(command(53), .close)
            XCTAssertEqual(command(mode == .strip ? 124 : 125), .navigate(1))
            XCTAssertEqual(command(36, locked: true), .unlock)
            XCTAssertNil(command(49, locked: true))
        }
    }

    func testPreviewOnlyActivatesOnceForUnmodifiedEnabledKeyboardFocus() {
        var actions = 0
        func activate(_ key: KeyEquivalent, modifiers: EventModifiers = [], enabled: Bool = true,
                      focused: Bool = true, repeating: Bool = false) -> Bool {
            PreviewControlFocus.handle(key, modifiers: modifiers, enabled: enabled, focused: focused,
                                       repeating: repeating) { actions += 1 }
        }
        for key in [KeyEquivalent.return, .space, KeyEquivalent("\u{3}")] {
            let before = actions
            XCTAssertTrue(activate(key))
            XCTAssertTrue(activate(key, repeating: true))
            XCTAssertFalse(activate(key, focused: false))
            XCTAssertFalse(activate(key, enabled: false))
            for modifier in [EventModifiers.option, .command, .control, .shift] {
                XCTAssertFalse(activate(key, modifiers: modifier))
            }
            XCTAssertEqual(actions, before + 1)
        }
        XCTAssertFalse(activate(.rightArrow))
        XCTAssertFalse(activate(.escape))
        XCTAssertEqual(actions, 3)
    }
}
#endif
