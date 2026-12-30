// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

struct StripPeekHeight: PreferenceKey {
    static var defaultValue: CGFloat? { nil }
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        value = nextValue() ?? value
    }
}

/// AppKit and SwiftUI must wrap at the same width, including after a display change.
struct StripLayout: Layout, Equatable {
    /// Nine full cards with the native insets. One point less drops a card.
    static let singleRow = CGSize(width: 984, height: 174)
    static let minimumWidth: CGFloat = 348
    /// Narrower strips keep their actions and drop the key hints and the explicit use action.
    static let hintWidth: CGFloat = 440
    static let fade: CGFloat = 38
    static let rowFade: CGFloat = 31
    static let margin: CGFloat = 14
    static let spacing: CGFloat = 7
    static let cardInset: CGFloat = 4
    /// The window edge above the header and below the last block, and the one gap between blocks.
    static let inset: CGFloat = 13
    static let headerHeight: CGFloat = 25
    static let sectionGap: CGFloat = 9
    static let card = CGSize(width: 100, height: 114)
    /// The card's border and the padding inside it.
    static let cardPadding: CGFloat = 9
    static let peek: CGFloat = 27
    /// Assumed until the Peek reports the height of its own content.
    static let previewHeight: CGFloat = 270
    /// Room for the action row and a few lines, kept even on a very low screen.
    static let minimumPeek: CGFloat = 120
    static let previewGap: CGFloat = 9
    static let poster: CGFloat = 218
    static let player: CGFloat = 360

    let limit: Int
    let itemCount: Int
    var expanded = false
    var noticeHeight: CGFloat = 0
    /// Screen recording is detected. A strip wide enough for it shows the notice above the cards.
    var recording = false
    /// What the Peek needs to show all of its content.
    var peekHeight: CGFloat = StripLayout.previewHeight

    var additionalHeight: CGFloat {
        notices(width: Self.singleRow.width) + (expanded ? peekHeight + Self.previewGap : 0)
    }

    /// A narrow strip keeps the header icon instead. Zero is a strip that is not measured yet.
    static func showsRecordingNotice(width: CGFloat) -> Bool { width == 0 || width >= hintWidth }

    private func notices(width: CGFloat) -> CGFloat {
        noticeHeight + (recording && Self.showsRecordingNotice(width: width)
            ? HistoryNoticeLayout.height + Self.sectionGap : 0)
    }

    struct Fit: Equatable {
        var rows: Int
        var overflowing: Bool
        var peek: CGFloat
    }

    /// The Peek grows with its content. Extra card rows give way first, whole rows at a time.
    /// Only then does the Peek stop growing, and its content scrolls above the actions.
    func fit(width: CGFloat, height: CGFloat) -> Fit {
        let occupied = 1 + (max(1, itemCount) - 1) / Self.columns(width: width)
        var rows = min(min(4, max(1, limit)), occupied)
        guard expanded else { return Fit(rows: rows, overflowing: occupied > rows, peek: 0) }
        func cards(_ rows: Int) -> CGFloat {
            Self.height(rows: rows, overflowing: occupied > rows) + notices(width: width) + Self.previewGap
        }
        while rows > 1, cards(rows) + peekHeight > height { rows -= 1 }
        let room = max(Self.minimumPeek, height - cards(rows))
        return Fit(rows: rows, overflowing: occupied > rows, peek: min(peekHeight, room))
    }

    @MainActor static func selectedCard(in model: HistoryPanelViewModel) -> HistoryRow? {
        guard model.displayMode == .strip, model.allowsPeek, let id = model.selectedID,
              let row = model.stripRows.first(where: { $0.id == id }),
              row.isAvailable || (row.originalUnavailable && model.peekedID == id) || model.peeksStatus(row),
              model.permits(model.actionTarget(for: row)) else { return nil }
        return row
    }

    /// The card with the open Peek. It stays while the list behind it reloads, so a draft or a saved edit is not
    /// torn down. Its actions still wait for a current page.
    @MainActor static func peekedCard(in model: HistoryPanelViewModel) -> HistoryRow? {
        guard model.displayMode == .strip, !model.isLocked, !model.isPanelHidden,
              let id = model.peekedID, id == model.selectedID,
              let row = model.stripRows.first(where: { $0.id == id }),
              row.isAvailable || row.originalUnavailable, row.isLive(at: Date()) else { return nil }
        return row
    }

    static func columns(width: CGFloat) -> Int {
        let usable = max(0, width - 2 * margin)
        let count = ((usable + spacing) / (card.width + spacing)).rounded(.down)
        return max(1, Int(exactly: count) ?? 1)
    }

    func verticalStep(width: CGFloat) -> Int {
        let columns = Self.columns(width: width)
        return limit > 1 && itemCount > columns ? columns : 1
    }

    /// A selected card stops clear of the faded edge and the arrow buttons.
    static func selectionMargin(horizontal: Bool) -> CGFloat { horizontal ? fade : rowFade }

