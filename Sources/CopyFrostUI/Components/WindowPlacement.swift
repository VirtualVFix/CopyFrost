// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit

@MainActor
public enum WindowPlacement {
    /// Centers a window that is about to open, whole and inside the usable part of the screen.
    /// - Parameter fittingContent: for a hosting controller that sizes the window itself. It does so only after its
    ///   first layout, so a window centered before that has no width yet and grows off the right edge of the screen.
    public static func center(_ window: NSWindow, fittingContent: Bool = false) {
        if fittingContent, let content = window.contentViewController?.view {
            content.layoutSubtreeIfNeeded()
            let size = content.fittingSize
            if size.width > 0 && size.height > 0 { window.setContentSize(size) }
        }
        window.center()
        guard let visible = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
        window.setFrameOrigin(PanelWindow.placed(window.frame, top: nil, visible: visible).origin)
    }
}
#endif
