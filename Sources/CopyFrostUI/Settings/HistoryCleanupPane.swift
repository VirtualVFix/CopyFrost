// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI

/// Settings > Clean Up History. It holds no records of its own: the controller drops them all as soon as
/// the pane leaves the screen or History is locked or masked.
struct HistoryCleanupPane: View {
    @ObservedObject var controller: HistoryCleanupController
    var historyFull = false
    var savesCopies = false

    var body: some View {
        Group {
            if let model = controller.model {
                CleanupWorkspace(model: model, historyFull: historyFull, savesCopies: savesCopies)
                    .id(ObjectIdentifier(model))
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    CleanupTitle()
                    ContentUnavailableView {
                        Label("History is protected", systemImage: "lock")
                    } description: {
                        Text("Unlock and turn off masking to review records.")
                    } actions: {
                        if controller.phase == .refused {
                            Button("Unlock…") { controller.unlock() }
                                .buttonStyle(ReviewButtonStyle())
                                .accessibilityIdentifier("cleanup.unlock")
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .modifier(CleanupInsets())
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("cleanup.restricted")
            }
        }
        .background(ProtectedWindowAttachment())
        .task { await controller.appear() }
        .onDisappear { controller.disappear() }
    }
}

private struct CleanupInsets: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.top, 15).padding(.horizontal, 20).padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct CleanupTitle: View {
    var body: some View {
        Text(SettingsSection.cleanup.title)
            .font(.system(size: 18, weight: .semibold))
            .tracking(-0.36)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Where the keyboard focus can go in Clean Up History.
enum CleanupFocus: Hashable { case reset, selectAll, deselectAll, unpinned }

private struct CleanupWorkspace: View {
    @ObservedObject var model: HistoryCleanupModel
    let historyFull: Bool
    let savesCopies: Bool
    @Environment(\.settingsSearchTarget) private var searchTarget
    @Environment(\.paperNestPalette) private var palette
    @FocusState private var focus: CleanupFocus?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
            GeometryReader { area in
                let left = (area.size.width - 16) * 0.43
                HStack(alignment: .top, spacing: 16) {
                    filters.frame(width: max(0, left))
                    matches(height: area.size.height)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(.top, 11)
            unpinned.padding(.top, 16)
        }
        .modifier(CleanupInsets())
        .task(id: model.generation) {
            do {
                try await Task.sleep(for: .milliseconds(130))
                try Task.checkCancellation()
                await model.load()
            } catch { return }
        }
        .task {
            // Expiry and a revoked session have no event of their own.
            while !Task.isCancelled && !model.restricted {
                model.checkAccess()
                do { try await Task.sleep(for: .milliseconds(150)) } catch { break }
            }
        }
        .sheet(isPresented: Binding(get: { model.dialog != nil }, set: { _ in })) {
            CleanupDialogView(model: model, historyFull: historyFull, savesCopies: savesCopies)
        }
        .onChange(of: model.dialog) { old, new in
            // The links turn off during a deletion. See CleanupSelectionBar.press.
            if old == nil, focus != .unpinned { focus = nil }
            if old == .receipt, new == nil { focus = .reset }
        }
        .onChange(of: searchTarget?.id, initial: true) { _, id in
            if id == "cleanup.clear" { focus = .unpinned }
        }
        .onChange(of: model.selected.count) { _, count in
            guard model.preview != nil, model.dialog == nil else { return }
            AccessibilityNotification.Announcement(String(localized: "\(count) selected")).post()
        }
    }

    private var heading: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                CleanupTitle()
                // A blank line keeps the columns in place until the first count.
                Text(model.totals.map { total($0.all) } ?? " ")
                .font(.system(size: 12.5))
                .modifier(PaperNestForeground(role: \.dim))
                .frame(minHeight: 18)
                .accessibilityIdentifier("cleanup.total")
            }
            Spacer(minLength: 0)
            Button("Review selection…") { model.beginReview() }
                .buttonStyle(ReviewButtonStyle(.settingsRow, primary: true))
                .disabled(model.selected.isEmpty || model.busy)
                .accessibilityIdentifier("cleanup.review")
        }
    }

