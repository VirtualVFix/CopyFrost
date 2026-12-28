// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

/// A menu can outlive the row that opened it. Carry only the state needed
/// to reject a stale command, without retaining its preview or reveal text.
struct RowActionTarget: Hashable, Sendable {
    let id: UUID
    let revision: UUID?
    let recordingMask: Bool
    let revealed: Bool
    let pinned: Bool
    let protected: Bool
    let available: Bool
    let fileAvailability: FileAvailability?

    init(_ row: HistoryRow, recordingMask: Bool, revealed: Bool) {
        id = row.id
        revision = row.revision
        self.recordingMask = recordingMask
        self.revealed = revealed
        pinned = row.pinned
        protected = row.isProtected
        available = row.isAvailable
        fileAvailability = row.fileAvailability
    }
}

extension HistoryRow {
    func canRevealInRow(recording: Bool) -> Bool {
        isAvailable && (isProtected ? hasPlainText : recording)
    }

    var originalUnavailable: Bool { isProxy && fileAvailability != .available }

    /// What one record is, as opposed to the plural name of its filter.
    var displayKind: String {
        let kind = ((referenceName ?? fileName ?? "") as NSString).pathExtension.lowercased()
        if kind == "pdf" { return String(localized: "PDF document") }
        return switch primaryType {
        case .text: kind == "md" ? "Markdown" : String(localized: "Text snippet")
        case .link: String(localized: "Web link")
        case .image: String(localized: "Image")
        case .video: String(localized: "Video")
        case .music: String(localized: "Audio")
        case .file: String(localized: "File")
        case .color: String(localized: "Color")
        case .code: String(localized: "Source code")
        case .data: kind.isEmpty ? String(localized: "Data") : kind.uppercased()
        case .personalInfo: String(localized: "Personal info")
        case .credential: String(localized: "Protected item")
        case .other: String(localized: "Other")
        }
    }

    var shortcutDigit: Int? {
        guard isAvailable, let quickNumber, (1...9).contains(quickNumber) else { return nil }
        return quickNumber
    }

    /// Only an open, readable color record shows its color.
    func colorSwatch(masked: Bool) -> Color? {
        guard !masked, !isProtected, !unreadable, primaryType == .color else { return nil }
        return PreviewText.swatch(preview)
    }

    /// A strip card has room for about eleven letters, so its status can use a shorter word.
    func proxyLabel(masked: Bool, strip: Bool = false) -> String? {
        guard isProxy, !masked, !isProtected, !unreadable else { return nil }
        switch fileAvailability {
        case .available: return String(localized: "Proxy")
        case .inBin where strip:
            return String(localized: "strip.inBin", defaultValue: "In Bin",
                          comment: "Status on a small Quick strip card, room for about eleven letters")
        case .inBin: return String(localized: "In Bin")
        case .deleted: return String(localized: "Deleted")
        case .unavailable where strip, nil where strip:
            return String(localized: "strip.unavailable", defaultValue: "Unavailable",
                          comment: "Status on a small Quick strip card, room for about eleven letters")
        case .unavailable, nil: return String(localized: "Unavailable")
        }
    }

    var missingOriginalCaption: String {
        switch fileAvailability {
        case .inBin: String(localized: "Original in bin")
        case .deleted: String(localized: "Original deleted")
        case .available, .unavailable, nil: String(localized: "Original unavailable")
        }
    }

    func showsThumbnail(enabled: Bool, masked: Bool) -> Bool {
        guard enabled, !masked, !isProtected, isAvailable else { return false }
        if primaryType == .file {
            // Inline PDF data is the only file payload without a locator.
            if let name = referenceName ?? fileName { return name.lowercased().hasSuffix(".pdf") }
            return !isProxy && !hasFileURL
        }
        return [.image, .video, .music].contains(primaryType)
    }

    var canEditInline: Bool {
        hasPlainText && !isProxy && !hasFileURL && !unreadable && ![.image, .music, .video, .file].contains(primaryType)
    }
}

struct ProxyBadge: View {
    let label: String
    let unavailable: Bool
    var deleted = false
    /// Quick strip cards use smaller text, and only the icon where the whole badge has no room.
    var strip = false
    var menu = false
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme

