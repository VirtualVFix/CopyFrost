// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

/// AppKit and SwiftUI must wrap at the same width, including after a display change.
struct StripLayout: Layout, Equatable {
    static let singleRow = CGSize(width: 1010, height: 174)
    static let margin: CGFloat = 14
    static let spacing: CGFloat = 7
    static let minimumCardWidth: CGFloat = 100
    static let cardHeight: CGFloat = 114
    static let peek: CGFloat = 27

    let limit: Int
    let itemCount: Int

    static func height(rows: Int, overflowing: Bool) -> CGFloat {
        let rows = min(4, max(1, rows))
        let extra = CGFloat(rows - 1) * (cardHeight + spacing)
        return singleRow.height + extra + (rows > 1 && overflowing ? peek : 0)
    }

    func size(fitting available: CGSize) -> CGSize {
        let width = min(available.width, Self.singleRow.width)
        let usable = max(0, width - 2 * Self.margin)
        let columns = max(1, Int((usable + Self.spacing) / (Self.minimumCardWidth + Self.spacing)))
        let maximum = min(4, max(1, limit))
        let occupied = 1 + (max(1, itemCount) - 1) / columns
        let height = Self.height(rows: min(maximum, occupied), overflowing: occupied > maximum)
        return CGSize(width: width, height: min(available.height, height))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        size(fitting: CGSize(width: proposal.width ?? Self.singleRow.width, height: proposal.height ?? .infinity))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            view.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
        }
    }
}

public struct QuickStripView: View {
    @ObservedObject var viewModel: HistoryPanelViewModel
    @ObservedObject private var drag: ClipReorder
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    private let onCustomExpiration: ((HistoryRow) -> Void)?
    @State private var edges = StripEdges()
    @State private var viewport: CGSize = .zero
    @State private var position = ScrollPosition(idType: UUID.self)

    public static let cellCount = 9
    public static let fullSize = CGSize(width: 520, height: 560)
    public static let paneWidth: CGFloat = 379
    public static let fullWithPaneSize = CGSize(width: 720, height: 560)
    public static let stripSize = StripLayout.singleRow

    /// Maximum viewport for callers measuring a fully populated, overflowing strip.
    public static func size(rows: Int) -> CGSize {
        CGSize(width: stripSize.width, height: StripLayout.height(rows: rows, overflowing: true))
    }

    public init(viewModel: HistoryPanelViewModel) {
        self.init(viewModel: viewModel, drag: ClipReorder())
    }

    init(viewModel: HistoryPanelViewModel, drag: ClipReorder,
         onCustomExpiration: ((HistoryRow) -> Void)? = nil) {
        self.onCustomExpiration = onCustomExpiration
        self.viewModel = viewModel
        self.drag = drag
    }

    private var horizontal: Bool { viewModel.settings.quickStripRows <= 1 }

