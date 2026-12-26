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

    #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
    func showSupport(_ form: SupportForm) {
        guard SupportForm.offered.contains(form) else { return }
        activateForSupport()
        supportWindows.show(form)
    }
    #endif

    private func activateForSupport() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func makeSupportWindows() -> SupportWindows {
        let windows = SupportWindows { [weak self] in
            self?.restoreAccessoryUnlessOtherPolicyWindowVisible(closing: $0)
        }
        #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
        windows.loadLog = { [weak self] in
            guard let self, !logsHidden, let log = await activityLog() else { return nil }
            return logsHidden ? nil : log
        }
        #endif
        return windows
    }

    #if COPYFROST_FEEDBACK || COPYFROST_BUG_REPORT || COPYFROST_FEATURE_REQUEST
    private var logsHidden: Bool { presentationBlocked || session.isLocked || recording.isMasked(settings) }
    #endif
}
#endif
