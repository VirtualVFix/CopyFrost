// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import CopyFrostCore
import CopyFrostUI

extension AppDelegate {
    /// Tells the next launch to open General again, so the person sees the new language. A sandboxed app can't
    /// pass arguments to another copy of itself.
    private static let reopensGeneralKey = "ai.copyfrost.reopensGeneral"

    /// Quits the usual way, so an unsaved edit can still stop it.
    func restart() {
        restarting = true
        NSApp.terminate(nil)
        // Only a cancelled quit gets here.
        restarting = false
    }

    /// Opens the new copy and then lets this one go, as soon as macOS reports the new one. For that moment both
    /// can hold the history, and `HistoryOpening.wait` keeps a short write from stopping the new copy.
    func openAgain() -> NSApplication.TerminateReply {
        // A second click or a Quit while macOS answers must not open one more copy.
        guard !openingAgain else { return .terminateCancel }
        openingAgain = true
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: Self.reopensGeneralKey)
        // The new copy reads its language before anything else.
        defaults.synchronize()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { copy, _ in
            let opened = copy != nil
            // While a quit waits for its answer the main queue can stand still. The run loop doesn't.
            RunLoop.main.perform(inModes: [.modalPanel, .common]) {
                MainActor.assumeIsolated { (NSApp.delegate as? AppDelegate)?.finishRestart(opened) }
            }
            CFRunLoopWakeUp(CFRunLoopGetMain())
        }
        return .terminateLater
    }

    private func finishRestart(_ opened: Bool) {
        openingAgain = false
        if opened { closeForQuit() } else { UserDefaults.standard.removeObject(forKey: Self.reopensGeneralKey) }
        NSApp.reply(toApplicationShouldTerminate: opened)
        guard !opened else { return }
        // Settings stays open while CopyFrost is locked, so this message does too.
        Task { await reportFailure(localized: "CopyFrost couldn’t restart. Quit CopyFrost and open it again.", locked: true) }
    }

    /// Opens General after a restart that began there.
    func reopenGeneral() {
        guard UserDefaults.standard.bool(forKey: Self.reopensGeneralKey) else { return }
        UserDefaults.standard.removeObject(forKey: Self.reopensGeneralKey)
        openSettings(to: .language)
    }
}
#endif