    public var body: some View {
        StripLayout(limit: viewModel.settings.quickStripRows, itemCount: viewModel.stripRows.count) {
            content
                .padding(.horizontal, StripLayout.margin)
                .padding(.vertical, 12)
        }
        .background { HistorySurface(strip: true) }
        .overlay {
            RoundedRectangle(cornerRadius: 11)
                .strokeBorder(edgeBorder, lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Recent clips").font(.system(size: 13, weight: .semibold))
                ShortcutHint(binding: viewModel.settings.shortcuts[.numbered].label,
                             action: viewModel.settings.autoPasteEnabled ? "Paste" : "Copy")
                if viewModel.isRecordingDetected {
                    Label("Screen recording detected", systemImage: "record.circle").foregroundStyle(.orange)
                }
                if viewModel.isMaskedForRecording { Text("Masked").foregroundStyle(.secondary) }
                Spacer()
                Menu {
                    Picker("Row limit", selection: viewModel.settingsBinding.quickStripRows) {
                        Text("One row").tag(1)
                        ForEach(2...4, id: \.self) { Text("Up to \($0) rows").tag($0) }
                    }
                    Toggle("Show item icons", isOn: viewModel.settingsBinding.quickStripShowsIcons)
                } label: {
                    Label(horizontal ? "One row" : "Up to \(viewModel.settings.quickStripRows) rows",
                          systemImage: "slider.horizontal.3")
                        .font(.system(size: 11.5))
                        .padding(.horizontal, 7).frame(height: 24)
                        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Quick strip layout")
                .accessibilityIdentifier("strip.layout")
                Button {
                    viewModel.expandToFull()
                } label: {
                    HStack(spacing: 5) {
                        Text("Full history").font(.system(size: 13, weight: .medium))
                        if let binding = GlobalHotkey.historyLabel { ShortcutHint(binding: binding) }
                    }
                    .frame(height: 24)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .accessibilityLabel("Show full history")
                .accessibilityIdentifier("strip.openHistory")
            }
            .font(.caption)
            if viewModel.stripRows.isEmpty {
                emptyState.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                cells
            }
        }
    }

    @ViewBuilder private var emptyState: some View {
        switch viewModel.loadState {
        case .loading: ProgressView("Loading history…")
        case .loaded: Text("No recent clips")
        case .failed:
            HStack {
                Text("Couldn’t load history")
                Button("Try again") { Task { await viewModel.reload() } }
                    .buttonStyle(ReviewButtonStyle(compact: true))
            }
        }
    }

    private var cells: some View {
        let ids = viewModel.stripRows.map(\.id)
        return ScrollViewReader { proxy in
            ScrollView(horizontal ? .horizontal : .vertical, showsIndicators: false) {
                if horizontal {
                    LazyHStack(spacing: StripLayout.spacing) {
                        cards(ids: ids)
                    }
                    .scrollTargetLayout()
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: StripLayout.minimumCardWidth),
                                                 spacing: StripLayout.spacing)], spacing: StripLayout.spacing) {
                        cards(ids: ids)
                    }
                    .scrollTargetLayout()
                }
            }
            .scrollPosition($position)
            .onScrollGeometryChange(for: StripEdges.self) { geometry in
                StripEdges(visible: geometry.visibleRect, content: geometry.contentSize, horizontal: horizontal)
            } action: { _, latest in edges = latest }
            .mask { overflowMask }
            .overlay {
                if edges.before { edgeCue(before: true) }
                if edges.after { edgeCue(before: false) }
            }
            .modifier(ReorderRegion(drag: drag, ids: ids, proxy: proxy, horizontal: horizontal,
                                    enabled: !viewModel.isMaskedForRecording && viewModel.hasCurrentResults,
                                    move: { viewModel.moveRow(id: $0, to: $1) }))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
            .task(id: viewport) {
                guard viewport != .zero, let id = viewModel.selectedID, ids.first != id else { return }
                await Task.yield()
                guard !Task.isCancelled, !drag.dragging, !viewModel.isPanelHidden,
                      viewModel.selectedID == id else { return }
                proxy.scrollTo(id)
            }
            .onChange(of: viewModel.selectedID) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    private func cards(ids: [UUID]) -> some View {
        ForEach(viewModel.stripRows) { row in
            StripCell(row: row, viewModel: viewModel, drag: drag)
                .contextMenu {
                    RowContextMenuContent(row: row, viewModel: viewModel,
                                          onCustomExpiration: onCustomExpiration.map { callback in { callback(row) } })
                }
                .frame(width: horizontal ? 98 : nil, height: StripLayout.cardHeight)
                .reorderItem(row.id, ids: ids, drag: drag, horizontal: true)
                .onAppear {
                    if row.id == ids.last && viewModel.hasMoreRows { viewModel.loadMore() }
                }
        }
    }

    private var overflowMask: some View {
        GeometryReader { proxy in
            let length = horizontal ? proxy.size.width : proxy.size.height
            // Both axes fade over 36 points, independent of the smaller vertical page overlap.
            let fade = min(0.5, 36 / max(1, length))
            LinearGradient(stops: [
                .init(color: edges.before ? .clear : .black, location: 0),
                .init(color: .black, location: fade),
                .init(color: .black, location: 1 - fade),
                .init(color: edges.after ? .clear : .black, location: 1)
            ], startPoint: horizontal ? .leading : .top, endPoint: horizontal ? .trailing : .bottom)
        }
    }

