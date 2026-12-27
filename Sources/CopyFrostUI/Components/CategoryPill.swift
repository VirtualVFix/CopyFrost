// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

struct CategoryPill: View {
    let filter: CategoryFilter
    let isSelected: Bool
    let count: Int
    let onTap: () -> Void
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var countText: String { String(count) }

    private var fill: Color {
        if isSelected { return palette.selection }
        return scheme == .light ? Color(.sRGB, red: 232/255, green: 234/255, blue: 240/255) : palette.subtle
    }

    private var outline: Color {
        if contrast == .increased { return isSelected ? palette.link : palette.edge }
        guard isSelected else { return .clear }
        return scheme == .light ? Color(.sRGB, red: 0, green: 122/255, blue: 1, opacity: 0.62)
            : Color(.sRGB, red: 22/255, green: 140/255, blue: 1, opacity: 96/255)
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 4) {
                Text(filter.label).font(.system(size: 11.5, weight: .medium))
                Text(verbatim: countText)
                    .font(.system(size: 11)).monospacedDigit()
                    .foregroundStyle(isSelected ? palette.link : palette.dim)
            }
            .fixedSize()
            .padding(.horizontal, 8)
            .frame(minHeight: 25)
            .foregroundStyle(isSelected ? palette.link : palette.text)
            .background(fill, in: Capsule())
            .overlay { Capsule().strokeBorder(outline) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(filter.label)
        .accessibilityValue(itemCountLabel(count))
        .accessibilityIdentifier("history.filter.\(filter.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(filter == .proxies ? String(localized: "Files stored by reference") : filter.label)
    }
}

struct FilterViewport: Equatable {
    var offset: CGFloat = 0
    var width: CGFloat = 0
    var contentWidth: CGFloat = 0

    var before: Bool { offset > 0.5 }
    var after: Bool { offset + width < contentWidth - 0.5 }

    /// The earlier arrow takes room only once the list is scrolled. After paging back to the start it keeps
    /// the room while the pointer is on it, so the next click there does not reach a filter.
    func showsEarlierArrow(pointerOnIt: Bool) -> Bool { before || pointerOnIt }

    func page(forward: Bool) -> CGFloat {
        let step = width * 0.75
        return min(max(0, contentWidth - width), max(0, offset + (forward ? step : -step)))
    }
}

enum HistoryFilterFocus: Hashable {
    case earlier, category(CategoryFilter), later
}

struct FilterFlowLayout: Layout {
    var spacing: CGFloat = 4

    static func frames(sizes: [CGSize], width: CGFloat, spacing: CGFloat = 4) -> [CGRect] {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var bottom: CGFloat = 0
        return sizes.map { size in
            if x > 0 && x + size.width > width {
                x = 0
                y = bottom + spacing
            }
            let frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
            x = frame.maxX + spacing
            bottom = max(bottom, frame.maxY)
            return frame
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = Self.frames(sizes: subviews.map { $0.sizeThatFits(.unspecified) },
                                 width: proposal.width ?? .infinity, spacing: spacing)
        let ideal = frames.map(\.maxX).max() ?? 0
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal
        return CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = Self.frames(sizes: subviews.map { $0.sizeThatFits(.unspecified) }, width: bounds.width,
                                 spacing: spacing)
        for (view, frame) in zip(subviews, frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }
}

/// Gives the scroll view of the wrapped filters their own height, or 140 points once they pass 146.
struct WrappedFilterHeight: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let natural = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: natural.width, height: natural.height > 146 ? 140 : natural.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

struct FilterPageGlyph: View {
    let forward: Bool
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        Image(systemName: forward ? "chevron.right" : "chevron.left")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(palette.link)
            .frame(width: 20, height: 24)
            .background(palette.panel, in: shape)
            .overlay { shape.strokeBorder(palette.edge) }
            .contentShape(Rectangle())
    }
}

struct HistoryFilters: View {
    @ObservedObject var viewModel: HistoryPanelViewModel
    let focus: FocusState<HistoryFilterFocus?>.Binding
    @State private var position = ScrollPosition(idType: CategoryFilter.self)
    @State private var viewport = FilterViewport()
    @State private var availableWidth: CGFloat = 0
    /// Set while an arrow hands its focus on, so the list stays at the end the user paged to.
    @State private var keepsPosition = false
    @State private var pointerOnEarlier = false
    @Environment(\.isEnabled) private var enabled

    static func visible(active: CategoryFilter, masked: Bool, count: (CategoryFilter) -> Int) -> [CategoryFilter] {
        guard !masked else { return [] }
        return CategoryFilter.allCases.filter { $0 == .all || $0 == active || count($0) > 0 }
    }

    private var filters: [CategoryFilter] {
        guard !viewModel.isMaskedForRecording else { return [] }
        var choices = viewModel.chosenFilters
        if !choices.contains(viewModel.activeFilter) { choices.append(viewModel.activeFilter) }
        return choices.filter { $0 == .all || $0 == viewModel.activeFilter || viewModel.count(for: $0) > 0 }
    }

    // Measure against the full bar so arrows disappear when a resize makes all the pills fit.
    private var overflow: Bool { Self.overflows(viewport, in: availableWidth) }