    private func total(_ count: Int) -> String {
        let saved = String(localized: "\(CleanupText.items(count)) in History")
        guard historyFull else { return saved }
        return "\(saved) · \(String(localized: "Not enough storage. Saving is paused."))"
    }

    // MARK: Filters

    private var filters: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                SettingsGroup(String(localized: "Filter records")) {
                    period
                    if model.filters.period == .range {
                        SettingsRow(String(localized: "From")) { date($model.filters.from, String(localized: "From")) }
                        SettingsRow(String(localized: "Through")) { date($model.filters.through, String(localized: "Through")) }
                    } else if model.filters.period != .all {
                        age
                    }
                    SettingsSwitch(String(localized: "Include pinned items"), isOn: $model.filters.scope.includePinned)
                        .accessibilityIdentifier("cleanup.pinned")
                }
                .overlay(alignment: .topTrailing) {
                    Button { model.reset() } label: {
                        Text(String(localized: "reset.action", defaultValue: "Reset", comment: "Button that restores the default"))
                            .underline(focus == .reset)
                    }
                        .buttonStyle(.link)
                        .font(.system(size: 12, weight: .medium))
                        .focused($focus, equals: .reset)
                        .accessibilityLabel("Reset filters")
                        .accessibilityIdentifier("cleanup.reset")
                }
                SettingsGroup(String(localized: "Record types")) {
                    CleanupTypeChips(scope: $model.filters.scope, offersOther: model.offersOther)
                        .padding(.vertical, 4)
                }
                SettingsGroup(String(localized: "Search records"), note: String(
                    localized: #"* matches any number of characters. ? matches one. Use \* or \? for a literal symbol. Example: *review*."#)) {
                    TextField("", text: $model.filters.scope.query)
                        .labelsHidden()
                        .textFieldStyle(.plain)
                        .mutedPlaceholder("App name, text or file name", shown: model.filters.scope.query.isEmpty)
                        .accessibilityLabel("Search app names, text or file names")
                        .accessibilityIdentifier("cleanup.search")
                        .modifier(SettingsSearchChrome())
                        .padding(.vertical, 5)
                }
            }
            // Leave room for the focus rings and the search highlight that the scroll view would clip.
            .padding(5)
        }
        .padding(-5)
        .disabled(model.busy)
        .accessibilityIdentifier("cleanup.filters")
    }

    private var period: some View {
        MenuField(String(localized: "Time period"), selection: $model.filters.period,
                  choices: CleanupFilters.Period.allCases.map { ($0, $0.title) })
            .accessibilityIdentifier("cleanup.period")
    }

    @ViewBuilder private var age: some View {
        SettingsRow(String(localized: "Age")) {
            MenuField(String(localized: "Age"), selection: $model.filters.age,
                      choices: CleanupFilters.Age.allCases.map { ($0, $0.title) })
                .accessibilityIdentifier("cleanup.age")
        }
        if model.filters.age == .custom {
            HStack(spacing: 8) {
                TextField("Custom age", text: $model.filters.amount)
                    .labelsHidden().textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing).monospacedDigit()
                    .accessibilityLabel("Custom age")
                    .accessibilityIdentifier("cleanup.amount")
                MenuField(String(localized: "Age unit"), selection: $model.filters.unit,
                          choices: HistoryCleanupScope.Unit.allCases.map { ($0, $0.title) })
                    .fixedSize()
                    .accessibilityIdentifier("cleanup.unit")
            }
        }
    }

    private func date(_ value: Binding<Date>, _ label: String) -> some View {
        DatePicker(label, selection: value, displayedComponents: .date)
            .labelsHidden()
            .accessibilityLabel(label)
    }

    // MARK: Matching records

    private func matches(height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Matching records").font(.system(size: 12.5, weight: .semibold)).frame(minHeight: 16)
                .accessibilityAddTraits(.isHeader)
            // The list stands out from the filter boxes.
            let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
            VStack(alignment: .leading, spacing: 0) {
                bar
                Divider()
                if model.preview != nil, model.message != nil {
                    message.padding(.horizontal, 12).padding(.vertical, 8)
                    Divider()
                }
                results(short: height < 320)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(palette.panel)
            .clipShape(shape)
            .overlay { shape.strokeBorder(palette.edge).allowsHitTesting(false) }
        }
    }

    private var message: some View {
        Text(model.message ?? "").font(.system(size: 12))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("cleanup.message")
    }

    private var bar: some View {
        CleanupSelectionBar(matched: model.preview?.records.count ?? 0, selected: model.selected.count,
                            busy: model.busy, focus: $focus, selectMatches: { model.selectMatches($0) })
    }

    @ViewBuilder private func results(short: Bool) -> some View {
        if let preview = model.preview, !preview.records.isEmpty {
            let page = RecordPage(model.page, count: preview.records.count)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    let shown = preview.records[page.range]
                    ForEach(shown) { record in
                        CleanupCheckRow(record: record, isOn: Binding(
                            get: { model.selected.contains(record.id) },
                            set: { model.select(record.id, checked: $0) }
                        ))
                        .padding(.horizontal, 12)
                        if record.id != shown.last?.id || short { Divider().padding(.horizontal, 12) }
                    }
                    // The summary gives up its fixed place when it would leave room for only a row or two.
                    if short { summary }
                }
            }
            .id(page.index)
            .accessibilityIdentifier("cleanup.records")
            .accessibilityLabel("Matching records")
            if page.isPaged {
                Divider()
                RecordPager(page: page) { model.page = $0 }
                    .padding(.horizontal, 12).padding(.vertical, 6)
            }
            if !short {
                Divider()
                summary
            }
        } else if short {
            ScrollView {
                VStack(spacing: 0) {
                    noRecords
                    Divider()
                    summary
                }
            }
        } else {
            noRecords.frame(maxHeight: .infinity)
            Divider()
            summary
        }
    }

    @ViewBuilder private var noRecords: some View {
        if let preview = model.preview {
            empty(preview.total == 0 ? String(localized: "There are no saved items.") : String(localized: "No matching items"),
                  preview.total == 0 ? nil : String(localized: "Try a different time, remove a filter or review the exceptions."))
        } else if model.invalidPeriod {
            empty(String(localized: "Check the dates"), model.message)
        } else if model.message != nil {
            message.padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            ProgressView("Loading History…").controlSize(.small)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func empty(_ title: String, _ detail: String?) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .resizable()
                .scaledToFit()
                .fontWeight(.light)
                .frame(width: 33, height: 33)
                .frame(width: 42, height: 42)
                .modifier(PaperNestForeground(role: \.dim))
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .tracking(-0.3)
            if let detail {
                Text(detail)
                    .font(.system(size: 12))
                    .modifier(PaperNestForeground(role: \.dim))
                    .padding(.top, 6)
                Button("Reset filters") { model.reset() }
                    .buttonStyle(ReviewButtonStyle(.settingsRow))
                    .accessibilityIdentifier("cleanup.emptyReset")
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: model.selected.isEmpty ? String(localized: "No items selected") : model.selection.label)
                .font(.system(size: 12, weight: .semibold))
                .frame(minHeight: 18)
                .accessibilityIdentifier("cleanup.summary")
            Text(model.selection.protectedCount > 0
                 ? String(localized: "Protected records are selected. Removing them requires another confirmation. Original files stay in place.")
                 : String(localized: "Protected items start unchecked. Their content and sources stay hidden. Original files stay in place."))
                .font(.system(size: 11.5))
                .lineSpacing(3)
                .padding(.vertical, 1.5)
                .modifier(PaperNestForeground(role: \.dim))
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.subtle)
    }

    // MARK: Unpinned records

    private var unpinned: some View {
        let count = model.totals?.unpinned ?? 0
        return SettingsGroup(String(localized: "Unpinned records")) {
            SettingsRow(String(localized: "\(CleanupText.items(count)) across all filters"),
                        note: String(localized: "Review all unpinned records, regardless of the selection above. Pinned records stay in History.")) {
                Button(role: .destructive) { Task { await model.beginUnpinnedReview() } } label: {
                    Text("Remove unpinned records…")
                        .modifier(PaperNestForeground(role: \.danger))
                        .underline(focus == .unpinned)
                }
                .buttonStyle(ReviewButtonStyle(.init(height: 25, fontSize: 11.5, padding: 9, radius: 7)))
                .focused($focus, equals: .unpinned)
                .disabled(count == 0 || model.busy)
                .accessibilityLabel("Remove unpinned records across all filters")
                .accessibilityIdentifier("cleanup.unpinned")
            }
        }
    }
}

