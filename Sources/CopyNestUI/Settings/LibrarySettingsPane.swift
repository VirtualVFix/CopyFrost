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
    var onPreviewTransforms: (() -> Void)?
    var onPreviewFilter: (@MainActor (String) -> Void)?
    /// Set when the window heading shows the note and the New button. It counts that button's clicks.
    var headingRequest: Int?
    @State private var draft: ActivityFilterRule?
    @State private var recipe: TransformDraft?
    @State private var removal: ActivityFilterRule?
    @State private var windowHeight = CGFloat.infinity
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
                                       repeatKey: TransformsSettingsPane.repeatKey(settings.shortcuts))
            }
        }
        .modifier(SettingsWindowHeight(height: $windowHeight))
        .sheet(item: $recipe) { draft in
            TransformEditor(config: $transforms, initial: draft, windowHeight: windowHeight,
                            onPinNewTransform: pin)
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
                    recipe = TransformExample.newDraft()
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
        guard !settings.exportFolderBookmark.isEmpty else { return "Downloads" }
        guard let resolved = try? FolderAccess.resolve(bookmark: settings.exportFolderBookmark),
              !resolved.isStale else { return "Choose the folder again" }
        return resolved.url.lastPathComponent
    }

    var body: some View {
        SettingsGroup("Save to File") {
            SettingsRow("Default folder", note: "Choose a different folder for any individual save.") {
                Image(systemName: "folder").foregroundStyle(palette.link).accessibilityHidden(true)
                Text(verbatim: location)
                    .lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: 150)
                Button("Choose…") { choose() }
                    .buttonStyle(ReviewButtonStyle(compact: true, width: 87))
                    .accessibilityIdentifier("general.exportFolder")
                Button("Reset") { settings.exportFolderBookmark = Data() }
                    .buttonStyle(.link)
                    .disabled(settings.exportFolderBookmark.isEmpty)
            }
            SettingsRow("Default for text", note: "Use the closest available format.") {
                Picker("Default for text", selection: $settings.exportTextPreference) {
                    ForEach(ExportTextPreference.allCases, id: \.self) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                .labelsHidden()
                .frame(width: 149)
            }
            SettingsRow("Save a copy of the selected record") {
                Button("Keyboard shortcuts…") { SettingsView.reveal("keyboard.global") }
                    .buttonStyle(.link)
                    .accessibilityIdentifier("general.keyboard")
                ShortcutKeycap("⇧⌘S")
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
