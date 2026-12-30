// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI

/// One home for the Settings window's layout dimensions. The SwiftUI `.frame` (SettingsView) and the
/// AppKit host window (`AppDelegate.openSettings`) must agree on the same numbers, so they live here
/// once and can't drift. Numbers only, no SwiftUI views, so both the view and the window-sizing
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

    /// The sidebar's width, with room for the longest word of a section. A translation can have one that is longer
    /// than the design allows, and a line can't break inside it.
    @MainActor static func sidebar(compact: Bool) -> CGFloat {
        let width = compact ? sidebarWidth : regularSidebarWidth
        return width + max(0, longestWord - (width - rowChrome))
    }

    static let sidebarFontSize: CGFloat = 13.5
    /// Everything in a sidebar row but its title: margins 10 and 10, padding 8 and 8, the icon 22 and its gap 9.
    private static let rowChrome: CGFloat = 67

    @MainActor private static let longestWord: CGFloat = {
        let font = NSFont.systemFont(ofSize: sidebarFontSize, weight: .medium)
        var widest: CGFloat = 0
        for title in SettingsSection.allCases.map(\.title) {
            title.enumerateSubstrings(in: title.startIndex..., options: .byWords) { word, _, _, _ in
                widest = max(widest, ceil(((word ?? "") as NSString).size(withAttributes: [.font: font]).width))
            }
        }
        return widest
    }()
}
#endif
