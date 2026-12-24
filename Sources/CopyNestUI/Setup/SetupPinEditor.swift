// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyNestCore

struct SetupPinEditor: View {
    @Binding var draft: SetupDraft
    @Binding var example: String?
    let catalog: SetupCatalog
    let library: SetupLibrary
    @State private var browsing = false

    private var pins: SetupPins { draft.value[library] }
    private var noun: String { library == .filters ? "filters" : "transforms" }

    static func matchNote(_ multiple: Bool) -> String {
        multiple ? "Show a copy in every matching filter and once in All." :
            "Show the best match and All. Filter order breaks ties."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Picker(library == .filters ? "History filter selection" : "Transform selection",
                   selection: Binding(get: { pins.usesCustom }, set: { custom in
                draft.use(custom: custom, for: library, catalog: catalog)
                example = nil
            })) {
                Text("Suggested").tag(false)
                Text("Custom").tag(true)
            }.labelsHidden().pickerStyle(.segmented).fixedSize()
                .accessibilityIdentifier("setup.\(noun).list")
            if library == .filters {
                SettingsSwitch("Allow multiple matches",
                               note: Self.matchNote(draft.value.settings.allowMultipleFilterMatches),
                               isOn: $draft.value.settings.allowMultipleFilterMatches)
                    .accessibilityIdentifier("setup.filters.multiple")
                    .padding(.horizontal, 10).padding(.vertical, 8).modifier(SettingsSurface())
            }
            HStack {
                Text("\(pins.ids.count) selected").fontWeight(.semibold)
                    .accessibilityIdentifier("setup.\(noun).count")
                Spacer()
                Button("All \(noun)…") { browsing = true }.buttonStyle(.link)
                    .accessibilityIdentifier("setup.\(noun).browse")
            }.font(.system(size: 13))
            list
            HStack {
                Button(pins.usesCustom ? "Restore Custom" : "Restore suggestions") {
                    draft.restorePins(library, catalog: catalog)
                    example = nil
                }.accessibilityIdentifier("setup.\(noun).restore")
                Spacer()
                Button("Clear selection") {
                    draft.clearPins(library, catalog: catalog)
                    example = nil
                }.accessibilityIdentifier("setup.\(noun).clear")
            }.buttonStyle(.link).font(.system(size: 13))
        }
        .sheet(isPresented: $browsing) {
            LibraryChooser(library: library, choices: catalog[library], pinned: pins.ids,
                           purpose: .select(all: { draft.pinAll(library, catalog: catalog) }),
                           toggle: { toggle($0, fromLibrary: true) }, close: { browsing = false })
                .background { PaperNestFill(role: \.plate) }
        }
    }

    private func toggle(_ id: String, fromLibrary: Bool = false) {
        draft.togglePin(id, in: library, catalog: catalog, fromLibrary: fromLibrary)
        example = pins.ids.contains(id) ? id : nil
    }

    private var list: some View {
        let rows = draft.rows(library, catalog: catalog)
        let known = Dictionary(uniqueKeysWithValues: catalog[library].map { ($0.id, $0) })
        let base = rows.base.compactMap { known[$0] }
        let added = rows.added.compactMap { known[$0] }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if base.isEmpty && added.isEmpty {
                    VStack(spacing: 6) {
                        Text("This set has no shortcuts yet.").foregroundStyle(.secondary)
                        Button("Browse all \(noun)") { browsing = true }.buttonStyle(.link)
                    }.frame(maxWidth: .infinity).padding(28)
                }
                ForEach(base) { row($0) }
                if !added.isEmpty {
                    Text("Added from the library").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary).padding(.top, 9).padding(.bottom, 3)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(added) { row($0) }
                }
            }.padding(.horizontal, 10)
        }
        .frame(minHeight: 140, maxHeight: 308).libraryCard()
        .accessibilityIdentifier("setup.\(noun).choices")
    }

    private func row(_ item: SetupChoice) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                ShortcutCheckRow(item: item, library: library, selected: pins.ids.contains(item.id), prefix: "setup.\(noun)") {
                    toggle(item.id)
                }
                Button { example = item.id } label: { Image(systemName: "info.circle") }
                    .buttonStyle(ReviewIconStyle(size: 22))
                    .accessibilityLabel("Example for " + item.name)
            }
            Divider()
        }
    }
}
#endif
