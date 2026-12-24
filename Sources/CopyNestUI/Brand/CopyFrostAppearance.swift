// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI
import CopyNestCore

/// Keep the process's effective appearance available for previews of System while a window
/// uses an explicit Light or Dark preference. Never change the desktop or read global defaults.
@MainActor
@Observable
public final class CopyFrostAppearance {
    public static let shared = CopyFrostAppearance()

    private(set) var systemScheme: ColorScheme?
    private(set) var selected: CopyNestAppearance?
    private let windows = NSHashTable<NSWindow>.weakObjects()

    static func windowAppearance(for selection: CopyNestAppearance) -> NSAppearance? {
        switch selection {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    public func configure(_ preference: CopyNestAppearance, desktop: NSAppearance) {
        let next: ColorScheme = desktop.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .dark : .light
        if next != systemScheme { systemScheme = next }
        guard preference != selected else { return }
        selected = preference
        for window in windows.allObjects { update(window) }
    }

    private func update(_ window: NSWindow) {
        guard let selected else { return }
        let value = Self.windowAppearance(for: selected)
        if window.appearance?.name != value?.name { window.appearance = value }
    }

    func attach(_ window: NSWindow) {
        if !windows.contains(window) { windows.add(window) }
        update(window)
    }

    /// The same protected window is styled before presentation. The display preference
    /// does not affect whether the window is excluded from recording.
    public static func prepare(_ window: NSWindow) {
        ScreenCaptureExclusion.apply(to: window)
        shared.attach(window)
    }

    static func resolve(_ selection: CopyNestAppearance, system: ColorScheme) -> ColorScheme {
        switch selection {
        case .system: system
        case .light: .light
        case .dark: .dark
        }
    }
}
#endif