    /// Where to scroll from `offset` so that card `index` shows with its margin. Nil while everything fits.
    /// Cards have a fixed size, so this does not wait for a lazy stack to measure itself.
    static func scrollOffset(revealing index: Int, of count: Int, columns: Int, horizontal: Bool,
                             viewport: CGSize, from offset: CGFloat) -> CGFloat? {
        let length = horizontal ? card.width : card.height
        let pitch = length + spacing
        let inset = horizontal ? 0 : cardInset
        let content = CGFloat((count - 1) / columns + 1) * pitch - spacing + 2 * inset
        // A bank barely taller than one card has no room for a margin.
        let margin = !horizontal && viewport.height < card.height + 50 ? 0 : selectionMargin(horizontal: horizontal)
        let edges = StripEdges(visible: CGRect(origin: CGPoint(x: offset, y: offset), size: viewport),
                               content: CGSize(width: content, height: content), horizontal: horizontal)
        return edges.offset(revealing: CGFloat(index / columns) * pitch + inset, length: length, margin: margin)
    }

    static func height(rows: Int, overflowing: Bool) -> CGFloat {
        let rows = min(4, max(1, rows))
        let extra = CGFloat(rows - 1) * (card.height + spacing)
        return singleRow.height + extra + (rows > 1 && overflowing ? peek : 0)
    }

    func size(fitting available: CGSize, preferredWidth: CGFloat = StripLayout.singleRow.width) -> CGSize {
        let width = min(available.width, preferredWidth)
        let fit = fit(width: width, height: available.height)
        let height = Self.height(rows: fit.rows, overflowing: fit.overflowing) + notices(width: width)
            + (expanded ? fit.peek + Self.previewGap : 0)
        return CGSize(width: width, height: min(available.height, height))
    }

    private func measured(width: CGFloat, subviews: Subviews) -> Self {
        guard expanded, subviews.count == 2 else { return self }
        var layout = self
        layout.peekHeight = ceil(subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
        return layout
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0 < .greatestFiniteMagnitude ? $0 : nil } ?? Self.singleRow.width
        return measured(width: width, subviews: subviews)
            .size(fitting: CGSize(width: width, height: proposal.height ?? .infinity), preferredWidth: width)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let cards = subviews.first else { return }
        var cardHeight = bounds.height - 2 * Self.inset
        if expanded, subviews.count == 2 {
            let height = measured(width: bounds.width, subviews: subviews)
                .fit(width: bounds.width, height: bounds.height).peek
            cardHeight -= height + Self.previewGap
            subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.maxY - Self.inset - height), anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: height))
        }
        cards.place(at: CGPoint(x: bounds.minX, y: bounds.minY + Self.inset), anchor: .topLeading,
                    proposal: ProposedViewSize(width: bounds.width, height: max(0, cardHeight)))
    }
}

public struct QuickStripView: View {
    @ObservedObject var viewModel: HistoryPanelViewModel
    @ObservedObject private var drag: ClipReorder
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    private let previewController: PreviewController?
    /// The Peek holds an open draft, so nothing outside it may act.
    private let editing: Bool
    private let onCustomExpiration: ((HistoryRow) -> Void)?
    private let onNumberedShortcuts: (() -> Void)?
    private let panelOptions: Binding<StripOptionsPresentation>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var width: CGFloat = 0
    @State private var standaloneOptions = StripOptionsPresentation()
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

    init(viewModel: HistoryPanelViewModel, drag: ClipReorder, previewController: PreviewController? = nil,
         editing: Bool = false,
         panelOptions: Binding<StripOptionsPresentation>? = nil,
         onCustomExpiration: ((HistoryRow) -> Void)? = nil,
         onNumberedShortcuts: (() -> Void)? = nil) {
        self.panelOptions = panelOptions
        self.onNumberedShortcuts = onNumberedShortcuts
        self.previewController = previewController
        self.editing = editing
        self.onCustomExpiration = onCustomExpiration
        self.viewModel = viewModel
        self.drag = drag
    }

    private var horizontal: Bool { viewModel.settings.quickStripRows <= 1 }

