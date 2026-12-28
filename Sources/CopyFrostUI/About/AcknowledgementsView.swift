// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

/// The Acknowledgements window: one tab for the app's license and one for each bundled dependency.
/// The texts are read from the bundled files through the injectable LicenseTextLoader.
public struct AcknowledgementsView: View {
    private let loader: LicenseTextLoader
    private let onDone: () -> Void
    @State private var selected: Acknowledgement

    /// `focus` pre-selects an entry (the About "License" button passes .applicationLicense); nil starts
    /// on the first entry. `onDone` closes the window.
    public init(focus: Acknowledgement? = nil, loader: LicenseTextLoader = LicenseTextLoader(),
                onDone: @escaping () -> Void = {}) {
        self.loader = loader
        self.onDone = onDone
        _selected = State(initialValue: focus ?? .applicationLicense)
    }

    public var body: some View {
        LicenseSheet(loader: loader, selected: $selected, onDone: onDone)
            .frame(width: 623, height: 501)
            .modifier(PlateWindow())
            .background(ProtectedWindowAttachment())
    }
}

private struct LicenseSheet: View {
    let loader: LicenseTextLoader
    @Binding var selected: Acknowledgement
    let onDone: () -> Void
    @State private var tabFocus = SettingsPartFocus()
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: AboutCopy.acknowledgements)
                    .font(.system(size: 13)).foregroundStyle(palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 19)
                tabs.padding(.vertical, 15)
                Text(verbatim: "\(selected.name) · \(selected.licenseName)")
                    .font(.system(size: 13, weight: .semibold))
                if selected == .applicationLicense {
                    Text(verbatim: AboutCopy.attribution)
                        .font(.system(size: 13)).foregroundStyle(palette.dim)
                        .frame(height: 19)
                }
                text.padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 21)
            .padding(.top, 8)
            .padding(.bottom, 19)
            footer
        }
    }

    private var tabs: some View {
        SettingsSegments(values: Acknowledgement.all.map(\.name), selection: selected.name,
                         label: Text("License"), focus: tabFocus, compact: true, inset: 10,
                         identifier: { "licenses.tab." + $0 },
                         choose: { name in selected = Acknowledgement.all.first { $0.name == name } ?? selected },
                         name: { Text(verbatim: $0) })
            .fixedSize()
    }

    private var text: some View {
        let box = RoundedRectangle(cornerRadius: 8)
        return ScrollView {
            Text(verbatim: loader.text(for: selected))
                .font(.system(size: 11.5, design: .monospaced))
                .lineSpacing(3)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 13)
                .padding(.vertical, 14.5)
        }
        // A new tab starts at its own first line.
        .id(selected.name)
        .background(palette.panel, in: box)
        .overlay { box.strokeBorder(palette.edge).allowsHitTesting(false) }
        .clipShape(box)
        .accessibilityLabel(Text(verbatim: String(localized: "\(selected.name) license")))
        .accessibilityIdentifier("licenses.text")
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button("Done", action: onDone)
                .buttonStyle(ReviewButtonStyle(primary: true, minWidth: 76))
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("licenses.done")
        }
        .padding(.horizontal, 18)
        .frame(height: 51)
        .background(palette.chrome)
        .overlay(alignment: .top) { palette.edge.frame(height: 1) }
        // Escape closes like Done. One button cannot hold both keys.
        .background {
            Button("Done", action: onDone)
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }
}
#endif
