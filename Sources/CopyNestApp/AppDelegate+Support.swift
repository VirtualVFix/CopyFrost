// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import CopyNestCore
import CopyNestUI

extension AppDelegate {
    func showHelp(_ page: HelpPage) {
        if page.url == nil { activateForSupport() }
        supportWindows.show(page)
    }

    func showSupport(_ form: SupportForm) {
        guard SupportForm.offered.contains(form) else { return }
        activateForSupport()
        supportWindows.show(form)
    }

    private func activateForSupport() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func makeSupportWindows() -> SupportWindows {
        SupportWindows(
            loadLog: { [weak self] in
                guard let self, !logsHidden, let log = await activityLog() else { return nil }
                return logsHidden ? nil : log
            },
            didClose: { [weak self] in self?.restoreAccessoryUnlessOtherPolicyWindowVisible(closing: $0) }
        )
    }

    private var logsHidden: Bool { presentationBlocked || session.isLocked || recording.isMasked(settings) }
}
#endif
