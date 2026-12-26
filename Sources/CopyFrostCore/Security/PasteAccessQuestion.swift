// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(ApplicationServices)
/// macOS asks about key presses only when someone chose "Paste into active app": right after it is
/// turned on, and after Finish in a first setup. Using an item, launching and resetting never ask.
public struct PasteAccessQuestion {
    private let isGranted: () -> Bool
    private let request: () -> Void

    public init(isGranted: @escaping () -> Bool = { AccessibilityPermission.isGranted },
                request: @escaping () -> Void = { AccessibilityPermission.request() }) {
        self.isGranted = isGranted
        self.request = request
    }

    /// Whether saving this change makes macOS ask when the permission is missing.
    public static func asks(from old: AppSettings, to new: AppSettings) -> Bool {
        // Settings saved by an earlier version can have paste on before anything asked on this Mac.
        let finishedFirstSetup = old.setupState == .pending && new.setupState == .finished
        return new.autoPasteEnabled && (!old.autoPasteEnabled || finishedFirstSetup)
    }

    public func settingsChanged(from old: AppSettings, to new: AppSettings) {
        if Self.asks(from: old, to: new), !isGranted() { request() }
    }
}
#endif
