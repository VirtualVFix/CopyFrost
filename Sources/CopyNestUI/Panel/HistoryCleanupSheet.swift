// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyNestCore
import SwiftUI

/// Host in a protected window. Revoke ifCurrent on lock, masking or dismissal.
public struct HistoryCleanupSheet: View {
    @StateObject private var model: HistoryCleanupModel
    private let onCancel: @MainActor () -> Void

    public init(store: ClipStore, ifCurrent: @escaping @Sendable () -> Bool,
                authorize: @escaping @MainActor (HistoryCleanupAuthorization) async -> Bool,
                onCommitted: @escaping @MainActor (HistoryCleanupReceipt) -> Void,
                onCancel: @escaping @MainActor () -> Void) {
        _model = StateObject(wrappedValue: HistoryCleanupModel(
            store: store, ifCurrent: ifCurrent, authorize: authorize, onCommitted: onCommitted
        ))
        self.onCancel = onCancel
    }

    public var body: some View {
        VStack(spacing: 0) {
            if model.restricted {
                result(symbol: "lock", title: "History is protected",
                       detail: "Unlock and turn off masking to review records.")
            } else if let receipt = model.receipt {
                result(symbol: "checkmark.circle.fill", title: "\(items(receipt.removedIDs.count)) removed",
                       detail: "\(items(receipt.remainingCount)) left in History. No original files were deleted.")
            } else if let review = model.review {
                CleanupConfirmation(model: model, review: review)
            } else {
                selection
            }
        }
        .frame(minWidth: 790, idealWidth: 860, minHeight: 540, idealHeight: 610)
        .background(Color(nsColor: .windowBackgroundColor))
        .task(id: model.generation) {
            do {
                try await Task.sleep(for: .milliseconds(130))
                try Task.checkCancellation()
                await model.load()
            } catch { return }
        }
        .task {
            while !Task.isCancelled && !model.restricted {
                model.checkAccess()
                do { try await Task.sleep(for: .milliseconds(150)) } catch { break }
            }
        }
        .onDisappear { model.close() }
    }

    private func dismiss() {
        model.close()
        onCancel()
    }

    private func result(symbol: String, title: String, detail: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 38)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title).font(.title2.bold())
            Text(detail).foregroundStyle(.secondary)
            Button("Done", action: dismiss).keyboardShortcut(.cancelAction)
        }
        .padding()
    }

    private var selection: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "trash").font(.title).foregroundStyle(.secondary).accessibilityHidden(true)
                VStack(alignment: .leading) {
                    Text("Choose what to remove").font(.title2.bold())
                    if let preview = model.preview {
                        Text("\(items(preview.total)) in History").foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Select all records…") { model.reset(allRecords: true) }
                    .help("Reset filters and include pinned and protected items for review.")
                    .accessibilityIdentifier("cleanup.all")
            }
            .padding()
            Divider()
            HStack(spacing: 0) {
                CleanupEditor(filters: $model.filters) { model.reset(allRecords: false) }
                    .frame(width: 292)
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    if let message = model.message {
                        Text(message).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    if let preview = model.preview {
                        matches(preview)
                    } else if model.message == nil {
                        ProgressView("Loading History…").frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Spacer()
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Text("Review the selection before deleting.").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", action: dismiss).keyboardShortcut(.cancelAction)
                Button("Review selection…") { model.beginReview() }
                    .disabled(model.selected.isEmpty).keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("cleanup.review")
            }
            .padding()
        }
    }

    @ViewBuilder private func matches(_ preview: HistoryCleanupPreview) -> some View {
        let count = preview.records.count
        HStack {
            Toggle("Select all matching records", isOn: Binding(
                get: { count > 0 && model.selected.count == count },
                set: { model.selectMatches($0) }
            ))
            .toggleStyle(.checkbox).labelsHidden().disabled(count == 0)
            .accessibilityLabel("Select all matching records")
            .accessibilityIdentifier("cleanup.matches")
            Text("\(items(count)) matched").bold()
            Spacer()
            Text("\(model.selected.count) selected").foregroundStyle(.secondary)
        }
        if count == 0 {
            VStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.title).accessibilityHidden(true)
                Text(preview.total == 0 ? "There are no saved items." : "No matching items").font(.headline)
                Button("Reset filters") { model.reset(allRecords: false) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(preview.records) { record in
                        Toggle(isOn: Binding(
                            get: { model.selected.contains(record.id) },
                            set: { model.select(record.id, checked: $0) }
                        )) { CleanupRow(record: record) }
                        .toggleStyle(.checkbox)
                        Divider()
                    }
                }
                .padding(.horizontal, 10)
            }
            .background(.background, in: RoundedRectangle(cornerRadius: 8))
            .accessibilityLabel("Selected records")
        }
        let selected = preview.records.filter { model.selected.contains($0.id) }
        Text(selected.isEmpty ? "No items selected" : breakdown(Dictionary(grouping: selected, by: \.type).mapValues(\.count)))
            .font(.callout.weight(.medium)).fixedSize(horizontal: false, vertical: true)
        Text(selected.contains(where: \.isProtected)
             ? "Protected items are included. Their contents stay hidden. Original files stay in place."
             : "Only checked History records will be removed. Original files stay in place.")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