/// How many records match and how many are selected, with the links that change the selection.
struct CleanupSelectionBar: View {
    let matched: Int
    let selected: Int
    let busy: Bool
    let focus: FocusState<CleanupFocus?>.Binding
    /// Checks or clears every match.
    let selectMatches: (Bool) -> Void

    var body: some View {
        // Each link stands once. A second copy bound to the same focus value keeps SwiftUI updating for ever.
        CleanupBarLayout {
            counts
            links
        }
        .monospacedDigit()
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var counts: some View {
        HStack(spacing: 9) {
            Text("\(CleanupText.items(matched)) matched")
                .font(.system(size: 12.5, weight: .semibold))
                .accessibilityIdentifier("cleanup.matched")
            Text("\(selected) selected")
                .font(.system(size: 11.5))
                .modifier(PaperNestForeground(role: \.dim))
                .accessibilityIdentifier("cleanup.selected")
        }
        .fixedSize()
    }

    private var links: some View {
        HStack(spacing: 9) {
            link(String(localized: "Select all"), .selectAll, disabled: selected == matched)
            link(String(localized: "Deselect all"), .deselectAll, disabled: selected == 0)
        }
        .font(.system(size: 12, weight: .medium))
        .fixedSize()
    }

    /// The pressed link turns off, so a keyboard user goes on from the other one. The focus leaves first: AppKit
    /// answers a focused link that turns off with a hit test in the middle of the layout, and SwiftUI loops.
    private func press(_ link: CleanupFocus) {
        let checked = link == .selectAll
        guard focus.wrappedValue == link else { return selectMatches(checked) }
        focus.wrappedValue = nil
        Task { @MainActor in
            selectMatches(checked)
            focus.wrappedValue = checked ? .deselectAll : .selectAll
        }
    }

    private func link(_ title: String, _ target: CleanupFocus, disabled: Bool) -> some View {
        Button { press(target) } label: { Text(title).underline(focus.wrappedValue == target) }
            .buttonStyle(.link)
            .focused(focus, equals: target)
            .disabled(disabled || busy)
            .accessibilityLabel(target == .selectAll ? String(localized: "Select all matching records") : String(localized: "Deselect all matching records"))
            .accessibilityIdentifier(target == .selectAll ? "cleanup.selectAll" : "cleanup.deselectAll")
    }
}

/// Puts the second view at the end of the first one's line, or under it when the line is too narrow.
private struct CleanupBarLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width, origin: nil)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        _ = arrange(subviews, width: bounds.width, origin: bounds.origin)
    }

    private func arrange(_ items: Subviews, width proposed: CGFloat?, origin: CGPoint?) -> CGSize {
        let first = items[0].sizeThatFits(.unspecified), second = items[1].sizeThatFits(.unspecified)
        let line = first.width + 18 + second.width
        let width = proposed.flatMap { $0.isFinite ? $0 : nil } ?? line
        let stacked = line > width
        let height = stacked ? first.height + 5 + second.height : max(first.height, second.height)
        if let origin {
            items[0].place(at: CGPoint(x: origin.x, y: origin.y + (stacked ? 0 : (height - first.height) / 2)),
                           proposal: .unspecified)
            items[1].place(at: CGPoint(x: origin.x + (stacked ? 0 : width - second.width),
                                       y: origin.y + (stacked ? first.height + 5 : (height - second.height) / 2)),
                           proposal: .unspecified)
        }
        return CGSize(width: width, height: height)
    }
}

