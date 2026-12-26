// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import CopyFrostCore

/// Use one policy for every CopyFrost surface, including sheets and status popovers.
/// Manual masking is the only mode that does not request window exclusion.
public enum ScreenCaptureExclusion {
    public static var sharingType: NSWindow.SharingType {
        ScreenCapturePolicy.allowsCaptureOfProtectedWindows ? .readOnly : .none
    }

    @MainActor private static var requested = true

    @MainActor public static func configure(for mode: RecordingMode) {
        requested = mode.requestsExclusion
        for window in NSApp.windows where window.isVisible {
            apply(to: window)
        }
    }

    @MainActor public static func apply(to window: NSWindow) {
        window.sharingType = requested ? sharingType : .readOnly
    }
}
#endif
