// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
#if canImport(AppKit)
import AppKit
#endif
@testable import CopyFrostCore
@testable import CopyFrostUI

/// The ⌥⌘V / menu matrix. The point these lock: EVERY invocation re-targets the paste
/// (rememberPasteTarget first) and EVERY visible invocation re-raises the window. The
/// paste-target regression (paste landing in the wrong app) came from remembering only on
/// the first open; the raise regression (a visible strip not coming to front) came from the
/// strip branch only resizing.
final class PanelShowPolicyTests: XCTestCase {
    func testClosedOpensFromClosed() {
        XCTAssertEqual(
            PanelShowPolicy.steps(isVisible: false, mode: .full),
            [.rememberPasteTarget, .openFromClosed]
        )
        // Mode is irrelevant when closed: openPanel re-derives it from settings.
        XCTAssertEqual(
            PanelShowPolicy.steps(isVisible: false, mode: .strip),
            [.rememberPasteTarget, .openFromClosed]
        )
    }

    func testVisibleStripExpandsAndRaises() {
        XCTAssertEqual(
            PanelShowPolicy.steps(isVisible: true, mode: .strip),
            [.rememberPasteTarget, .expandToFull, .raise]
        )
    }

    func testVisibleFullReRaises() {
        XCTAssertEqual(
            PanelShowPolicy.steps(isVisible: true, mode: .full),
            [.rememberPasteTarget, .raise]
        )
    }

    func testEveryBranchRemembersPasteTargetFirst() {
        for visible in [true, false] {
            for mode in [PanelDisplayMode.strip, .full] {
                XCTAssertEqual(
                    PanelShowPolicy.steps(isVisible: visible, mode: mode).first,
                    .rememberPasteTarget,
                    "paste target must be snapshotted before the window takes key on every show"
                )
            }
        }
    }

    #if canImport(AppKit)
    private func command(_ key: UInt16, _ characters: String? = nil, _ flags: NSEvent.ModifierFlags = [],
                         mode: PanelDisplayMode = .full, editing: Bool = false, locked: Bool = false) -> PanelKeyCommand? {
        PanelKeyCommand.resolve(key: key, characters: characters, flags: flags,
                                mode: mode, editing: editing, locked: locked)
    }

    func testSearchKeepsDigitsSpaceDeleteAndModifiedArrows() {
        for digit in 1...9 {
            XCTAssertNil(command(18, String(digit), editing: true))
            XCTAssertNil(command(18, String(digit)))
            XCTAssertEqual(command(18, String(digit), mode: .strip), .paste(index: digit - 1, plain: false))
        }
        for key in [UInt16(49), 51, 117, 123, 124] {
            XCTAssertNil(command(key, editing: true))
        }
        XCTAssertNil(command(125, nil, .shift, editing: true))
        XCTAssertNil(command(36, nil, .command))
        XCTAssertNil(command(18, "1", [.command, .control]))
        XCTAssertNil(command(35, "p", [.command, .shift]))
    }

    func testPanelKeysRequireExactModifiersAndRespectLock() {
        XCTAssertEqual(command(35, "p", .command), .pin)
        XCTAssertEqual(command(3, "f", .command), .search)
        XCTAssertEqual(command(51), .delete)
        XCTAssertEqual(command(49), .peek)
        XCTAssertEqual(command(36, editing: true), .paste(index: nil, plain: false))
        XCTAssertEqual(command(36, nil, .option), .paste(index: nil, plain: true))
        XCTAssertEqual(command(36, nil, [.command, .option]), .repeatTransform)
        XCTAssertEqual(command(18, "1", .command, editing: true), .paste(index: 0, plain: false))
        XCTAssertEqual(command(18, "9", [.command, .option]), .paste(index: 8, plain: true))
        XCTAssertEqual(command(53), .close)
        XCTAssertEqual(command(53, locked: true), .close)
        XCTAssertEqual(command(36, locked: true), .unlock)
        XCTAssertNil(command(36, nil, .option, locked: true))
        XCTAssertNil(command(35, "p", .command, locked: true))
        XCTAssertNil(command(51, locked: true))
    }
    #endif

    // MARK: - Arrow navigation axis (↑/↓ full list, ←/→ quick strip)

    func testFullListNavigatesWithUpDown() {
        XCTAssertEqual(ArrowNavigation.selectionOffset(keyCode: 126, mode: .full), -1) // ↑
        XCTAssertEqual(ArrowNavigation.selectionOffset(keyCode: 125, mode: .full), 1)  // ↓
        // Left/right are not the full-list axis.
        XCTAssertNil(ArrowNavigation.selectionOffset(keyCode: 123, mode: .full))       // ←
        XCTAssertNil(ArrowNavigation.selectionOffset(keyCode: 124, mode: .full))       // →
    }

    func testStripNavigatesWithLeftRight() {
        XCTAssertEqual(ArrowNavigation.selectionOffset(keyCode: 123, mode: .strip), -1) // ←
        XCTAssertEqual(ArrowNavigation.selectionOffset(keyCode: 124, mode: .strip), 1)  // →
        // Up/down are not the strip axis.
        XCTAssertNil(ArrowNavigation.selectionOffset(keyCode: 126, mode: .strip))       // ↑
        XCTAssertNil(ArrowNavigation.selectionOffset(keyCode: 125, mode: .strip))       // ↓
    }

    func testNonArrowKeyHasNoOffset() {
        XCTAssertNil(ArrowNavigation.selectionOffset(keyCode: 36, mode: .full))  // ↩
        XCTAssertNil(ArrowNavigation.selectionOffset(keyCode: 36, mode: .strip))
    }
}
