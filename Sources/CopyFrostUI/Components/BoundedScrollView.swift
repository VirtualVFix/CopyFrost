// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI

/// A ScrollView alone takes all proposed height even for a single notice.
struct BoundedScrollView<Content: View>: View {
    let maximumHeight: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content().fixedSize(horizontal: false, vertical: true)
            ScrollView {
                content()
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: maximumHeight)
        }
        .frame(maxHeight: maximumHeight, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
    }
}
#endif
