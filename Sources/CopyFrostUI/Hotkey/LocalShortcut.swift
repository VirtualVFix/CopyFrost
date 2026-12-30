// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import CopyFrostCore
import KeyboardShortcuts

public extension ShortcutModifiers {
    init(_ flags: NSEvent.ModifierFlags) {
        self.init()
        if flags.contains(.control) { insert(.control) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.shift) { insert(.shift) }
        if flags.contains(.command) { insert(.command) }
    }

    var eventFlags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if contains(.control) { flags.insert(.control) }
        if contains(.option) { flags.insert(.option) }
        if contains(.shift) { flags.insert(.shift) }
        if contains(.command) { flags.insert(.command) }
        return flags
    }
}

public extension LocalShortcut {
    static func eventKey(code: UInt16, characters: String?) -> String? {
        switch code {
        case 36, 76: "return"
        case 51, 117: "delete"
        case 49: "space"
        default: characters?.lowercased()
        }
    }

    var menuKey: String {
        switch key {
        case "return": "\r"
        case "space": " "
        case "delete": "\u{8}"
        default: key
        }
    }
}

public extension ShortcutPreferences {
    func command(key: UInt16, characters: String?, flags: NSEvent.ModifierFlags) -> LocalCommand? {
        guard let value = LocalShortcut.eventKey(code: key, characters: characters) else { return nil }
        let modifiers = ShortcutModifiers(flags)
        return LocalCommand.allCases.first { matches($0, key: value, modifiers: modifiers) }
    }
}

public struct DeliveryWording {
    private let autoPasteEnabled: Bool

    public init(autoPasteEnabled: Bool) {
        self.autoPasteEnabled = autoPasteEnabled
    }

    public var protectedConversionReason: String {
        autoPasteEnabled
            ? String(localized: "paste a protected conversion")
            : String(localized: "copy a protected conversion")
    }

    func shortcutTitle(_ command: LocalCommand) -> String {
        switch command {
        case .paste:
            autoPasteEnabled ? String(localized: "Paste selected item") : String(localized: "Copy selected item")
        case .plain:
            autoPasteEnabled ? String(localized: "Paste as text") : String(localized: "Copy as text")
        case .repeatTransform: String(localized: "Repeat last transform")
        case .find: String(localized: "Search history")
        case .pin: String(localized: "Pin or unpin")
        case .actions: String(localized: "Row actions")
        case .reveal: String(localized: "Reveal item")
        case .peek: String(localized: "Peek in list view")
        case .remove: String(localized: "Delete selected item")
        case .numbered:
            autoPasteEnabled ? String(localized: "Paste items 1–9") : String(localized: "Copy items 1–9")
        case .numberedPlain:
            autoPasteEnabled ? String(localized: "Paste items 1–9 as text") : String(localized: "Copy items 1–9 as text")
        }
    }

    /// Why the command can't have its keys.
    @MainActor
    func shortcutIssue(_ preferences: ShortcutPreferences, for command: LocalCommand) -> String? {
        let global = GlobalHotkey.name(using: preferences[command]).map { Self.inUse(GlobalHotkey.title($0)) }
        return switch preferences.issue(for: command) {
        case .unsupportedKey: String(localized: "Choose a supported key.")
        case .needsModifier: String(localized: "Include Command, Control or Option.")
        case .reserved: global ?? String(localized: "This shortcut is reserved for an app or editing command.")
        case .usedBy(let other): Self.inUse(shortcutTitle(other))
        case nil: global
        }
    }

    static func inUse(_ title: String) -> String { String(localized: "Already used by “\(title)”.") }
}

public extension GlobalHotkey {
    static func restoreDefaults() {
        KeyboardShortcuts.reset(names)
        registerAll()
    }
}

extension GlobalHotkey {
    static let names: [KeyboardShortcuts.Name] = [.showHistory, .panicLock]

    static func title(_ name: KeyboardShortcuts.Name) -> String {
        name == .panicLock ? String(localized: "Lock now") : String(localized: "Open history")
    }

    /// The package unregisters the keys a name gives up, also when the other name uses them.
    static func registerAll() { KeyboardShortcuts.enable(names) }

    /// While the package's recorder records, macOS still takes the registered keys and the recorder never sees them,
    /// so it couldn't say who uses them. The observer outlives the sheet: both shortcuts must work again after it.
    static let recordingObserver = NotificationCenter.default.addObserver(
        forName: .init("KeyboardShortcuts_recorderActiveStatusDidChange"), object: nil, queue: nil
    ) { note in
        let recording = note.userInfo?["isActive"] as? Bool == true
        MainActor.assumeIsolated { recording ? KeyboardShortcuts.disable(names) : registerAll() }
    }

    static func name(using shortcut: LocalShortcut) -> KeyboardShortcuts.Name? {
        let forms = globalForms(of: shortcut)
        return names.first { name in KeyboardShortcuts.getShortcut(for: name).map(forms.contains) == true }
    }

    /// The package already refuses the keys of the app's menus.
    static func overlapsHistory(_ shortcut: KeyboardShortcuts.Shortcut, _ preferences: ShortcutPreferences) -> Bool {
        let arrows: [KeyboardShortcuts.Key] = [.leftArrow, .rightArrow, .upArrow, .downArrow]
        let fixed = arrows.map { KeyboardShortcuts.Shortcut($0, modifiers: .option) }
            + [.init(.z, modifiers: .control), .init(.z, modifiers: [.control, .shift])]
        return fixed.contains(shortcut)
            || LocalCommand.allCases.contains { globalForms(of: preferences[$0]).contains(shortcut) }
    }

    /// Every key that types the shortcut in History, which doesn't tell the keypad from the main keys.
    private static func globalForms(of shortcut: LocalShortcut) -> [KeyboardShortcuts.Shortcut] {
        let letters: [KeyboardShortcuts.Key] = [
            .a, .b, .c, .d, .e, .f, .g, .h, .i, .j, .k, .l, .m,
            .n, .o, .p, .q, .r, .s, .t, .u, .v, .w, .x, .y, .z
        ]
        let digits: [[KeyboardShortcuts.Key]] = [
            [.zero, .keypad0], [.one, .keypad1], [.two, .keypad2], [.three, .keypad3], [.four, .keypad4],
            [.five, .keypad5], [.six, .keypad6], [.seven, .keypad7], [.eight, .keypad8], [.nine, .keypad9]
        ]
        let other: [String: [KeyboardShortcuts.Key]] = [
            "return": [.return, .keypadEnter], "delete": [.delete, .deleteForward],
            "space": [.space], ".": [.period, .keypadDecimal]
        ]
        let keys: [KeyboardShortcuts.Key]
        if shortcut.key == "1–9" { keys = digits.dropFirst().flatMap { $0 } }
        else if let i = Array("abcdefghijklmnopqrstuvwxyz").map(String.init).firstIndex(of: shortcut.key) {
            keys = [letters[i]]
        } else if let digit = Int(shortcut.key), digits.indices.contains(digit) {
            keys = digits[digit]
        } else {
            keys = other[shortcut.key] ?? []
        }
        return keys.map { KeyboardShortcuts.Shortcut($0, modifiers: shortcut.modifiers.eventFlags) }
    }
}
#endif