    private var missing: Bool { deleted || unavailable }
    private var tint: Color { missing ? NoticeTone.warning(scheme) : palette.link }
    private var fill: Color {
        missing ? Color(.sRGB, red: 235/255, green: 158/255, blue: 21/255, opacity: 0.125) : tint.opacity(0.13)
    }

    var body: some View {
        Group {
            if strip && unavailable {
                // The status must stay readable, so the icon goes first and the text may shrink a little.
                badge(icon: false, text: true).minimumScaleFactor(0.85)
            } else if strip {
                ViewThatFits(in: .horizontal) {
                    badge(icon: true, text: true)
                    badge(icon: true, text: false)
                }
            } else {
                badge(icon: true, text: true)
            }
        }
        .accessibilityLabel(unavailable ? String(localized: "Proxy, \(label)") : label)
    }

    private func badge(icon: Bool, text: Bool) -> some View {
        HStack(spacing: strip ? 2 : 4) {
            if icon {
                let side: CGFloat = strip ? 10 : 11
                Image(systemName: missing ? "exclamationmark.triangle" : "folder")
                    .resizable().scaledToFit().frame(width: side, height: side)
                    .accessibilityHidden(true)
            }
            if text { Text(label) }
        }
        .font(.system(size: strip ? (missing ? 9 : 9.5) : menu ? 9.5 : 10, weight: .medium))
        .foregroundStyle(tint)
        .padding(.horizontal, icon ? 4 : 3)
        .padding(.vertical, strip ? 1 : 2)
        .background(fill, in: RoundedRectangle(cornerRadius: 4))
    }
}

/// The 13-point row action from the original Swift design. Its head fills in place when pinned.
struct RecordPinGlyph: View {
    let filled: Bool

