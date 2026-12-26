// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import CopyFrostCore
import CopyFrostUI

extension AppDelegate {
    func showHelp(_ page: HelpPage) {
        if page.url == nil { activateForSupport() }
        supportWindows.show(page)
    }

    private func activateForSupport() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func makeSupportWindows() -> SupportWindows {
        let windows = SupportWindows { [weak self] in
            self?.restoreAccessoryUnlessOtherPolicyWindowVisible(closing: $0)
        }
        return windows
    }

}
#endif
