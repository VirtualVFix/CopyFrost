// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI

struct ViewIconComparison: View {
    @State private var comparing = false

    var body: some View {
        Button("Show both icons") { comparing = true }
            .buttonStyle(.link)
            .accessibilityIdentifier("view.icon.compare")
            .popover(isPresented: $comparing) {
                HStack(spacing: 24) {
                    ForEach([AppearanceChoice.light, .dark]) { tone in
                        VStack {
                            CopyFrostMark(appearance: tone).frame(width: 92, height: 92)
                            Text(tone.title)
                        }
                    }
                }
                .padding(20)
            }
    }
}

// These examples never consult the history store or a file URL.
/// The sunset every sample picture shows, drawn so no file is read.
struct SampleArtwork: View {
    let movie: Bool
    var size = CGSize(width: 84, height: 69)
    /// History's thumbnail draws its own play mark.
    var play = true

    var body: some View {
        Canvas { context, area in Self.draw(in: context, area: area) }
            .overlay {
                if movie && play {
                    let side = min(size.width, size.height) * 0.42
                    Image(systemName: "play.fill").font(.system(size: side * 0.42)).foregroundStyle(.white)
                        .frame(width: side, height: side).background(.black.opacity(0.47), in: Circle())
                }
            }
            .frame(width: size.width, height: size.height)
    }

    private static func draw(in context: GraphicsContext, area: CGSize) {
        let width = area.width, height = area.height, horizon = height * 0.62
        func color(_ value: UInt32) -> Color {
            Color(.sRGB, red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255,
                  blue: Double(value & 255) / 255)
        }
        func fill(_ points: [(CGFloat, CGFloat)], _ shade: Color) {
            var path = Path()
            path.addLines(points.map { CGPoint(x: $0.0 * width, y: $0.1 * height) })
            path.closeSubpath()
            context.fill(path, with: .color(shade))
        }
        func wash(_ rect: CGRect, _ colors: [UInt32]) {
            context.fill(Path(rect), with: .linearGradient(
                Gradient(colors: colors.map(color)), startPoint: CGPoint(x: 0, y: rect.minY),
                endPoint: CGPoint(x: 0, y: rect.maxY)))
        }
        wash(CGRect(x: 0, y: 0, width: width, height: horizon), [0x3a2d63, 0x8c4f8c, 0xf2a065])
        let sun = min(width, height) * 0.14
        context.fill(Path(ellipseIn: CGRect(x: width * 0.64 - sun, y: height * 0.42 - sun, width: sun * 2, height: sun * 2)),
                     with: .color(color(0xffd977)))
        fill([(0, 0.62), (0.24, 0.28), (0.48, 0.62)], color(0x5b4684))
        fill([(0.3, 0.62), (0.52, 0.46), (0.66, 0.56), (0.84, 0.32), (1, 0.46), (1, 0.62)], color(0x463a70))
        wash(CGRect(x: 0, y: horizon, width: width, height: height - horizon), [0xd9896b, 0x4b3a72])
        fill([(0.58, 0.62), (0.7, 0.62), (0.68, 1), (0.6, 1)], color(0xffd977).opacity(0.35))
        fill([(0.3, 0.42), (0.3, 0.68), (0.19, 0.68)], .white)
        fill([(0.32, 0.5), (0.39, 0.68), (0.32, 0.68)], color(0xc9514c))
        fill([(0.16, 0.7), (0.43, 0.7), (0.38, 0.76), (0.21, 0.76)], color(0x2c2350))
    }
}

/// The photo and the movie of the sample History, as rows.
struct ViewRowPreview: View {
    @Binding var settings: AppSettings
    @State private var showingMarkdown = false
    @State private var opened = Date()

