// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI

/// The locked panel body (ux #9 / ui-design.md §9): lock glyph, the product line,
/// one Unlock button that re-runs the gate. The password fallback is the SYSTEM
/// auth sheet's own field (deviceOwnerAuthentication provides it); this view never
/// collects credentials and renders no history content.
struct LockView: View {
    @ObservedObject var viewModel: HistoryPanelViewModel
    @Environment(\.paperNestPalette) private var palette

    static func status(sessionLocked: Bool) -> String {
        let prompt = "Use Touch ID or your Mac password to unlock history."
        return sessionLocked ? prompt + "\nNothing is saved while locked." : prompt
    }

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "lock")
                .font(.system(size: 25))
                .foregroundStyle(palette.dim)
                .frame(width: 32, height: 32)
            Text(viewModel.sessionIsLocked ? "CopyFrost is locked" : "Unlock history")
                .font(.system(size: 21, weight: .semibold))
            Text(verbatim: Self.status(sessionLocked: viewModel.sessionIsLocked))
                .multilineTextAlignment(.center)
                .font(.system(size: 12)).lineSpacing(3)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 22)
                .accessibilityIdentifier("history.lock.status")
            Button { viewModel.requestUnlock() } label: {
                Label("Unlock…", systemImage: "touchid")
                    .font(.system(size: 12, weight: .medium)).padding(.horizontal, 5)
            }
                .buttonStyle(ReviewButtonStyle(primary: true))
                .padding(.top, 6)
                .accessibilityIdentifier("history.unlock")
                .keyboardShortcut(.defaultAction)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
#endif
