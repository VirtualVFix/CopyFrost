// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class StripKeyboardAndDeliveryTests: XCTestCase {
    private final class FocusableView: NSView {
        override var acceptsFirstResponder: Bool { true }
    }

    private func makeModel() throws -> HistoryPanelViewModel {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let model = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto))
        model.displayMode = .strip
        return model
    }

    func testStripOptionsTakeKeysUntilEscapeReturnsFocusToLayout() {
        var options = StripOptionsPresentation()
        let shortcuts: [(UInt16, String?, NSEvent.ModifierFlags, PanelKeyCommand)] = [
            (124, nil, [], .navigate(1)), (125, nil, [], .navigate(1)),
            (36, nil, [], .paste(index: nil, plain: false)), (49, " ", [], .peek),
            (18, "1", [], .paste(index: 0, plain: false)), (124, nil, .option, .reorder(1)),
            (53, nil, [], .close)
        ]
        for (key, characters, flags, expected) in shortcuts {
            XCTAssertEqual(options.route(key: key, modifiers: flags), .history)
            XCTAssertEqual(PanelKeyCommand.resolve(key: key, characters: characters, flags: flags,
                                                   mode: .strip, editing: false, locked: false), expected)
        }

        options.isPresented = true
        for (key, _, flags, _) in shortcuts where key != 53 {
            XCTAssertEqual(options.route(key: key, modifiers: flags), .popover)
        }
        XCTAssertEqual(options.route(key: 53, modifiers: .shift), .popover)
        XCTAssertEqual(options.route(key: 3, characters: "f", modifiers: .command), .blockMenuCommand)
        XCTAssertEqual(options.route(key: 1, characters: "S", modifiers: [.command, .shift]), .blockMenuCommand)
        var remapped = ShortcutPreferences()
        remapped.bindings[.find] = LocalShortcut(key: "k", modifiers: .command)
        XCTAssertEqual(options.route(key: 40, characters: "k", modifiers: .command, preferences: remapped),
                       .blockMenuCommand)
        XCTAssertEqual(options.route(key: 3, characters: "f", modifiers: .command, preferences: remapped), .popover)
        XCTAssertNil(options.focusRequest)
        XCTAssertEqual(options.route(key: 53, modifiers: []), .dismiss)
        options.cancel()
        XCTAssertFalse(options.isPresented)
        XCTAssertNotNil(options.focusRequest)
        XCTAssertEqual(options.route(key: 53, modifiers: []), .history)
        XCTAssertEqual(options.route(key: 3, characters: "f", modifiers: .command), .history)
    }

    func testStripOptionsFollowLiveFocusAcrossArrowsReturnAndDismissal() throws {
        let model = try makeModel()
        model.settings.quickStripRows = 1
        model.settings.quickStripShowsIcons = false
        var options = StripOptionsPresentation()
        var focused: StripOption?
        options.isPresented = true
        options.optionFocus = Binding(get: { focused }, set: { focused = $0 })
        func move(_ key: UInt16, to expected: StripOption) {
            guard case .focus(let target) = options.route(key: key, modifiers: []) else {
                return XCTFail("Arrow must reach the options even before a button takes focus")
            }
            options.optionFocus?.wrappedValue = target
            XCTAssertEqual(focused, expected)
        }
        XCTAssertEqual(options.route(key: 36, modifiers: []), .activate(nil))
        move(125, to: .rows(1))
        move(126, to: .settings)
        move(125, to: .rows(1))
        move(125, to: .rows(2))
        for key in [UInt16(36), 76] {
            XCTAssertEqual(options.route(key: key, modifiers: []), .activate(.rows(2)))
            XCTAssertEqual(options.route(key: key, modifiers: .command), .popover)
        }
        XCTAssertEqual(model.settings.quickStripRows, 1)
        guard case .activate(let target?) = options.route(key: 36, modifiers: []) else {
            return XCTFail("Return must activate the focused row limit")
        }
        target.apply(to: model)
        XCTAssertEqual(model.settings.quickStripRows, 2)
        XCTAssertFalse(model.settings.quickStripShowsIcons)
        // A native Tab change must supersede the last arrow destination.
        focused = .icons
        XCTAssertEqual(options.route(key: 36, modifiers: []), .activate(.icons))
        move(126, to: .rows(4))
        XCTAssertEqual(options.route(key: 125, modifiers: .shift), .popover)
        options.cancel()
        XCTAssertNil(options.optionFocus)
        XCTAssertEqual(options.route(key: 125, modifiers: []), .history)
        options.isPresented = true
        XCTAssertEqual(options.route(key: 36, modifiers: []), .popover)
    }

    func testArrowReleasesTabbedControlBeforeSelectionMovesAndSpacePeeks() throws {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let control = FocusableView()
        window.contentView = control
        let model = try makeModel()
        let rows = (0..<5).map { _ in
            HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                       capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                       byteSize: 4, preview: "Test", labels: [])
        }
        model.rows = rows
        model.select(rows[0].id)
        let steps: [(UInt16, Int)] = [(124, 1), (125, 4), (126, 1), (123, 0), (123, 0)]
        for (key, destination) in steps {
            XCTAssertTrue(window.makeFirstResponder(control))
            XCTAssertTrue(window.firstResponder === control)
            let original = model.selectedID
            var released = 0
            var focus: StripKeyboardFocus? = StripKeyboardFocus(id: UUID()) {
                XCTAssertEqual(model.selectedID, original)
                released += 1
            }
            func space() -> PanelKeyCommand? {
                PanelKeyCommand.resolve(key: 49, characters: " ", flags: [], mode: .strip,
                                        editing: false, locked: false, stripControlFocused: focus != nil)
            }
            XCTAssertNil(space(), "Tab must leave Space to the focused control")
            let arrow = PanelKeyCommand.resolve(key: key, characters: nil, flags: [], mode: .strip,
                                                editing: false, locked: false, stripColumns: 3,
                                                stripControlFocused: focus != nil)
            guard case .navigate(let step) = arrow else { return XCTFail("Expected strip navigation") }
            HistoryPanelView.navigate(by: step, in: model, window: window, stripFocus: &focus)
            XCTAssertEqual(released, 1)
            XCTAssertNil(focus)
            XCTAssertFalse(window.firstResponder === control)
            XCTAssertEqual(model.selectedID, rows[destination].id)
            XCTAssertEqual(space(), .peek)
        }
    }

    func testFullHistoryArrowReleasesTabbedPreviewBeforeSelectionMoves() throws {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let control = FocusableView()
        window.contentView = control
        let model = try makeModel()
        model.displayMode = .full
        let rows = (0..<2).map { _ in
            HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                       capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                       byteSize: 4, preview: "Test", labels: [])
        }
        model.rows = rows
        model.select(rows[0].id)
        XCTAssertTrue(window.makeFirstResponder(control))
        var released = 0
        var focus: StripKeyboardFocus? = StripKeyboardFocus(id: UUID()) {
            XCTAssertEqual(model.selectedID, rows[0].id)
            released += 1
        }
        HistoryPanelView.navigate(by: 1, in: model, window: window, stripFocus: &focus)
        XCTAssertEqual(model.selectedID, rows[1].id)
        XCTAssertEqual(released, 1)
        XCTAssertNil(focus)
        XCTAssertFalse(window.firstResponder === control)
    }

    func testPanelShortcutsWithoutPreviewFocusAndStripCardReturn() {
        for mode in [PanelDisplayMode.full, .strip] {
            for key in [UInt16(36), 76] {
                XCTAssertEqual(PanelKeyCommand.resolve(key: key, characters: nil, flags: [], mode: mode,
                                                       editing: false, locked: false),
                               .paste(index: nil, plain: false))
            }
            XCTAssertEqual(PanelKeyCommand.resolve(key: 49, characters: " ", flags: [], mode: mode,
                                                   editing: false, locked: false), .peek)
        }
        XCTAssertEqual(PanelKeyCommand.resolve(key: 36, characters: nil, flags: [], mode: .strip,
                                               editing: false, locked: false, stripControlFocused: true),
                       .paste(index: nil, plain: false))
    }

    #if COPYFROST_AUTO_PASTE
    func testClickOptionAccessibilityFollowsDeliveryEvenWhenUnchecked() throws {
        let model = try makeModel()
        let option = try XCTUnwrap(StripOption.choices.first { $0.identifier == "strip.pasteOnClick" })
        XCTAssertEqual(option, .pasteOnClick)
        for (automatic, expected) in [(true, "Paste on click"), (false, "Copy on click")] {
            model.settings.autoPasteEnabled = automatic
            model.settings.stripPasteOnClick = false
            for checked in [false, true] {
                XCTAssertEqual(option.title(pastes: model.pastes), expected)
                XCTAssertEqual(option.checked(in: model.settings), checked)
                XCTAssertEqual(model.tapAction(), checked ? .paste : .select)
                option.apply(to: model)
            }
            XCTAssertFalse(option.checked(in: model.settings))
            XCTAssertEqual(model.tapAction(), .select)
        }
    }
    #endif
}
#endif
