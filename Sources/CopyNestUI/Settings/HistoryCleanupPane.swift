// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyNestCore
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

private struct CleanupWorkspace: View {
    private enum Focus: Hashable { case reset, selectAll, deselectAll, unpinned }

    @ObservedObject var model: HistoryCleanupModel
    let historyFull: Bool
    let savesCopies: Bool
    @Environment(\.settingsSearchTarget) private var searchTarget
    @Environment(\.paperNestPalette) private var palette
    @FocusState private var focus: Focus?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
            GeometryReader { area in
                let left = (area.size.width - 16) * 0.43
                HStack(alignment: .top, spacing: 16) {
                    filters.frame(width: max(0, left))
                    matches(height: area.size.height, width: area.size.width - 16 - left)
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
            if old == .receipt, new == nil { focus = .reset }
        }
        .onChange(of: searchTarget?.id, initial: true) { _, id in
            if id == "cleanup.clear" { focus = .unpinned }
        }
        .onChange(of: model.selected.count) { _, count in
            guard model.preview != nil, model.dialog == nil else { return }
            AccessibilityNotification.Announcement(count.formatted() + " selected").post()
        }
    }

    private var heading: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                CleanupTitle()
                // A blank line keeps the columns in place until the first count.
                Text(model.totals.map {
                    CleanupText.items($0.all) + " in History"
                        + (historyFull ? " · Not enough storage. Saving is paused." : "")
                } ?? " ")
                .settingsNote()
                .accessibilityIdentifier("cleanup.total")
            }
            Spacer(minLength: 0)
            Button("Review selection…") { model.beginReview() }
                .buttonStyle(ReviewButtonStyle(primary: true))
                .disabled(model.selected.isEmpty || model.busy)
                .accessibilityIdentifier("cleanup.review")
        }
    }

    // MARK: Filters

    private var filters: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                SettingsGroup("Filter records") {
                    period
                    if model.filters.period == .range {
                        SettingsRow("From") { date($model.filters.from, "From") }
                        SettingsRow("Through") { date($model.filters.through, "Through") }
                    } else if model.filters.period != .all {
                        age
                    }
                    SettingsSwitch("Include pinned items", isOn: $model.filters.scope.includePinned)
                        .accessibilityIdentifier("cleanup.pinned")
                }
                .overlay(alignment: .topTrailing) {
                    Button { model.reset() } label: { Text("Reset").underline(focus == .reset) }
                        .buttonStyle(.link)
                        .font(.system(size: 12))
                        .focused($focus, equals: .reset)
                        .accessibilityLabel("Reset filters")
                        .accessibilityIdentifier("cleanup.reset")
                }
                SettingsGroup("Record types") {
                    CleanupTypeChips(scope: $model.filters.scope, offersOther: model.offersOther)
                        .padding(.vertical, 3)
                }
                SettingsGroup("Search records",
                              note: #"* matches any number of characters. ? matches one. Use \* or \? for a literal symbol. Example: *review*."#) {
                    TextField("", text: $model.filters.scope.query)
                        .labelsHidden()
                        .textFieldStyle(.plain)
                        .mutedPlaceholder("App name, text or file name", shown: model.filters.scope.query.isEmpty)
                        .accessibilityLabel("Search app names, text or file names")
                        .accessibilityIdentifier("cleanup.search")
                        .modifier(SettingsSearchChrome())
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
        PeriodMenu(selection: $model.filters.period)
    }

    @ViewBuilder private var age: some View {
        SettingsRow("Age") {
            Picker("Age", selection: $model.filters.age) {
                ForEach(CleanupFilters.Age.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .labelsHidden()
            .accessibilityIdentifier("cleanup.age")
        }
        if model.filters.age == .custom {
            HStack(spacing: 8) {
                TextField("Custom age", text: $model.filters.amount)
                    .labelsHidden().textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing).monospacedDigit()
                    .accessibilityLabel("Custom age")
                    .accessibilityIdentifier("cleanup.amount")
                Picker("Age unit", selection: $model.filters.unit) {
                    ForEach(HistoryCleanupScope.Unit.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }
                .labelsHidden()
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

    private func matches(height: CGFloat, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Matching records").font(.system(size: 12.5, weight: .semibold)).frame(minHeight: 16)
                .accessibilityAddTraits(.isHeader)
            // The list stands out from the filter boxes.
            let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
            VStack(alignment: .leading, spacing: 0) {
                bar(wide: width >= 420)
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

    private func bar(wide: Bool) -> some View {
        let matched = model.preview?.records.count ?? 0, selected = model.selected.count
        let layout = wide ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
        return layout {
            HStack(spacing: 10) {
                Text("\(CleanupText.items(matched)) matched").fontWeight(.semibold)
                    .accessibilityIdentifier("cleanup.matched")
                Text("\(selected.formatted()) selected").foregroundStyle(.secondary)
                    .accessibilityIdentifier("cleanup.selected")
            }
            if wide { Spacer(minLength: 0) }
            HStack(spacing: 12) {
                selectLink("Select all", .selectAll, disabled: selected == matched) {
                    model.selectMatches(true)
                    focus = .deselectAll
                }
                selectLink("Deselect all", .deselectAll, disabled: selected == 0) {
                    model.selectMatches(false)
                    focus = .selectAll
                }
            }
        }
        .font(.system(size: 12))
        .monospacedDigit()
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func selectLink(_ title: String, _ target: Focus, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).underline(focus == target) }
            .buttonStyle(.link)
            .focused($focus, equals: target)
            .disabled(disabled || model.busy)
            .accessibilityLabel(title + " matching records")
            .accessibilityIdentifier(target == .selectAll ? "cleanup.selectAll" : "cleanup.deselectAll")
    }

    @ViewBuilder private func results(short: Bool) -> some View {
        if let preview = model.preview, !preview.records.isEmpty {
            let page = RecordPage(model.page, count: preview.records.count)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(preview.records[page.range]) { record in
                        Toggle(isOn: Binding(
                            get: { model.selected.contains(record.id) },
                            set: { model.select(record.id, checked: $0) }
                        )) { CleanupRow(record: record) }
                        .toggleStyle(.checkbox)
                        .padding(.horizontal, 12)
                        Divider()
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
        } else if let preview = model.preview {
            empty(preview.total == 0 ? "There are no saved items." : "No matching items",
                  preview.total == 0 ? nil : "Try a different time, remove a filter or review the exceptions.")
        } else if model.invalidPeriod {
            empty("Check the dates", model.message)
        } else if model.message != nil {
            message.padding(12)
        } else {
            ProgressView("Loading History…").controlSize(.small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func empty(_ title: String, _ detail: String?) -> some View {
        ContentUnavailableView {
            Text(title).font(.system(size: 14, weight: .semibold))
        } description: {
            if let detail { Text(detail).font(.system(size: 12)) }
        } actions: {
            if detail != nil {
                Button("Reset filters") { model.reset() }
                    .buttonStyle(ReviewButtonStyle(compact: true))
                    .accessibilityIdentifier("cleanup.emptyReset")
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: model.selected.isEmpty ? "No items selected" : model.selection.label)
                .font(.system(size: 12, weight: .medium))
                .accessibilityIdentifier("cleanup.summary")
            Text((model.selection.protectedCount > 0
                  ? "Protected records are selected. Removing them requires another confirmation."
                  : "Protected items start unchecked. Their content and sources stay hidden.")
                 + " Original files stay in place.")
                .settingsNote()
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.subtle)
    }

    // MARK: Unpinned records

    private var unpinned: some View {
        let count = model.totals?.unpinned ?? 0
        return SettingsGroup("Unpinned records") {
            SettingsRow("\(CleanupText.items(count)) across all filters",
                        note: "Review all unpinned records, regardless of the selection above. Pinned records stay in History.") {
                Button(role: .destructive) { Task { await model.beginUnpinnedReview() } } label: {
                    Text("Remove unpinned records…")
                        .modifier(PaperNestForeground(role: \.danger))
                        .underline(focus == .unpinned)
                }
                .buttonStyle(ReviewButtonStyle())
                .focused($focus, equals: .unpinned)
                .disabled(count == 0 || model.busy)
                .accessibilityLabel("Remove unpinned records across all filters")
                .accessibilityIdentifier("cleanup.unpinned")
            }
        }
    }
}

/// SwiftUI's menu picker keeps the width of its title, and the design's period menu fills the row.
private struct PeriodMenu: NSViewRepresentable {
    @Binding var selection: CleanupFilters.Period

    @MainActor final class Coordinator: NSObject {
        var choose: (CleanupFilters.Period) -> Void = { _ in }

        @objc func changed(_ button: NSPopUpButton) {
            if let period = button.titleOfSelectedItem.flatMap(CleanupFilters.Period.init(rawValue:)) { choose(period) }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.addItems(withTitles: CleanupFilters.Period.allCases.map(\.rawValue))
        button.setAccessibilityLabel("Time period")
        button.setAccessibilityIdentifier("cleanup.period")
        button.target = context.coordinator
        button.action = #selector(Coordinator.changed)
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        context.coordinator.choose = { selection = $0 }
        button.selectItem(withTitle: selection.rawValue)
        button.isEnabled = context.environment.isEnabled
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSPopUpButton, context: Context) -> CGSize? {
        let ideal = nsView.intrinsicContentSize
        return CGSize(width: proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal.width, height: ideal.height)
    }
}

private struct CleanupTypeChips: View {
    @Binding var scope: HistoryCleanupScope
    let offersOther: Bool
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        FilterFlowLayout {
            chip("All types", scope.types.isEmpty && !scope.proxies) {
                scope.types.removeAll()
                scope.proxies = false
            }
            ForEach(CleanupText.chipTypes, id: \.self, content: typeChip)
            chip("Proxies", scope.proxies) { scope.proxies.toggle() }
            if offersOther { typeChip(.other) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Record types")
    }

    private func typeChip(_ type: PrimaryType) -> some View {
        chip(CleanupText.typeName(type), scope.types.contains(type)) {
            if !scope.types.insert(type).inserted { scope.types.remove(type) }
        }
    }

    private func chip(_ title: String, _ selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5))
                .padding(.horizontal, 9)
                .frame(height: 24)
                .foregroundStyle(selected ? Color.accentColor : Color.primary)
                .background(selected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06), in: Capsule())
                .overlay { Capsule().strokeBorder(selected ? Color.accentColor : palette.edge) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("cleanup.type." + title)
    }
}

private struct CleanupRow: View {
    let record: HistoryCleanupRecord

    var body: some View {
        HStack(spacing: 9) {
            // Every protected record gets the same tile, and an unreadable one none, as in History.
            Group {
                if !record.showsNoType {
                    ClipCategoryChip(type: record.isProtected ? .credential : record.type, size: 24)
                }
            }
            .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: CleanupText.title(record)).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
                Text(verbatim: CleanupText.detail(record)).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                    .accessibilityLabel(Text(verbatim: CleanupText.detail(record, exact: true)))
            }
            Spacer(minLength: 0)
            if record.pinned {
                Image(systemName: "pin.fill").font(.system(size: 11)).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 54)
        .contentShape(Rectangle())
        .help(Text(verbatim: CleanupText.moment(record.capturedAt)))
        .accessibilityElement(children: .combine)
    }
}
#endif