    private var rows: [HistoryRow] {
        [("photo", 2), ("movie", 5)].compactMap { id, number in
            guard var record = SampleRecord.all.first(where: { $0.id == id }) else { return nil }
            record.pinned = false
            return record.row(number: number, opened: opened, movie: .proxy)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Row preview").font(.system(size: 12.5, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("See Markdown") { showingMarkdown = true }
                    .buttonStyle(.link)
                    .accessibilityIdentifier("view.markdown.example")
                    .popover(isPresented: $showingMarkdown) {
                        VStack(spacing: 12) {
                            MarkdownModeBar(preview: $settings.renderMarkdown)
                            PreviewTextView(source: "# Review notes\n\n- Check the **illustrations**\n- Share the final draft",
                                            syntax: nil, markdown: settings.renderMarkdown,
                                            block: true, selectable: false)
                                .environment(\.contentTypography, ContentTypography(settings))
                        }
                        .padding(16)
                        .frame(width: 340, height: 210)
                    }
            }
            VStack(spacing: 0) {
                ForEach(rows) { row in
                    if row.quickNumber == 5 { Divider() }
                    // A row at rest shows no size here, so the row buttons stay off.
                    HistoryRowView(row: row, isSelected: false, isMasked: false,
                                   density: settings.rowDensity, typography: ContentTypography(settings),
                                   typeIndicator: settings.typeIndicator, quickNumber: row.quickNumber,
                                   inlineActions: false, rowButtons: settings.historyRowButtons,
                                   thumbnailProvider: { item in
                                       ImageRenderer(content: SampleArtwork(movie: item.primaryType == .video,
                                                                            play: false)).nsImage
                                   }, thumbnails: settings.showImageThumbnails, pasteOnClick: settings.pasteOnSelect)
                        .allowsHitTesting(false)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(row.fileName ?? "")
                }
            }
            .libraryCard()
        }
        .modifier(SettingsSearchDestination(heading: String(localized: "Row preview")))
    }
}

struct ViewStripPreview: View {
    let settings: AppSettings
    var canPaste = true
    let onOpenQuickStrip: (() -> Void)?
    @State private var enlarged = false

    private var rows: Int { min(4, max(1, settings.quickStripRows)) }

    var body: some View {
        VStack(spacing: 7) {
            HStack {
                Text("Quick strip preview")
                    .font(.system(size: 12.5, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let onOpenQuickStrip {
                    Button("Open Quick strip", action: onOpenQuickStrip)
                        .buttonStyle(.link)
                        .accessibilityIdentifier("view.strip.try")
                }
            }
            SampleStripWindow(settings: settings, columns: 4, rows: rows,
                              scale: min(0.85, 200 / (CGFloat(rows) * (StripLayout.card.height + StripLayout.spacing))),
                              canPaste: canPaste)
                .padding(15)
                .frame(maxWidth: .infinity)
                .samplePreviewGround(label: String(localized: "Enlarge Quick strip"), identifier: "view.strip.enlarge") { enlarged = true }
                .popover(isPresented: $enlarged) {
                    SampleStripWindow(settings: settings, columns: 4, rows: rows, canPaste: canPaste).padding(14)
                }
        }
    }
}

/// The Quick strip as a small window: its header and made-up cards. Nothing in it can be clicked.
struct SampleStripWindow: View {
    let settings: AppSettings
    let columns: Int
    let rows: Int
    var scale: CGFloat = 1
    var masked = false
    var canPaste = true
    @Environment(\.paperNestPalette) private var palette

    /// A narrow window puts Full history on a line of its own.
    private static func headerHeight(columns: Int) -> CGFloat { columns >= 5 ? 24 : 48 }

    static func size(columns: Int, rows: Int) -> CGSize {
        let cards = SampleStrip.Fit(columns: columns, rows: rows, scale: 1).size
        return CGSize(width: cards.width + 2 * StripLayout.margin,
                      height: cards.height + headerHeight(columns: columns) + 9 + 2 * StripLayout.margin)
    }

    /// The design's few columns, as large as the room allows. A full strip would make every card tiny.
    static func fitting(rows requested: Int, in area: CGSize) -> (columns: Int, rows: Int, scale: CGFloat) {
        let rows = min(4, max(1, requested))
        let columns = rows == 1 || rows == 4 ? 4 : 5
        let size = size(columns: columns, rows: rows)
        return (columns, rows, min(area.width / size.width, area.height / size.height))
    }

    var body: some View {
        let size = Self.size(columns: columns, rows: rows)
        VStack(alignment: .leading, spacing: 9) {
            header.frame(height: Self.headerHeight(columns: columns), alignment: .top)
            SampleStrip(settings: settings, fit: .init(columns: columns, rows: rows, scale: 1), masked: masked)
        }
        .padding(StripLayout.margin)
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .bottomTrailing) { if rows == 1 { more } }
        .sampleWindow()
        .scaleEffect(scale)
        .frame(width: size.width * scale, height: size.height * scale)
    }

    @ViewBuilder private var header: some View {
        VStack(alignment: .trailing, spacing: 4) {
            if columns >= 5 {
                HStack(spacing: 9) {
                    title
                    Spacer(minLength: 0)
                    options
                    fullHistory
                }
                .frame(height: 24)
            } else {
                // A window that wraps Full history keeps the row count beside the title, while there is room.
                ViewThatFits(in: .horizontal) {
                    VStack(alignment: .trailing, spacing: 4) {
                        HStack(spacing: 9) {
                            title
                            options
                            Spacer(minLength: 0)
                        }
                        .frame(height: 24)
                        fullHistory.frame(height: 20)
                    }
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack(spacing: 9) {
                            title
                            Spacer(minLength: 0)
                        }
                        .frame(height: 22)
                        HStack(spacing: 9) {
                            options
                            fullHistory
                        }
                        .frame(height: 24)
                    }
                }
            }
        }
        .font(.system(size: 11.5))
        .lineLimit(1)
    }

