// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyNestCore

extension AppSettings {
    public var userFilterChoices: [SetupChoice] {
        customHistoryFilters.map { rule in
            SetupChoice(id: rule.id, name: rule.name,
                        description: rule.logic == .all ? "Match every condition" : "Match any condition",
                        symbol: "line.3.horizontal.decrease.circle", sample: "Test a sample in Filters")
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

    public func orderedTransforms(_ available: [Transform], pinsOnly: Bool = false) -> [Transform] {
        let catalog = PaperNestCatalog.make(available: available)
        let pins = catalog.snapshot(self, captureEnabled: false).transforms.ids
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

    var selectedFilterSetName: String {
        let id = settings.activitySelections.filters
        return id == "custom" ? "Custom" : settings.historyCatalog.activity(id)?.choice.name ?? "Basic"
    }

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
        guard id == "custom" ? settings.activitySelections.customFilters != nil
                : settings.historyCatalog.activity(id) != nil else { return }
        var copy = settings
        copy.activitySelections.filters = id
        setSettings(copy)
    }

    func chooseTransformSet(_ id: String) {
        guard !isLocked, !isMaskedForRecording else { return }
        guard id == "custom" ? settings.activitySelections.customTransforms != nil
                : settings.historyCatalog.activity(id) != nil else { return }
        var copy = settings
        copy.activitySelections.transforms = id
        setSettings(copy)
    }
}

struct HistoryFilterListPicker: View {
    @ObservedObject var viewModel: HistoryPanelViewModel

    var body: some View {
        let catalog = viewModel.settings.historyCatalog
        let selected = viewModel.settings.activitySelections.filters
        Menu {
            ForEach([catalog.basic] + catalog.activities) { activity in
                Button { viewModel.chooseFilterSet(activity.id) } label: {
                    Label(activity.choice.name, systemImage: selected == activity.id ? "checkmark" : activity.choice.symbol)
                }
            }
            Divider()
            Button { viewModel.chooseFilterSet("custom") } label: {
                Label("Custom", systemImage: selected == "custom" ? "checkmark" : "slider.horizontal.3")
            }
            .disabled(viewModel.settings.activitySelections.customFilters == nil)
            Divider()
            Menu("All filters") {
                ForEach(catalog.filters) { entry in
                    Button(entry.name) {
                        guard !viewModel.isMaskedForRecording, !viewModel.isLocked,
                              let choice = viewModel.filter(for: entry.id) else { return }
                        viewModel.activeFilter = choice
                    }
                }
            }
            if let manage = viewModel.onManageFilters { Button("Manage filters…", action: manage) }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "square.stack.3d.up")
                Text(viewModel.selectedFilterSetName).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .font(.system(size: 11.5, weight: .medium))
            .padding(.horizontal, 8)
            .frame(minHeight: 25)
            .background(Color.secondary.opacity(0.10), in: Capsule())
        }
        .fixedSize()
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .accessibilityLabel("History filter set")
        .accessibilityValue(viewModel.selectedFilterSetName)
        .accessibilityIdentifier("history.filterSet")
        .help("Switch activity filters")
    }
}
#endif
