// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyFrostCore

/// Every filter or transform, with a search field. Setup selects shortcuts here,
/// History applies one filter or pins it.
struct LibraryChooser: View {
    enum Purpose {
        case select(all: () -> Void)
        /// `nil` stands for all records.
        case use((String?) -> Void, manage: (() -> Void)?)
    }

    static let width: CGFloat = 570

    let library: SetupLibrary
    let choices: [SetupChoice]
    let pinned: [String]
    let purpose: Purpose
    let toggle: (String) -> Void
    let close: () -> Void
    @State private var query = ""
    @FocusState private var searching: Bool

    private var noun: String { library == .filters ? "filters" : "transforms" }
    private var prefix: String { "chooser.\(noun)" }

    /// `detail` is the text a row shows, so the search finds what the user reads.
    static func matches(_ choices: [SetupChoice], query: String,
                        detail: (SetupChoice) -> String = \.description) -> [SetupChoice] {
        guard let matcher = HistoryTextMatch(query.trimmingCharacters(in: .whitespacesAndNewlines)) else { return choices }
        return choices.filter { matcher.matches($0.name) || matcher.matches(detail($0)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(library == .filters ? String(localized: "All filters") : String(localized: "All transforms"))
                .font(.system(size: 15, weight: .semibold)).accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                TextField(library == .filters ? String(localized: "Search filters") : String(localized: "Search transforms"),
                          text: $query,
                          prompt: Text(library == .filters ? String(localized: "Search filters…")
                                        : String(localized: "Search transforms…")))
                    .textFieldStyle(.roundedBorder).focused($searching)
                    .accessibilityIdentifier(prefix + ".search")
                SettingsBadge(text: String(localized: "\(choices.count) choices"), color: .secondary)
            }
            list
            Text(note).settingsNote()
            footer
        }
        .padding(16).frame(width: Self.width)
        .background(ProtectedWindowAttachment())
        .onAppear { searching = true }
        .onExitCommand(perform: close)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(prefix)
    }

    private var note: String {
        switch purpose {
        case .select: String(localized: "Select the shortcuts you want to keep.")
        case .use: String(localized: "Choose any filter to use it now. Pin one to keep it in History.")
        }
    }

    private func detail(_ item: SetupChoice) -> String {
        if case .select = purpose { return PaperNestCatalog.guide(for: item, in: library) }
        return item.description
    }

    private var list: some View {
        let found = Self.matches(choices, query: query, detail: detail)
        return ScrollView {
            LazyVStack(spacing: 0) {
                if case let .use(use, _) = purpose, query.isEmpty {
                    Button { use(nil) } label: {
                        Text("All records").fontWeight(.medium)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier(prefix + ".all")
                    Divider()
                }
                if found.isEmpty {
                    VStack(spacing: 5) {
                        Text(library == .filters ? String(localized: "No matching filters")
                             : String(localized: "No matching transforms")).fontWeight(.semibold)
                        Text("Try a different search.").foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity).padding(28)
                }
                ForEach(found) { item in
                    row(item)
                    Divider()
                }
            }
        }
        .frame(height: 342).libraryCard()
    }

    @ViewBuilder private func row(_ item: SetupChoice) -> some View {
        let selected = pinned.contains(item.id)
        switch purpose {
        case .select:
            ShortcutCheckRow(item: item, library: library, selected: selected, prefix: prefix) { toggle(item.id) }
                .padding(.horizontal, 10)
        case let .use(use, _):
            HStack(spacing: 6) {
                Button { use(item.id) } label: {
                    ShortcutLabel(item: item, library: library, detail: item.description).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(item.name).accessibilityHint(item.description)
                    .accessibilityIdentifier("\(prefix).use.\(item.id)")
                Button { toggle(item.id) } label: { Image(systemName: selected ? "pin.fill" : "pin") }
                    .buttonStyle(ReviewIconStyle(size: 22))
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                    .accessibilityLabel(selected ? String(localized: "Unpin \(item.name)") : String(localized: "Pin \(item.name)"))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("\(prefix).pin.\(item.id)")
            }.padding(.horizontal, 10)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            switch purpose {
            case let .select(all):
                Button("Select all", action: all).buttonStyle(.link)
                    .accessibilityIdentifier(prefix + ".selectAll")
                SettingsBadge(text: String(localized: "\(pinned.count) selected"), color: .secondary)
            case let .use(_, manage):
                if let manage {
                    Button(library == .filters ? String(localized: "Manage filters") : String(localized: "Manage transforms"),
                           action: manage).buttonStyle(.link)
                        .accessibilityIdentifier(prefix + ".manage")
                }
            }
            Spacer()
            Button("Done", action: close).buttonStyle(ReviewButtonStyle(primary: true))
                .keyboardShortcut(.defaultAction).accessibilityIdentifier(prefix + ".done")
        }
    }
}

struct ShortcutLabel: View {
    /// A row of the lists in Setup. The library sheets have smaller ones.
    static let tall: CGFloat = 45
    let item: SetupChoice
    let library: SetupLibrary
    let detail: String
    var isTall = false
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        HStack(spacing: 8) {
            if isTall {
                GuideGlyph(item, in: library).foregroundStyle(palette.dim)
            } else {
                LibraryGlyph(item: item, library: library)
            }
            VStack(alignment: .leading, spacing: isTall ? 3 : 1) {
                Text(item.name).font(.system(size: isTall ? 12.5 : 13, weight: .medium)).lineLimit(1)
                if !detail.isEmpty {
                    Text(detail).font(.system(size: isTall ? 11.5 : 11)).foregroundStyle(palette.dim)
                        .lineLimit(isTall ? 2 : 1)
                        .fixedSize(horizontal: false, vertical: isTall)
                }
            }
            .padding(.vertical, isTall ? 5 : 0)
            Spacer(minLength: 4)
        }.frame(minHeight: isTall ? Self.tall : 34)
    }
}

struct ShortcutCheckRow: View {
    let item: SetupChoice
    let library: SetupLibrary
    let selected: Bool
    let prefix: String
    var isTall = false
    let toggle: () -> Void

    private var detail: String { PaperNestCatalog.guide(for: item, in: library) }

    var body: some View {
        // The system checkbox lines up with the title, so it stands beside the label here.
        HStack(spacing: isTall ? 8 : 7) {
            Toggle(item.name, isOn: Binding(get: { selected }, set: { if $0 != selected { toggle() } }))
                .toggleStyle(.checkbox).labelsHidden().frame(width: isTall ? 14 : nil)
                .accessibilityLabel(item.name).accessibilityHint(detail)
                .accessibilityIdentifier("\(prefix).choice.\(item.id)")
            ShortcutLabel(item: item, library: library, detail: detail, isTall: isTall).contentShape(Rectangle())
                .onTapGesture(perform: toggle)
                .accessibilityHidden(true)
        }
        .help(detail)
    }
}
#endif
