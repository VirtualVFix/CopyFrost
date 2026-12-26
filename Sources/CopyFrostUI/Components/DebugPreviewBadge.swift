// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG && canImport(SwiftUI)
import SwiftUI

/// Marks an entry that is in this build only because it is a Debug build.
struct DebugPreviewBadge: View {
    var onPrimary = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = scheme == .light
            ? Color(.sRGB, red: 148/255, green: 96/255, blue: 9/255)
            : Color(.sRGB, red: 1, green: 177/255, blue: 58/255)
        let amber = Color(.sRGB, red: 229/255, green: 160/255, blue: 65/255)
        let shape = RoundedRectangle(cornerRadius: 5)
        Text(verbatim: "Debug")
            .font(.system(size: 10, weight: .semibold))
            .fixedSize()
            .foregroundStyle(onPrimary ? Color.white : ink)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(onPrimary ? Color.black.opacity(0.13) : amber.opacity(0.137), in: shape)
            .overlay { if !onPrimary { shape.strokeBorder(amber.opacity(0.29)) } }
            .help("Debug preview")
    }
}
#endif
