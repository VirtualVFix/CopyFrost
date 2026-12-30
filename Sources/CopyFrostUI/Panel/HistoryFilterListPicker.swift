// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyFrostCore

extension AppSettings {
    public var userFilterChoices: [SetupChoice] {
        customHistoryFilters.map { rule in
            SetupChoice(id: rule.id, name: rule.name,
                        description: rule.logic == .all ? String(localized: "Match every condition")
                            : String(localized: "Match any condition"),
                        symbol: "line.3.horizontal.decrease.circle",
                        sample: String(localized: "Test a sample in Filters"), isCustom: true)
        }
    }

    var historyCatalog: SetupCatalog {
        PaperNestCatalog.make(available: [], custom: userFilterChoices)
    }

    var chosenFilterIDs: [String] {
        let selection = activitySelections
        if selection.filters == "basic" { return ActivityFilterCatalog.basicIDs }
        if selection.filters == "custom", let custom = selection.customFilters { return custom }
        return historyCatalog.activity(selection.filters)?.filters ?? ActivityFilterCatalog.basicIDs
    }

    var filterSetName: String {
        let id = activitySelections.filters
        return id == "custom" ? String(localized: "Custom")
            : historyCatalog.activity(id)?.choice.name ?? String(localized: "Basic")
    }

    public func orderedTransforms(_ available: [Transform], pinsOnly: Bool = false) -> [Transform] {
        let catalog = PaperNestCatalog.make(available: available)
        let pins = catalog.snapshot(self).transforms.ids
        let live = Dictionary(available.map { (PaperNestCatalog.key(for: $0.id), $0) },
                              uniquingKeysWith: { first, _ in first })
        let ordered = pins.compactMap { live[$0] }
        if pinsOnly { return ordered }
        let included = Set(ordered.map(\.id))
        return ordered + available.filter { !included.contains($0.id) }
    }
}

extension HistoryPanelViewModel {
    func filter(for key: String) -> CategoryFilter? {
        if let standard = CategoryFilter(rawValue: key) { return standard }
        guard let custom = settings.customHistoryFilters.first(where: { $0.id == key }) else { return nil }
        return .activity(custom.id, custom.name)
    }

    var chosenFilters: [CategoryFilter] {
        [.all] + settings.chosenFilterIDs.compactMap { filter(for: $0) }
    }

    var selectedFilterSetName: String { settings.filterSetName }

    func activityContext(for category: CategoryFilter) -> ActivityFilterContext? {
        guard !isMaskedForRecording, !isLocked else { return nil }
        if settings.activitySelections.filters == "basic", settings.allowMultipleFilterMatches,
           CategoryFilter.allCases.contains(category) { return nil }
        return ActivityFilterContext(selectedID: category.activityID, orderedIDs: settings.chosenFilterIDs,
                                     customRules: settings.customHistoryFilters,
                                     allowsMultiple: settings.allowMultipleFilterMatches)
    }

    func chooseFilterSet(_ id: String) {
        guard !isLocked, !isMaskedForRecording else { return }
        guard id == "custom" || settings.historyCatalog.activity(id) != nil else { return }
        var copy = settings
        if id == "custom", copy.activitySelections.customFilters == nil {
            copy.activitySelections.saveCustomFilters(settings.chosenFilterIDs)
        }
        copy.activitySelections.filters = id
        setSettings(copy)
    }

    /// `nil` shows all records.
    func chooseFilter(_ id: String?) {
        guard !isLocked, !isMaskedForRecording else { return }
        guard let choice = id.map({ filter(for: $0) }) ?? .all else { return }
        activeFilter = choice
    }

    /// Pinning from the full list edits the row the user sees, so it becomes the Custom list.
    func toggleFilterPin(_ id: String) {
        guard !isLocked, !isMaskedForRecording, filter(for: id) != nil else { return }
        var copy = settings
        var ids = copy.chosenFilterIDs
        if ids.contains(id) { ids.removeAll { $0 == id } } else { ids.append(id) }
        copy.activitySelections.saveCustomFilters(ids)
        setSettings(copy)
    }

