// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import SwiftUI
import CopyFrostCore
import CopyFrostUI

/// A deterministic contact sheet for the offline gallery. These are native images from the
/// status-item renderer, without a clipboard, a capture loop or commands that change real items.
struct MenuMotionFixture: View {
    private typealias Action = MenuBarController.Activity
    let preset: MenuIconPreset
    @Environment(\.colorScheme) private var scheme

    @MainActor static func window(_ preset: MenuIconPreset) -> NSWindow {
        guard Guest.isEnabled, Bundle.main.bundleIdentifier == Guest.hostID else { exit(EXIT_FAILURE) }
        let controller = NSHostingController(rootView: Self(preset: preset))
        let window = NSWindow(contentViewController: controller)
        window.title = "CopyFrost · " + preset.title
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        // Resolve SwiftUI's intrinsic width before centering. AppKit otherwise centers the
        // initial zero-width view and expands the right edge beyond the small test desktop.
        window.setContentSize(NSSize(width: 688, height: controller.view.fittingSize.height))
        window.center()
        return window
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(preset.title).font(.system(size: 23, weight: .bold))
                Spacer()
                Text("Menu bar icon sets").foregroundStyle(.secondary)
            }
            .frame(height: 40)
            Text("Each pair shows the menu bar and the enlarged preview.")
                .foregroundStyle(.secondary).frame(height: 23)
            HStack(spacing: 0) {
                Text("Action").frame(width: 128, alignment: .leading)
                ForEach(["Peak", "Return", "At rest", "Duration"], id: \.self) { title in
                    Text(title).frame(width: 128)
                }
            }
            .font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            .frame(height: 33)
            ForEach(Action.allCases, id: \.self) { action in
                Divider()
                row(action)
            }
            Divider()
            Text("Lock and Pause stay visible while active. The enlarged example holds the selected mark.")
                .font(.system(size: 12)).foregroundStyle(.secondary).frame(height: 35)
        }
        .font(.system(size: 13))
        .frame(width: 640)
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func row(_ action: Action) -> some View {
        let duration = Int((MenuIconRenderer.duration(for: action, preset: preset) * 1_000).rounded())
        return HStack(spacing: 0) {
            Text(String(describing: action).capitalized)
                .fontWeight(.medium)
                .frame(width: 128, alignment: .leading)
            pair(action, phase: peak(action))
            pair(action, phase: 0.72)
            pair(action, phase: nil)
            Text("\(duration) ms").monospacedDigit().foregroundStyle(.secondary).frame(width: 128)
        }
        .frame(height: 48)
    }

    private func peak(_ action: Action) -> Double {
        switch (preset, action) {
        case (.fox, .capture): 0.44
        case (.fox, .copy), (.fox, .resume): 0.28
        case (.paws, .capture), (.paws, .paste), (.paws, .pin): 0.45
        default: 0.4
        }
    }

    private func pair(_ action: Action, phase: Double?) -> some View {
        let state: MenuBarIconState = action == .lock ? .locked : (action == .pause ? .paused : .idle)
        return HStack(spacing: 12) {
            ForEach([22, 46], id: \.self) { size in
                let visible = phase != nil || size == 46
                let image = MenuIconRenderer.image(preset: preset, state: state,
                    activity: visible ? action : nil, phase: phase ?? 1, reduceMotion: false,
                    dark: scheme == .dark, size: CGFloat(size))
                Image(nsImage: image).accessibilityHidden(true)
            }
        }
        .frame(width: 128)
    }
}
#endif
