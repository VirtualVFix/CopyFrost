// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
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
    private func record(_ shortcut: KeyboardShortcuts.Shortcut?, for name: KeyboardShortcuts.Name = .panicLock,
                        in recorder: GlobalShortcutCheck) -> String? {
        KeyboardShortcuts.setShortcut(shortcut, for: name)
        return recorder.recorded(shortcut)
    }

    func testKeysOfTheOtherGlobalShortcutAreRefusedAndTheOldShortcutStays() {
        let names = KeyboardShortcuts.Name.self
        for (name, other, title) in [(names.panicLock, names.showHistory, "Open history"),
                                     (names.showHistory, names.panicLock, "Lock now")] {
            let recorder = GlobalShortcutCheck(name: name, history: ShortcutPreferences())
            XCTAssertEqual(record(other.defaultShortcut, for: name, in: recorder), "Already used by “\(title)”.")
            for each in Self.names { check(each, each.defaultShortcut) }
        }
    }

    /// An older version let a global shortcut take the keys of History or of the other one.
    func testChangingOneGlobalShortcutLeavesTheOtherRegistered() {
        let shared = KeyboardShortcuts.Shortcut(.one, modifiers: .command)
        let free = KeyboardShortcuts.Shortcut(.k, modifiers: [.control, .option, .command])
        KeyboardShortcuts.setShortcut(shared, for: .showHistory)
        XCTAssertNotNil(record(shared, in: GlobalShortcutCheck(name: .panicLock, history: ShortcutPreferences())))
        check(.panicLock, KeyboardShortcuts.Name.panicLock.defaultShortcut)
        check(.showHistory, shared)

        for (changed, other) in [(KeyboardShortcuts.Name.panicLock, KeyboardShortcuts.Name.showHistory),
                                 (.showHistory, .panicLock)] {
            for name in Self.names { KeyboardShortcuts.setShortcut(shared, for: name) }
            let recorder = GlobalShortcutCheck(name: changed, history: ShortcutPreferences())
            XCTAssertNil(record(free, for: changed, in: recorder))
            check(changed, free)
            check(other, shared)

            KeyboardShortcuts.setShortcut(shared, for: changed)
            let clearing = GlobalShortcutCheck(name: changed, history: ShortcutPreferences())
            XCTAssertNil(record(nil, for: changed, in: clearing))
            check(changed, nil)
            check(other, shared)
        }
    }

    /// macOS keeps registered keys from the recorder. Both must work again however the recording ends.
    func testBothShortcutsAreFreeOnlyWhileTheRecorderRecords() async {
        _ = GlobalHotkey.recordingObserver
        for removed in [false, true] {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 60), styleMask: .titled,
                                  backing: .buffered, defer: true)
            let recorder = KeyboardShortcuts.RecorderCocoa(for: .showHistory)
            window.contentView?.addSubview(recorder)
            let free = { Self.names.allSatisfy { !KeyboardShortcuts.isEnabled(for: $0) } }
            guard await reachedTestGate({ window.makeFirstResponder(recorder) && free() }) else { return }
            if removed { recorder.removeFromSuperview() } else { window.makeFirstResponder(nil) }
            for name in Self.names { check(name, name.defaultShortcut) }
        }
    }

    func testAConflictInHistoryNamesTheOtherCommand() {
        for automatic in [true, false] {
            let wording = DeliveryWording(autoPasteEnabled: automatic)
            func issue(_ command: LocalCommand, _ shortcut: LocalShortcut) -> String? {
                var preferences = ShortcutPreferences()
                preferences.bindings[command] = shortcut
                return wording.shortcutIssue(preferences, for: command)
            }
            let verb = automatic ? "Paste" : "Copy"
            XCTAssertEqual(issue(.pin, LocalCommand.find.standard), "Already used by “Search history”.")
            XCTAssertEqual(issue(.pin, LocalCommand.plain.standard), "Already used by “\(verb) as text”.")
            XCTAssertEqual(issue(.pin, LocalShortcut(key: "3", modifiers: .command)), "Already used by “\(verb) items 1–9”.")
            XCTAssertEqual(issue(.numbered, LocalCommand.numberedPlain.standard),
                           "Already used by “\(verb) items 1–9 as text”.")
            XCTAssertEqual(issue(.pin, LocalShortcut(key: "v", modifiers: [.option, .command])),
                           "Already used by “Open history”.")
            KeyboardShortcuts.setShortcut(.init(.keypad5, modifiers: .control), for: .panicLock)
            XCTAssertEqual(issue(.pin, LocalShortcut(key: "5", modifiers: .control)), "Already used by “Lock now”.")
            XCTAssertEqual(issue(.pin, LocalShortcut(key: "l", modifiers: [.control, .option, .command])),
                           "This shortcut is reserved for an app or editing command.")
            XCTAssertNil(issue(.pin, LocalCommand.pin.standard))
        }
    }

    func testKeysOfHistoryAreRefusedAndTheOldShortcutStays() {
        var history = ShortcutPreferences()
        history.bindings[.pin] = LocalShortcut(key: "k", modifiers: [.control, .command])
        let recorder = GlobalShortcutCheck(name: .panicLock, history: history)
        let used: [KeyboardShortcuts.Shortcut] = [
            .init(.one, modifiers: .command), .init(.nine, modifiers: [.command, .option]),
            .init(.return, modifiers: .option), .init(.period, modifiers: .command),
            .init(.k, modifiers: [.control, .command]), .init(.upArrow, modifiers: .option),
            .init(.z, modifiers: .control), .init(.z, modifiers: [.control, .shift]),
            .init(.keypadEnter, modifiers: .option), .init(.keypad1, modifiers: .command),
            .init(.keypad9, modifiers: [.command, .option]), .init(.keypadDecimal, modifiers: .command),
            .init(.deleteForward, modifiers: [])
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
