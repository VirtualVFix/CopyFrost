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
        case .repeatTransform: "Repeat last transform"
        case .find: "Search history"
        case .pin: "Pin or unpin"
        case .actions: "Row actions"
        case .reveal: "Reveal item"
        case .peek: "Peek in list view"
        case .remove: "Delete selected item"
        case .numbered:
            autoPasteEnabled ? String(localized: "Paste items 1–9") : String(localized: "Copy items 1–9")
        case .numberedPlain:
            autoPasteEnabled ? String(localized: "Paste items 1–9 as text") : String(localized: "Copy items 1–9 as text")
        }
    }
}

public extension GlobalHotkey {
    static func restoreDefaults() {
        KeyboardShortcuts.reset(.showHistory, .panicLock)
        // The package unregisters the keys a name gives up, also when the other name has just taken them.
        KeyboardShortcuts.enable(.showHistory, .panicLock)
    }

    static func overlapsGlobal(_ shortcut: LocalShortcut) -> Bool {
        let global = [KeyboardShortcuts.Name.showHistory, .panicLock].compactMap { KeyboardShortcuts.getShortcut(for: $0) }
        return globalForms(of: shortcut).contains(where: global.contains)
    }

    /// The package already refuses the keys of the app's menus.
    internal static func overlapsHistory(_ shortcut: KeyboardShortcuts.Shortcut, _ preferences: ShortcutPreferences) -> Bool {
        let arrows: [KeyboardShortcuts.Key] = [.leftArrow, .rightArrow, .upArrow, .downArrow]
        let fixed = arrows.map { KeyboardShortcuts.Shortcut($0, modifiers: .option) } + [.init(.z, modifiers: .control)]
        return fixed.contains(shortcut)
            || LocalCommand.allCases.contains { globalForms(of: preferences[$0]).contains(shortcut) }
    }

    private static func globalForms(of shortcut: LocalShortcut) -> [KeyboardShortcuts.Shortcut] {
        let letters: [KeyboardShortcuts.Key] = [
            .a, .b, .c, .d, .e, .f, .g, .h, .i, .j, .k, .l, .m,
            .n, .o, .p, .q, .r, .s, .t, .u, .v, .w, .x, .y, .z
        ]
        let numbers: [KeyboardShortcuts.Key] = [.one, .two, .three, .four, .five, .six, .seven, .eight, .nine]
        let options: [KeyboardShortcuts.Key]
        if shortcut.key == "1–9" { options = numbers }
        else if let i = Array("abcdefghijklmnopqrstuvwxyz").map(String.init).firstIndex(of: shortcut.key) {
            options = [letters[i]]
        } else if let digit = Int(shortcut.key), (1...9).contains(digit) {
            options = [numbers[digit - 1]]
        } else {
            let other: [String: KeyboardShortcuts.Key] = [
                "return": .return, "space": .space, "delete": .delete, ".": .period, "0": .zero
            ]
            options = other[shortcut.key].map { [$0] } ?? []
        }
        return options.map { KeyboardShortcuts.Shortcut($0, modifiers: shortcut.modifiers.eventFlags) }
    }
}
#endif
