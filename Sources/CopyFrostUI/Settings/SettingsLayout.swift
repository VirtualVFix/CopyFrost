// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI

/// One home for the Settings window's layout dimensions. The SwiftUI `.frame` (SettingsView) and the
/// AppKit host window (`AppDelegate.openSettings`) must agree on the same numbers, so they live here
/// once and can't drift. Pure CGFloat values, no SwiftUI views, so both the view and the window-sizing
/// code read the same source. Value bounds for the numeric SETTINGS (item counts, ranges) live on
/// `AppSettings` instead, next to the decode clamps that enforce them.
public enum SettingsLayout {
    // The hosting window's resize bounds. SettingsView's `.frame` uses min/ideal/max; the AppKit
    // window opens at the ideal and clamps to [min, max] (AppDelegate.openSettings).
    public static let windowMinWidth: CGFloat = 680
    public static let windowIdealWidth: CGFloat = 908
    public static let windowMaxWidth: CGFloat = 1100
    public static let windowMinHeight: CGFloat = 460
    public static let windowIdealHeight: CGFloat = 616
    public static let windowMaxHeight: CGFloat = 800

    /// Preserve the compact detail width when the window is resized.
    public static let sidebarWidth: CGFloat = 172
    static let regularSidebarWidth: CGFloat = 178

    /// Leading label-column widths that align a section's rows. Two values because the columns hold
    /// different content: category names in the TTL list, shortcut names in the Keyboard tab.
    public static let ttlLabelColumnWidth: CGFloat = 140
    public static let shortcutLabelColumnWidth: CGFloat = 200
}
#endif
