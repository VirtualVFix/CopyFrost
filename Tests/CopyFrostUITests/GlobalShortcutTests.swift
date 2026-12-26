// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import CopyFrostCore
import KeyboardShortcuts
import XCTest
@testable import CopyFrostUI

/// Uses the names and the storage of the package itself, because its registration is what these rules work around.
@MainActor
final class GlobalShortcutTests: XCTestCase {
    private static let names: [KeyboardShortcuts.Name] = [.showHistory, .panicLock]
    private static var stored: [String: String] = [:]

    private static func key(_ name: KeyboardShortcuts.Name) -> String { "KeyboardShortcuts_" + name.rawValue }

    override func setUp() async throws {
        for name in Self.names { Self.stored[Self.key(name)] = UserDefaults.standard.string(forKey: Self.key(name)) }
        GlobalHotkey.restoreDefaults()
    }

    override func tearDown() async throws {
        KeyboardShortcuts.disable(Self.names)
        for name in Self.names {
            UserDefaults.standard.set(Self.stored[Self.key(name)], forKey: Self.key(name))
        }
    }

    private func check(_ name: KeyboardShortcuts.Name, _ shortcut: KeyboardShortcuts.Shortcut?,
                       line: UInt = #line) {
        XCTAssertEqual(KeyboardShortcuts.getShortcut(for: name), shortcut, name.rawValue, line: line)
        XCTAssertEqual(KeyboardShortcuts.isEnabled(for: name), shortcut != nil, "\(name.rawValue) is registered", line: line)
    }

    func testRestoringDefaultsRegistersBothShortcutsWhenOneHadTheKeysOfTheOther() {
        for (taken, other) in [(KeyboardShortcuts.Name.showHistory, KeyboardShortcuts.Name.panicLock),
                               (.panicLock, .showHistory)] {
            KeyboardShortcuts.setShortcut(.init(.k, modifiers: [.control, .option, .command]), for: taken)
            KeyboardShortcuts.setShortcut(taken.defaultShortcut, for: other)
            GlobalHotkey.restoreDefaults()
            for name in Self.names { check(name, name.defaultShortcut) }
        }
    }

    /// The package saves the shortcut and only then reports it.
    private func record(_ shortcut: KeyboardShortcuts.Shortcut?, in recorder: GlobalShortcutCheck) -> String? {
        KeyboardShortcuts.setShortcut(shortcut, for: .panicLock)
        return recorder.recorded(shortcut)
    }

    func testKeysOfHistoryAreRefusedAndTheOldShortcutStays() {
        var history = ShortcutPreferences()
        history.bindings[.pin] = LocalShortcut(key: "k", modifiers: [.control, .command])
        let recorder = GlobalShortcutCheck(name: .panicLock, history: history)
        let used: [KeyboardShortcuts.Shortcut] = [
            .init(.one, modifiers: .command), .init(.nine, modifiers: [.command, .option]),
            .init(.return, modifiers: .option), .init(.period, modifiers: .command),
            .init(.k, modifiers: [.control, .command]), .init(.upArrow, modifiers: .option),
            .init(.z, modifiers: .control)
        ]
        for shortcut in used {
            XCTAssertEqual(record(shortcut, in: recorder), "A History shortcut already uses these keys.", "\(shortcut)")
            check(.panicLock, KeyboardShortcuts.Name.panicLock.defaultShortcut)
        }

        // The keys Pin gave up are free, and they are what a later refusal goes back to.
        let free = KeyboardShortcuts.Shortcut(.p, modifiers: .command)
        XCTAssertNil(record(free, in: recorder))
        check(.panicLock, free)
        XCTAssertNotNil(record(used[0], in: recorder))
        check(.panicLock, free)
        XCTAssertNil(record(nil, in: recorder))
        XCTAssertNotNil(record(used[0], in: recorder))
        check(.panicLock, nil)
        check(.showHistory, KeyboardShortcuts.Name.showHistory.defaultShortcut)
    }
}
#endif