    private static func overflows(_ viewport: FilterViewport, in width: CGFloat) -> Bool {
        width > 0 && viewport.contentWidth > width + 0.5
    }

    /// An arrow that stops being available passes its focus on first. Without that the next Space or Return
    /// would reach the selected record.
    private func measure(_ latest: FilterViewport, in width: CGFloat) {
        let pages = Self.overflows(latest, in: width)
        if focus.wrappedValue == .earlier && !(pages && latest.before)
            || focus.wrappedValue == .later && !(pages && latest.after) {
            keepsPosition = true
            focus.wrappedValue = .category(viewModel.activeFilter)
        }
        viewport = latest
        availableWidth = width
    }

    private var pills: some View {
        ForEach(filters, id: \.self) { filter in
            CategoryPill(filter: filter, isSelected: viewModel.activeFilter == filter,
                         count: viewModel.count(for: filter)) {
                viewModel.activeFilter = filter
            }
            .focused(focus, equals: .category(filter))
            .onKeyPress(.return) {
                viewModel.activeFilter = filter
                return .handled
            }
        }
    }

    private var scrolling: some View {
        HStack(spacing: 7) {
            if overflow && viewport.showsEarlierArrow(pointerOnIt: pointerOnEarlier) {
                scrollButton(forward: false, available: viewport.before)
                    .background { Color.clear.contentShape(Rectangle()) }
                    .onHover { pointerOnEarlier = $0 }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) { pills }
                    .scrollTargetLayout()
                    .padding(.vertical, 3)
            }
            .frame(height: 31)
            .scrollPosition($position)
            .onScrollGeometryChange(for: FilterViewport.self) { geometry in
                FilterViewport(offset: geometry.visibleRect.minX, width: geometry.visibleRect.width,
                               contentWidth: geometry.contentSize.width)
            } action: { _, latest in measure(latest, in: availableWidth) }
            if overflow { scrollButton(forward: true, available: viewport.after) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { measure(viewport, in: $0) }
        .onChange(of: overflow, initial: true) { _, needed in
            if needed { show(viewModel.activeFilter) } else { pointerOnEarlier = false }
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            if !viewModel.isMaskedForRecording {
                HistoryFilterListPicker(viewModel: viewModel)
                    .padding(.vertical, 3)
            }
            if viewModel.settings.wrapFilters {
                // One copy of the pills. A second one bound to the same focus values can loop the focus.
                WrappedFilterHeight {
                    // The inset keeps the focus ring of an edge pill inside the scroll view.
                    ScrollView { FilterFlowLayout { pills }.padding(2) }
                        .scrollBounceBehavior(.basedOnSize)
                        .padding(-2)
                }
                .padding(.vertical, 3)
            } else {
                scrolling
            }
            if !viewModel.isMaskedForRecording {
                AllFiltersButton(viewModel: viewModel)
                    .padding(.vertical, 3)
            }
        }
        .onChange(of: viewModel.settings.wrapFilters) { _, wrapped in
            if wrapped { viewport = FilterViewport() }
            pointerOnEarlier = false
            if focus.wrappedValue == .earlier || focus.wrappedValue == .later {
                focus.wrappedValue = .category(viewModel.activeFilter)
            }
        }
        .onChange(of: viewModel.activeFilter) { _, filter in show(filter) }
        .onChange(of: focus.wrappedValue) { _, value in
            if case .category(let filter) = value, !keepsPosition { show(filter) }
            keepsPosition = false
        }
        .onChange(of: filters) { _, visible in
            if case .category(let current) = focus.wrappedValue, !visible.contains(current) {
                focus.wrappedValue = nil
            }
            show(viewModel.activeFilter)
        }
        .onMoveCommand { direction in
            guard case .category(let current) = focus.wrappedValue,
                  direction == .left || direction == .right,
                  let index = filters.firstIndex(of: current) else { return }
            let next = index + (direction == .left ? -1 : 1)
            guard filters.indices.contains(next) else { return }
            focus.wrappedValue = .category(filters[next])
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        // macOS already fades held plain buttons to about 48%. This makes it the 35% of the design.
        .opacity(enabled ? 1 : 0.73)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Filter history")
    }

    private func show(_ filter: CategoryFilter) {
        guard !viewModel.settings.wrapFilters, filters.contains(filter) else { return }
        position.scrollTo(id: filter, anchor: .center)
    }

    /// A shown arrow with nowhere to go stays as empty room, so the pills don't move under the pointer.
    private func scrollButton(forward: Bool, available: Bool) -> some View {
        let label = forward ? String(localized: "Show later categories") : String(localized: "Show earlier categories")
        return Button {
            position.scrollTo(x: viewport.page(forward: forward))
        } label: { FilterPageGlyph(forward: forward) }
        .buttonStyle(.plain)
        .focused(focus, equals: forward ? .later : .earlier)
        .disabled(!available)
        .opacity(available ? 1 : 0)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityIdentifier(forward ? "history.filters.next" : "history.filters.previous")
        .accessibilityHidden(!available)
    }
}
#endif
