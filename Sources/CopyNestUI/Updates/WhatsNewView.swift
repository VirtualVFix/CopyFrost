// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

/// The What's New window (ux #13 form A): the default auto-popup and the menu-triggered form.
/// Renders ONE release entry, features first then fixes. Shows no clipboard content -- only
/// bundled release-note strings -- so it needs no screen-capture exclusion (decision 7).
public struct WhatsNewView: View {
    public let version: String
    public let entry: ReleaseNotes.Entry
    /// Bound to AppSettings.showUpdateNotesOnLaunch (the checkbox is the INVERSE: see below).
    @Binding public var suppressAutoPopup: Bool
    public let onDismiss: () -> Void

    public init(version: String, entry: ReleaseNotes.Entry,
                suppressAutoPopup: Binding<Bool>, onDismiss: @escaping () -> Void) {
        self.version = version
        self.entry = entry
        self._suppressAutoPopup = suppressAutoPopup
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("What's New").font(.title).bold()
                Text(versionLine).font(.callout).foregroundStyle(.secondary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !entry.features.isEmpty {
                        section("New features", items: entry.features, icon: "sparkles")
                    }
                    if !entry.fixes.isEmpty {
                        section("Fixes & improvements", items: entry.fixes, icon: "wrench.and.screwdriver")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Toggle("Never show update notes again", isOn: $suppressAutoPopup)
                .toggleStyle(.checkbox)
                .font(.callout)
            HStack {
                Spacer()
                Button("Continue") { onDismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460, height: 420)
    }

    private var versionLine: String {
        if let date = entry.date { return "Version \(version) · \(date)" }
        return "Version \(version)"
    }

    @ViewBuilder
    private func section(_ title: String, items: [String], icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            ForEach(items, id: \.self) { item in
                Label(item, systemImage: icon).font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
#endif
