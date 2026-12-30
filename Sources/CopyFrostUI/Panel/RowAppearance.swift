// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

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
    @Environment(\.paperNestPalette) private var palette
    var body: some View {
        Text(verbatim: "\(number)")
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(overMedia ? Color.white : selected ? palette.link : palette.dim)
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
/// renders head + bullets + tail as one run in the row's text font.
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
    var dim = false
    @Environment(\.contentTypography) private var typography
    @Environment(\.paperNestPalette) private var palette

    /// The zero-width spaces let a narrow card break beside a visible fragment, never inside it.
    nonisolated static func text(head: String?, count: Int, tail: String?) -> String {
        [head, String(repeating: glyph, count: count), tail].compactMap { $0 }.filter { !$0.isEmpty }
            .joined(separator: "\u{200B}")
    }

    var body: some View {
        Text(verbatim: Self.text(head: head, count: count, tail: tail))
            .font(typography.font(at: dim ? fontSize - 1 : fontSize))
            .tracking(dim ? 1.35 : 0)
            .foregroundStyle(dim ? palette.dim : .primary)
            .lineLimit(lineLimit)
            .truncationMode(.tail)
            .accessibilityLabel("Hidden content")
    }
}

extension PrimaryType {
    /// The one per-type color. The icon chip and the color bar BOTH read this, so the
    /// bar can never drift from the chip (ui-04 done-criterion).
    var indicatorColor: Color {
        let value: UInt32 = switch self {
        case .text, .other: 0x858993
        case .link: 0x178aff
        case .image: 0xf7457a
        case .code: 0xa541ef
        case .data: 0x049580
        case .credential: 0xf64a3f
        case .personalInfo: 0x0ba2ae
        case .file: 0x79889c
        case .color: 0x7350ec
        case .video: 0x525eda
        case .music: 0xe44a80
        }
        return Color(.sRGB, red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255,
                     blue: Double(value & 255) / 255)
    }

    var iconName: String {
        switch self {
        case .data: return "curlybraces"
        case .video: return "film"
        case .music: return "music.note"
        case .text: return "text.alignleft"
        case .link: return "link"
        case .image: return "photo"
        case .file: return "doc.text"
        case .color: return "paintpalette"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .credential: return "lock"
        case .personalInfo: return "person"
        case .other: return "doc.text"
        }
    }
}
#endif
