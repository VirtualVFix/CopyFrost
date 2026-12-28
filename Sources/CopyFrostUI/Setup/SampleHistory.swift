// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI

/// A picture of live views. Tab, clicks, the pointer and VoiceOver stop at its edge,
/// and its buttons keep their enabled look, which `disabled` would take away.
struct StillPicture<Content: View>: NSViewRepresentable {
    let content: Content

    final class Host: NSHostingView<Content> {
        override var acceptsFirstResponder: Bool { false }
        override var canBecomeKeyView: Bool { false }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func isAccessibilityElement() -> Bool { false }
        override func accessibilityChildren() -> [Any]? { [] }
    }

    func makeNSView(context: Context) -> Host {
        let host = Host(rootView: content)
        host.sizingOptions = []
        host.clipsToBounds = false
        return host
    }

    func updateNSView(_ host: Host, context: Context) { host.rootView = content }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Host, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: SetupSampleWindow.size)
    }
}

/// History as the draft would show it, drawn from History's own parts and made-up copies.
struct SampleHistory: View {
    let snapshot: SetupSnapshot
    let scene: SampleHistoryScene
    let canPaste: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        StillPicture(content: ScaledSample(canvas: scene.layout == .strip ? Self.stripCanvas : SetupSampleWindow.size) {
            Group {
                if scene.layout == .strip {
                    let fit = SampleStripWindow.fitting(rows: snapshot.settings.quickStripRows, in: Self.stripCanvas)
                    SampleStripWindow(settings: snapshot.settings, columns: fit.columns, rows: fit.rows,
                                      scale: fit.scale, masked: scene.masked, canPaste: canPaste)
                        .frame(maxHeight: .infinity)
                } else {
                    SampleHistoryWindow(settings: snapshot.settings, scene: scene, canPaste: canPaste,
                                        pasteOnClick: snapshot.pasteOnClick)
                        .frame(width: SetupSampleWindow.size.width, height: SetupSampleWindow.size.height)
                        .sampleWindow()
                }
            }
            .allowsHitTesting(false)
            // The draft's appearance shows here first, so System needs the desktop's scheme, not the window's.
            .paperNestAppearance(snapshot.settings.appAppearance)
            .environment(\.colorScheme, CopyFrostAppearance.shared.systemScheme ?? scheme)
        })
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(scene.spoken)
        .accessibilityIdentifier("setup.preview.sample")
    }

    /// The strip has no window to match, so its canvas takes the shape of the whole ground.
    nonisolated static let stripCanvas = CGSize(width: 792, height: 557)
}

extension SampleRecord {
    /// A row like the ones History reads from its store.
    func row(number: Int, opened: Date, movie: SampleHistoryScene.MoviePath) -> HistoryRow {
        let hidden = type == .credential
        let isFile = [.image, .video, .music, .file].contains(type)
        let availability: FileAvailability? = id != "movie" || movie == .copy ? nil : movie == .proxy ? .available : .unavailable
        return HistoryRow(
            id: Self.uuid(id), primaryType: type, sourceBundleID: nil, sourceAppName: source.isEmpty ? nil : source,
            capturedAt: opened.addingTimeInterval(-60 * Double(minutes)), expiresAt: nil, pinned: pinned, redacted: hidden,
            byteSize: bytes, preview: hidden ? "" : (text ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " "),
            labels: [], fileName: isFile ? name : nil, hasPlainText: text != nil, quickNumber: number,
            revision: Self.uuid(id), fileAvailability: availability, hasFileURL: type == .file,
            referenceName: isFile ? name : nil
        )
    }

    private static func uuid(_ id: String) -> UUID {
        let place = UInt8((all + extras).firstIndex { $0.id == id } ?? 0)
        return UUID(uuid: (0, 0, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, place))
    }
}

private struct SampleHistoryWindow: View {
    let settings: AppSettings
    let scene: SampleHistoryScene
    let canPaste: Bool
    let pasteOnClick: Bool
    /// Ages count from here, so they don't start again with every change of the draft.
    @State private var opened = Date()
    @State private var viewport = FilterViewport()
    @Environment(\.paperNestPalette) private var palette

    private static let listWidth: CGFloat = 350

    private var side: Bool { scene.layout == .side }
    private var pastes: Bool { settings.pastes(allowed: canPaste) }
    private var verb: String { pastes ? String(localized: "Paste") : String(localized: "Copy") }

