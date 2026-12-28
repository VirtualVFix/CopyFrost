// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI

struct LibrarySelectionView: View {
    @Environment(\.paperNestPalette) private var palette
    let mode: ActivitySelectionPane.Mode
    @Binding var snapshot: SetupSnapshot
    let selection: SetupActivitySelection
    @Binding var multipleMatches: Bool
    let editableIDs: Set<String>
    let onPreview: (() -> Void)?
    var onPreviewFilter: (@MainActor (String) -> Void)?
    var showsIntro = true
    let add: () -> Void
    let edit: (String) -> Void

    @State private var selectedID: String?
    @State private var pendingReset: SetupActivitySelection.Reset?
    @State private var query = ""
    @State private var selectedCategory = "All"
    @State private var example: SetupChoice?
    @State private var previewing = false

    private var catalog: SetupCatalog { selection.catalog }
    private var sets: [SetupActivity] { [catalog.basic] + catalog.activities }
    private var filters: Bool { mode == .filters }
    private var library: SetupLibrary { filters ? .filters : .transforms }
    private var prefix: String { "activity." + library.rawValue }
    private var heading: String { mode == .activities ? String(localized: "Activity sets") : library.title }

    private static let cardHeight: CGFloat = 365

    struct Layout {
        let width: CGFloat
        var compact: Bool { width <= 820 }
        var activityColumns: Int { compact ? 2 : 1 }
    }

    var body: some View {
        GeometryReader { geometry in
            // The detail pane reaches the window's trailing edge. The sidebar changes width at 820.
            let layout = Layout(width: geometry.frame(in: .global).maxX)
            SettingsPage {
                VStack(alignment: .leading, spacing: mode == .activities ? 14 : 11) {
                    if mode == .activities {
                        overview(layout: layout)
                    } else {
                        shortcuts(compact: layout.compact)
                    }
                }
                .font(.system(size: 12.5))
                .modifier(SettingsSearchDestination(heading: heading))
            }
        }
    }

    func send(_ action: SetupActivitySelection.Action) {
        let current = snapshot
        let next = selection.applying(action, to: current)
        if next != current { snapshot = next }
    }

    private var preview: SetupActivity { preview(for: selectedID) }

    private func preview(for selectedID: String?) -> SetupActivity {
        let id = selectedID ?? (snapshot.filters.suggestedBy ?? snapshot.activities).first
        return id.flatMap { catalog.activity($0) } ?? catalog.basic
    }