private struct CleanupEditor: View {
    @Binding var filters: CleanupFilters
    let reset: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Filter records").font(.headline)
                    Spacer()
                    Button("Reset", action: reset).buttonStyle(.link)
                }
                period
                Divider()
                Text("Record types").font(.headline)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 76))], spacing: 6) {
                    chip("All types", filters.scope.types.isEmpty && !filters.scope.proxies) {
                        filters.scope.types.removeAll()
                        filters.scope.proxies = false
                    }
                    ForEach(PrimaryType.allCases, id: \.self) { type in
                        chip(typeName(type), filters.scope.types.contains(type)) {
                            if !filters.scope.types.insert(type).inserted { filters.scope.types.remove(type) }
                        }
                    }
                    chip("Proxies", filters.scope.proxies) { filters.scope.proxies.toggle() }
                }
                Divider()
                Text("Match all filled fields").font(.headline)
                Grid(alignment: .leading) {
                    field("App name", text: $filters.scope.app, id: "cleanup.app")
                    field("Text", text: $filters.scope.text, id: "cleanup.text")
                    field("File name", text: $filters.scope.file, id: "cleanup.file")
                }
                Text("Use * for any number of characters and ? for one.").font(.callout).foregroundStyle(.secondary)
                Divider()
                Text("Exceptions").font(.headline)
                Toggle("Include pinned items", isOn: $filters.scope.includePinned)
                    .accessibilityIdentifier("cleanup.pinned")
                Toggle("Include secrets and personal items", isOn: $filters.scope.includeProtected)
                    .accessibilityIdentifier("cleanup.protected")
                Text("Protected content and sources are never searched or shown here.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .toggleStyle(.checkbox)
            .textFieldStyle(.roundedBorder)
            .padding()
        }
    }

    private func field(_ title: String, text: Binding<String>, id: String) -> some View {
        GridRow {
            Text(title)
            TextField("", text: text).accessibilityLabel(title).accessibilityIdentifier(id)
        }
    }

    private func chip(_ title: String, _ selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity, minHeight: 24)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .background(selected ? Color.accentColor : Color.secondary.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var period: some View {
        Picker("Time period", selection: $filters.period) {
            ForEach(CleanupFilters.Period.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        if filters.period == .range {
            DatePicker("From", selection: $filters.from, displayedComponents: .date)
            DatePicker("Through", selection: $filters.through, displayedComponents: .date)
        } else if filters.period != .all {
            Picker("Age", selection: $filters.age) {
                ForEach(CleanupFilters.Age.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            if filters.age == .custom {
                HStack {
                    TextField("Amount", text: $filters.amount).accessibilityLabel("Custom age")
                    Picker("Age unit", selection: $filters.unit) {
                        ForEach(HistoryCleanupScope.Unit.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                    }
                    .labelsHidden()
                }
            }
        }
    }
}

private struct CleanupRow: View {
    let record: HistoryCleanupRecord

    var body: some View {
        HStack(spacing: 10) {
            if record.isProtected {
                Image(systemName: "lock.fill").foregroundStyle(.secondary).frame(width: 24).accessibilityHidden(true)
            } else {
                ClipCategoryChip(type: record.type, size: 24)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: title).lineLimit(1).truncationMode(.middle)
                Text(verbatim: detail).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            if record.pinned { Image(systemName: "pin.fill").accessibilityHidden(true) }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        if record.isProtected { return record.type == .personalInfo ? "Personal item" : "Secret" }
        if record.unreadable { return "Can’t read this item" }
        if let file = record.file, !file.isEmpty { return file }
        if let excerpt = record.excerpt, !excerpt.isEmpty { return excerpt }
        return typeName(record.type)
    }

    private var detail: String {
        var fields = [typeName(record.type)]
        if let app = record.app { fields.append(app) }
        fields.append(record.capturedAt.formatted(date: .abbreviated, time: .shortened))
        if record.isProxy && !record.isProtected { fields.append("Proxy") }
        if record.pinned { fields.append("Pinned") }
        return fields.joined(separator: " · ")
    }
}

private struct CleanupConfirmation: View {
    @ObservedObject var model: HistoryCleanupModel
    let review: HistoryCleanupReview
    @FocusState private var cancelFocused: Bool
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(review.records.count == review.total ? "Delete all \(items(review.total))?" :
                    "Delete \(items(review.records.count))?", systemImage: "trash.fill")
                .font(.title2.bold()).foregroundStyle(.red)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Only these History records will be removed. Original files and the current clipboard stay unchanged.")
                    summary
                    DisclosureGroup("Selected records (\(review.records.count))", isExpanded: $expanded) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(review.records) { record in
                                CleanupRow(record: record)
                                Divider()
                            }
                        }
                    }
                    if review.pinnedCount > 0 || review.protectedCount > 0 {
                        Text("This selection includes pinned or protected items.").bold()
                    }
                    Text("This cannot be undone.").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if review.protectedCount > 0 {
                Toggle("I confirm removal of the selected protected items.", isOn: $model.protectedConfirmed)
                    .toggleStyle(.checkbox).disabled(model.busy)
                    .accessibilityIdentifier("cleanup.confirmProtected")
            }
            if let message = model.message { Text(message).foregroundStyle(.secondary) }
            Divider()
            HStack {
                Spacer()
                Button("Cancel") { model.cancelReview() }
                    .keyboardShortcut(.cancelAction).focused($cancelFocused).disabled(model.busy)
                    .accessibilityIdentifier("cleanup.cancelReview")
                Button("Delete \(items(review.records.count))", role: .destructive) {
                    Task { await model.commit() }
                }
                .buttonStyle(.borderedProminent).tint(.red).disabled(!model.canCommit)
                .accessibilityIdentifier("cleanup.delete")
            }
        }
        .padding(24)
        .onAppear {
            expanded = review.records.count <= 3
            cancelFocused = true
        }
        .onKeyPress(.return) { .handled }
    }

    private var summary: some View {
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
            entry("Selected", "\(items(review.records.count)) of \(review.total)")
            entry("Time", periodDescription(review))
            if let first = review.records.last, let last = review.records.first {
                let start = first.capturedAt.formatted(date: .abbreviated, time: .shortened)
                let end = last.capturedAt.formatted(date: .abbreviated, time: .shortened)
                entry("Captured", start == end ? start : "\(start) – \(end)")
            }
            entry("Type filter", typeFilter)
            entry("Exceptions", exceptions)
            entry("Selected types", breakdown(review.typeCounts))
            entry("App name", review.scope.app)
            entry("Text", review.scope.text)
            entry("File name", review.scope.file)
            if !review.scope.app.isEmpty || !review.scope.text.isEmpty || !review.scope.file.isEmpty {
                entry("Match", review.scope.usesPatterns ? "Automatic wildcards · all fields" : "Contains · all fields")
            }
            entry("Included", "\(review.pinnedCount) pinned · \(review.protectedCount) protected · \(proxyCount)")
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 10))
    }

    private var typeFilter: String {
        var names = PrimaryType.allCases.filter { review.scope.types.contains($0) }.map(typeName)
        if review.scope.proxies { names.append("Proxies") }
        return names.isEmpty ? "All types" : names.joined(separator: ", ")
    }

    private var exceptions: String {
        let pins = review.scope.includePinned ? "Pins included" : "Pins excluded"
        let sensitive = review.scope.includeProtected ? "Protected items included" : "Protected items excluded"
        return "\(pins) · \(sensitive)"
    }

    private var proxyCount: String {
        review.proxyCount == 1 ? "1 proxy" : "\(review.proxyCount) proxies"
    }

    @ViewBuilder private func entry(_ label: String, _ value: String) -> some View {
        if !value.isEmpty {
            GridRow {
                Text(label).foregroundStyle(.secondary)
                Text(verbatim: value).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private func items(_ count: Int) -> String { count == 1 ? "1 item" : "\(count) items" }

private func typeName(_ type: PrimaryType) -> String {
    CategoryFilter.allCases.first { $0.primaryType == type }?.label ?? "Other"
}

private func breakdown(_ counts: [PrimaryType: Int]) -> String {
    PrimaryType.allCases.compactMap { type in
        counts[type].map { "\(typeName(type)) \($0)" }
    }.joined(separator: " · ")
}

private func periodDescription(_ review: HistoryCleanupReview) -> String {
    switch review.scope.period {
    case .all: return "All time"
    case .range(let start, let end):
        return "\(start.formatted(date: .abbreviated, time: .omitted)) – \(end.formatted(date: .abbreviated, time: .omitted))"
    case .olderThan(let n, let unit), .withinLast(let n, let unit):
        let name = n == 1 ? String(unit.rawValue.dropLast()) : unit.rawValue
        let date = review.referenceDate.formatted(date: .abbreviated, time: .shortened)
        if case .olderThan = review.scope.period { return "Older than \(n) \(name) as of \(date)" }
        return "Within the last \(n) \(name) as of \(date)"
    }
}
