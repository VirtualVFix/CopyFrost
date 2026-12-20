// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import CopyNestCore

/// The What's New window (ux #13 form A): the default auto-popup and the menu-triggered form.
/// Renders the bundled entry, features first and fixes second.
public struct WhatsNewView: View {
    static func contentSize(availableHeight: CGFloat, hasNotes: Bool) -> NSSize {
        let target: CGFloat = hasNotes ? 622 : 220
        return NSSize(width: 470, height: min(target, max(200, availableHeight - 68)))
    }
    public let version: String
    public let entry: ReleaseNotes.Entry
    private let isFallback: Bool
    /// Bound to AppSettings.showUpdateNotesOnLaunch (the checkbox is the INVERSE: see below).
    @Binding public var suppressAutoPopup: Bool
    @State private var displayedPreference: Bool
    @Environment(\.appearsActive) private var appearsActive
    public let onDismiss: () -> Void

    public init(version: String, entry: ReleaseNotes.Entry, isFallback: Bool = false,
                suppressAutoPopup: Binding<Bool>, onDismiss: @escaping () -> Void) {
        self.version = version
        self.entry = entry
        self.isFallback = isFallback
        self._suppressAutoPopup = suppressAutoPopup
        _displayedPreference = State(initialValue: suppressAutoPopup.wrappedValue)
        self.onDismiss = onDismiss
    }

    @MainActor
    public static func makeWindow(
        currentVersion: String?, notes: ReleaseNotes, suppressAutoPopup: Binding<Bool>
    ) -> NSWindow {
        let shown = notes.presentation(for: currentVersion)
        let size = contentSize(availableHeight: NSScreen.main?.visibleFrame.height ?? 700, hasNotes: shown != nil)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        window.title = "What's New in CopyNest"
        window.isReleasedWhenClosed = false
        let view = WhatsNewView(
            version: shown?.version ?? "",
            entry: shown?.entry ?? .init(features: [], fixes: []),
            isFallback: shown?.isCurrent == false,
            suppressAutoPopup: suppressAutoPopup
        ) { [weak window] in window?.close() }
        let hosting = NSHostingView(rootView: view)
        hosting.sizingOptions = []
        window.contentView = hosting
        window.setContentSize(size)
        ScreenCaptureExclusion.apply(to: window)
        window.center()
        return window
    }

    private var hasNotes: Bool { !entry.featureItems.isEmpty || !entry.fixItems.isEmpty }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What’s New").font(.system(size: 21, weight: .bold))
            if hasNotes {
                Text(versionLine).font(.system(size: 11.5)).foregroundStyle(.secondary)
                    .accessibilityIdentifier("updates.version")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    if !hasNotes {
                        Text("Release notes aren’t available for this build of CopyNest.")
                            .accessibilityIdentifier("updates.empty")
                    }
                    section("New features", items: entry.featureItems, fallback: "sparkles")
                    section("Fixes & improvements", items: entry.fixItems, fallback: "wrench.and.screwdriver")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                // The retained AppKit window receives a closure-backed preference.
                // Keep immediate feedback even when its owner doesn't invalidate SwiftUI.
                Toggle("Don’t show automatically", isOn: Binding(
                    get: { displayedPreference },
                    set: { value in
                        suppressAutoPopup = value
                        displayedPreference = value
                    }
                ))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 12))
                    .accessibilityIdentifier("updates.automatic")
                Spacer()
                Button("Continue") { onDismiss() }
                    .buttonStyle(ReviewButtonStyle(primary: true, width: 80))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("updates.continue")
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ProtectedWindowAttachment())
        .onChange(of: appearsActive, initial: true) { _, active in
            if active { displayedPreference = suppressAutoPopup }
        }
    }

    private var versionLine: String {
        var line = "Version \(version)"
        if let date = entry.date { line += " · \(date)" }
        if isFallback { line += " · Latest bundled notes" }
        return line
    }

    @ViewBuilder
    private func section(_ title: String, items: [ReleaseNotes.Item], fallback: String) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 13) {
                if items.allSatisfy({ $0.title == nil }) { Text(title).font(.headline) }
                ForEach(items.indices, id: \.self) { index in
                    let item = items[index]
                    let symbol = item.symbol ?? fallback
                    HStack(alignment: .top, spacing: 13) {
                        Image(systemName: symbol)
                            .font(.system(size: 15, weight: .medium))
                            .frame(width: 28, height: 28)
                            .foregroundStyle(.white)
                            .background(Self.tint(for: symbol).gradient, in: RoundedRectangle(cornerRadius: 6))
                            .shadow(color: .black.opacity(0.13), radius: 1, y: 1)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            if let title = item.title { Text(verbatim: title).font(.system(size: 13, weight: .semibold)) }
                            Text(verbatim: item.text)
                                .font(.system(size: 12)).lineSpacing(3).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(title)
        }
    }

    private static func tint(for symbol: String) -> Color {
        switch symbol {
        case "pin.fill": .orange
        case "photo": .pink
        case "checkmark.shield": .green
        case "wand.and.stars", "clock": .purple
        default: .blue
        }
    }
}
#endif
