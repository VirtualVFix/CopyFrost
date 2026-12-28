// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI

struct LibrarySettingsPane: View {
    @Binding var settings: AppSettings
    @Binding var transforms: TransformConfig
    var mode: ActivitySelectionPane.Mode
    var pastes = false
    var onReviewTerminal: (() -> Void)?
    var onOpenHistory: (() -> Void)?
    var onPreviewTransforms: (() -> Void)?
    var onPreviewFilter: (@MainActor (String) -> Void)?
    /// Set when the window heading shows the note and the New button. It counts that button's clicks.
    var headingRequest: Int?
    /// True after a command outside Settings asked for a new filter or transform.
    var opensEditor: Binding<Bool> = .constant(false)
    @State private var draft: ActivityFilterRule?
    @State private var recipe: TransformDraft?
    @State private var removal: ActivityFilterRule?
    @Environment(\.settingsPart) private var part

    private var catalog: SetupCatalog {
        PaperNestCatalog.make(available: transforms.availableTransforms(), custom: settings.userFilterChoices)
    }

    private func snapshot(using catalog: SetupCatalog) -> Binding<SetupSnapshot> {
        Binding(get: { catalog.snapshot(settings) }, set: { update in
            var next = settings
            next.activitySelections = update.appliedSettings.activitySelections
            settings = next
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            if mode != .transforms || part == nil || part == "pinned" {
                selection
                    .onChange(of: headingRequest) { _, request in
                        guard request != nil, recipe == nil, draft == nil,
                              mode == .filters || mode == .transforms && part == "pinned" else { return }
                        selection.add()
                    }
            }
            if mode == .transforms && part != "pinned" {
                TransformsSettingsPane(config: $transforms, onReviewTerminal: onReviewTerminal,
                                       onOpenHistory: onOpenHistory, onPinNewTransform: pin,
                                       newTransformRequest: headingRequest,
                                       repeatKey: TransformsSettingsPane.repeatKey(settings.shortcuts), pastes: pastes)
            }
        }
        .onChange(of: opensEditor.wrappedValue, initial: true) { _, opens in
            guard opens else { return }
            opensEditor.wrappedValue = false
            if recipe == nil, draft == nil { selection.add() }
        }
        .sheet(item: $recipe) { draft in
            TransformEditor(config: $transforms, initial: draft, onPinNewTransform: pin)
        }
        .sheet(item: $draft, content: filterEditor)
        .question($removal, ask: { _ in
            .question(String(localized: "Remove this filter?"), String(localized: "The saved copies stay in History."),
                      choices: [String(localized: "Remove")], removing: String(localized: "Remove"))
        }, onConfirm: { filter in
            var next = settings
            next.customHistoryFilters.removeAll { $0.id == filter.id }
            next.activitySelections.customFilters?.removeAll { $0 == filter.id }
            settings = next
        })
    }

    var selection: LibrarySelectionView {
        let choices = catalog
        let editable = transforms.recipes.filter { TransformEditorSession.allows($0.mode) }
        return LibrarySelectionView(
            mode: mode, snapshot: snapshot(using: choices), selection: SetupActivitySelection(catalog: choices),
            multipleMatches: $settings.allowMultipleFilterMatches,
            editableIDs: mode == .filters ? Set(settings.customHistoryFilters.map(\.id))
                : Set(editable.map { $0.transformID.rawValue }),
            onPreview: mode == .transforms ? (onPreviewTransforms ?? onOpenHistory) : onOpenHistory,
            onPreviewFilter: onPreviewFilter,
            showsIntro: headingRequest == nil || mode == .transforms && part != "pinned",
            add: {
                if mode == .filters {
                    #if COPYFROST_NEW_FILTER
                    draft = ActivityFilterRule(name: "", conditions: [.init(.text, "")])
                    #endif
                } else {
                    #if COPYFROST_NEW_TRANSFORM
                    recipe = TransformExample.newDraft(in: transforms)
                    #endif
                }
            },
            edit: { id in
                if mode == .filters {
                    draft = settings.customHistoryFilters.first { $0.id == id }
                } else if let current = recipeDraft(for: id) {
                    recipe = current
                }
            }
        )
    }

    func recipeDraft(for id: String) -> TransformDraft? {
        guard case let .recipe(entry)? = transforms.transform(withID: TransformID(id)),
              TransformEditorSession.allows(entry.mode) else { return nil }
        return TransformDraft(editing: entry)
    }

    private func filterEditor(_ filter: ActivityFilterRule) -> some View {
        let existing = settings.customHistoryFilters.first { $0.id == filter.id }
        // The names on screen as well, so that two filters never look the same. A saved filter is only checked against
        // the English ones: after a change of language it must not become invalid.
        let taken = settings.customHistoryFilters.map(\.name) + ActivityFilterCatalog.builtIns.map(\.name)
        return ActivityFilterEditor(rule: existing, existingNames: taken,
                                    filterSet: settings.filterSetName, onSave: save, onCancel: { draft = nil },
                                    onRemove: existing.map { rule in { draft = nil; removal = rule } })
    }

    private func pin(_ id: TransformID) {
        var next = settings
        var item = catalog.snapshot(settings)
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
            #if COPYFROST_NEW_FILTER
            guard next.customHistoryFilters.count < 100 else { NSSound.beep(); return }
            next.customHistoryFilters.append(filter)
            var ids = next.chosenFilterIDs
            if !ids.contains(filter.id) { ids.append(filter.id) }
            next.activitySelections.saveCustomFilters(ids)
            #else
            // The rule was deleted while its editor was open. Only a build with New Filter adds rules.
            draft = nil
            return
            #endif
        }
        settings = next
        draft = nil
    }
}