    func chooseTransformSet(_ id: String) {
        guard !isLocked, !isMaskedForRecording else { return }
        guard id == "custom" || settings.historyCatalog.activity(id) != nil else { return }
        var copy = settings
        if id == "custom", copy.activitySelections.customTransforms == nil {
            let catalog = PaperNestCatalog.make(available: availableTransforms)
            copy.activitySelections.customTransforms =
                catalog.snapshot(settings).transforms.ids
            copy.activitySelections.customTransformOrigin = settings.activitySelections.transforms
        }
        copy.activitySelections.transforms = id
        setSettings(copy)
    }
}

struct FilterSetLabel: View {
    let name: String
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "square.stack.3d.up")
            Text(name).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(palette.link)
        .padding(.horizontal, 8)
        .frame(height: 25)
        .background(scheme == .light ? Color(.sRGB, red: 0, green: 122/255, blue: 1, opacity: 22/255)
                                     : palette.selection,
                    in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }
}

/// The glyph of the button at the end of the filter row.
struct AllFiltersGlyph: View {
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        Image(systemName: "slider.horizontal.3")
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(palette.dim)
            .frame(width: 26, height: 26).contentShape(Rectangle())
    }
}

struct HistoryFilterListPicker: View {
    @ObservedObject var viewModel: HistoryPanelViewModel

    var body: some View {
        let catalog = viewModel.settings.historyCatalog
        let selected = viewModel.settings.activitySelections.filters
        Menu {
            choice(catalog.basic.id, catalog.basic.choice.name, catalog.basic.choice.symbol, selected: selected)
            choice("custom", String(localized: "Custom"), "slider.horizontal.3", selected: selected)
            ForEach(catalog.activities) { activity in
                choice(activity.id, activity.choice.name, activity.choice.symbol, selected: selected)
            }
            Divider()
            Menu("All filters") { AllFilterChoices(viewModel: viewModel) }
            if let manage = viewModel.onManageFilters { Button("Manage filters…", action: manage) }
        } label: {
            // A plain menu lists every part of its label as a button of its own.
            FilterSetLabel(name: viewModel.selectedFilterSetName)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("History filter set")
        }
        .fixedSize()
        // A borderless menu drops the label's color, fill and chevron.
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel("History filter set")
        .accessibilityValue(viewModel.selectedFilterSetName)
        .accessibilityIdentifier("history.filterSet")
        .help("Switch activity filters")
    }

    private func choice(_ id: String, _ name: String, _ symbol: String, selected: String) -> some View {
        Button { viewModel.chooseFilterSet(id) } label: {
            Label(name, systemImage: selected == id ? "checkmark" : symbol)
        }
    }
}

/// Every filter, pinned to the row or not.
struct AllFilterChoices: View {
    @ObservedObject var viewModel: HistoryPanelViewModel

    var body: some View {
        ForEach(viewModel.settings.historyCatalog.filters) { entry in
            Button(entry.name) {
                viewModel.chooseFilter(entry.id)
            }
        }
    }
}

struct AllFiltersButton: View {
    @ObservedObject var viewModel: HistoryPanelViewModel

    var body: some View {
        Button { viewModel.choosingFilter.toggle() } label: { AllFiltersGlyph() }
        .buttonStyle(.plain)
        .accessibilityLabel("All filters")
        .accessibilityIdentifier("history.allFilters")
        .help("All filters")
        .popover(isPresented: $viewModel.choosingFilter, arrowEdge: .top) {
            LibraryChooser(library: .filters, choices: viewModel.settings.historyCatalog.filters,
                           pinned: viewModel.settings.chosenFilterIDs,
                           purpose: .use({ id in
                               viewModel.choosingFilter = false
                               viewModel.chooseFilter(id)
                           }, manage: viewModel.onManageFilters.map { manage in
                               return { viewModel.choosingFilter = false; manage() }
                           }),
                           toggle: { viewModel.toggleFilterPin($0) }, close: { viewModel.choosingFilter = false })
        }
        // Leaving the full layout removes this button, and the chooser must not return with it.
        .onDisappear { viewModel.choosingFilter = false }
    }
}
#endif
