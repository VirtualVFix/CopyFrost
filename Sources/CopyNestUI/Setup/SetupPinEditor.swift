// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyNestCore

struct SetupPinEditor: View {
    @Binding var draft: SetupDraft
    @Binding var example: SetupChoice?
    let catalog: SetupCatalog
    let library: SetupLibrary
    @State private var showAll = false
    @State private var search = ""

    private var pins: SetupPins { draft.value[library] }

    private var rows: [SetupChoice] {
        let options = catalog[library]
        let suggested = draft.suggestions(library, catalog: catalog)
        let available = showAll ? options.map(\.id) : pins.usesCustom ? pins.custom ?? [] : suggested
        var seen = Set<String>()
        return (pins.ids + available).compactMap { id in
            guard seen.insert(id).inserted, let item = options.first(where: { $0.id == id }) else { return nil }
            return search.isEmpty || HistoryTextMatch.matches(item.name, query: search) ? item : nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Picker(library.title, selection: Binding(get: { pins.usesCustom }, set: { restore($0) })) {
                Text("Suggested").tag(false)
                Text("Custom").tag(true).disabled(pins.custom == nil)
            }.labelsHidden().pickerStyle(.segmented)
            if library == .filters {
                Toggle("Allow multiple matches", isOn: $draft.value.settings.allowMultipleFilterMatches)
                Toggle("Wrap filters", isOn: $draft.value.settings.wrapFilters)
            }
            HStack {
                TextField(library == .filters ? "Find a filter" : "Find a transform", text: $search)
                    .textFieldStyle(.roundedBorder)
                Toggle(library == .filters ? "All filters" : "All transforms", isOn: $showAll)
                    .toggleStyle(.button)
                if showAll {
                    Button("Pin all") {
                        let existing = Set(pins.ids)
                        draft.value[library].ids += catalog[library].map(\.id).filter { !existing.contains($0) }
                    }.buttonStyle(ReviewButtonStyle(compact: true))
                }
            }
            HStack {
                Button(pins.custom == nil ? "Use as Custom" : "Update Custom") {
                    draft.value[library].saveCustom()
                }
                Button(pins.usesCustom ? "Restore Custom" : "Restore suggestions") { restore(pins.usesCustom) }
                Button("Clear selection") { draft.value[library].ids = []; example = nil }
            }.buttonStyle(ReviewButtonStyle(compact: true))
            if rows.isEmpty { Text("No matching shortcuts.").foregroundStyle(.secondary) }
            ForEach(rows) { item in
                row(item)
                Divider()
            }
        }
    }

    private func restore(_ custom: Bool) {
        draft.restoreList(library, custom: custom, catalog: catalog)
        example = nil
        search = ""
        showAll = false
    }

    private func row(_ item: SetupChoice) -> some View {
        let index = pins.ids.firstIndex(of: item.id)
        return HStack(spacing: 5) {
            Toggle(isOn: Binding(get: { index != nil }, set: { pinned in
                guard pinned != pins.ids.contains(item.id) else { return }
                draft.togglePin(item.id, in: library)
                example = pinned ? item : nil
            })) {
                VStack(alignment: .leading, spacing: 3) {
                    Label(item.name, systemImage: item.symbol).fontWeight(.medium)
                    Text(item.description).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.checkbox)
            .accessibilityLabel("Pin " + item.name)
            Spacer(minLength: 4)
            if let index {
                Button { draft.move(item.id, in: library, by: -1) } label: { Image(systemName: "chevron.up") }
                    .disabled(index == 0).accessibilityLabel("Move " + item.name + " up")
                Button { draft.move(item.id, in: library, by: 1) } label: { Image(systemName: "chevron.down") }
                    .disabled(index == pins.ids.count - 1).accessibilityLabel("Move " + item.name + " down")
            }
            Button { example = item } label: { Image(systemName: "info.circle") }
                .accessibilityLabel("Show example for " + item.name)
        }.buttonStyle(ReviewIconStyle(size: 22))
    }
}
#endif
