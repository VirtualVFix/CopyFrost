// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(ApplicationServices)
import ApplicationServices

/// The permission to send key presses, which macOS lists under Accessibility. CopyFrost never asks
/// for the wider one that also reads and controls other apps.
public enum AccessibilityPermission {
    #if COPYFROST_AUTO_PASTE
    public static var isGranted: Bool { CGPreflightPostEventAccess() }

    @discardableResult
    public static func request() -> Bool { CGRequestPostEventAccess() }
    #else
    public static var isGranted: Bool { false }

    @discardableResult
    public static func request() -> Bool { false }
    #endif
}
#endif