    @ViewBuilder private func overview(layout: Layout) -> some View {
        if showsIntro { Text(Self.activitiesHint).foregroundStyle(.secondary) }
        HStack(spacing: 10) {
            ForEach(SetupLibrary.allCases, id: \.self) { list in
                Button {
                    SettingsView.reveal(list == .filters ? "filters.multiple" : "transforms.pinned")
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: list == .filters ? "slider.horizontal.3" : "wand.and.stars")
                            .font(.system(size: 17)).foregroundStyle(palette.link)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(list == .filters ? String(localized: "Filters") : String(localized: "Transforms")).settingsNote()
                            Text(selection.activeName(list, in: snapshot)).font(.system(size: 13, weight: .semibold))
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 13).padding(.vertical, 10.5).libraryCard()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("activity.current.\(list.rawValue)")
            }
        }
        if layout.compact {
            setList(columns: layout.activityColumns).frame(height: 154)
            detail.libraryCard()
        } else {
            HStack(alignment: .top, spacing: 12) {
                setList(columns: layout.activityColumns).frame(width: 186)
                ScrollView { detail.frame(minHeight: Self.cardHeight, alignment: .top) }.id(preview.id).libraryCard()
            }
            .frame(height: Self.cardHeight)
        }
        Text("Only shortcuts change. Your records, app exclusions, capture choices and transform rules stay in place.")
            .settingsNote()
    }

    private func setList(columns: Int) -> some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: columns), spacing: 0) {
                ForEach(sets) { activity in
                    let state = card(activity.id, previewID: selectedID)
                    Button { selectedID = activity.id } label: {
                        HStack(spacing: 8) {
                            tile(activity, size: 22)
                            Text(activity.choice.name).fontWeight(.medium)
                                .foregroundStyle(state.selected ? palette.link : Color.primary)
                            Spacer(minLength: 0)
                            if state.appliedToBoth {
                                Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(palette.link)
                            }
                        }
                        .padding(.horizontal, 8).frame(minHeight: 35)
                        .background(state.selected ? palette.selection : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Preview \(activity.choice.name)"))
                    .accessibilityValue(state.value)
                    .accessibilityAddTraits(state.selected ? .isSelected : [])
                    .accessibilityIdentifier("activity.card.\(activity.id)")
                }
            }.padding(4)
        }.libraryCard()
    }

    func card(_ id: String, previewID: String?) -> (selected: Bool, appliedToBoth: Bool, value: String) {
        let active = snapshot.settings.activitySelections
        let selected = preview(for: previewID).id == id
        let filters = active.filters == id
        let transforms = active.transforms == id
        return (selected, filters && transforms,
                activityValue(previewing: selected, filters: filters, transforms: transforms))
    }

    private func activityValue(previewing: Bool, filters: Bool, transforms: Bool) -> String {
        switch (filters, transforms) {
        case (true, true):
            previewing ? String(localized: "Previewing, applied to both lists") : String(localized: "Applied to both lists")
        case (true, false):
            previewing ? String(localized: "Previewing, applied to filters only") : String(localized: "Applied to filters only")
        case (false, true):
            previewing ? String(localized: "Previewing, applied to transforms only") : String(localized: "Applied to transforms only")
        case (false, false):
            previewing ? String(localized: "Previewing, not applied") : String(localized: "Not applied")
        }
    }

    private func tile(_ activity: SetupActivity, size: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.23)
        return Image(systemName: activity.choice.symbol)
            .font(.system(size: size * 0.56, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [.white.opacity(0.13), .black.opacity(0.03)],
                                       startPoint: .top, endPoint: .bottom), in: shape)
            .background(SetupTileIcon.color(activity.id), in: shape)
            .accessibilityHidden(true)
    }

    private var detail: some View {
        let activity = preview
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                tile(activity, size: 28)
                Text(activity.choice.name).font(.system(size: 16, weight: .semibold))
                    .accessibilityIdentifier("activity.preview")
                Spacer()
                if activity.id == catalog.basic.id { SettingsBadge(text: String(localized: "Default"), color: .blue) }
            }
            Text(activity.choice.description).foregroundStyle(.secondary)
            recommendations(.filters, activity)
            recommendations(.transforms, activity)
            Spacer(minLength: 0)
            Divider()
            HStack {
                Button("Preview in History") { previewing = true }
                    .buttonStyle(.link)
                    .popover(isPresented: $previewing) {
                        let proposed = selection.applying(.use(activity.id, only: nil), to: snapshot)
                        SetupIllustration(snapshot: proposed, catalog: catalog, scene: .filters,
                                          example: catalog.filterExample(for: activity.choice))
                            .padding(16).frame(width: 380)
                            .background(ProtectedWindowAttachment())
                    }
                Spacer()
                Button("Use both lists") { send(.use(activity.id, only: nil)) }
                    .buttonStyle(ReviewButtonStyle(primary: true))
                    .accessibilityHint(String(localized: "Apply both lists from \(activity.choice.name)"))
                    .accessibilityIdentifier("activity.apply.both")
            }
        }
        .padding(16)
    }

    private func recommendations(_ list: SetupLibrary, _ activity: SetupActivity) -> some View {
        let names = selection.recommendedNames(list, for: activity)
        let title = list == .filters ? String(localized: "Filters") : String(localized: "Transforms")
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(verbatim: "\(title) · \(names.count)").fontWeight(.semibold)
                Spacer()
                Button(list == .filters ? String(localized: "Use filters only") : String(localized: "Use transforms only")) {
                    send(.use(activity.id, only: list))
                }
                .buttonStyle(.link)
                .accessibilityHint(String(localized: "Apply this list from \(activity.choice.name) and keep the other list."))
                .accessibilityIdentifier("activity.apply.\(list.rawValue)")
            }
            if names.isEmpty { Text("No pinned shortcuts").settingsNote() }
            FilterFlowLayout(spacing: 5) {
                ForEach(names, id: \.self) { name in
                    Text(name).font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
                }
            }
        }
    }

    static let activitiesHint = String(
        localized: "Choose a starting point for both lists or change just one. Each list has its own Custom choice.")
    static let filtersHint = String(localized: "Pinned filters appear in History when they have matches.")
    static let pinnedHint = String(localized: "Pin built-in or custom actions to put them first in Transform.")

    @ViewBuilder static func addButton(for library: SetupLibrary, action: @escaping () -> Void) -> some View {
        Group {
            if library == .filters {
                #if COPYFROST_NEW_FILTER
                NewFilterButton(action: action)
                #endif
            } else {
                #if COPYFROST_NEW_TRANSFORM
                NewTransformButton(action: action)
                #endif
            }
        }
        .accessibilityIdentifier("activity.\(library.rawValue).add")
    }

    @ViewBuilder private func shortcuts(compact: Bool) -> some View {
        if showsIntro {
            HStack {
                Text(filters ? Self.filtersHint : Self.pinnedHint)
                    .foregroundStyle(.secondary)
                Spacer()
                Self.addButton(for: library, action: add)
            }
        }
        HStack(spacing: 12) {
            MenuField(title: filters ? String(localized: "Active filter set") : String(localized: "Active transform set"),
                      value: selection.activeName(library, in: snapshot)) {
                setButton(catalog.basic)
                Button(String(localized: "Custom")) { send(.restore(library)) }
                    .accessibilityHint(snapshot[library].custom == nil
                        ? String(localized: "Start with the current pins.") : String(localized: "Your last ordered selection."))
                    .accessibilityIdentifier("\(prefix).restore")
                ForEach(catalog.activities) { setButton($0) }
            }
            .frame(width: 153)
            .accessibilityIdentifier("\(prefix).set")
            Button("Activity sets") { SettingsView.reveal("activities.sets") }.buttonStyle(.link)
            Spacer(minLength: 0)
            if let onPreview {
                Button("Preview in History", action: onPreview)
                    .buttonStyle(ReviewButtonStyle(.settingsSmall)).fixedSize()
                    .accessibilityIdentifier("\(prefix).preview")
            }
        }
        if filters {
            SettingsSwitch(String(localized: "Allow multiple matches"), note: multipleMatches
                ? String(localized: "Show a copy in every matching filter and once in All.")
                : String(localized: "Show the best match and All. Filter order breaks ties."), isOn: $multipleMatches)
                .padding(.horizontal, 12).padding(.vertical, 12).modifier(SettingsSurface())
                .accessibilityIdentifier("filters.multiple")
        }
        lists(compact: compact)
        Text(filters ? String(localized: "All shows each record once. Only filters with matches appear in History.")
                     : String(localized: "Use Built-ins to turn supplied actions on or off. Pinning changes their menu order."))
            .settingsNote()
    }

    private func setButton(_ activity: SetupActivity) -> some View {
        Button(activity.choice.name) { send(.use(activity.id, only: library)) }
            .accessibilityIdentifier("\(prefix).set.\(activity.id)")
    }

    @ViewBuilder func lists(compact: Bool) -> some View {
        if compact {
            available.frame(height: 274)
            pinned.frame(height: 274)
        } else {
            GeometryReader { bounds in
                HStack(spacing: 12) {
                    available.frame(width: (bounds.size.width - 12) * 1.2 / 2.2)
                    pinned
                }
            }.frame(height: filters ? 350 : 362)
        }
    }

    func matches(_ query: String, category selectedCategory: String) -> [SetupChoice] {
        let matcher = HistoryTextMatch(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return catalog[library].filter { item in
            let group = category(for: item.id)
            guard let matcher, selectedCategory == "All" || selectedCategory == group else { return false }
            return matcher.matches(group) || matcher.matches(Self.name(ofCategory: group)) || matcher.matches(item.name)
                || matcher.matches(item.description) || matcher.matches(item.id)
        }
    }

    private var available: some View {
        var seen = Set<String>()
        let categories = catalog[library].map { category(for: $0.id) }.filter { seen.insert($0).inserted }
        let items = matches(query, category: selectedCategory)
        return VStack(spacing: 0) {
            VStack(spacing: 7) {
                HStack {
                    Text(filters ? String(localized: "All filters") : String(localized: "All transforms")).fontWeight(.semibold)
                    Spacer()
                    SettingsBadge(text: String(items.count), color: .secondary)
                }
                HStack(spacing: 6) {
                    SettingsSearchField(prompt: filters ? "Search filters…" : "Search transforms…", text: $query)
                        .accessibilityIdentifier("\(prefix).search")
                    MenuField(String(localized: "Category"), selection: $selectedCategory,
                              choices: (["All"] + categories).map { ($0, Self.name(ofCategory: $0)) },
                              fontSize: 11.5, fill: \.plate)
                        .popupWidth(107, upTo: 160)
                        .accessibilityIdentifier("\(prefix).category")
                }
            }
            .padding(.horizontal, 11).frame(minHeight: 75)
            Divider()
            ScrollView {
                LazyVStack(spacing: 0) {
                    if items.isEmpty {
                        VStack(spacing: 4) {
                            Text(filters ? String(localized: "No matching filters") : String(localized: "No matching transforms")).fontWeight(.semibold)
                            Text("Try a different search or category.").settingsNote()
                        }
                        .padding()
                    }
                    ForEach(items) { item in
                        availableRow(item)
                        Divider()
                    }
                }
            }
            .id([query, selectedCategory])
        }
        .libraryCard()
        .onChange(of: categories) { _, names in
            if !names.contains(selectedCategory) { selectedCategory = "All" }
        }
        .popover(item: $example) { item in
            VStack(alignment: .leading, spacing: 8) {
                if let current = catalog[library].first(where: { $0.id == item.id }) {
                    Text(verbatim: "\(String(localized: "Example")) · \(current.name)").font(.headline)
                    Text("This example uses sample data and leaves your pins unchanged.").settingsNote()
                    ScrollView {
                        SetupIllustration(snapshot: snapshot, catalog: catalog,
                                          scene: .transforms, example: current).padding(10)
                    }
                } else {
                    Text("This example is no longer available.").settingsNote()
                }
                Button("Done") { example = nil }.keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("\(prefix).sample.done")
            }
            .padding(14).frame(width: 380, height: 410)
            .background(ProtectedWindowAttachment())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("\(prefix).sample")
        }
    }

    private func category(for id: String) -> String { Self.category(for: id, in: library) }

    /// The catalog supplies the filter groups as shown names. The other categories stay English as identities.
    private static func name(ofCategory category: String) -> String {
        switch category {
        case "All": String(localized: "filter.all", defaultValue: "All", comment: "The filter All, which shows every record")
        case "Custom": String(localized: "Custom")
        case "Text": String(localized: "Text")
        case "Design": String(localized: "Design")
        case "Code & data": String(localized: "Code & data")
        case "AI & writing": String(localized: "AI & writing")
        case "Files & media": String(localized: "Files & media")
        default: category
        }
    }

    static func category(for id: String, in library: SetupLibrary) -> String {
        if library == .filters {
            return ActivityFilterCatalog.builtIns.first { $0.id == id }?.group ?? "Custom"
        }
        switch id {
        case "terminal", "trim", "plain", "quotes": return "Text"
        case "color", "cssToken", "dimensions", "imageMd": return "Design"
        case "pretty", "minify", "b64", "unb64", "url", "fence", "ansi", "dedupe", "sort", "csv", "tablemd":
            return "Code & data"
        case "prompt", "context", "extract", "cleanmd", "unwrap", "hyphens", "bullets", "quote", "linkmd", "cite":
            return "AI & writing"
        case "fileName", "mediaInfo", "duration", "frame", "timecode", "srt", "untimed", "cueList": return "Files & media"
        default: return "Custom"
        }
    }

    struct RowAction {
        let label: String
        let hint: String
        let perform: (@MainActor () -> Void)?
    }

    func rowAction(for item: SetupChoice) -> RowAction {
        if filters {
            let label = String(localized: "Preview \(item.name) in History")
            guard let onPreviewFilter else {
                return RowAction(label: label, hint: String(localized: "History preview is unavailable."), perform: nil)
            }
            return RowAction(label: label,
                             hint: String(localized: "Clear the History search and show matching records without changing pins."),
                             perform: { onPreviewFilter(item.id) })
        }
        if category(for: item.id) == "Custom" {
            guard editableIDs.contains(item.id) else {
                return RowAction(label: String(localized: "No sample test available for \(item.name)"), hint: "", perform: nil)
            }
            return RowAction(label: String(localized: "Open \(item.name) in the test editor"),
                             hint: String(localized: "Choose Run test to try this transform on sample text."),
                             perform: { edit(item.id) })
        }
        return RowAction(label: String(localized: "Test example for \(item.name)"),
                         hint: String(localized: "Show a sample without running code or changing pins."),
                         perform: { example = item })
    }

    private func availableRow(_ item: SetupChoice) -> some View {
        let active = snapshot[library].ids.contains(item.id)
        let custom = category(for: item.id) == "Custom"
        let action = rowAction(for: item)
        let basic = filters ? catalog.basic.filters : catalog.basic.transforms
        return HStack(spacing: 5) {
            Button { action.perform?() } label: {
                HStack(spacing: 9) {
                    LibraryGlyph(item: item, library: library)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(item.name).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
                            if custom {
                                SettingsBadge(text: String(localized: "Custom"), color: .secondary)
                            } else if !basic.contains(item.id) {
                                SettingsBadge(text: String(localized: "New"), color: .blue)
                            }
                        }
                        Text(item.description).settingsNote()
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(action.perform == nil)
            .help(action.label)
            .accessibilityLabel(action.label)
            .accessibilityHint(action.hint)
            .accessibilityIdentifier("\(prefix).example.\(item.id)")
            if editableIDs.contains(item.id) {
                tool("pencil", String(localized: "Edit \(item.name)"), "edit." + item.id) { edit(item.id) }
            }
            tool(active ? "pin.fill" : "pin", active ? String(localized: "Unpin \(item.name)") : String(localized: "Pin \(item.name)"),
                 "pin." + item.id) {
                send(active ? .unpin(item.id, in: library) : .pin(item.id, in: library))
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 8.5)
    }

    private var pinned: some View {
        let pins = snapshot[library]
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(verbatim: "\(PinnedOrderList.heading(for: library)) · \(selection.activeName(library, in: snapshot))")
                        .fontWeight(.semibold)
                    Spacer()
                    SettingsBadge(text: String(pins.ids.count), color: .secondary)
                        .accessibilityIdentifier("\(prefix).count")
                }
                Text(PinnedOrderList.hint(for: library)).settingsNote()
            }
            .padding(.horizontal, 11).padding(.vertical, 10).frame(minHeight: 75)
            Divider()
            PinnedOrderList(library: library, choices: catalog[library], ids: pins.ids, send: send)
            Divider()
            HStack {
                resetButton
                Spacer()
                Button(filters ? String(localized: "Pin all filters") : String(localized: "Pin all transforms")) { send(.pinAll(library)) }
                    .disabled(catalog[library].isEmpty)
                    .help("Pin the entire library in its listed order, including shortcuts outside the search results.")
                    .accessibilityHint("Updates Custom with the entire library, including shortcuts outside the search results.")
                    .accessibilityIdentifier("\(prefix).pinAll")
            }
            .buttonStyle(.link).padding(.horizontal, 11).frame(minHeight: 38)
        }
        .libraryCard()
    }

    var reset: SetupActivitySelection.Reset { selection.reset(for: library, in: snapshot) }

    func confirmReset(_ request: SetupActivitySelection.Reset) {
        guard request == reset else { return }
        send(.use(request.preset.id, only: request.library))
    }

    var resetButton: some View {
        let reset = self.reset
        return Button(reset.label) { pendingReset = reset }
            .disabled(!reset.isEnabled)
            .accessibilityIdentifier("\(prefix).basic")
            .question($pendingReset, ask: { .question($0.title, $0.message, choices: [String(localized: "Restore")]) },
                      onConfirm: confirmReset)
    }

    private func tool(_ symbol: String, _ label: String, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if symbol == "pin" || symbol == "pin.fill" {
                RecordPinGlyph(filled: symbol == "pin.fill")
                    .foregroundStyle(symbol == "pin.fill" ? palette.pin : .secondary)
            } else {
                Image(systemName: symbol).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(ReviewIconStyle(size: 22))
        .help(label).accessibilityLabel(label).accessibilityIdentifier(prefix + "." + id)
    }
}

extension SetupActivitySelection.Reset {
    var isEnabled: Bool { pins.usesCustom || pins.suggestedBy != [] }
}

extension View {
    func libraryCard() -> some View { modifier(LibraryCard()) }
}

private struct LibraryCard: ViewModifier {
    @Environment(\.paperNestPalette) private var palette

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11)
        content.background(palette.panel, in: shape)
            .overlay(shape.strokeBorder(palette.edge).allowsHitTesting(false))
    }
}
#endif