private struct CleanupTypeChips: View {
    @Binding var scope: HistoryCleanupScope
    let offersOther: Bool
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        FilterFlowLayout(spacing: 5) {
            chip(String(localized: "All types"), id: "All types", scope.types.isEmpty && !scope.proxies) {
                scope.types.removeAll()
                scope.proxies = false
            }
            ForEach(CleanupText.chipTypes, id: \.self, content: typeChip)
            chip(String(localized: "Proxies"), id: "Proxies", scope.proxies) { scope.proxies.toggle() }
            if offersOther { typeChip(.other) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Record types")
    }

    private func typeChip(_ type: PrimaryType) -> some View {
        chip(CleanupText.typeName(type), id: Self.identifier(for: type), scope.types.contains(type)) {
            if !scope.types.insert(type).inserted { scope.types.remove(type) }
        }
    }

    private func chip(_ title: String, id: String, _ selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5))
                .padding(.horizontal, 9)
                .frame(height: 24)
                .foregroundStyle(selected ? palette.link : Color.primary)
                .background(selected ? palette.selection : Color.primary.opacity(0.06), in: Capsule())
                .overlay { Capsule().strokeBorder(selected ? Color.accentColor : palette.edge) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("cleanup.type." + id)
    }

    /// The identifiers stay English, whatever the chips show.
    private static func identifier(for type: PrimaryType) -> String {
        switch type {
        case .text: "Text"
        case .link: "Links"
        case .image: "Images"
        case .code: "Code"
        case .data: "Data"
        case .credential: "Secrets"
        case .personalInfo: "Personal"
        case .file: "Files"
        case .color: "Colors"
        case .video: "Video"
        case .music: "Music"
        case .other: "Other"
        }
    }
}