    @ViewBuilder private var title: some View {
        let keys = settings.shortcuts
        Text("Recent clips").font(.system(size: 13, weight: .semibold))
        if masked {
            Text("Masked")
        } else {
            Text(keys[.numbered].label)
            hint(keys[.paste].label, settings.pastes(allowed: canPaste) ? String(localized: "Paste") : String(localized: "Copy"))
        }
        hint(keys[.peek].label, String(localized: "Peek"))
    }

    private func hint(_ key: String, _ action: String) -> some View {
        HStack(spacing: 5) {
            ShortcutHint(binding: key)
            Text(action)
        }.fixedSize()
    }

    private var options: some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        return HStack(spacing: 5) {
            Image(systemName: "slider.horizontal.3")
            Text(StripOption.rows(rows).title(pastes: settings.pastes(allowed: canPaste)))
        }
        .padding(.horizontal, 8).frame(height: 23)
        .background(palette.panel, in: shape)
        .overlay { shape.strokeBorder(palette.edge) }
        .fixedSize()
    }

    private var fullHistory: some View {
        HStack(spacing: 5) {
            Text("Full history")
            if let key = GlobalHotkey.historyLabel { ShortcutHint(binding: key) }
        }.fixedSize()
    }

    /// The faded edge of a strip that has more cards to the right.
    private var more: some View {
        LinearGradient(colors: [palette.plate.opacity(0), palette.plate], startPoint: .leading, endPoint: .trailing)
            .frame(width: StripLayout.fade + StripLayout.margin, height: StripLayout.card.height)
            .overlay {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    .frame(width: 20, height: 20).background(palette.plate, in: Circle())
                    .overlay { Circle().strokeBorder(palette.edge) }
            }
            .padding(.bottom, StripLayout.margin)
            .accessibilityHidden(true)
    }
}

/// Quick strip cards of the sample History, filled left to right.
struct SampleStrip: View {
    struct Fit: Equatable {
        let columns: Int
        let rows: Int
        let scale: CGFloat

        static let maximumScale: CGFloat = 1.15

        private static func length(_ count: Int, _ card: CGFloat) -> CGFloat {
            CGFloat(count) * (card + StripLayout.spacing) - StripLayout.spacing
        }

        var size: CGSize {
            CGSize(width: Self.length(columns, StripLayout.card.width) * scale,
                   height: Self.length(rows, StripLayout.card.height) * scale)
        }

        init(columns: Int, rows: Int, scale: CGFloat) {
            self.columns = columns
            self.rows = rows
            self.scale = scale
        }

        /// The number of columns that leaves the least empty room beside every requested row.
        init(rows requested: Int, in area: CGSize) {
            let rows = min(4, max(1, requested))
            let tallest = min(Self.maximumScale, area.height / Self.length(rows, StripLayout.card.height))
            let fits = (area.width / tallest + StripLayout.spacing) / (StripLayout.card.width + StripLayout.spacing)
            let columns = min(SampleStrip.examples.count / rows, max(1, Int(fits.rounded())))
            self.init(columns: columns, rows: rows,
                      scale: max(0.1, min(tallest, area.width / Self.length(columns, StripLayout.card.width))))
        }
    }

