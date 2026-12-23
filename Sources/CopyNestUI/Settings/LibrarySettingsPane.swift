// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyNestCore
import SwiftUI

struct LibrarySettingsPane: View {
    @Binding var settings: AppSettings
    @Binding var transforms: TransformConfig
    var mode: ActivitySelectionPane.Mode
    var onReviewTerminal: (() -> Void)?
    var onOpenHistory: (() -> Void)?
    @State private var draft: ActivityFilterRule?
    @State private var recipe: TransformDraft?
    @State private var removal: ActivityFilterRule?
    @State private var pane: TransformPane = .pinned
    @Environment(\.settingsSearchTarget) private var target

    private enum TransformPane: String, CaseIterable {
        case pinned = "Pinned", configuration = "Recipes & options"
    }

    private var catalog: SetupCatalog {
        PaperNestCatalog.make(available: transforms.availableTransforms(), custom: settings.userFilterChoices)
    }

    private var snapshot: Binding<SetupSnapshot> {
        Binding(get: { catalog.snapshot(settings, captureEnabled: false) }, set: { update in
            var next = settings
            next.activitySelections = update.appliedSettings.activitySelections
            settings = next
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            if mode == .transforms {
                Picker("Transform settings", selection: $pane) {
                    ForEach(TransformPane.allCases, id: \.self) { part in Text(part.rawValue).tag(part) }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(maxWidth: 342)
                .padding(.top, 14)
                .accessibilityIdentifier("transforms.sections")
            }
            if mode == .filters {
                SettingsSwitch("Allow multiple matches",
                               note: "A copy can appear in more than one filter. Turn this off to show it only in its best match and All.",
                               isOn: $settings.allowMultipleFilterMatches)
                    .padding(.horizontal, 17)
                    .padding(.top, 13)
                    .accessibilityIdentifier("filters.multiple")
            }
            if mode == .transforms && pane == .configuration {
                TransformsSettingsPane(config: $transforms, onReviewTerminal: onReviewTerminal,
                                       onOpenHistory: onOpenHistory, onPinNewTransform: pin)
                    .formStyle(.grouped)
            } else {
                selection
            }
        }
        .onChange(of: target?.id, initial: true) { _, _ in
            guard mode == .transforms, let target, target.section == .transforms else { return }
            pane = target.showsTransformOptions ? .configuration : .pinned
        }
        .sheet(item: $recipe) { draft in
            TransformEditor(config: $transforms, initial: draft, onPinNewTransform: pin)
        }
        .sheet(item: $draft, content: filterEditor)
        .alert("Remove this filter?", isPresented: Binding(
            get: { removal != nil }, set: { if !$0 { removal = nil } }
        ), presenting: removal) { filter in
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                var next = settings
                next.customHistoryFilters.removeAll { $0.id == filter.id }
                next.activitySelections.customFilters?.removeAll { $0 == filter.id }
                settings = next
            }
        } message: { _ in
            Text("The saved copies stay in History.")
        }
    }

    private var selection: some View {
        ActivitySelectionPane(
            mode: mode, snapshot: snapshot, catalog: catalog,
            customFilterIDs: Set(settings.customHistoryFilters.map(\.id)),
            customTransformIDs: Set(transforms.recipes.map { $0.transformID.rawValue }),
            onAddFilter: { draft = ActivityFilterRule(name: "", conditions: [.init(.text, "")]) },
            onEditFilter: { id in draft = settings.customHistoryFilters.first { $0.id == id } },
            onAddTransform: { recipe = TransformExample.newDraft() },
            onEditTransform: { id in
                guard let entry = transforms.recipes.first(where: { $0.transformID.rawValue == id }),
                      TransformEditorSession.allows(entry.mode) else { return }
                recipe = TransformDraft(editing: entry)
            }
        )
    }

    private func filterEditor(_ filter: ActivityFilterRule) -> some View {
        let existing = settings.customHistoryFilters.first { $0.id == filter.id }
        return VStack(spacing: 0) {
            ActivityFilterEditor(rule: existing, existingNames: settings.customHistoryFilters.map(\.name),
                                 onSave: save, onCancel: { draft = nil })
            if let existing {
                Button("Remove filter…", role: .destructive) { draft = nil; removal = existing }
                    .buttonStyle(.link)
                    .padding(.bottom, 12)
            }
        }
    }

    private func pin(_ id: TransformID) {
        var next = settings
        var item = catalog.snapshot(settings, captureEnabled: false)
        let key = PaperNestCatalog.key(for: id)
        if !item.transforms.ids.contains(key) { item.transforms.ids.append(key) }
        item.transforms.saveCustom()
        next.activitySelections = item.appliedSettings.activitySelections
        settings = next
    }

    private func save(_ filter: ActivityFilterRule) {
        var next = settings
        if let index = next.customHistoryFilters.firstIndex(where: { $0.id == filter.id }) {
            next.customHistoryFilters[index] = filter
        } else {
            guard next.customHistoryFilters.count < 100 else { NSSound.beep(); return }
            next.customHistoryFilters.append(filter)
            var ids = next.chosenFilterIDs
            if !ids.contains(filter.id) { ids.append(filter.id) }
            next.activitySelections.filters = "custom"
            next.activitySelections.customFilters = ids
        }
        settings = next
        draft = nil
    }
}

struct ExportSettingsGroup: View {
    @Binding var settings: AppSettings
    @State private var folderError = false

    private var location: String {
        guard !settings.exportFolderBookmark.isEmpty else { return "Downloads" }
        guard let resolved = try? FolderAccess.resolve(bookmark: settings.exportFolderBookmark),
              !resolved.isStale else { return "Choose the folder again" }
        return resolved.url.lastPathComponent
    }

    var body: some View {
        SettingsGroup("Save to File", note: "Choose a starting folder and text format. You can change both for a single copy.") {
            SettingsRow("Default folder", note: location) {
                Button("Choose…") { choose() }
                    .buttonStyle(ReviewButtonStyle(compact: true, width: 87))
                    .accessibilityIdentifier("general.exportFolder")
                Button("Reset") { settings.exportFolderBookmark = Data() }
                    .buttonStyle(.link)
                    .disabled(settings.exportFolderBookmark.isEmpty)
            }
            SettingsRow("Text format") {
                Picker("Text format", selection: $settings.exportTextPreference) {
                    ForEach(ExportTextPreference.allCases, id: \.self) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                .labelsHidden()
                .frame(width: 149)
            }
        }
        .alert("Choose a different folder", isPresented: $folderError) {
            Button("OK") {}
        } message: { Text("CopyFrost couldn’t save access to this folder. The previous location was kept.") }
    }

    private func choose() {
        Task { @MainActor in
            guard let url = await FolderAccess.presentPicker(message: "Choose the starting folder for Save to File.") else { return }
            do { settings.exportFolderBookmark = try FolderAccess.makeBookmark(for: url) }
            catch { folderError = true }
        }
    }
}
#endif
