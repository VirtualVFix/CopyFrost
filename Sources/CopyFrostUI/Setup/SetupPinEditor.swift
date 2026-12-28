// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyFrostCore

struct SetupPinEditor: View {
    @Binding var draft: SetupDraft
    @Binding var example: String?
    let catalog: SetupCatalog
    let library: SetupLibrary
    @State private var browsing = false
    @State private var listFocus = SettingsPartFocus()

    private var pins: SetupPins { draft.value[library] }
    private var noun: String { library == .filters ? "filters" : "transforms" }

    static func matchNote(_ multiple: Bool) -> String {
        multiple ? String(localized: "Show a copy in every matching filter and once in All.") :
            String(localized: "Show the best match and All. Filter order breaks ties.")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsSegments(values: [false, true], selection: pins.usesCustom,
                             label: Text(library == .filters ? String(localized: "History filter selection")
                                          : String(localized: "Transform selection")),
                             focus: listFocus, compact: true, inset: 10, fontSize: 11.5,
                             identifier: { "setup.\(noun).list." + ($0 ? "custom" : "suggested") },
                             choose: { custom in
                draft.use(custom: custom, for: library, catalog: catalog)
                example = nil
            }) { custom in
                Text(custom ? String(localized: "Custom") : String(localized: "Suggested"))
            }
            .fixedSize()
            if library == .filters {
                SettingsSwitch(String(localized: "Allow multiple matches"),
                               note: Self.matchNote(draft.value.settings.allowMultipleFilterMatches), titleWeight: .medium,
                               isOn: $draft.value.settings.allowMultipleFilterMatches)
                    .accessibilityIdentifier("setup.filters.multiple")
                    .padding(.horizontal, 11).padding(.vertical, 7)
                    .frame(minHeight: 51).modifier(SettingsSurface())
            }
            HStack {
                Text("\(pins.ids.count) selected").font(.system(size: 13, weight: .semibold))
                    .accessibilityIdentifier("setup.\(noun).count")
                Spacer()
                Button(library == .filters ? String(localized: "All filters…") : String(localized: "All transforms…")) {
                    browsing = true
                }.buttonStyle(.link)
                    .accessibilityIdentifier("setup.\(noun).browse")
            }.font(.system(size: 12, weight: .medium)).frame(minHeight: 17.5)
            list.padding(.bottom, 2)
            HStack {
                Button(pins.usesCustom ? String(localized: "Restore Custom") : String(localized: "Restore suggestions")) {
                    draft.restorePins(library, catalog: catalog)
                    example = nil
                }.accessibilityIdentifier("setup.\(noun).restore")
                Spacer()
                Button("Clear selection") {
                    draft.clearPins(library, catalog: catalog)
                    example = nil
                }.accessibilityIdentifier("setup.\(noun).clear")
            }.buttonStyle(.link).font(.system(size: 12, weight: .medium))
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
                        Button(library == .filters ? String(localized: "Browse all filters")
                               : String(localized: "Browse all transforms")) { browsing = true }.buttonStyle(.link)
                    }.frame(maxWidth: .infinity).padding(28)
                }
                ForEach(base) { row($0, first: $0.id == base.first?.id) }
                if !added.isEmpty {
                    Text("Added from the library").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary).padding(.top, 9).padding(.bottom, 3).padding(.leading, 6)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(added) { row($0, first: $0.id == added.first?.id) }
                }
            }.padding(.horizontal, 5).padding(.top, 1)
        }
        .frame(minHeight: 140, maxHeight: Self.listHeight(library)).libraryCard()
        .accessibilityIdentifier("setup.\(noun).choices")
    }

    /// The filters step gives some of its height to the switch above the list.
    static func listHeight(_ library: SetupLibrary) -> CGFloat { library == .filters ? 228 : 314 }

    private func row(_ item: SetupChoice, first: Bool) -> some View {
        VStack(spacing: 0) {
            if !first { PaperNestFill(role: \.edge).frame(height: 1) }
            HStack(spacing: 3) {
                ShortcutCheckRow(item: item, library: library, selected: pins.ids.contains(item.id),
                                 prefix: "setup.\(noun)", isTall: true) {
                    toggle(item.id)
                }
                Button { example = item.id } label: { GuideGlyph("info.circle") }
                    .buttonStyle(ReviewIconStyle(size: 23))
                    .accessibilityLabel(String(localized: "Example for \(item.name)"))
            }.padding(.leading, 6).padding(.trailing, 4)
        }
    }
}
#endif