struct ExportSettingsGroup: View {
    @Binding var settings: AppSettings
    @Environment(\.paperNestPalette) private var palette
    @State private var folderError = false

    private var location: String {
        guard !settings.exportFolderBookmark.isEmpty else { return String(localized: "Downloads") }
        guard let resolved = try? FolderAccess.resolve(bookmark: settings.exportFolderBookmark),
              !resolved.isStale else { return String(localized: "Choose the folder again") }
        return resolved.url.lastPathComponent
    }

    var body: some View {
        SettingsGroup(String(localized: "Save to File")) {
            SettingsRow(String(localized: "Default folder"), note: String(localized: "Choose a different folder for any individual save.")) {
                Image(systemName: "folder").foregroundStyle(palette.link).accessibilityHidden(true)
                Text(verbatim: location)
                    .lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: 150)
                Button("Choose…") { choose() }
                    .buttonStyle(ReviewButtonStyle(.settingsSmall))
                    .fixedSize()
                    .accessibilityIdentifier("general.exportFolder")
                Button(String(localized: "reset.action", defaultValue: "Reset", comment: "Button that restores the default")) {
                    settings.exportFolderBookmark = Data()
                }
                    .buttonStyle(.link)
                    .fixedSize()
                    .disabled(settings.exportFolderBookmark.isEmpty)
            }
            SettingsRow(String(localized: "Default for text"), note: String(localized: "Use the closest available format.")) {
                MenuField(String(localized: "Default for text"), selection: $settings.exportTextPreference,
                          choices: ExportTextPreference.allCases.map { ($0, $0.title) })
            }
            SettingsRow(String(localized: "Save a copy of the selected record")) {
                Button("Keyboard shortcuts…") { SettingsView.reveal("keyboard.global") }
                    .buttonStyle(.link)
                    .accessibilityIdentifier("general.keyboard")
                ShortcutKeycap("⇧⌘S")
            }
        }
        .question(isPresented: $folderError, ask: {
            .question(String(localized: "Choose a different folder"),
                      String(localized: "CopyFrost couldn’t save access to this folder. The previous location was kept."),
                      cancel: String(localized: "OK"), choices: [])
        }, onConfirm: {})
    }

    private func choose() {
        Task { @MainActor in
            guard let url = await FolderAccess.presentPicker(
                message: String(localized: "Choose the starting folder for Save to File.")) else { return }
            do { settings.exportFolderBookmark = try FolderAccess.makeBookmark(for: url) }
            catch { folderError = true }
        }
    }
}
#endif
