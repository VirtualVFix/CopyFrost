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
    @ObservationIgnored private var app = CopyNestAppearance.system
    @ObservationIgnored private var icon = CopyNestAppearance.system
    @ObservationIgnored private var desktop: NSKeyValueObservation?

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

    /// Styles the windows and the app icon, now and when macOS switches between Light and Dark.
    /// The Dock and `NSAlert.question` show `NSApp.applicationIconImage`.
    public func apply(_ settings: AppSettings) {
        app = settings.appAppearance
        icon = settings.iconAppearance
        if desktop == nil {
            desktop = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.refresh() }
            }
        }
        refresh()
    }

    private func refresh() {
        configure(app, desktop: NSApp.effectiveAppearance)
        guard let systemScheme else { return }
        let scheme = Self.resolve(icon == .system ? app : icon, system: systemScheme)
        if let image = CopyFrostArtwork.image(named: CopyFrostMark().assetName(in: scheme)) {
            NSApp.applicationIconImage = image
        }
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
