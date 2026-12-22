// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

struct CategoryPill: View {
    let filter: CategoryFilter
    let isSelected: Bool
    let count: Int
    let onTap: () -> Void

    var countText: String { String(count) }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 3) {
                Text(filter.label).font(.system(size: 11.5, weight: .medium))
                Text(verbatim: countText)
                    .font(.system(size: 11)).monospacedDigit()
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            }
            .fixedSize()
            .padding(.horizontal, 5)
            .frame(minHeight: 25)
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
            .background(isSelected ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.08), in: Capsule())
            .overlay {
                Capsule().strokeBorder(isSelected ? Color.accentColor.opacity(0.4) : .clear)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(filter.label)
        .accessibilityValue(itemCountLabel(count))
        .accessibilityIdentifier("history.filter.\(filter.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(filter == .proxies ? "Files stored by reference" : filter.label)
    }
}

struct FilterViewport: Equatable {
    var offset: CGFloat = 0
    var width: CGFloat = 0
    var contentWidth: CGFloat = 0

    var before: Bool { offset > 0.5 }
    var after: Bool { offset + width < contentWidth - 0.5 }

    func page(forward: Bool) -> CGFloat {
        let step = width * 0.75
        return min(max(0, contentWidth - width), max(0, offset + (forward ? step : -step)))
    }
}

enum HistoryFilterFocus: Hashable {
    case earlier, category(CategoryFilter), later
}

struct FilterFlowLayout: Layout {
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
                                 width: proposal.width ?? .infinity)
        let ideal = frames.map(\.maxX).max() ?? 0
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal
        return CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = Self.frames(sizes: subviews.map { $0.sizeThatFits(.unspecified) }, width: bounds.width)
        for (view, frame) in zip(subviews, frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }
}

struct HistoryFilters: View {
    @ObservedObject var viewModel: HistoryPanelViewModel
    let focus: FocusState<HistoryFilterFocus?>.Binding
    @State private var position = ScrollPosition(idType: CategoryFilter.self)
    @State private var viewport = FilterViewport()
    @State private var availableWidth: CGFloat = 0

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
    private var overflow: Bool { availableWidth > 0 && viewport.contentWidth > availableWidth + 0.5 }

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
        HStack(spacing: 4) {
            if overflow { scrollButton(forward: false, visible: viewport.before) }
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
            } action: { _, latest in viewport = latest }
            if overflow { scrollButton(forward: true, visible: viewport.after) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { availableWidth = $0 }
        .onChange(of: overflow, initial: true) { _, needed in
            if needed { show(viewModel.activeFilter) }
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            if !viewModel.isMaskedForRecording {
                HistoryFilterListPicker(viewModel: viewModel)
                    .padding(.vertical, 3)
            }
            if viewModel.settings.wrapFilters {
                ViewThatFits(in: .vertical) {
                    FilterFlowLayout { pills }.fixedSize(horizontal: false, vertical: true)
                    ScrollView { FilterFlowLayout { pills } }.frame(maxHeight: 140)
                }
                .frame(maxHeight: 146)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 3)
            } else {
                scrolling
            }
        }
        .onChange(of: viewModel.settings.wrapFilters) { _, wrapped in
            if wrapped { viewport = FilterViewport() }
            if focus.wrappedValue == .earlier || focus.wrappedValue == .later {
                focus.wrappedValue = .category(viewModel.activeFilter)
            }
        }
        .onChange(of: viewModel.activeFilter) { _, filter in show(filter) }
        .onChange(of: focus.wrappedValue) { _, value in
            if case .category(let filter) = value { show(filter) }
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
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Filter history")
    }

    private func show(_ filter: CategoryFilter) {
        guard !viewModel.settings.wrapFilters, filters.contains(filter) else { return }
        position.scrollTo(id: filter, anchor: .center)
    }

    private func scrollButton(forward: Bool, visible: Bool) -> some View {
        let label = forward ? "Show later categories" : "Show earlier categories"
        return Button {
            position.scrollTo(x: viewport.page(forward: forward))
        } label: {
            Image(systemName: forward ? "chevron.right" : "chevron.left")
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 22, height: 25)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused(focus, equals: forward ? .later : .earlier)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityIdentifier(forward ? "history.filters.next" : "history.filters.previous")
        .disabled(!visible)
        .opacity(visible ? 1 : 0)
        .accessibilityHidden(!visible)
    }
}
#endif
