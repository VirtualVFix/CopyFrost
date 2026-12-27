// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

/// What the app around the guide is doing. The texts follow it, and the guide can change none of it.
public struct SetupStatus: Equatable, Sendable {
    /// A new install saves nothing until setup is finished or skipped.
    public var awaitingSetup: Bool
    public var paused: Bool
    /// Accessibility is allowed, so CopyFrost can paste into the previous app.
    public var canPaste: Bool
    /// Finish with paste on makes macOS ask for Accessibility. A repeated setup that had it on does not.
    public var asksForPaste: Bool
    /// A new install whose login item is still only a choice. Finish adds it.
    public var offersLogin: Bool
    /// History is masked. Names of custom filters and transforms can be private too.
    public var namesHidden: Bool

    public init(awaitingSetup: Bool = false, paused: Bool = false, canPaste: Bool = true, asksForPaste: Bool = true,
                offersLogin: Bool = false, namesHidden: Bool = false) {
        self.awaitingSetup = awaitingSetup
        self.paused = paused
        self.canPaste = canPaste
        self.asksForPaste = asksForPaste
        self.offersLogin = offersLogin
        self.namesHidden = namesHidden
    }
}
