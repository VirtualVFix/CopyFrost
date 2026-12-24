// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG && canImport(SwiftUI)
import SwiftUI

/// Marks an entry that is in this build only because it is a Debug build.
struct DebugPreviewBadge: View {
    var onPrimary = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = Color.orange.mix(with: .primary, by: scheme == .light ? 0.4 : 0.28)
        Text(verbatim: "Debug")
            .font(.system(size: 10, weight: .semibold))
            .fixedSize()
            .foregroundStyle(onPrimary ? Color.white : ink)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(onPrimary ? Color.black.opacity(0.13) : Color.orange.opacity(0.13),
                        in: RoundedRectangle(cornerRadius: 5))
            .help("Debug preview")
    }
}
#endif
