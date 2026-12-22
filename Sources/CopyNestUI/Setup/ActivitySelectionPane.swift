// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import CopyNestCore

public struct ActivitySelectionPane: View {
    public enum Mode: Hashable, Sendable {
        case activities, filters, transforms
    }

    private let mode: Mode
    @Binding private var snapshot: SetupSnapshot
    private let selection: SetupActivitySelection
    private let customIDs: Set<String>
    let onAdd: (() -> Void)?
    private let onEdit: ((String) -> Void)?
    @State private var selectedID: String?
    @State private var query = ""
    @State private var example: SetupChoice?

    public init(mode: Mode, snapshot: Binding<SetupSnapshot>, catalog: SetupCatalog,
                customFilterIDs: Set<String> = [], customTransformIDs: Set<String> = [],
                onAddFilter: (() -> Void)? = nil, onEditFilter: ((String) -> Void)? = nil,
                onAddTransform: (() -> Void)? = nil, onEditTransform: ((String) -> Void)? = nil) {
        self.mode = mode
        self._snapshot = snapshot
        selection = SetupActivitySelection(catalog: catalog)
        switch mode {
        case .activities:
            customIDs = []
            onAdd = nil
            onEdit = nil
        case .filters:
            customIDs = customFilterIDs
            onAdd = onAddFilter
            onEdit = onEditFilter
        case .transforms:
            customIDs = customTransformIDs
            onAdd = onAddTransform
            onEdit = onEditTransform
        }
    }

