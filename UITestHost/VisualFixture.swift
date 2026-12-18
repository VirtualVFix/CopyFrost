// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import SwiftUI
import CopyNestCore
import CopyNestUI

/// Render production views without opening an existing product vault or asking for device grants.
@MainActor
final class VisualFixture {
    private var window: NSWindow?
    private var menu: MenuBarController?

    func show(scene: String, query: HistoryQuery) async throws {
        NSApp.activate()
        switch scene {
        case "about":
            showWindow("About CopyNest", view: AboutView(
                versionLine: "Version 0.1.0 (build 1)", onWebsite: {}, onSource: {}, onLicense: {},
                onWhatsNew: {}, onAcknowledgements: {}
            ))
        case "permissions":
            UserDefaults.standard.set(SettingsSection.permissions.rawValue, forKey: SettingsSection.selectionDefaultsKey)
            let permissions = PermissionsViewModel(
                accessibilityGranted: { false }, clipboardAccess: { .unknown },
                requestAccessibilityPrompt: { false }, openURL: { _ in }
            )
            showWindow("Permissions", view: SettingsView(
                settings: .constant(.default), makePermissionsViewModel: { permissions }
            ))
        case "first-use", "recent":
            let recent = try await query.recent()
            let firstUse = scene == "first-use"
            let notice = UserNotice.screenRecordingNeeded()
            let controller = MenuBarController { action in
                if case .quit = action { NSApp.terminate(nil) }
            }
            menu = controller
            controller.updateState(
                itemCount: firstUse ? 0 : recent.count, paused: false, captureEnabled: !firstUse,
                isLocked: false, recentClips: firstUse ? [] : recent, isMaskedForRecording: false,
                captureClipboardImages: true, updateAvailable: false,
                listedNotices: firstUse ? [notice] : [],
                inbox: firstUse ? [NoticeEntry(notice: notice)] : [],
                badgeSeverity: firstUse ? .permission : nil
            )
        default:
            NSApp.terminate(nil)
        }
    }

    private func showWindow<Content: View>(_ title: String, view: Content) {
        let surface = NSWindow(contentViewController: NSHostingController(rootView: view))
        surface.title = title
        surface.styleMask = [.titled, .closable]
        surface.isReleasedWhenClosed = false
        if let content = surface.contentView { surface.setContentSize(content.fittingSize) }
        surface.center()
        window = surface
        NSApp.activate(ignoringOtherApps: true)
        surface.makeKeyAndOrderFront(nil)
    }
}
#endif
