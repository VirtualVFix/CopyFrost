// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import CopyFrostCore

@MainActor
private final class UpdatesWindow: NSWindow {
    var beforeOpen: (() -> Void)?

    override func makeKeyAndOrderFront(_ sender: Any?) {
        if !isVisible { beforeOpen?() }
        super.makeKeyAndOrderFront(sender)
    }
}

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
    private(set) var tourSession: TourSession?
    @State private var showNotes = false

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
    /// Keep a visible slide and its enlarged example current without resetting local choices.
    public static func refreshAppearance(in window: NSWindow?) {
        guard let host = window?.contentView as? NSHostingView<WhatsNewView>,
              let session = host.rootView.tourSession else { return }
        session.draft.refreshAppearance(from: session.tour.snapshot().settings)
    }

    public static func makeWindow(
        currentVersion: String?, notes: ReleaseNotes, suppressAutoPopup: Binding<Bool>,
        tour: WhatsNewTour? = nil
    ) -> NSWindow {
        let shown = notes.presentation(for: currentVersion)
        let size = tour == nil
            ? contentSize(availableHeight: NSScreen.main?.visibleFrame.height ?? 700, hasNotes: shown != nil)
            : GuideWindow.fitted(GuideWindow.news)
        let window = UpdatesWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        window.title = String(localized: "What’s New in CopyFrost")
        window.isReleasedWhenClosed = false
        var view = WhatsNewView(
            version: shown?.version ?? "",
            entry: shown?.entry ?? .init(features: [], fixes: []),
            isFallback: shown?.isCurrent == false,
            suppressAutoPopup: suppressAutoPopup
        ) { [weak window] in window?.close() }
        if let tour {
            let session = TourSession(tour: tour, dismiss: view.onDismiss)
            view.tourSession = session
            window.beforeOpen = { session.reset() }
        }
        let hosting = NSHostingView(rootView: view)
        hosting.sizingOptions = []
        window.contentView = hosting
        window.setContentSize(size)
        CopyFrostAppearance.prepare(window)
        WindowPlacement.center(window)
        return window
    }

    private var hasNotes: Bool { !entry.featureItems.isEmpty || !entry.fixItems.isEmpty }

    var versionIdentifier: String? { hasNotes ? "updates.version" : nil }
    let preferenceIdentifier = "updates.automatic"

    public var body: some View {
        Group {
            if let tourSession {
                UpdateTourView(session: tourSession, showAfterUpdates: Binding(
                    get: { !displayedPreference },
                    set: { updatePreference(!$0) }
                ), preferenceIdentifier: preferenceIdentifier) {
                    HStack {
                        Button("Release notes") { showNotes = true }.buttonStyle(.link)
                            .popover(isPresented: $showNotes) {
                                notesBody.padding().frame(width: 440, height: 390)
                                    .background(ProtectedWindowAttachment())
                            }
                        versionLabel
                    }.font(.system(size: 12))
                }
            } else {
                compactNotes
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(PlateWindow(artwork: false))
        .background(ProtectedWindowAttachment())
        .onChange(of: appearsActive, initial: true) { _, active in
            if active { displayedPreference = suppressAutoPopup }
        }
    }

    private func updatePreference(_ value: Bool) {
        suppressAutoPopup = value
        displayedPreference = value
    }

    @ViewBuilder private var versionLabel: some View {
        if let versionIdentifier {
            Text(versionLine).font(.system(size: 11.5)).foregroundStyle(.secondary)
                .accessibilityIdentifier(versionIdentifier)
        }
    }

    private var notesBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                if !hasNotes {
                    Text("Release notes aren’t available for this build of CopyFrost.")
                        .accessibilityIdentifier("updates.empty")
                }
                section(String(localized: "New features"), items: entry.featureItems, fallback: "sparkle")
                section(String(localized: "Fixes & improvements"), items: entry.fixItems, fallback: "wrench.and.screwdriver")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var compactNotes: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What’s New").font(.system(size: 21, weight: .bold))
            versionLabel
            notesBody
            HStack {
                // The retained AppKit window receives a closure-backed preference.
                // Keep immediate feedback even when its owner doesn't invalidate SwiftUI.
                Toggle("Don’t show automatically", isOn: Binding(
                    get: { displayedPreference },
                    set: { updatePreference($0) }
                ))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 12))
                    .accessibilityIdentifier(preferenceIdentifier)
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
    }

    private var versionLine: String {
        var facts = [String(localized: "Version \(version)")]
        if let date = entry.date { facts.append(date) }
        if isFallback { facts.append(String(localized: "Latest bundled notes")) }
        return facts.joined(separator: " · ")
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
