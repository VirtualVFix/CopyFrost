// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

// These buttons do not exist in a build without their flag, so every place that
// offers one repeats the condition and cannot show it by mistake.
#if canImport(SwiftUI) && (COPYFROST_NEW_FILTER || COPYFROST_NEW_TRANSFORM)
import SwiftUI

private struct CreationLabel: View {
    let title: LocalizedStringKey
    let primary: Bool

    var body: some View {
        HStack(spacing: 6) {
            Label(title, systemImage: "plus")
            #if DEBUG
            DebugPreviewBadge(onPrimary: primary)
            #endif
        }
    }
}

#if COPYFROST_NEW_FILTER
struct NewFilterButton: View {
    var compact = false
    let action: () -> Void

    var body: some View {
        Button(action: action) { CreationLabel(title: "New filter…", primary: true) }
            .buttonStyle(ReviewButtonStyle(primary: true, compact: compact)).fixedSize()
            .accessibilityLabel("New filter…")
    }
}
#endif

#if COPYFROST_NEW_TRANSFORM
struct NewTransformButton: View {
    var title: LocalizedStringKey = "New transform…"
    var primary = true
    var compact = false
    let action: () -> Void

    var body: some View {
        Button(action: action) { CreationLabel(title: title, primary: primary) }
            .buttonStyle(ReviewButtonStyle(primary: primary, compact: compact)).fixedSize()
            .accessibilityLabel(title)
    }
}
#endif
#endif
