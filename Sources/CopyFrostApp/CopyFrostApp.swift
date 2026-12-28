// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
import CopyFrostCore
import CopyFrostUI

/// Plain AppKit launch. A SwiftUI `App` owns the menu bar and puts its own menus back over `CopyFrostMenus`,
/// and every window already belongs to `AppDelegate`.
@main
enum CopyFrostApp {
    @MainActor
    static func main() {
        #if SWIFT_PACKAGE
        CopyFrostArtwork.bundle = .module
        #endif
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

struct SettingsRoot: View {
    @ObservedObject var delegate: AppDelegate

    var body: some View {
        SettingsView(settings: Binding(
            get: { delegate.settings },
            set: { delegate.update(settings: $0) }
        ), makePermissionsViewModel: { delegate.makePermissionsViewModel() },
           transforms: Binding(get: { delegate.guideCapacity.editingValue(delegate.transformConfig) },
                               set: { delegate.updateTransforms($0) }),
           onReviewTerminal: { delegate.reviewTerminal() },
           onLimitChange: { delegate.requestHistoryLimit($0) },
           onReset: { delegate.confirmReset() },
           onRestoreSize: { delegate.restoreLayout() },
           onOpenHistory: { delegate.showRegularHistory() },
           onPreviewTransforms: { delegate.previewHistoryTransforms() },
           onPreviewFilter: { delegate.previewHistoryFilter($0) },
           onOpenQuickStrip: { delegate.showQuickStrip() },
           onRequestRecordingAccess: { delegate.requestOrOpenScreenRecording() },
           contentBlocked: delegate.presentationBlocked,
           onSetup: { delegate.openSetup() }, onUpdates: { delegate.showWhatsNew() },
           onAbout: { delegate.showAbout() },
            cleanup: delegate.cleanup, savesCopies: delegate.session.canCapture && !delegate.historyFull,
            historyFull: delegate.historyFull, limitReceipt: delegate.limitReceipt,
            historyCounts: delegate.historyCounts, hidesCustomNames: delegate.recording.isDetected,
            language: delegate.language)
        #if COPYFROST_LOGS
        .logs { delegate.makeLogsViewModel() }
        #endif
    }
}
#endif