    private var edgeBorder: Color {
        if contrast == .increased { return .primary }
        return scheme == .dark ? .white.opacity(0.18) : Color(red: 21/255, green: 39/255, blue: 71/255).opacity(0.22)
    }

    private func edgeCue(before: Bool) -> some View {
        let direction = horizontal ? (before ? "left" : "right") : (before ? "up" : "down")
        let alignment: Alignment = horizontal ? (before ? .leading : .trailing) : (before ? .top : .bottom)
        let plate = scheme == .dark
            ? Color(red: 34/255, green: 34/255, blue: 40/255)
            : Color(red: 244/255, green: 244/255, blue: 247/255)
        return Button {
            let offset = edges.page(before: before)
            if horizontal { position.scrollTo(x: offset) } else { position.scrollTo(y: offset) }
        } label: {
            Image(systemName: "chevron.\(direction)")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.primary)
                .frame(width: 26, height: 26)
                .background {
                    Circle().fill(plate)
                        .shadow(color: .black.opacity(scheme == .dark ? 0.4 : 0.22), radius: 3, y: 1)
                }
                .overlay { Circle().strokeBorder(edgeBorder) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(before ? "Previous clips" : "Next clips")
        .accessibilityIdentifier(before ? "strip.previous" : "strip.next")
        .padding(horizontal ? .horizontal : .vertical, horizontal ? 1 : 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }
}

struct StripEdges: Equatable {
    var before = false
    var after = false
    private var offset: CGFloat = 0
    private var step: CGFloat = 0
    private var end: CGFloat = 0

    init() {}

    init(visible: CGRect, content: CGSize, horizontal: Bool) {
        let length = horizontal ? content.width : content.height
        let viewport = horizontal ? visible.width : visible.height
        guard length > viewport + 1 else { return }
        offset = horizontal ? visible.minX : visible.minY
        end = length - viewport
        step = max(1, viewport - (horizontal ? 36 : StripLayout.peek))
        before = offset > 1
        after = offset < end - 1
    }

    func page(before: Bool) -> CGFloat {
        min(end, max(0, offset + (before ? -step : step)))
    }
}

private struct StripCell: View {
    let row: HistoryRow
    @ObservedObject var viewModel: HistoryPanelViewModel
    let drag: ClipReorder
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var tileShadow: Color { .black.opacity(scheme == .dark ? 0.4 : 0.2) }
    private var cardInk: Color { scheme == .dark ? .white : Color(red: 34/255, green: 41/255, blue: 65/255) }

    private var selected: Bool { viewModel.selectedID == row.id }
    private var revealed: Bool { viewModel.isRevealed(row.id) }
    private var masked: Bool { viewModel.isMaskedForRecording && !revealed }
    private var proxy: String? { row.proxyLabel(masked: masked) }
    private var thumbnail: Bool {
        row.showsThumbnail(enabled: true, masked: masked)
    }
    private var remaining: Date? {
        guard !masked, !row.pinned, let expiry = row.expiresAt,
              row.isProtected || expiry.timeIntervalSinceNow <= 600 else { return nil }
        return expiry
    }

    var body: some View {
        let target = viewModel.actionTarget(for: row)
        VStack(alignment: .leading, spacing: 3) {
            VStack(alignment: .leading, spacing: 6) {
                if thumbnail && row.primaryType != .music {
                    let hasLabel = proxy != nil || remaining != nil
                    ClipThumbnail(row: row, height: hasLabel ? 52 : 69, provider: { await viewModel.thumbnail(for: $0) },
                                  generation: viewModel.thumbnailGeneration,
                                  showFallbackIcon: viewModel.settings.quickStripShowsIcons, strip: true)
                        .id(row.revision)
                        .shadow(color: tileShadow, radius: 1, y: 1)
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .topTrailing) {
                            if let number = row.shortcutDigit {
                                QuickNumberBadge(number: number, overMedia: true).padding(4)
                            }
                        }
                } else if !viewModel.settings.quickStripShowsIcons && !masked {
                    ClipCaption(row: row, masked: false, revealedText: viewModel.revealedContent[row.id],
                                fragments: viewModel.rowMaskFragments(row), fontSize: 11.5, lines: 4)
                        .environment(\.contentTypography, ContentTypography(viewModel.settings))
                        .padding(.trailing, row.shortcutDigit == nil ? 0 : 21)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .topTrailing) {
                            if let number = row.shortcutDigit { QuickNumberBadge(number: number) }
                        }
                } else {
                    HStack(spacing: 3) {
                        if !masked && !row.unreadable {
                            ClipCategoryChip(type: row.isProtected ? .credential : row.primaryType, size: 22)
                                .shadow(color: tileShadow, radius: 1.5, y: 1)
                        }
                        Spacer()
                        if let number = row.shortcutDigit { QuickNumberBadge(number: number) }
                    }.frame(height: 22)
                    ClipCaption(row: row, masked: masked, revealedText: viewModel.revealedContent[row.id],
                                fragments: viewModel.rowMaskFragments(row), fontSize: 11.5)
                        .environment(\.contentTypography, ContentTypography(viewModel.settings))
                }
                Spacer(minLength: 0)
                if let proxy {
                    ProxyBadge(label: proxy, unavailable: row.originalUnavailable, deleted: row.fileAvailability == .deleted)
                        .lineLimit(1)
                } else if let expiry = remaining {
                    DeadlineText(expiresAt: expiry).font(.system(size: 10)).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
            .onTapGesture { activate(target) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(clipAccessibilityLabel(row, masked: masked, number: row.shortcutDigit))
            .accessibilityIdentifier("strip.row.\(row.shortcutDigit.map(String.init) ?? "unnumbered")")
            .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            .accessibilityAction { activate(target) }
            HStack(spacing: 3) {
                if row.canRevealInRow(recording: viewModel.isMaskedForRecording) {
                    RevealButton(revealed: revealed) {
                        if !drag.blocksActivation { viewModel.toggleReveal(target) }
                    }
                    .accessibilityIdentifier("strip.row.reveal")
                } else if row.isAvailable && !viewModel.isMaskedForRecording && !row.isProtected {
                    RelativeAgeText(capturedAt: row.lastSeenAt ?? row.capturedAt, short: true)
                        .font(.system(size: 10)).lineLimit(1).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button {
                    if !drag.blocksActivation && viewModel.permits(target) { viewModel.togglePin(rowID: row.id) }
                } label: {
                    Image(systemName: row.pinned ? "pin.fill" : "pin")
                        .rotationEffect(.degrees(36))
                        .foregroundStyle(row.pinned ? Color.orange : Color.secondary)
                }
                .buttonStyle(ReviewIconStyle(size: 20))
                .background(row.pinned ? Color.orange.opacity(0.15) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 5))
                .accessibilityLabel(row.pinned ? "Unpin" : "Pin")
                .help(row.pinned ? "Unpin" : "Pin")
            }
        }
        .padding(8)
        .background {
            RoundedRectangle(cornerRadius: 9)
                .fill(selected ? Color.accentColor.opacity(scheme == .dark ? 0.21 : 0.125) : cardInk.opacity(0.055))
                .shadow(color: tileShadow, radius: 2, y: 1)
        }
        .overlay {
            let border = cardInk.opacity(contrast == .increased ? 0.45 : scheme == .dark ? 0.105 : 0.13)
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(selected ? Color.accentColor : border)
                .allowsHitTesting(false)
        }
    }

    private func activate(_ target: RowActionTarget) {
        guard !drag.blocksActivation, !row.unreadable, viewModel.permits(target) else { return }
        if row.originalUnavailable {
            if proxy != nil { viewModel.relinkProxy(rowID: row.id) }
        } else {
            viewModel.pasteRow(id: row.id, asPlainText: false)
        }
    }
}
#endif