/// `.checkbox` puts its box on the label's first line, so the row stands beside a box without a label.
private struct CleanupCheckRow: View {
    let record: HistoryCleanupRecord
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: $isOn)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .accessibilityLabel(Text(verbatim: CleanupText.spoken(record)))
                .help(Text(verbatim: CleanupText.help(record)))
            CleanupRow(record: record)
                .onTapGesture { isOn.toggle() }
                .accessibilityHidden(true)
        }
    }
}

private struct CleanupRow: View {
    let record: HistoryCleanupRecord
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        HStack(spacing: 10) {
            // Every protected record gets the same tile, and an unreadable one none, as in History.
            Group {
                if !record.showsNoType {
                    ClipCategoryChip(type: record.isProtected ? .credential : record.type, size: 22,
                                     hidden: record.isProtected)
                }
            }
            .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: CleanupText.title(record)).font(.system(size: 13, weight: .medium))
                    .lineLimit(1).truncationMode(.middle)
                if !record.isDamaged {
                    Text(verbatim: CleanupText.detail(record)).font(.system(size: 11.5))
                        .modifier(PaperNestForeground(role: \.dim)).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if record.pinned {
                RecordPinGlyph(filled: true).foregroundStyle(palette.pin)
            }
        }
        // The divider under the row is the last point of the design's 54.
        .frame(maxWidth: .infinity, minHeight: 53)
        .contentShape(Rectangle())
        .help(Text(verbatim: CleanupText.help(record)))
    }
}
#endif
