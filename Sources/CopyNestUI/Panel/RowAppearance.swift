// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

/// Per-density layout numbers, pulled out of the SwiftUI body so they are unit-testable.
/// Type chips grow with the text while compact rows retain a single line.
struct RowDensityMetrics: Equatable {
    let verticalPadding: CGFloat
    let previewFontSize: CGFloat
    let previewLineLimit: Int
    let typeSlotSize: CGFloat   // square side of the leading type icon / bar height anchor
    let isSingleLine: Bool      // compact collapses to one line (metadata trails the preview)

    static func forDensity(_ density: RowDensity) -> RowDensityMetrics {
        switch density {
        case .compact:
            return RowDensityMetrics(
                verticalPadding: 8, previewFontSize: 12, previewLineLimit: 1,
                typeSlotSize: 22, isSingleLine: true
            )
        case .comfortable:
            return RowDensityMetrics(
                verticalPadding: 10, previewFontSize: 13, previewLineLimit: 2,
                typeSlotSize: 28, isSingleLine: false
            )
        case .rich:
            return RowDensityMetrics(
                verticalPadding: 13, previewFontSize: 14, previewLineLimit: 3,
                typeSlotSize: 34, isSingleLine: false
            )
        }
    }
}

/// The 1-9 quick-number badge (ui-02). Shared by the list row and the strip cell so the
/// two can't drift in look. 15×15 to match the row's reserved slot; callers handle the
/// empty/reserve case (the list row keeps a clear slot for rows past nine).
struct QuickNumberBadge: View {
    let number: Int
    var boxed = true
    var selected = false
    var overMedia = false
    var body: some View {
        Text("\(number)")
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(overMedia ? Color.white : selected ? Color.accentColor : Color.secondary)
            .frame(width: boxed ? 18 : 15, height: boxed ? 20 : 15)
            .background(overMedia ? .black.opacity(0.54) : Color.secondary.opacity(boxed ? 0.1 : 0),
                        in: RoundedRectangle(cornerRadius: 4))
            .overlay {
                if boxed { RoundedRectangle(cornerRadius: 4).strokeBorder(.secondary.opacity(0.18)) }
            }
    }
}

/// The masked-preview rendering, a row of native secure-field bullets, optionally framed by
/// plaintext head/tail fragments (feature-17 partial-identification styles). Shared by every
/// surface that shows a masked clip (the list row, the strip cell, the detail body, the
/// popover's last clip), so none can diverge onto a different glyph. The count and any
/// fragments always come from `maskedDisplay`/`detailDisplay`'s `MaskSpec`; this view only
/// renders head + bullets + tail as one monospaced run.
struct MaskedBlocks: View {
    /// fix-09: a bullet, not the old heavy `▓` block, matching macOS's native secure-field
    /// look. A named constant so the render is unit-testable without a view inspector.
    nonisolated static let glyph: Character = "•"
    let count: Int
    /// nil for hide-all or a failed short-secret guard: no fragment is shown either side.
    var head: String? = nil
    var tail: String? = nil
    var fontSize: CGFloat = 13
    var lineLimit: Int? = nil
    var body: some View {
        Text((head ?? "") + String(repeating: String(Self.glyph), count: count) + (tail ?? ""))
            .font(.system(size: fontSize, design: .monospaced))
            .foregroundStyle(.secondary)
            .lineLimit(lineLimit)
            .truncationMode(.tail)
            .accessibilityLabel("Hidden content")
    }
}

extension PrimaryType {
    /// The one per-type color. The icon chip and the color bar BOTH read this, so the
    /// bar can never drift from the chip (ui-04 done-criterion).
    var indicatorColor: Color {
        switch self {
        case .data: return .teal
        case .video: return .purple
        case .music: return .cyan
        case .credential: return .red
        case .link: return .blue
        case .code: return .purple
        case .image: return .pink
        case .color: return .indigo
        case .personalInfo: return .teal
        default: return .secondary
        }
    }

    var iconName: String {
        switch self {
        case .data: return "curlybraces"
        case .video: return "film"
        case .music: return "music.note"
        case .text: return "text.alignleft"
        case .link: return "link"
        case .image: return "photo"
        case .file: return "doc"
        case .color: return "paintpalette"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .credential: return "lock.fill"
        case .personalInfo: return "person.text.rectangle"
        case .other: return "doc.text"
        }
    }
}
#endif