    /// A long list scrolls just far enough to show the selected row near its top.
    private var rows: ArraySlice<(offset: Int, element: SampleRecord)> {
        let all = Array(scene.records.enumerated())
        let place = all.firstIndex { $0.element.id == scene.selected.id } ?? 0
        return all.dropFirst(place > 4 ? place - 2 : 0).prefix(10)
    }

    private func row(_ record: SampleRecord, _ offset: Int = 0) -> HistoryRow {
        record.row(number: offset + 1, opened: opened, movie: scene.moviePath)
    }

    var body: some View {
        VStack(spacing: 0) {
            search
            Divider()
            if scene.masked {
                RecordingWarning(detected: false, masked: true, onSettings: {}, onMaskingOff: {})
            } else {
                filters
                Divider()
            }
            HStack(spacing: 0) {
                list.frame(width: side ? Self.listWidth : nil)
                if side {
                    Rectangle().fill(Color(nsColor: .separatorColor)).frame(width: 1)
                    preview(peek: false).background { PaperNestFill(role: \.preview) }
                }
            }
            .frame(maxHeight: .infinity)
            Divider()
            footer
        }
        .environment(\.contentTypography, ContentTypography(settings))
    }

    private var search: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").frame(width: 16)
                Text("Search history…").font(.system(size: 13.5))
                Spacer(minLength: 0)
                if !scene.masked { ShortcutHint(binding: settings.shortcuts[.find].label) }
            }
            .foregroundStyle(.secondary)
            .historySearchField()
            Button {} label: { Image(systemName: "slider.horizontal.3") }.buttonStyle(ReviewIconStyle())
            Button {} label: { Image(systemName: "xmark") }.buttonStyle(ReviewIconStyle())
        }
        .font(.system(size: 13))
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
    }

    private var pills: some View {
        ForEach(scene.chips, id: \.filter) { chip in
            CategoryPill(filter: chip.filter, isSelected: chip.filter == scene.filter, count: chip.count) {}
                .id(chip.filter)
        }
    }

    private var filters: some View {
        HStack(alignment: .top, spacing: 7) {
            FilterSetLabel(name: scene.filterSet).fixedSize().padding(.vertical, 3)
            if settings.wrapFilters {
                FilterFlowLayout { pills }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3)
            } else {
                HStack(spacing: 4) {
                    if viewport.before { FilterPageGlyph(forward: false) }
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 4) { pills }.padding(.vertical, 3)
                        }
                        .frame(height: 31)
                        .onScrollGeometryChange(for: FilterViewport.self) { geometry in
                            FilterViewport(offset: geometry.visibleRect.minX, width: geometry.visibleRect.width,
                                           contentWidth: geometry.contentSize.width)
                        } action: { _, latest in viewport = latest }
                        .onChange(of: scene.filter, initial: true) { _, filter in proxy.scrollTo(filter, anchor: .center) }
                    }
                    if viewport.after { FilterPageGlyph(forward: true) }
                }
            }
            AllFiltersGlyph().padding(.vertical, 3)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var list: some View {
        Color.clear.overlay(alignment: .top) {
            VStack(spacing: 0) {
                ForEach(rows, id: \.element.id) { offset, record in
                    let selected = record.id == scene.selected.id
                    let peek = selected && scene.layout == .peek
                    HistoryRowView(row: row(record, offset), isSelected: selected, isMasked: scene.masked,
                                   density: settings.rowDensity, typography: ContentTypography(settings),
                                   typeIndicator: settings.typeIndicator, quickNumber: offset < 9 ? offset + 1 : nil,
                                   inlineActions: settings.inlineActions, rowButtons: settings.historyRowButtons,
                                   thumbnailProvider: { item in
                                       ImageRenderer(content: SampleArtwork(movie: item.primaryType == .video,
                                                                            play: false)).nsImage
                                   }, thumbnails: settings.showImageThumbnails, pasteOnClick: pasteOnClick,
                                   autoPasteEnabled: pastes, recordingMaskEnabled: scene.masked)
                        .background { if selected { PaperNestFill(role: \.selection) } }
                    RowSeparator(continuesLine: peek)
                    if peek {
                        preview(peek: true)
                            .fixedSize(horizontal: false, vertical: true)
                            .background { PaperNestFill(role: \.preview) }
                            .overlay(alignment: .leading) { HistorySelection.accent.frame(width: 3) }
                        Divider()
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .clipped()
    }

    @ViewBuilder private func preview(peek: Bool) -> some View {
        let record = scene.selected
        VStack(spacing: 0) {
            if !peek {
                header(record)
                Divider()
            }
            SamplePreview(record: record, row: row(record), masked: scene.masked, missing: isMissing(record), peek: peek,
                          rendersMarkdown: settings.renderMarkdown)
                .padding(.horizontal, 16).padding(.top, peek ? 12 : 15).padding(.bottom, peek ? 0 : 15)
                .frame(maxWidth: .infinity, maxHeight: peek ? nil : .infinity, alignment: .topLeading)
                .clipped()
            if record.type != .credential, !isMissing(record) {
                if !peek { Divider() }
                actions(record, peek: peek)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let menu = scene.menu {
                TransformMenuCard(title: scene.menuTitle, items: menu).padding(.trailing, 13).padding(.bottom, 52)
            }
        }
    }

    private func isMissing(_ record: SampleRecord) -> Bool { record.id == "movie" && scene.moviePath == .missing }

    private func header(_ record: SampleRecord) -> some View {
        let item = row(record)
        return PreviewHeader(title: scene.masked ? String(localized: "Masked record") : record.heading) {
            ClipCategoryChip(type: scene.masked ? .credential : record.type, size: 28, hidden: scene.masked)
        } detail: {
            if scene.masked {
                Text("Reveal to view this item").font(.system(size: 11.5)).foregroundStyle(.secondary)
            } else if record.type != .credential {
                PreviewOrigin(row: item)
            }
        } tools: {
            if scene.masked {
                icon("eye")
            } else if record.type != .credential {
                if item.canEditInline { icon("pencil") }
                icon("square.and.arrow.down")
                icon("info.circle")
            }
            icon("ellipsis")
        }
    }

    private func icon(_ symbol: String) -> some View {
        Button {} label: { Image(systemName: symbol) }.buttonStyle(ReviewIconStyle())
    }

    @ViewBuilder private func actions(_ record: SampleRecord, peek: Bool) -> some View {
        PreviewActionLayout {
            if !pasteOnClick {
                Button {} label: { Label(verb, systemImage: pastes ? "return" : "doc.on.doc") }
                    .buttonStyle(ReviewButtonStyle.previewDelivery).disabled(scene.masked)
            }
            if !scene.masked {
                if record.text != nil {
                    Button(pastes ? String(localized: "Paste as text") : String(localized: "Copy as text")) {}.buttonStyle(ReviewButtonStyle.previewPlain)
                }
                Button {} label: { PreviewTransformLabel() }.buttonStyle(ReviewButtonStyle.previewTransform)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, peek ? 16 : 13)
        .padding(.vertical, 11)
    }

    private var footer: some View {
        let keys = settings.shortcuts
        let delivers = !scene.masked && scene.selected.type != .credential && !isMissing(scene.selected)
        return HStack(spacing: side ? 12 : 6) {
            HStack(spacing: 3) {
                ShortcutHint(binding: "↑")
                ShortcutHint(binding: "↓", action: String(localized: "Select"))
            }
            if delivers {
                ShortcutHint(binding: keys[.paste].label, action: verb)
                if scene.selected.text != nil { ShortcutHint(binding: keys[.plain].label, action: String(localized: "As text")) }
            }
            if !side { ShortcutHint(binding: keys[.peek].label, action: String(localized: "Peek")) }
            if delivers { ShortcutHint(binding: keys[.numbered].label) }
            ShortcutHint(binding: keys[.pin].label, action: scene.selected.pinned ? String(localized: "Unpin") : String(localized: "Pin"))
            ShortcutHint(binding: keys[.remove].label, action: String(localized: "Delete"))
            Spacer(minLength: 0)
            if !scene.masked { Text(itemCountLabel(scene.records.count)).fixedSize() }
            ShortcutHint(binding: keys[.actions].label, action: String(localized: "More"))
        }
        .font(.system(size: 11)).foregroundStyle(.secondary)
        .padding(.horizontal, side ? 10 : 8)
        .frame(height: 34)
        .environment(\.tightShortcutHints, !side)
    }
}

extension SampleRecord {
    /// The title History gives the preview of such a copy.
    var heading: String {
        switch type {
        case .credential: String(localized: "Protected item")
        case .text: String(localized: "Text snippet")
        case .color: String(localized: "Color")
        case .code, .data:
            text.flatMap(PreviewText.language).map {
                type == .code ? String(localized: "\($0.name) code") : String(localized: "\($0.name) data")
            } ?? CaptureAnimationCategoryList.settingsLabel(for: type)
        case .image, .video, .music, .file: name
        default: CaptureAnimationCategoryList.settingsLabel(for: type)
        }
    }
}

/// Only the layout step has a Peek, and it always opens the note.
private struct SamplePreview: View {
    let record: SampleRecord
    let row: HistoryRow
    let masked: Bool
    let missing: Bool
    let peek: Bool
    let rendersMarkdown: Bool

    var body: some View {
        if masked {
            message("eye.slash", String(localized: "Record masked"),
                    String(localized: "Only one item can be revealed at a time. A camera or recorder can see what you reveal."), size: 13)
        } else if record.type == .credential {
            message("lock", String(localized: "Protected item"), String(localized: "Reveal it to see what it holds."))
        } else if missing {
            message("questionmark.folder", String(localized: "Original unavailable"),
                    String(localized: "Find the file again to use this item."))
        } else {
            VStack(alignment: .leading, spacing: 12) {
                content
                if !peek { summary }
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch record.type {
        case .image, .video:
            Color.clear.aspectRatio(16 / 10, contentMode: .fit)
                .overlay {
                    GeometryReader { area in
                        SampleArtwork(movie: record.type == .video, size: area.size)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Spacer(minLength: 0)
        case .music, .file:
            VStack(spacing: 10) {
                ClipCategoryChip(type: record.type, size: 58)
                Text(record.name).font(.system(size: 14, weight: .semibold))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .color:
            RoundedRectangle(cornerRadius: 9).fill(record.text.flatMap(PreviewText.swatch) ?? .clear)
                .overlay {
                    Text(record.text ?? "").font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white).padding(.horizontal, 9).padding(.vertical, 5)
                        .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 6))
                }
                .frame(height: 190)
            Spacer(minLength: 0)
        default:
            let text = record.text ?? ""
            let source = record.type == .code || record.type == .data
            PreviewTextView(source: text, syntax: source ? PreviewText.language(text) : nil,
                            markdown: rendersMarkdown && record.type == .text && PreviewText.markdown(text),
                            openLink: record.type == .link ? {} : nil, openEmbeddedLink: { _ in }, isCode: source)
                .frame(height: peek ? 150 : nil)
        }
    }

    private var summary: some View {
        HStack(spacing: 6) {
            Text(record.format + " · " + PreviewMetadata.size(record.bytes))
            Text("·")
            PreviewRetention(row: row)
        }
        .font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
    }

    private func message(_ symbol: String, _ title: String, _ detail: String, size: CGFloat = 17) -> some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 32, weight: .light)).foregroundStyle(.secondary)
            Text(title).font(.system(size: size, weight: .semibold))
            Text(detail).font(.system(size: 12)).lineSpacing(3).multilineTextAlignment(.center)
                .foregroundStyle(.secondary).frame(maxWidth: 290)
        }
        .frame(maxWidth: .infinity, maxHeight: peek ? nil : .infinity)
        .padding(.bottom, peek ? 12 : 0)
    }
}

/// The open Transform menu. A real menu can't be part of a picture.
private struct TransformMenuCard: View {
    let title: String
    let items: [SampleHistoryScene.MenuItem]
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.dim)
                .padding(.horizontal, 8).frame(height: 24)
            if items.isEmpty {
                line(String(localized: "No pinned transforms"), nil).foregroundStyle(palette.dim)
            }
            ForEach(items) { item in
                line(item.name, item.symbol)
                    .foregroundStyle(item.highlighted ? palette.link : Color.primary)
                    .opacity(item.fits ? 1 : 0.42)
                    .background(item.highlighted ? palette.selection : .clear, in: RoundedRectangle(cornerRadius: 6))
            }
            Divider().padding(.vertical, 4)
            line(String(localized: "All transforms…"), "list.bullet")
            line(String(localized: "Edit pinned transforms…"), "pin")
            line(String(localized: "Switch set…"), "square.stack.3d.up")
        }
        .popupWidth(250, upTo: 340)
        .padding(6)
        .background { palette.plate }
        .clipShape(shape)
        .overlay { shape.strokeBorder(palette.edge) }
        .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
    }

    private func line(_ title: String, _ symbol: String?) -> some View {
        HStack(spacing: 9) {
            if let symbol { Image(systemName: symbol).font(.system(size: 11.5)).frame(width: 16) }
            Text(title).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8).frame(height: 24)
    }
}
#endif