    public var body: some View {
        let selected = editing ? nil : StripLayout.selectedCard(in: viewModel)
        let peeked = StripLayout.peekedCard(in: viewModel)
        let expanded = peeked != nil
        let notices = HistoryPanelNotices(viewModel: viewModel, spacing: StripLayout.sectionGap)
        StripLayout(limit: viewModel.settings.quickStripRows, itemCount: viewModel.stripRows.count,
                    expanded: expanded, noticeHeight: notices.layout.stripHeight,
                    recording: viewModel.isRecordingDetected) {
            content(selected: selected, expanded: expanded, notices: notices)
                .padding(.horizontal, StripLayout.margin)
            if let peeked {
                preview(peeked)
                    .frame(height: previewController == nil ? StripLayout.previewHeight : nil)
                    .background { PaperNestFill(role: \.preview) }
                    // The window follows what the content needs, not what the current frame could show.
                    .backgroundPreferenceValue(PeekOverflow.self) { hidden in
                        GeometryReader { bounds in
                            Color.clear.preference(key: StripPeekHeight.self, value: ceil(bounds.size.height + hidden))
                        }
                    }
                    .overlay(alignment: .leading) {
                        StripColors.peekLine(scheme).frame(width: 3).allowsHitTesting(false)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("strip.peek")
                    .padding(.horizontal, 12)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background { HistorySurface(strip: true) }
        .overlay {
            RoundedRectangle(cornerRadius: 11)
                .strokeBorder(edgeBorder, lineWidth: 0.5)
                .allowsHitTesting(false)
        }
    }

    private func content(selected: HistoryRow?, expanded: Bool, notices: HistoryPanelNotices) -> some View {
        let recordingNotice = viewModel.isRecordingDetected && StripLayout.showsRecordingNotice(width: width)
        return VStack(alignment: .leading, spacing: StripLayout.sectionGap) {
            ViewThatFits(in: .horizontal) {
                header(.full(hints: width == 0 || width >= StripLayout.hintWidth), selected: selected,
                       expanded: expanded, warns: !recordingNotice)
                header(.full(hints: false), selected: selected, expanded: expanded, warns: !recordingNotice)
                header(.compact, selected: selected, expanded: expanded, warns: !recordingNotice)
            }
            .frame(height: StripLayout.headerHeight)
            .padding(.leading, 3)
            .padding(.trailing, 4)
            if recordingNotice {
                RecordingWarning(detected: true, masked: false,
                                 onSettings: editing ? nil : viewModel.onRecordingSettings, strip: true)
                    .disabled(viewModel.isAuthenticating || drag.dragging)
            }
            if notices.layout.stripHeight > 0 { notices.disabled(drag.dragging) }
            if viewModel.stripRows.isEmpty {
                emptyState.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { proxy in
                    cells(width: proxy.size.width + 2 * StripLayout.margin)
                }
                .frame(minHeight: StripLayout.card.height + 2 * StripLayout.cardInset)
                // The cards keep room for their focus border. It must not widen the gap above them.
                .padding(.vertical, -StripLayout.cardInset)
            }
        }
    }

    private func preview(_ row: HistoryRow) -> some View {
        let hidden = viewModel.isMaskedForRecording && !viewModel.isRevealed(row.id)
        let detail = viewModel.detail.flatMap { $0.id == row.id && !hidden ? $0 : nil }
        return DetailPaneView(detail: detail, row: row, isMaskedForRecording: hidden, fixedPaneWidth: false,
                              revealedText: hidden ? nil : viewModel.revealedContent[row.id],
                              fragments: hidden ? nil : viewModel.detailMaskFragments,
                              viewModel: viewModel, controller: previewController)
            .id(viewModel.actionTarget(for: row))
            // The shared workspace supplies its own content and action insets.
            .padding(.leading, previewController == nil ? 3 : 0)
            .padding(.horizontal, previewController == nil ? 16 : 0)
            .padding(.vertical, previewController == nil ? 12 : 0)
    }

    private enum HeaderStyle: Equatable {
        case full(hints: Bool), compact

        var hints: Bool { self == .full(hints: true) }
    }

    /// `warns` is false while the recording notice below already states it.
    private func header(_ style: HeaderStyle, selected: HistoryRow?, expanded: Bool, warns: Bool) -> some View {
        let compact = style == .compact
        let link = StripColors.link(viewModel.settings.appAppearance, scheme)
        return HStack(spacing: compact ? 5 : 9) {
            if !compact { headerTitle(selected, hints: style.hints, link: link) }
            if warns && viewModel.isRecordingDetected {
                Image(systemName: "record.circle").foregroundStyle(.orange)
                    .accessibilityLabel("Screen recording detected").help("Screen recording detected")
                if !compact { Text("Screen recording detected").fixedSize().accessibilityHidden(true) }
            }
            // The recording notice says why the records are covered.
            if viewModel.isMaskedForRecording && (compact || warns) {
                if compact {
                    Label("Masked", systemImage: "eye.slash").labelStyle(.iconOnly).help("Masked")
                } else {
                    Text("Masked").fixedSize()
                }
            }
            if selected != nil {
                StripHeaderLink(title: String(localized: "Peek"), binding: style.hints ? viewModel.settings.shortcuts[.peek].label : nil,
                                link: link) {
                    if !drag.blocksActivation { viewModel.togglePeek() }
                }
                .help(expanded ? String(localized: "Collapse") : String(localized: "Peek"))
                .accessibilityLabel("Peek")
                .accessibilityValue(expanded ? String(localized: "Expanded") : String(localized: "Collapsed"))
                .accessibilityHint(expanded ? String(localized: "Escape also closes the preview")
                    : String(localized: "Shows a preview of the selected item"))
                .accessibilityIdentifier("strip.togglePeek")
                .modifier(StripControlFocus())
            }
            Spacer(minLength: 0)
            StripOptionsButton(viewModel: viewModel, options: panelOptions ?? $standaloneOptions)
                .disabled(editing)
            StripHeaderLink(title: compact ? nil : String(localized: "Full history"), symbol: compact ? "list.bullet" : nil,
                            binding: style.hints ? GlobalHotkey.historyLabel : nil, bindingTrails: true, link: link) {
                // An unsaved draft asks first.
                if previewController?.requestClose() != false { viewModel.expandToFull() }
            }
            .help("Show full history")
            .accessibilityLabel("Full history")
            .accessibilityIdentifier("strip.openHistory")
            .modifier(StripControlFocus())
        }
        .font(.caption)
    }

    @ViewBuilder private func headerTitle(_ selected: HistoryRow?, hints: Bool, link: Color) -> some View {
        Text("Recent clips").font(.system(size: 13, weight: .semibold)).fixedSize()
        if hints, !viewModel.isMaskedForRecording {
            let pastes = viewModel.pastes
            StripHeaderLink(title: viewModel.settings.shortcuts[.numbered].label, binding: nil, link: link) {
                onNumberedShortcuts?()
            }
            .disabled(onNumberedShortcuts == nil || editing)
            .help(pastes ? String(localized: "Numbered paste shortcuts")
                : String(localized: "Numbered copy shortcuts"))
            .accessibilityLabel(pastes ? String(localized: "Numbered paste shortcuts")
                : String(localized: "Numbered copy shortcuts"))
            .accessibilityIdentifier("strip.numberedShortcuts")
            .modifier(StripControlFocus())
            // A protected card offers delivery only while it is revealed.
            // A missing original has nothing to deliver.
            if let selected, selected.isAvailable, !selected.isProtected || viewModel.isRevealed(selected.id) {
                StripHeaderLink(title: pastes ? String(localized: "Paste") : String(localized: "Copy"), binding: viewModel.settings.shortcuts[.paste].label,
                                link: link) {
                    guard !drag.blocksActivation, viewModel.permits(viewModel.actionTarget(for: selected)) else { return }
                    viewModel.pasteRow(id: selected.id, asPlainText: false)
                }
                .help(pastes ? String(localized: "Paste selected item") : String(localized: "Copy selected item"))
                .accessibilityLabel(pastes ? String(localized: "Paste selected item")
                    : String(localized: "Copy selected item"))
                .accessibilityIdentifier("strip.useSelection")
                .modifier(StripControlFocus())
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
                    .modifier(StripControlFocus())
            }
        }
    }

    private func cells(width: CGFloat) -> some View {
        let ids = viewModel.stripRows.map(\.id)
        return ScrollViewReader { proxy in
            ScrollView(horizontal ? .horizontal : .vertical, showsIndicators: false) {
                if horizontal {
                    LazyHStack(spacing: StripLayout.spacing) {
                        cards(ids: ids)
                    }
                    .scrollTargetLayout()
                    .padding(.vertical, StripLayout.cardInset)
                } else {
                    let column = GridItem(.fixed(StripLayout.card.width), spacing: StripLayout.spacing)
                    LazyVGrid(columns: Array(repeating: column, count: StripLayout.columns(width: width)),
                              alignment: .leading, spacing: StripLayout.spacing) {
                        cards(ids: ids)
                    }
                    .scrollTargetLayout()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, StripLayout.cardInset)
                }
            }
            .scrollClipDisabled()
            .focusEffectDisabled()
            .scrollPosition($position)
            .onScrollGeometryChange(for: StripEdges.self) { geometry in
                StripEdges(visible: geometry.visibleRect, content: geometry.contentSize, horizontal: horizontal)
            } action: { _, latest in edges = latest }
            .mask { overflowMask.padding(.horizontal, -4) }
            .overlay {
                if edges.before { edgeCue(before: true) }
                if edges.after { edgeCue(before: false) }
            }
            .modifier(ReorderRegion(drag: drag, ids: viewModel.stripRows.filter { !$0.isDamaged }.map(\.id), proxy: proxy, horizontal: horizontal,
                                    enabled: !editing && !viewModel.isMaskedForRecording && viewModel.hasCurrentResults,
                                    move: { viewModel.moveRow(id: $0, to: $1) }))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
            .task(id: viewport) {
                guard viewport != .zero, let id = viewModel.selectedID, ids.first != id else { return }
                await Task.yield()
                guard !Task.isCancelled, !drag.dragging, !viewModel.isPanelHidden,
                      viewModel.selectedID == id else { return }
                reveal(id, ids: ids, width: width, proxy: proxy)
            }
            .onChange(of: viewModel.selectedID) { _, id in
                if let id { reveal(id, ids: ids, width: width, proxy: proxy) }
            }
        }
    }

    private func reveal(_ id: UUID, ids: [UUID], width: CGFloat, proxy: ScrollViewProxy) {
        guard let index = ids.firstIndex(of: id) else { return }
        guard viewport != .zero, let offset = StripLayout.scrollOffset(
            revealing: index, of: ids.count, columns: horizontal ? 1 : StripLayout.columns(width: width),
            horizontal: horizontal, viewport: viewport, from: edges.offset) else {
            proxy.scrollTo(id)
            return
        }
        if horizontal { position.scrollTo(x: offset) } else { position.scrollTo(y: offset) }
    }

    private func cards(ids: [UUID]) -> some View {
        ForEach(viewModel.stripRows) { row in
            StripCell(row: row, viewModel: viewModel, drag: drag,
                      onCustomExpiration: onCustomExpiration.map { callback in { callback(row) } })
                .disabled(editing)
                .contextMenu {
                    if editing {
                        EmptyView()
                    } else {
                        RowContextMenuContent(row: row, viewModel: viewModel,
                                              onCustomExpiration: onCustomExpiration.map { callback in { callback(row) } })
                    }
                }
                .frame(width: StripLayout.card.width, height: StripLayout.card.height)
                .reorderItem(row.id, ids: ids, drag: drag, horizontal: horizontal)
                .onAppear {
                    // Another page can replace the list and would drop the draft.
                    if row.id == ids.last && viewModel.hasMoreRows && !editing { viewModel.loadMore() }
                }
        }
    }

    private var overflowMask: some View {
        GeometryReader { proxy in
            let length = horizontal ? proxy.size.width : proxy.size.height
            let fade = min(0.5, (horizontal ? StripLayout.fade : StripLayout.rowFade) / max(1, length))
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
        return Button {
            let offset = edges.page(before: before)
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                if horizontal { position.scrollTo(x: offset) } else { position.scrollTo(y: offset) }
            }
        } label: {
            Image(systemName: "chevron.\(direction)")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.primary)
                .frame(width: 24, height: 24)
                .background {
                    PaperNestFill(role: \.plate).clipShape(Circle())
                        .shadow(color: .black.opacity(scheme == .dark ? 0.4 : 0.22), radius: 3, y: 1)
                }
                .overlay { Circle().strokeBorder(edgeBorder) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(before ? String(localized: "Earlier items") : String(localized: "More items"))
        .accessibilityIdentifier(before ? "strip.previous" : "strip.next")
        .modifier(StripControlFocus())
        .padding(horizontal ? .horizontal : .vertical, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }
}

struct StripEdges: Equatable {
    var before = false
    var after = false
    private(set) var offset: CGFloat = 0
    private var step: CGFloat = 0
    private var end: CGFloat = 0
    private var viewport: CGFloat = 0

    init() {}

    init(visible: CGRect, content: CGSize, horizontal: Bool) {
        let length = horizontal ? content.width : content.height
        let viewport = horizontal ? visible.width : visible.height
        guard length > viewport + 1 else { return }
        self.viewport = viewport
        offset = horizontal ? visible.minX : visible.minY
        end = length - viewport
        // A page keeps about one card of the previous view in sight.
        step = max(96, viewport - 101)
        // scrollTo makes the selected card fully visible but can leave its four
        // points of outer padding beyond the viewport. Only indicate hidden cards.
        let tolerance = (horizontal ? 0 : StripLayout.cardInset) + 1
        before = offset > tolerance
        after = offset < end - tolerance
    }

    func page(before: Bool) -> CGFloat {
        min(end, max(0, offset + (before ? -step : step)))
    }

    /// The nearest offset that shows a card with `margin` around it. Nil while nothing overflows.
    func offset(revealing start: CGFloat, length: CGFloat, margin: CGFloat) -> CGFloat? {
        guard end > 0 else { return nil }
        var next = offset
        if start - margin < offset {
            next = start - margin
        } else if start + length + margin > offset + viewport {
            next = start + length + margin - viewport
        }
        return min(end, max(0, next))
    }
}

enum StripColors {
    /// The approved link color. It also draws the selected card's border.
    static func link(_ appearance: AppearanceChoice, _ scheme: ColorScheme) -> Color {
        if appearance == .dark { return Color(.sRGB, red: 67/255, green: 164/255, blue: 1) }
        if scheme == .dark { return Color(.sRGB, red: 97/255, green: 175/255, blue: 1) }
        return Color(.sRGB, red: 7/255, green: 104/255, blue: 206/255)
    }

    /// The dark fill of marks that sit on a picture.
    static func posterPlate(_ opacity: Double = 0.79) -> Color {
        Color(.sRGB, red: 17/255, green: 22/255, blue: 38/255, opacity: opacity)
    }

    /// The fixed system blue of the Peek's leading line, whatever accent the user chose.
    static func peekLine(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(.sRGB, red: 10/255, green: 132/255, blue: 1) : Color(.sRGB, red: 0, green: 122/255, blue: 1)
    }
}

/// A header action in regular text. Hover colors the label alone and the key hint stays dim.
private struct StripHeaderLink: View {
    let title: String?
    var symbol: String?
    let binding: String?
    var bindingTrails = false
    let link: Color
    let action: () -> Void
    @State private var hovered = false
    @Environment(\.isEnabled) private var enabled

    // 450 sits between the regular and medium system weights.
    private static let font = Font(NSFont.systemFont(ofSize: 11.5, weight: NSFont.Weight(rawValue: 0.115)) as CTFont)

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let binding, !bindingTrails { ShortcutHint(binding: binding) }
                Group {
                    if let symbol { Image(systemName: symbol).frame(width: 24) }
                    if let title { Text(verbatim: title).font(Self.font) }
                }
                .foregroundStyle(hovered && enabled ? link : Color.primary)
                if let binding, bindingTrails { ShortcutHint(binding: binding) }
            }
            .fixedSize()
            .frame(height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

enum StripCardLayout: Equatable {
    case picture, dots, text, tile
}

extension HistoryRow {
    /// A picture or video takes the picture layout only once its picture is there, so one without keeps
    /// its tile and name. A file always does, so two documents with a similar first page stay apart.
    func stripCardLayout(masked: Bool, hasPicture: Bool, showsIcons: Bool) -> StripCardLayout {
        if showsThumbnail(enabled: true, masked: masked), primaryType != .file,
           primaryType == .music || hasPicture { return .picture }
        if masked { return .dots }
        return showsIcons ? .tile : .text
    }

    /// Selection alone does not show More. VoiceOver has no pointer, so it keeps the button.
    /// A masked card offers no menu at all.
    func showsStripMore(masked: Bool, hovered: Bool, keyboardFocus: Bool, voiceOver: Bool) -> Bool {
        !masked && !unreadable && (hovered || keyboardFocus || voiceOver)
    }

    /// The T on a picture that carries text. It says nothing about the text.
    func showsStripTextMark(masked: Bool) -> Bool {
        primaryType == .image && hasPlainText && showsThumbnail(enabled: true, masked: masked)
    }
}

private struct StripPicture: View {
    let image: NSImage

    var body: some View {
        GeometryReader { proxy in
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .background(Color.secondary.opacity(0.09))
                .clipped()
        }
        .frame(height: 69)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .accessibilityHidden(true)
    }
}

/// The strip's number is lighter than the grey box of the menu and turns dark over a picture.
private struct StripNumberBadge: View {
    let number: Int
    let overMedia: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4)
        Text(verbatim: "\(number)")
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(overMedia ? Color.white : Color.primary)
            .frame(width: 16, height: 16)
            .background(fill, in: shape)
            .overlay { shape.strokeBorder(border) }
    }

    private var fill: Color {
        if overMedia { return StripColors.posterPlate(palette.usesMaterial ? 0.8 : 1) }
        if !palette.usesMaterial { return palette.plate }
        return scheme == .dark
            ? Color(.sRGB, red: 32/255, green: 32/255, blue: 38/255, opacity: 0.87) : .white.opacity(0.82)
    }

    private var border: Color {
        overMedia ? .white.opacity(contrast == .increased ? 0.8 : 1/3) : palette.edge
    }
}

/// Music has no artwork on a card, so it gets a picture of its own.
private struct StripAlbumArt: View {
    var body: some View {
        LinearGradient(colors: [Color(.sRGB, red: 212/255, green: 105/255, blue: 153/255),
                                Color(.sRGB, red: 153/255, green: 92/255, blue: 202/255),
                                Color(.sRGB, red: 63/255, green: 42/255, blue: 131/255)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
            .frame(height: 69)
            // Play owns the center, so the note sits where pictures with text carry their T.
            .overlay(alignment: .bottomLeading) {
                Image(systemName: "music.note")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 15, height: 15)
                    .background(StripColors.posterPlate(), in: RoundedRectangle(cornerRadius: 4))
                    .padding(4)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
    }
}

/// Every card covered for recording shows the same eight dots, so their number says nothing.
private struct StripMaskDots: View {
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        Text(verbatim: String(repeating: "\u{2022}", count: 8))
            .font(.system(size: 12))
            .tracking(2)
            .foregroundStyle(palette.dim)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}

private struct StripCell: View {
    let row: HistoryRow
    @ObservedObject var viewModel: HistoryPanelViewModel
    let drag: ClipReorder
    var onCustomExpiration: (() -> Void)?
    @State private var hovered = false
    @State private var loaded: LoadedThumbnail?
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private var tileShadow: Color { .black.opacity(scheme == .dark ? 0.4 : 0.2) }
    // Increase Contrast takes the darker amber of the rows.
    private var pinInk: Color {
        scheme == .light && contrast != .increased
            ? Color(.sRGB, red: 220/255, green: 129/255, blue: 3/255) : ClipActionButton.amber(scheme)
    }
    private var pinFill: Color { Color(.sRGB, red: 1, green: 171/255, blue: 23/255, opacity: 0.125) }
    private var pinRing: Color {
        Color(.sRGB, red: 1, green: 166/255, blue: 25/255, opacity: contrast == .increased ? 1 : 0.4)
    }

    private var selected: Bool { viewModel.selectedID == row.id }
    private var revealed: Bool { viewModel.isRevealed(row.id) }
    private var masked: Bool { viewModel.isMaskedForRecording && !revealed }
    private var proxy: String? { row.proxyLabel(masked: masked, strip: true) }
    private var thumbnail: Bool {
        row.showsThumbnail(enabled: true, masked: masked)
    }
    private var canReveal: Bool { row.canRevealInRow(recording: viewModel.isMaskedForRecording) }
    private var loadsPicture: Bool { thumbnail && (row.primaryType == .image || row.primaryType == .video) }
    /// Never a previous revision's picture.
    private var picture: NSImage? { loaded.flatMap { $0.revision == row.revision ? $0.image : nil } }
    private var remaining: Date? {
        guard !masked, !row.pinned, let expiry = row.expiresAt,
              row.isProtected || expiry.timeIntervalSinceNow <= 600 else { return nil }
        return expiry
    }

    var body: some View {
        let target = viewModel.actionTarget(for: row)
        let layout = row.stripCardLayout(masked: masked, hasPicture: picture != nil,
                                         showsIcons: viewModel.settings.quickStripShowsIcons)
        let poster = layout == .picture
        // Four lines of text without icons reach to 2 points above the metadata row.
        VStack(alignment: .leading, spacing: 2) {
            VStack(alignment: .leading, spacing: 7) {
                if poster {
                    Group {
                        if row.primaryType == .music {
                            StripAlbumArt()
                        } else if let picture {
                            StripPicture(image: picture)
                        }
                    }
                    .shadow(color: tileShadow, radius: 1, y: 1)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .bottomLeading) {
                        if row.showsStripTextMark(masked: masked) { textMark }
                    }
                } else if layout == .dots {
                    StripMaskDots()
                        .padding(.top, 34)
                } else if layout == .text {
                    ClipCaption(row: row, masked: false, revealedText: viewModel.revealedContent[row.id],
                                fragments: viewModel.rowMaskFragments(row), fontSize: 11.5, lines: canReveal ? 3 : 4,
                                nameLines: 2, breaksLinks: true)
                        .environment(\.contentTypography, ContentTypography(viewModel.settings))
                        // The reveal, More and number marks own the title area, so no line runs under them.
                        .padding(.top, 18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: 3) {
                        if !row.unreadable && !canReveal {
                            ClipCategoryChip(type: row.isProtected ? .credential : row.primaryType, size: 22,
                                             swatch: row.colorSwatch(masked: masked),
                                             hidden: row.isProtected && !revealed)
                                .shadow(color: tileShadow, radius: 1.5, y: 1)
                        }
                        Spacer()
                    }.frame(height: 22)
                    ClipCaption(row: row, masked: false, revealedText: viewModel.revealedContent[row.id],
                                fragments: viewModel.rowMaskFragments(row), fontSize: 11.5, nameLines: 2,
                                breaksLinks: true)
                        .environment(\.contentTypography, ContentTypography(viewModel.settings))
                        .lineSpacing(1.5)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .onTapGesture { activate(target) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(clipAccessibilityLabel(row, masked: masked, number: row.shortcutDigit))
            .accessibilityIdentifier("strip.row.\(row.shortcutDigit.map(String.init) ?? "unnumbered")")
            .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            .accessibilityAction { activate(target) }
            HStack(spacing: 3) {
                if let proxy {
                    // The badge picks its form from all the room left, not from a share of it.
                    proxyButton(proxy, target: target).layoutPriority(1)
                } else if let expiry = remaining {
                    DeadlineText(expiresAt: expiry, icon: false).font(.system(size: 10)).lineLimit(1)
                } else if row.isAvailable && !viewModel.isMaskedForRecording && !row.isProtected {
                    RelativeAgeText(capturedAt: row.lastSeenAt ?? row.capturedAt, short: true)
                        .font(.system(size: 10)).lineLimit(1).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button {
                    guard !drag.blocksActivation && viewModel.permits(target) else { return }
                    if row.isDamaged { viewModel.ask(.delete, rowID: row.id) } else { viewModel.togglePin(rowID: row.id) }
                } label: {
                    if row.isDamaged {
                        Image(systemName: "trash").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                    } else {
                        RecordPinGlyph(filled: row.pinned)
                            .foregroundStyle(row.pinned ? pinInk : Color.secondary)
                    }
                }
                .buttonStyle(ReviewIconStyle(size: 20))
                .modifier(StripControlFocus())
                .background(row.pinned ? pinFill : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                .overlay {
                    if row.pinned {
                        RoundedRectangle(cornerRadius: 6).strokeBorder(pinRing).allowsHitTesting(false)
                    }
                }
                .accessibilityLabel(row.isDamaged ? String(localized: "Delete")
                    : row.pinned ? String(localized: "Unpin") : String(localized: "Pin"))
                .help(row.isDamaged ? String(localized: "Delete")
                    : row.pinned ? String(localized: "Unpin") : String(localized: "Pin"))
            }
        }
        .padding(StripLayout.cardPadding)
        .background {
            let shape = RoundedRectangle(cornerRadius: 9)
            // Without the glass window the translucent fills need an opaque base.
            if !palette.usesMaterial { shape.fill(palette.plate) }
            shape.fill(selected ? palette.selection : palette.subtle)
        }
        .overlay {
            let link = StripColors.link(viewModel.settings.appAppearance, scheme)
            // The selected border and its inner line share the link color.
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(selected ? link : palette.edge, lineWidth: selected ? 2 : 1)
                .allowsHitTesting(false)
        }
        // The title area takes clicks only on its own buttons.
        .overlay(alignment: .top) {
            if poster && (row.primaryType == .video || row.primaryType == .music) {
                playButton(row.primaryType == .video ? String(localized: "Play video preview")
                               : String(localized: "Open music player"), target: target)
                    .padding(.top, StripLayout.cardPadding + (69 - 20) / 2)
            }
        }
        .overlay(alignment: .topLeading) {
            if canReveal { revealButton(target).padding(7) }
        }
        .overlay(alignment: .topTrailing) {
            if let number = row.shortcutDigit {
                StripNumberBadge(number: number, overMedia: poster)
                    .padding(.top, 8)
                    .padding(.trailing, 7)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .overlayPreferenceValue(StripKeyboardFocus.self, alignment: .topTrailing) { focus in
            // A masked card offers no menu at all.
            if enabled && !masked && !row.unreadable {
                let shown = row.showsStripMore(masked: masked, hovered: hovered, keyboardFocus: focus != nil,
                                               voiceOver: voiceOver)
                // Only transparent, so that arriving focus adds no view and an open menu keeps its button.
                // Zero opacity also leaves accessibility; `accessibilityHidden` would list the button twice.
                moreButton
                    .padding(.top, 5)
                    .padding(.trailing, row.shortcutDigit == nil ? 6 : 29)
                    .opacity(shown ? 1 : 0)
                    .allowsHitTesting(shown)
            }
        }
        .onHover { hovered = $0 }
        .task(id: [loadsPicture ? row.id : nil, row.revision, viewModel.thumbnailGeneration]) {
            // A newer page keeps the picture of the same revision until its own answer arrives.
            if !loadsPicture || picture == nil { loaded = nil }
            guard loadsPicture else { return }
            let image = await viewModel.thumbnail(for: row)
            guard !Task.isCancelled else { return }
            loaded = image.map { LoadedThumbnail(id: row.id, revision: row.revision, image: $0) }
        }
        .onDisappear { loaded = nil }
        .background(
            selected
                ? GeometryReader { proxy in
                    Color.clear.preference(key: SelectedRowFrameKey.self, value: proxy.frame(in: .global))
                  }
                : nil
        )
    }

    private var textMark: some View {
        Text(verbatim: "T")
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white)
            .padding(.horizontal, 3)
            .frame(height: 15)
            .background(StripColors.posterPlate(), in: RoundedRectangle(cornerRadius: 4))
            .padding(4)
    }

    private var titlePlate: some View {
        PaperNestFill(role: \.chrome).clipShape(RoundedRectangle(cornerRadius: 5))
    }

    /// The raised button of the design: white in Light, a veil with a lit upper edge in Dark.
    private var revealPlate: some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        let dark = scheme == .dark
        let lift = dark ? Color.black.opacity(0.33) : Color(.sRGB, red: 13/255, green: 20/255, blue: 50/255, opacity: 0.14)
        return ZStack {
            if !palette.usesMaterial { shape.fill(palette.plate) }
            shape.fill(dark ? Color.white.opacity(0.155) : .white).shadow(color: lift, radius: 1, y: 0.5)
            if dark {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.27), .clear],
                                                  startPoint: .top, endPoint: .center), lineWidth: 0.5)
            }
            if contrast == .increased { shape.strokeBorder(Color.primary.opacity(0.44)) }
        }
        .allowsHitTesting(false)
    }

    private func revealButton(_ target: RowActionTarget) -> some View {
        let title = revealed ? String(localized: "Hide item") : String(localized: "Reveal item")
        return Button {
            if !drag.blocksActivation { viewModel.toggleReveal(target) }
        } label: {
            Image(systemName: revealed ? "eye.slash" : "eye")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background { revealPlate }
        .help(title)
        .accessibilityLabel(title)
        .accessibilityIdentifier("strip.row.reveal")
        .modifier(StripControlFocus())
    }

    /// The same commands as the context menu, bound to this card.
    private var moreButton: some View {
        Menu {
            RowContextMenuContent(row: row, viewModel: viewModel, onCustomExpiration: onCustomExpiration)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 12))
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain).fixedSize()
        // The keyboard opens the same menu with the More shortcut. A native focus stop here
        // would let Return deliver the card behind it.
        .focusable(false)
        .background { titlePlate }
        .disabled(drag.dragging)
        .help("More actions")
        .accessibilityLabel("More actions")
        .accessibilityIdentifier("strip.row.more")
    }

    private func playButton(_ title: String, target: RowActionTarget) -> some View {
        Button {
            if !drag.blocksActivation && viewModel.permits(target) { viewModel.playInStripPeek(rowID: row.id) }
        } label: {
            Image(systemName: "play.fill")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(StripColors.posterPlate(), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityIdentifier("strip.row.play")
        .modifier(StripControlFocus())
    }

    private func proxyButton(_ label: String, target: RowActionTarget) -> some View {
        let title = row.originalUnavailable ? String(localized: "Locate original…") : String(localized: "Go to Folder")
        return Button {
            guard !drag.blocksActivation, viewModel.permits(target) else { return }
            if row.originalUnavailable { viewModel.relinkProxy(rowID: row.id) }
            else { viewModel.showInFinder(rowID: row.id) }
        } label: {
            ProxyBadge(label: label, unavailable: row.originalUnavailable,
                       deleted: row.fileAvailability == .deleted, strip: true)
                .lineLimit(1)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityValue(row.proxyLabel(masked: masked) ?? label)
        .accessibilityIdentifier("strip.row.proxy")
        .modifier(StripControlFocus())
    }

    private func activate(_ target: RowActionTarget) {
        guard enabled, !drag.blocksActivation, viewModel.permits(target) else { return }
        viewModel.clickStripCard(id: row.id)
    }
}
#endif