    struct Outline: Shape {
        func path(in rect: CGRect) -> Path {
            let unit = min(rect.width, rect.height) / 24
            let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY)
                .rotated(by: 39 * .pi / 180)
                .scaledBy(x: unit, y: unit)
                .translatedBy(x: -12, y: -12)
            var path = Path()
            path.addLines([
                CGPoint(x: 7, y: 3), CGPoint(x: 17, y: 3), CGPoint(x: 17, y: 5),
                CGPoint(x: 15.4, y: 6.4), CGPoint(x: 15.4, y: 11.5),
                CGPoint(x: 18.3, y: 14.3), CGPoint(x: 18.3, y: 16),
                CGPoint(x: 5.7, y: 16), CGPoint(x: 5.7, y: 14.3),
                CGPoint(x: 8.6, y: 11.5), CGPoint(x: 8.6, y: 6.4), CGPoint(x: 7, y: 5)
            ])
            path.closeSubpath()
            path.move(to: CGPoint(x: 12, y: 16))
            path.addLine(to: CGPoint(x: 12, y: 21))
            return path.applying(transform)
        }
    }

    var body: some View {
        ZStack {
            if filled { Outline().fill() }
            Outline().stroke(style: StrokeStyle(lineWidth: 13 * 1.7 / 24, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 13, height: 13)
        .accessibilityHidden(true)
    }
}

struct ClipActionButton: View {
    let symbol: String
    let title: String
    var emphasized = false
    var accented = false
    let action: () -> Void
    @State private var hovered = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette

    /// SF draws these heavier than the icons beside them.
    private static let lightSymbols: Set<String> = ["return", "trash", "eye", "eye.slash"]

    static func pin(_ pinned: Bool, action: @escaping () -> Void) -> Self {
        Self(symbol: pinned ? "pin.fill" : "pin", title: pinned ? String(localized: "Unpin") : String(localized: "Pin"), emphasized: pinned, action: action)
    }

    static func amber(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(.sRGB, red: 1, green: 177/255, blue: 58/255)
            : Color(.sRGB, red: 173/255, green: 88/255, blue: 0)
    }

    private var tint: Color {
        if emphasized { return Self.amber(scheme) }
        if accented { return palette.link }
        if hovered && enabled { return symbol == "trash" ? .red : .primary }
        return .secondary
    }

    private var backgroundTint: Color {
        if emphasized {
            return Color(.sRGB, red: 1, green: 171/255, blue: 23/255).opacity(hovered && enabled ? 57/255 : 32/255)
        }
        return Color.secondary.opacity(hovered && enabled ? 0.15 : 0.08)
    }

    private var outlineTint: Color {
        emphasized ? Color(.sRGB, red: 1, green: 166/255, blue: 25/255).opacity(0.4) : Color.secondary.opacity(0.18)
    }

    @ViewBuilder private var glyph: some View {
        if symbol == "pin" || symbol == "pin.fill" {
            RecordPinGlyph(filled: emphasized)
        } else {
            let light = Self.lightSymbols.contains(symbol)
            Image(systemName: symbol).font(.system(size: light ? 9 : 11, weight: light ? .regular : .medium))
        }
    }

    var body: some View {
        Button(action: action) {
            glyph
                .frame(width: 22, height: 23)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(tint)
        .background(backgroundTint, in: RoundedRectangle(cornerRadius: 5))
        .overlay {
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(outlineTint)
                .allowsHitTesting(false)
        }
        .onHover { hovered = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

struct RevealButton: View {
    let revealed: Bool
    let action: () -> Void

    var body: some View {
        ClipActionButton(symbol: revealed ? "eye.slash" : "eye",
                         title: revealed ? String(localized: "Hide item") : String(localized: "Reveal item"),
                         action: action)
    }
}

/// The picture the chosen row already loaded. The preview header shows it without another read.
struct LoadedThumbnail: Equatable, @unchecked Sendable {
    let id: UUID
    let revision: UUID?
    let image: NSImage

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.revision == rhs.revision && lhs.image === rhs.image
    }
}

struct LoadedThumbnailKey: PreferenceKey {
    static let defaultValue: LoadedThumbnail? = nil
    static func reduce(value: inout LoadedThumbnail?, nextValue: () -> LoadedThumbnail?) {
        value = value ?? nextValue()
    }
}

extension EnvironmentValues {
    @Entry var rowThumbnail: LoadedThumbnail? = nil
}

/// Marks a small picture as a video.
struct PlayMark: View {
    var body: some View {
        Image(systemName: "play.fill")
            .font(.system(size: 7, weight: .bold))
            .foregroundStyle(.white)
            .padding(4)
            .background(.black.opacity(0.55), in: Circle())
    }
}

/// The provider owns authorization and decoding. Never keep a previous revision's image on screen.
struct ClipThumbnail: View {
    let row: HistoryRow
    let height: CGFloat
    let provider: (@MainActor (HistoryRow) async -> NSImage?)?
    var generation: UUID? = nil
    var showFallbackIcon = true
    var publishes = false
    @State private var image: NSImage?

    var body: some View {
        Group {
            if row.primaryType == .music && showFallbackIcon {
                // Audio without embedded artwork must still be legible in both appearances.
                ClipCategoryChip(type: .music, size: min(height, 28))
            } else if let image {
                GeometryReader { proxy in
                    Image(nsImage: image).resizable()
                        .aspectRatio(contentMode: row.primaryType == .file ? .fit : .fill)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .background(Color.secondary.opacity(0.09))
                        .clipped()
                        .overlay {
                            if row.primaryType == .video {
                                PlayMark()
                            }
                        }
                }
            } else if showFallbackIcon {
                ClipCategoryChip(type: row.primaryType, size: min(height, 26))
            } else {
                Text(row.referenceName ?? row.fileName ?? CaptureAnimationCategoryList.settingsLabel(for: row.primaryType))
                    .font(.caption).lineLimit(1)
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .accessibilityHidden(true)
        .preference(key: LoadedThumbnailKey.self, value: publishes ? image.map {
            LoadedThumbnail(id: row.id, revision: row.revision, image: $0)
        } : nil)
        .task(id: [row.id, row.revision, generation]) {
            image = nil
            guard row.primaryType != .music else { return }
            let result = await provider?(row)
            guard !Task.isCancelled else { return }
            image = result
        }
        .onDisappear { image = nil }
    }
}

enum HistoryMatch {
    /// The link ink goes on after the matches, so a match inside a link keeps it.
    static func styled(_ text: String, needle: String, syntax: TextSyntax? = nil,
                       link: Color? = nil) -> AttributedString {
        var result = marked(text, needle: needle, syntax: syntax)
        if let link {
            result.foregroundColor = link
            // A match keeps its own underline.
            for run in result.runs {
                let underline: Text.LineStyle? = run.underlineStyle
                if underline == nil { result[run.range].underlineStyle = Text.LineStyle(pattern: .solid) }
            }
        }
        return result
    }

    private static func marked(_ text: String, needle: String, syntax: TextSyntax?) -> AttributedString {
        var result = syntax == nil
            ? highlightedPreview(text, needle: needle)
            : PreviewText.styled(text, syntax: syntax, search: needle)
        guard !needle.isEmpty else { return result }
        // Reuse the existing match ranges without changing row width or syntax colors.
        guard syntax == nil else { return result }
        for run in result.runs where run.inlinePresentationIntent == .stronglyEmphasized {
            result[run.range].inlinePresentationIntent = nil
            result[run.range].foregroundColor = Optional<Color>.none
            PreviewText.mark(run.range, in: &result)
        }
        return result
    }
}

struct ClipCaption: View {
    @Environment(\.contentTypography) private var typography
    @Environment(\.paperNestPalette) private var palette
    let row: HistoryRow
    let masked: Bool
    let revealedText: String?
    let fragments: MaskFragments?
    var needle = ""
    var fontSize: CGFloat = 12
    var lines = 2
    /// Lines for a file name before it is cut in the middle, which keeps its extension.
    var nameLines: Int?
    /// The menu draws its mask dots in the secondary ink.
    var dimMask = false
    /// A narrow card fills its lines with an address instead of breaking after the scheme.
    var breaksLinks = false

    static func showsLink(_ row: HistoryRow, masked: Bool) -> Bool {
        !masked && !row.isProtected && row.primaryType == .link
    }

    var body: some View {
        Group {
            if !masked && !row.isProtected && row.requiresRecopy {
                Text("Copy the original again")
            } else if !masked && !row.isProtected, let name = row.referenceName {
                // Keep the extension readable in narrow rows next to the location controls.
                Text(HistoryMatch.styled(name, needle: needle))
                    .font(typography.font(at: fontSize))
                    .lineLimit(nameLines ?? 1)
                    .truncationMode(.middle)
            } else if row.originalUnavailable, row.proxyLabel(masked: masked) != nil {
                Text(row.missingOriginalCaption)
            } else {
                caption
            }
        }
        .font(.system(size: fontSize))
        .lineLimit(lines)
        .truncationMode(.tail)
    }

    @ViewBuilder private var caption: some View {
        switch maskedDisplay(for: row, isMasked: masked, revealedText: revealedText, fragments: fragments) {
        case .masked(let spec):
            MaskedBlocks(count: spec.bulletCount, head: spec.head, tail: spec.tail, fontSize: fontSize, lineLimit: lines,
                         dim: dimMask)
        case .text(let preview):
            if !row.isProtected && (row.isProxy || [.file, .video, .music].contains(row.primaryType)) {
                Text(HistoryMatch.styled(row.fileName ?? CaptureAnimationCategoryList.settingsLabel(for: row.primaryType),
                                         needle: needle))
                    .font(typography.font(at: fontSize))
                    .lineLimit(nameLines ?? lines)
                    .truncationMode(nameLines == nil ? .tail : .middle)
            } else if !row.isProtected && (row.primaryType == .code || row.primaryType == .data) {
                Text(HistoryMatch.styled(preview, needle: needle, syntax: PreviewText.language(preview)))
                    .font(typography.font(at: fontSize, monospaced: true))
            } else {
                let link = Self.showsLink(row, masked: masked)
                // Zero-width spaces allow a break between any two characters. They would hide every search
                // match, so a searched address keeps its usual breaks.
                Text(HistoryMatch.styled(
                    link && breaksLinks && needle.isEmpty ? preview.map(String.init).joined(separator: "\u{200B}") : preview,
                    needle: row.isProtected ? "" : needle, link: link ? palette.link : nil))
                    .font(typography.font(at: fontSize))
            }
        case .image:
            Text(HistoryMatch.styled(imageDisplayName(for: row), needle: needle))
                .font(typography.font(at: fontSize))
        case .unreadable: Text("Can’t read this item").foregroundStyle(DimInk())
        }
    }
}
#endif
