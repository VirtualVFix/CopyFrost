// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Launch at login is on by default, but only for a new install and only once. The offer opens on
/// the very first launch and closes with setup. From then on macOS holds the real state.
/// An update, a reset, a removed item and unreadable settings never open it again.
public struct LoginItemOffer {
    public enum SetupEnding: Sendable {
        case finished, skipped

        /// Only Finish agrees to the login item. Skip decides nothing, so it adds nothing.
        var addsLoginItem: Bool { self == .finished }
    }

    static let key = "ai.copyfrost.loginItemOffer"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// While open, the switch is a choice for later and macOS must not be touched.
    public var isOpen: Bool { defaults.object(forKey: Self.key) as? Bool == true }

    /// Call once per launch, right after `HistorySession.resolveLaunch`. An install that lost its
    /// settings, or whose setup ended without the app, also lost the choice.
    public func resolve(newInstall: Bool, awaitingSetup: Bool, hasSavedSettings: Bool) {
        if newInstall {
            defaults.set(true, forKey: Self.key)
        } else if !awaitingSetup || !hasSavedSettings {
            defaults.removeObject(forKey: Self.key)
        }
    }

    /// What the switch shows.
    public func shows(choice: Bool, system: Bool) -> Bool { isOpen ? choice : system }

    /// Closes the offer. Returns the state macOS should get, or nil to leave the login item alone.
    /// It closes before anything is added, so a crash in between can't add the item twice.
    public func end(_ ending: SetupEnding, choice: Bool) -> Bool? {
        guard isOpen else { return nil }
        defaults.removeObject(forKey: Self.key)
        guard choice else { return false }
        return ending.addsLoginItem ? true : nil
    }
}
