// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

public extension AppSettings {
    /// Apply to the watcher's snapshot only. The combined folder switch also changes video consent.
    func shouldWatchFolders(canCapture: Bool, historyFull: Bool, suspended: Bool) -> Bool {
        canCapture && !historyFull && !suspended && captureMediaEnabled && screenshotAutoCaptureEnabled
    }
}

#if canImport(AppKit)
public extension CaptureCoordinator {
    nonisolated var isCaptureSuspended: Bool { activeEpoch == nil }
}
#endif
