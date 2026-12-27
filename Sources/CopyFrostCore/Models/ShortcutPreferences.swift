// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Local menu and panel commands. System-wide hotkeys stay registered by KeyboardShortcuts.
public enum LocalCommand: String, Codable, Hashable, CaseIterable, Identifiable, Sendable {
    public var id: String { rawValue }
    case paste, plain, repeatTransform, find, pin, actions, reveal, peek, remove, numbered, numberedPlain

    public var usesNumbers: Bool { self == .numbered || self == .numberedPlain }

    public var standard: LocalShortcut {
        switch self {
        case .paste: .init(key: "return", modifiers: [])
        case .plain: .init(key: "return", modifiers: .option)
        case .repeatTransform: .init(key: "return", modifiers: [.command, .option])
        case .find: .init(key: "f", modifiers: .command)
        case .pin: .init(key: "p", modifiers: .command)
        case .actions: .init(key: ".", modifiers: .command)
        case .reveal: .init(key: "r", modifiers: .command)
        case .peek: .init(key: "space", modifiers: [])
        case .remove: .init(key: "delete", modifiers: [])
        case .numbered: .init(key: "1–9", modifiers: .command)
        case .numberedPlain: .init(key: "1–9", modifiers: [.command, .option])
        }
    }
}

public struct ShortcutModifiers: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }
    public static let control = Self(rawValue: 1)
    public static let option = Self(rawValue: 2)
    public static let shift = Self(rawValue: 4)
    public static let command = Self(rawValue: 8)
    public static let all: Self = [.control, .option, .shift, .command]

    public var label: String {
        (contains(.control) ? "⌃" : "") + (contains(.option) ? "⌥" : "")
            + (contains(.shift) ? "⇧" : "") + (contains(.command) ? "⌘" : "")
    }
}

public struct LocalShortcut: Codable, Hashable, Sendable {
    public var key: String
    public var modifiers: ShortcutModifiers

    public init(key: String, modifiers: ShortcutModifiers) {
        self.key = key.lowercased()
        self.modifiers = modifiers
    }

    public var label: String {
        let special = ["return": "↩", "delete": "⌫", "space": String(localized: "Space")]
        return modifiers.label + (special[key] ?? key.uppercased())
    }

    public static let choices = ["return", "space", "delete", "."] + Array("abcdefghijklmnopqrstuvwxyz1234567890").map(String.init)
}

public enum ShortcutIssue: Equatable, Sendable {
    case unsupportedKey, needsModifier, reserved, usedBy(LocalCommand)
}

public struct ShortcutPreferences: Hashable, Codable, Sendable {
    public var bindings: [LocalCommand: LocalShortcut] = [:]
    public init() {}

    public subscript(_ command: LocalCommand) -> LocalShortcut { bindings[command] ?? command.standard }

    public func matches(_ command: LocalCommand, key: String, modifiers: ShortcutModifiers) -> Bool {
        let shortcut = self[command]
        guard modifiers == shortcut.modifiers else { return false }
        if command.usesNumbers { return key.count == 1 && "123456789".contains(key) }
        return shortcut.key == key.lowercased()
    }

    public func issue(for command: LocalCommand) -> ShortcutIssue? {
        let binding = self[command]
        let modifiers = binding.modifiers
        guard modifiers.isSubset(of: .all),
              command.usesNumbers ? binding.key == "1–9" : LocalShortcut.choices.contains(binding.key)
        else { return .unsupportedKey }
        if modifiers.intersection([.command, .control, .option]).isEmpty,
           !["return", "delete", "space"].contains(binding.key) {
            return .needsModifier
        }
        let keys = command.usesNumbers ? (1...9).map(String.init) : [binding.key]
        for key in keys {
            if modifiers == .command && ["a", "c", "v", "x", "z", "s", "w", "q", "h", "m"].contains(key)
                || modifiers == [.shift, .command] && ["z", "s"].contains(key)
                || modifiers == [.control, .option, .command] && key == "l"
                || modifiers == [.option, .command] && key == "v" {
                return .reserved
            }
            if let other = LocalCommand.allCases.first(where: {
                $0 != command && matches($0, key: key, modifiers: modifiers)
            }) { return .usedBy(other) }
        }
        return nil
    }

    /// Shift-Command-S used to be available for rebinding. Preserve the rest
    /// of an existing profile, even if another command now uses this one's default.
    var reservingSaveToFile: Self {
        guard let command = LocalCommand.allCases.first(where: {
            self[$0] == LocalShortcut(key: "s", modifiers: [.command, .shift])
        }) else { return self }
        var migrated = self
        migrated.bindings.removeValue(forKey: command)
        if migrated.issue(for: command) == nil { return migrated }
        for raw in UInt8(1)...ShortcutModifiers.all.rawValue {
            let modifiers = ShortcutModifiers(rawValue: raw)
            migrated.bindings[command] = LocalShortcut(key: command.standard.key, modifiers: modifiers)
            if migrated.issue(for: command) == nil { return migrated }
        }
        // Leave malformed profiles to normal settings validation.
        return migrated
    }

    public var isValid: Bool { LocalCommand.allCases.allSatisfy { issue(for: $0) == nil } }
}
