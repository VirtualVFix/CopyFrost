// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

public struct QuickStripView: View {
    @ObservedObject var viewModel: HistoryPanelViewModel
    @ObservedObject private var drag: ClipReorder
    private let onCustomExpiration: ((HistoryRow) -> Void)?
    @State private var edges = StripEdges()

    public static let cellCount = 9
    public static let fullSize = CGSize(width: 520, height: 560)
    public static let paneWidth: CGFloat = 379
    public static let fullWithPaneSize = CGSize(width: 720, height: 560)
    public static let stripSize = CGSize(width: 1040, height: 174)
    static let cardHeight: CGFloat = 114

    public static func size(rows: Int) -> CGSize {
        let additional = CGFloat(min(4, max(1, rows)) - 1) * (cardHeight + 8)
        return CGSize(width: stripSize.width, height: stripSize.height + additional)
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
        VStack(alignment: .leading, spacing: 6) {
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
                    Label(horizontal ? "1 row" : "\(viewModel.settings.quickStripRows) rows",
                          systemImage: "slider.horizontal.3")
                }
                .fixedSize().controlSize(.small)
                .accessibilityLabel("Quick strip layout")
                .accessibilityIdentifier("strip.layout")
                Button {
                    viewModel.expandToFull()
                } label: {
                    Text("Full history")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 5).frame(height: 22)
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
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: Self.stripSize.width, maxHeight: Self.size(rows: viewModel.settings.quickStripRows).height)
        .background { HistorySurface() }
    }

    @ViewBuilder private var emptyState: some View {
        switch viewModel.loadState {
        case .loading: ProgressView("Loading history…")
        case .loaded: Text("No recent clips")
        case .failed:
            HStack {
                Text("Couldn’t load history")
                Button("Try again") { Task { await viewModel.reload() } }
            }
        }
    }

    private var cells: some View {
        let ids = viewModel.stripRows.map(\.id)
        return ScrollViewReader { proxy in
            ScrollView(horizontal ? .horizontal : .vertical, showsIndicators: false) {
                if horizontal {
                    LazyHStack(spacing: 8) {
                        cards(ids: ids)
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 102), spacing: 8)], spacing: 8) {
                        cards(ids: ids)
                    }
                }
            }
            .onScrollGeometryChange(for: StripEdges.self) { geometry in
                StripEdges(visible: geometry.visibleRect, content: geometry.contentSize, horizontal: horizontal)
            } action: { _, latest in edges = latest }
            .overlay {
                if edges.before { edgeCue(before: true) }
                if edges.after { edgeCue(before: false) }
            }
            .modifier(ReorderRegion(drag: drag, ids: ids, proxy: proxy, horizontal: horizontal,
                                    enabled: !viewModel.isMaskedForRecording && viewModel.hasCurrentResults,
                                    move: { viewModel.moveRow(id: $0, to: $1) }))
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
                .frame(width: horizontal ? 106 : nil, height: Self.cardHeight)
                .reorderItem(row.id, ids: ids, drag: drag, horizontal: true)
                .onAppear {
                    if row.id == ids.last && viewModel.hasMoreRows { viewModel.loadMore() }
                }
        }
    }

    private func edgeCue(before: Bool) -> some View {
        let direction = horizontal ? (before ? "left" : "right") : (before ? "up" : "down")
        let start: UnitPoint = horizontal ? .leading : .top
        let end: UnitPoint = horizontal ? .trailing : .bottom
        let alignment: Alignment = horizontal ? (before ? .leading : .trailing) : (before ? .top : .bottom)
        return LinearGradient(colors: [Color(nsColor: .windowBackgroundColor), .clear],
                              startPoint: before ? start : end, endPoint: before ? end : start)
            .frame(width: horizontal ? 24 : nil, height: horizontal ? nil : 22)
            .overlay {
                Image(systemName: "chevron.\(direction)").font(.caption.bold())
                    .frame(width: 23, height: 23)
                    .background(.regularMaterial, in: Circle())
                    .overlay { Circle().strokeBorder(.secondary.opacity(0.35)) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct StripEdges: Equatable {
    var before = false
    var after = false

    init() {}

    init(visible: CGRect, content: CGSize, horizontal: Bool) {
        let length = horizontal ? content.width : content.height
        guard length > (horizontal ? visible.width : visible.height) + 1 else { return }
        before = (horizontal ? visible.minX : visible.minY) > 1
        after = (horizontal ? visible.maxX : visible.maxY) < length - 1
    }
}

private struct StripCell: View {
    let row: HistoryRow
    @ObservedObject var viewModel: HistoryPanelViewModel
    let drag: ClipReorder

    private var selected: Bool { viewModel.selectedID == row.id }
    private var revealed: Bool { viewModel.isRevealed(row.id) }
    private var masked: Bool { viewModel.isMaskedForRecording && !revealed }
    private var proxy: String? { row.proxyLabel(masked: masked) }
    private var thumbnail: Bool {
        row.showsThumbnail(enabled: true, masked: masked)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            VStack(alignment: .leading, spacing: 4) {
                if thumbnail && row.primaryType != .music {
                    let hasLabel = proxy != nil || (!row.pinned && row.expiresAt != nil)
                    ClipThumbnail(row: row, height: hasLabel ? 52 : 69, provider: { await viewModel.thumbnail(for: $0) },
                                  showFallbackIcon: viewModel.settings.quickStripShowsIcons, strip: true)
                        .id(row.revision)
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .topTrailing) {
                            if let number = row.shortcutDigit {
                                QuickNumberBadge(number: number, overMedia: true).padding(4)
                            }
                        }
                } else {
                    HStack(spacing: 3) {
                        if viewModel.settings.quickStripShowsIcons && !masked && !row.isProtected && !row.unreadable {
                            ClipCategoryChip(type: row.primaryType, size: 21)
                        }
                        Spacer()
                        if let number = row.shortcutDigit { QuickNumberBadge(number: number) }
                    }.frame(height: 21)
                    ClipCaption(row: row, masked: masked, revealedText: viewModel.revealedContent[row.id],
                                fragments: viewModel.rowMaskFragments(row), fontSize: 11.5)
                }
                Spacer(minLength: 0)
                if let proxy {
                    ProxyBadge(label: proxy, unavailable: row.originalUnavailable)
                } else if !masked && !row.pinned, let expiry = row.expiresAt {
                    DeadlineText(expiresAt: expiry).font(.system(size: 10)).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: activate)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(clipAccessibilityLabel(row, masked: masked, number: row.shortcutDigit))
            .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            .accessibilityAction { activate() }
            HStack(spacing: 3) {
                if viewModel.isMaskedForRecording || row.isProtected {
                    RevealButton(revealed: revealed) {
                        if !drag.blocksActivation { viewModel.toggleReveal(rowID: row.id) }
                    }
                        .disabled(row.unreadable)
                } else if row.isAvailable {
                    RelativeAgeText(capturedAt: row.lastSeenAt ?? row.capturedAt, short: true)
                        .font(.system(size: 10)).lineLimit(1).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                ClipActionButton(symbol: row.pinned ? "pin.fill" : "pin", title: row.pinned ? "Unpin" : "Pin",
                                 emphasized: row.pinned) {
                    if !drag.blocksActivation { viewModel.togglePin(rowID: row.id) }
                }
            }
        }
        .padding(7)
        .background(selected ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: 9))
        .overlay {
            RoundedRectangle(cornerRadius: 9)
                .stroke(selected ? Color.accentColor : Color.secondary.opacity(0.16))
                .allowsHitTesting(false)
        }
    }

    private func activate() {
        guard !drag.blocksActivation, !row.unreadable else { return }
        if row.originalUnavailable {
            if proxy != nil { viewModel.relinkProxy(rowID: row.id) }
        } else {
            viewModel.pasteRow(id: row.id, asPlainText: false)
        }
    }
}
#endif