    private var catalog: SetupCatalog { selection.catalog }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch mode {
            case .activities: overview
            case .filters: libraryPane(.filters)
            case .transforms: libraryPane(.transforms)
            }
        }
        .font(.system(size: 12.5))
        .padding(.horizontal, 16).padding(.vertical, 12)
        .onChange(of: mode) { _, _ in
            query = ""
            example = nil
            selectedID = nil
        }
    }

    func send(_ action: SetupActivitySelection.Action) {
        let current = snapshot
        let next = selection.applying(action, to: current)
        if next != current { snapshot = next }
    }

    func editAction(for id: String) -> (() -> Void)? {
        guard let onEdit, customIDs.contains(id) else { return nil }
        let library: SetupLibrary = mode == .filters ? .filters : .transforms
        guard catalog[library].contains(where: { $0.id == id }) else { return nil }
        return { onEdit(id) }
    }

    func sample(for id: String) -> SetupIllustration? {
        guard mode != .activities else { return nil }
        let library: SetupLibrary = mode == .filters ? .filters : .transforms
        guard let item = catalog[library].first(where: { $0.id == id }) else { return nil }
        return SetupIllustration(snapshot: snapshot, catalog: catalog,
                                 scene: library == .filters ? .filters : .transforms, example: item)
    }

    private var preview: SetupActivity? {
        if let selectedID { return catalog.activity(selectedID) }
        let source = snapshot.filters.suggestedBy ?? snapshot.activities
        return source.first.flatMap { catalog.activity($0) } ?? catalog.basic
    }

    @ViewBuilder private var overview: some View {
        Text("Activity sets").font(.headline).accessibilityAddTraits(.isHeader)
        Text("Preview a set, then apply one list or both. Your Custom lists stay available.")
            .settingsNote()
        HStack(spacing: 10) {
            ForEach(SetupLibrary.allCases, id: \.self) { library in
                HStack {
                    Image(systemName: library == .filters ? "line.3.horizontal.decrease.circle" : "wand.and.stars")
                        .foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(library.title).font(.caption).foregroundStyle(.secondary)
                        Text(selection.activeName(library, in: snapshot)).fontWeight(.medium)
                            .accessibilityIdentifier("activity.current.\(library.rawValue)")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(9).activityCard()
            }
        }
        HStack(alignment: .top, spacing: 10) {
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach([catalog.basic] + catalog.activities) { activity in
                        activityButton(activity)
                    }
                }.padding(5)
            }
            .frame(width: 149).activityCard()
            VStack(alignment: .leading, spacing: 9) {
                if let preview {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 9) {
                            Label(preview.choice.name, systemImage: preview.choice.symbol).font(.headline)
                                .accessibilityIdentifier("activity.preview")
                            Text(preview.choice.description).settingsNote()
                            recommendations(.filters, activity: preview)
                            recommendations(.transforms, activity: preview)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(2)
                    }.id(preview.id)
                    Button("Use both lists") { send(.use(preview.id, only: nil)) }
                        .buttonStyle(ReviewButtonStyle(primary: true))
                        .accessibilityHint("Apply both lists from " + preview.choice.name)
                        .accessibilityIdentifier("activity.apply.both")
                } else {
                    Text("This set is no longer available. Choose another activity.").settingsNote()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(10).activityCard()
        }
        .frame(minHeight: 185, idealHeight: 300, maxHeight: .infinity)
    }

    private func activityButton(_ activity: SetupActivity) -> some View {
        let selected = activity.id == preview?.id
        return Button {
            selectedID = activity.id
        } label: {
            HStack(spacing: 6) {
                Image(systemName: activity.choice.symbol)
                    .foregroundStyle(Color.accentColor).frame(width: 18)
                Text(activity.choice.name).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark").font(.caption.bold()) }
            }
            .padding(7).frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            .background(selected ? Color.accentColor.opacity(0.15) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Preview " + activity.choice.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("activity.card.\(activity.id)")
    }

    private func recommendations(_ library: SetupLibrary, activity: SetupActivity) -> some View {
        let names = selection.recommendedNames(library, for: activity)
        return VStack(alignment: .leading, spacing: 5) {
            Divider()
            Text("\(library.title) · \(names.count)").fontWeight(.semibold)
            Text(names.isEmpty ? "No pinned shortcuts" : names.joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button(library == .filters ? "Use filters only" : "Use transforms only") {
                send(.use(activity.id, only: library))
            }
            .buttonStyle(.link)
            .accessibilityHint("Apply this list from " + activity.choice.name + " and keep the other list.")
            .accessibilityIdentifier("activity.apply.\(library.rawValue)")
        }
    }

    @ViewBuilder private func libraryPane(_ library: SetupLibrary) -> some View {
        let filters = library == .filters
        HStack {
            Text(library.title).font(.headline).accessibilityAddTraits(.isHeader)
            Spacer()
            if let onAdd {
                Button(filters ? "New filter…" : "New transform…", systemImage: "plus") { onAdd() }
                    .buttonStyle(ReviewButtonStyle(primary: true, compact: true))
                    .accessibilityIdentifier("activity.\(library.rawValue).add")
            }
        }
        Text(filters ? "All stays first. Pin, unpin or move a filter to update your Custom list." :
             "Compatible pins appear first. Changing their order updates Custom without running a transform.")
            .settingsNote()
        HStack(spacing: 8) {
            Text("Active set").foregroundStyle(.secondary)
            Menu {
                ForEach([catalog.basic] + catalog.activities) { activity in
                    Button(activity.choice.name) { send(.use(activity.id, only: library)) }
                        .accessibilityIdentifier("activity.\(library.rawValue).set.\(activity.id)")
                }
            } label: {
                Text(selection.activeName(library, in: snapshot))
            }
            .frame(maxWidth: 180)
            .accessibilityLabel(library.title + " activity")
            .accessibilityValue(selection.activeName(library, in: snapshot))
            .accessibilityIdentifier("activity.\(library.rawValue).set")
            Spacer()
            Button("Restore Custom") { send(.restore(library)) }
                .buttonStyle(ReviewButtonStyle(compact: true))
                .disabled(snapshot[library].custom == nil || snapshot[library].usesCustom)
                .accessibilityHint("Restore the last Custom order for " + library.rawValue)
                .accessibilityIdentifier("activity.\(library.rawValue).restore")
        }
        HStack(alignment: .top, spacing: 10) {
            available(library)
            pinned(library)
        }
        .frame(minHeight: 195, idealHeight: 300, maxHeight: .infinity)
        .popover(item: $example) { choice in
            VStack(alignment: .leading, spacing: 8) {
                if let illustration = sample(for: choice.id) {
                    Text("Example · " + choice.name).font(.headline)
                    Text("This example uses sample data and leaves your pins unchanged.").settingsNote()
                    ScrollView { illustration.padding(10) }
                } else {
                    Text("This example is no longer available.").settingsNote()
                }
                Button("Done") { example = nil }.keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("activity.\(library.rawValue).sample.done")
            }
            .padding(14).frame(width: 380, height: 410)
            .background(ProtectedWindowAttachment())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("activity.\(library.rawValue).sample")
        }
    }

    private func available(_ library: SetupLibrary) -> some View {
        let items = selection.available(library, query: query)
        return VStack(alignment: .leading, spacing: 6) {
            Text("Available · \(items.count)").fontWeight(.semibold)
            TextField(library == .filters ? "Search filters" : "Search transforms", text: $query)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("activity.\(library.rawValue).search")
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 5) {
                    if items.isEmpty { Text("No matching shortcuts.").settingsNote() }
                    ForEach(items) { choice in
                        availableRow(choice, library: library)
                        Divider()
                    }
                }.padding(2)
            }.id(query)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(9).activityCard()
    }

    private func availableRow(_ item: SetupChoice, library: SetupLibrary) -> some View {
        let active = snapshot[library].ids.contains(item.id)
        let prefix = "activity." + library.rawValue
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 2) {
                Text(item.name).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 1)
                if let edit = editAction(for: item.id) {
                    tool("pencil", "Edit " + item.name, "\(prefix).edit.\(item.id)") { edit() }
                }
                tool(active ? "pin.fill" : "pin", (active ? "Unpin " : "Pin ") + item.name,
                     "\(prefix).pin.\(item.id)") {
                    send(active ? .unpin(item.id, in: library) : .pin(item.id, in: library))
                }
            }
            Text(item.description).settingsNote()
            Button("Test example", systemImage: "play.circle") { example = item }
                .font(.caption).buttonStyle(.link)
                .accessibilityLabel("Test example for " + item.name)
                .accessibilityHint("Show a sample without running code or changing pins.")
                .accessibilityIdentifier("\(prefix).example.\(item.id)")
        }.padding(.vertical, 2)
    }

    private func pinned(_ library: SetupLibrary) -> some View {
        let ids = snapshot[library].ids
        return VStack(alignment: .leading, spacing: 6) {
            Text("Pinned · \(ids.count)").fontWeight(.semibold)
                .accessibilityIdentifier("activity.\(library.rawValue).count")
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    if ids.isEmpty {
                        Text(library == .filters ? "Only All is visible." : "No transforms pinned.").settingsNote()
                    }
                    ForEach(Array(ids.enumerated()), id: \.element) { index, id in
                        pinnedRow(id, index: index, library: library)
                        Divider()
                    }
                }.padding(2)
            }
            Button(library == .filters ? "Pin all filters" : "Pin all transforms") {
                send(.pinAll(library))
            }
            .buttonStyle(ReviewButtonStyle(compact: true))
            .disabled(catalog[library].isEmpty)
            .help("Pin the entire library in its listed order, including shortcuts outside the search results.")
            .accessibilityHint("Updates Custom with the entire library, including shortcuts outside the search results.")
            .accessibilityIdentifier("activity.\(library.rawValue).pinAll")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(9).activityCard()
    }

    private func pinnedRow(_ id: String, index: Int, library: SetupLibrary) -> some View {
        let name = catalog[library].first { $0.id == id }?.name ?? "Unavailable shortcut"
        let prefix = "activity." + library.rawValue
        return HStack(spacing: 1) {
            Text("\(index + 1)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .frame(minWidth: 17, alignment: .leading)
            Text(name).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 1)
            tool("chevron.up", "Move " + name + " up", "\(prefix).up.\(id)") {
                send(.move(id, by: -1, in: library))
            }.disabled(index == 0)
            tool("chevron.down", "Move " + name + " down", "\(prefix).down.\(id)") {
                send(.move(id, by: 1, in: library))
            }.disabled(index == snapshot[library].ids.count - 1)
            tool("pin.slash", "Unpin " + name, "\(prefix).unpin.\(id)") { send(.unpin(id, in: library)) }
        }.frame(minHeight: 28)
    }

    private func tool(_ symbol: String, _ label: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(ReviewIconStyle(size: 23))
            .help(label).accessibilityLabel(label).accessibilityIdentifier(id)
    }
}

private extension View {
    func activityCard() -> some View {
        background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color(nsColor: .separatorColor))
                .allowsHitTesting(false))
    }
}
#endif