    let settings: AppSettings
    let fit: Fit
    var masked = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.paperNestPalette) private var palette

    /// The sample History first. A large strip goes on with more made-up names.
    nonisolated static let examples: [SampleRecord] = SampleRecord.all + more

    private nonisolated static let more: [SampleRecord] = ([
        (.file, "Outline.md"), (.text, "Project brief"), (.code, "let count = 4"), (.text, "Agenda"),
        (.file, "Sketch.pdf"), (.music, "Piano"), (.text, "Draft"), (.file, "Report"), (.color, "#2288EE"),
        (.text, "Friday"), (.file, "Map"), (.text, "New ideas"), (.code, "return true"),
        (.image, "Morning tide.jpg"), (.text, "Packing list"), (.file, "Slides.key"), (.text, "Follow up"),
        (.text, "Chapter two"), (.code, "print(total)"), (.file, "Budget.csv"), (.text, "Questions"),
        (.video, "Pier walk.mov"), (.text, "Summary"), (.color, "#F2A65A"), (.file, "Tickets.pdf"),
        (.text, "Reading list"), (.music, "Field sounds")
    ] as [(PrimaryType, String)]).enumerated().map { place, sample in
        SampleRecord(id: "strip\(place)", type: sample.0, name: sample.1, source: "", minutes: 40 + place, bytes: 0,
                     filters: [], text: [.text, .code, .color].contains(sample.0) ? sample.1 : nil)
    }

    var body: some View {
        VStack(spacing: StripLayout.spacing) {
            ForEach(0..<fit.rows, id: \.self) { row in
                HStack(spacing: StripLayout.spacing) {
                    ForEach(0..<fit.columns, id: \.self) { column in
                        card(row * fit.columns + column)
                    }
                }
            }
        }
        .fixedSize()
        .scaleEffect(fit.scale)
        .frame(width: fit.size.width, height: fit.size.height)
        .accessibilityElement(children: .combine)
    }

    private static func title(_ record: SampleRecord) -> String {
        if record.type == .credential { return String(localized: "Protected item") }
        guard let text = record.text else { return record.name }
        return text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private func card(_ index: Int) -> some View {
        let record = Self.examples[index % Self.examples.count]
        // A masked card says nothing about its item, not even its type.
        let type = masked ? .other : record.type
        let title = masked ? "••••••••••" : Self.title(record)
        let selected = index == 0
        let pinned = record.pinned
        let amber = ClipActionButton.amber(scheme)
        let font = ContentTypography(settings).font(at: 11.5, monospaced: type == .code || type == .data)
        let shape = RoundedRectangle(cornerRadius: 9)
        // Code and data take the colors they have in History.
        let text = type == .code || type == .data
            ? Text(HistoryMatch.styled(title, needle: "", syntax: PreviewText.language(title))) : Text(title)
        return VStack(alignment: .leading, spacing: 5) {
            if type == .image || type == .video {
                SampleArtwork(movie: type == .video)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                    .accessibilityLabel(title)
                    .overlay(alignment: .topTrailing) {
                        if index < 9 { QuickNumberBadge(number: index + 1, overMedia: true).offset(x: 1, y: -1) }
                    }
            } else if settings.quickStripShowsIcons {
                HStack {
                    ClipCategoryChip(type: type, size: 22)
                    Spacer()
                    if index < 9 { QuickNumberBadge(number: index + 1) }
                }
                text.font(font).lineSpacing(1).lineLimit(2).padding(.top, 3)
            } else {
                text.font(font).lineLimit(4)
                    .padding(.trailing, index < 9 ? 21 : 0)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .topTrailing) {
                        if index < 9 { QuickNumberBadge(number: index + 1) }
                    }
            }
            HStack {
                if !masked {
                    Text(ClipTimeLabel.duration(Double(record.minutes) * 60, compact: true))
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                RecordPinGlyph(filled: pinned)
                    .foregroundStyle(pinned ? amber : Color.secondary)
                    .frame(width: 20, height: 20)
                    .background(pinned ? amber.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 5))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .padding(8)
        .frame(width: StripLayout.card.width, height: StripLayout.card.height)
        .background(selected ? palette.selection : palette.subtle)
        .background { PaperNestFill(role: \.plate) }
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(selected ? Color.accentColor : palette.edge, lineWidth: selected ? 2 : 1)
        }
    }
}
#endif
