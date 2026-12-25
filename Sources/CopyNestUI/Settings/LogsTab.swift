// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if COPYFROST_LOGS && canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import CopyNestCore

struct LogsTab: View {
    @Environment(\.paperNestPalette) private var palette
    @StateObject private var viewModel: LogsViewModel
    @State private var confirmingClear = false
    @State private var preview: ActivityDocument?
    @State private var exportFailed = false

    init(viewModel: LogsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        let timeline = viewModel.timeline
        VStack(spacing: 0) {
            toolbar
            if viewModel.clearFailed || viewModel.loadFailed {
                VStack(alignment: .leading, spacing: 4) {
                    if viewModel.clearFailed {
                        Text("Couldn’t clear the activity log.")
                    }
                    if viewModel.loadFailed {
                        Text(viewModel.entries.isEmpty
                             ? "Couldn’t load the activity log."
                             : "Couldn’t refresh the activity log. Showing previous entries.")
                        Button("Retry loading") { viewModel.load() }
                            .buttonStyle(ReviewButtonStyle(compact: true, width: 96))
                            .accessibilityIdentifier("logs.retry")
                            .disabled(viewModel.isLoading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
            }
            Divider()
            content(timeline)
            Divider()
            footer(hasMatches: !timeline.isEmpty)
        }
        .onAppear { viewModel.onAppear() }
        .onDisappear { preview = nil }
        .sheet(item: $preview) { document in ActivityExportView(document: document) }
        .question(isPresented: $exportFailed, ask: {
            .question("Couldn’t prepare the activity log.", "", cancel: "Done", choices: [])
        }, onConfirm: {})
    }

    // MARK: Toolbar (search + source + level)

    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 11) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text("Logs").font(.system(size: 18, weight: .semibold)).tracking(-0.36)
                        .accessibilityAddTraits(.isHeader)
                    #if DEBUG
                    DebugPreviewBadge()
                    #endif
                }
                Text("Notices, actions and app events. Clipboard contents stay out of the log.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 2)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 7) { searchField; filters }
                VStack(alignment: .leading, spacing: 7) {
                    searchField
                    filters
                }
            }
            .modifier(SettingsSearchDestination(heading: "Logs"))
        }
        .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 13)
    }

    private var searchField: some View {
        SettingsSearchField(prompt: "Search messages…", label: "Search messages", text: $viewModel.searchText)
            .accessibilityIdentifier("logs.search")
            .frame(minWidth: 125, idealWidth: 125, maxWidth: .infinity)
    }

    private var filters: some View {
        LogFilters(source: $viewModel.sourceFilter, level: $viewModel.levelFilter,
                   showsDebug: viewModel.showsDebugLevel)
    }

    // MARK: Content (loading / empty / list)

    @ViewBuilder private func content(_ timeline: [LogTimelineItem]) -> some View {
        // Keep existing entries visible during a reload.
        if viewModel.isLoading && timeline.isEmpty {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if viewModel.loadFailed && viewModel.entries.isEmpty {
            Spacer()
        } else if timeline.isEmpty {
            placeholder
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(timeline) { item in
                        row(for: item)
                            .padding(.horizontal, 19).padding(.vertical, 10)
                        if item.id != timeline.last?.id { Divider() }
                    }
                }
            }
            .accessibilityIdentifier("logs.timeline")
        }
    }

    private var placeholder: some View {
        VStack(spacing: 6) {
            Image(systemName: "list.bullet.rectangle").font(.system(size: 28))
                .foregroundStyle(.tertiary).accessibilityHidden(true)
            Text(viewModel.entries.isEmpty ? "No events" : "No matching events")
                .font(.headline).foregroundStyle(.secondary)
            Text("Activity messages exclude clipboard contents.").settingsNote()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func row(for item: LogTimelineItem) -> some View {
        switch item {
        case .app(let entry):
            AppLogRow(entry: entry)
        case .notice(let thread):
            NoticeThreadRow(thread: thread) { action in
                // Only an .enabled button fires this, and that state is gated on a live notice, so
                // the dispatch always acts on the real live notice (never a reconstruction).
                guard let live = thread.liveNotice else { return }
                viewModel.dispatch(action, on: live)
            } stateProvider: { action in
                viewModel.state(for: action, in: thread)
            }
        }
    }

    // MARK: Footer

    private func footer(hasMatches: Bool) -> some View {
        HStack(spacing: 9) {
            LogBadge(text: viewModel.buildChipText, color: .secondary,
                     font: .system(size: 9.5, weight: .semibold, design: .monospaced))
            Text("\(viewModel.policy.maxEntries.formatted()) entries · \(Int(viewModel.policy.maxAge / 86_400)) days")
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
                .accessibilityLabel(viewModel.retentionText).help(viewModel.retentionText)
            Spacer(minLength: 0)
            Button("Export…", systemImage: "doc.text") {
                do {
                    let bytes = try ActivityExport.data(from: viewModel.entries,
                        level: viewModel.levelFilter, source: viewModel.sourceFilter, search: viewModel.searchText)
                    preview = ActivityDocument(data: bytes)
                } catch { exportFailed = true }
            }
            .buttonStyle(ReviewButtonStyle(compact: true, width: 84))
            .accessibilityIdentifier("logs.export")
            .disabled(viewModel.isLoading || viewModel.loadFailed || !hasMatches)
            Button(role: .destructive) {
                confirmingClear = true
            } label: {
                Label("Clear All…", systemImage: "trash").foregroundStyle(palette.danger)
            }
            .buttonStyle(ReviewButtonStyle(compact: true, width: 94))
            .accessibilityIdentifier("logs.clear")
            .disabled(viewModel.isLoading || viewModel.loadFailed || viewModel.entries.isEmpty)
        }
        .padding(.horizontal, 17).padding(.vertical, 11)
        .background { PaperNestFill(role: \.preview) }
        .question(isPresented: $confirmingClear, ask: {
            .question("Clear the activity log?", "This removes activity messages. Clipboard history stays unchanged.",
                      choices: ["Clear log"], removing: "Clear log")
        }, onConfirm: { viewModel.clear() })
    }
}

struct LogFilters: View {
    @Binding var source: LogSource?
    @Binding var level: LogLevel?
    let showsDebug: Bool
    @State private var sourceFocus = SettingsPartFocus()
    @State private var levelFocus = SettingsPartFocus()

    var body: some View {
        HStack(spacing: 7) {
            SettingsSegments(values: [nil, .notice, .app], selection: source, label: Text("Source"), focus: sourceFocus,
                             fitted: true, identifier: { "logs.source." + ($0?.rawValue ?? "all") },
                             choose: { source = $0 }) { value in
                switch value {
                case nil: Text("All")
                case .notice?: Text("Notices")
                case .app?: Text("App")
                }
            }
            .accessibilityIdentifier("logs.source")
            SettingsSegments(values: levels, selection: level, label: Text("Minimum level"), focus: levelFocus,
                             fitted: true, identifier: { "logs.level." + ($0?.rawValue ?? "all") },
                             choose: { level = $0 }) { value in
                switch value {
                case nil: Text("All")
                case .debug?: Text("Debug")
                case .info?: Text("Info")
                case .warning?: Text("Warn")
                case .error?: Text("Error")
                }
            }
            .accessibilityIdentifier("logs.level")
        }
    }

    private var levels: [LogLevel?] {
        showsDebug ? [nil, .debug, .info, .warning, .error] : [nil, .info, .warning, .error]
    }
}

private struct ActivityDocument: FileDocument, Identifiable {
    static var readableContentTypes: [UTType] { [.json] }
    let id = UUID()
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct ActivityExportView: View {
    let document: ActivityDocument
    @Environment(\.dismiss) private var dismiss
    @State private var saving = false
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Export filtered activity").font(.title2.bold())
            Text("Review the local JSON file. It includes event times, levels, categories and notice actions. Messages, searches, paths, source apps and item identifiers are excluded.").preferenceNote()
            ScrollView {
                Text(verbatim: String(decoding: document.data, as: UTF8.self))
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(10).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            if failed { Text("Couldn’t save the file. Choose a writable location.").foregroundStyle(.red) }
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(ReviewButtonStyle(width: 64)).keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("logs.export.cancel")
                Spacer()
                Button("Save JSON…") { saving = true }
                    .buttonStyle(ReviewButtonStyle(primary: true, width: 104)).keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("logs.export.save")
            }
        }
        .padding(20).frame(width: 450, height: 375)
        .fileExporter(isPresented: $saving, document: document, contentType: .json,
                      defaultFilename: "CopyFrost-activity.json") { result in
            switch result {
            case .success: dismiss()
            case .failure: failed = true
            }
        }
    }
}

private struct LogBadge: View {
    let text: String
    let color: Color
    var width: CGFloat?
    var font: Font = .system(size: 10, weight: .semibold)

    var body: some View {
        Text(text)
            .font(font)
            .tracking(0.24)
            .fixedSize()
            .padding(.horizontal, width == nil ? 6 : 0)
            .frame(width: width, height: 18)
            .foregroundStyle(color)
            .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 4))
    }
}

private struct LogStamp: View {
    let date: Date
    let level: LogLevel
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Text(date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
            .frame(width: 49, height: 18, alignment: .leading)
            .accessibilityLabel(date.formatted())
            .help(date.formatted())
        LogBadge(text: level == .warning ? "WARN" : level.rawValue.uppercased(), color: color, width: 44)
    }

    private var color: Color {
        switch level {
        case .debug: .secondary
        case .info: .blue
        case .warning: NoticeTone.warning(scheme)
        case .error: .red
        }
    }
}

private struct AppLogRow: View {
    let entry: LogEntry
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            LogStamp(date: entry.timestamp, level: entry.level)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(entry.category).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                Text(entry.message).font(.system(size: 12.5)).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
        }
    }
}

private struct NoticeThreadRow: View {
    let thread: NoticeThread
    let onAction: (NoticeAction) -> Void
    let stateProvider: (NoticeAction) -> NoticeActionState

    var body: some View {
        let notice = thread.displayNotice
        HStack(alignment: .top, spacing: 10) {
            if let newest = thread.entries.first {
                LogStamp(date: thread.newestTimestamp, level: newest.level)
            }
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 7) {
                    Image(systemName: notice.iconName)
                        .font(.system(size: 12)).frame(width: 22, height: 22)
                        .foregroundStyle(.white)
                        .background(notice.accent.gradient, in: RoundedRectangle(cornerRadius: 5))
                    Text(notice.title).font(.system(size: 13, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    if notice.count > 1 { SettingsBadge(text: "×\(notice.count)", color: .blue) }
                    LogPill(pill: thread.pill)
                }
                if thread.headline != notice.title {
                    Text(thread.headline).font(.system(size: 12)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 7) { actions }.fixedSize()
                    VStack(alignment: .leading, spacing: 7) { actions }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var actions: some View {
        ForEach(thread.displayNotice.actions) { descriptor in
            let state = stateProvider(descriptor.id)
            if state != .notApplicable {
                HStack(spacing: 7) {
                    LogActionButton(descriptor: descriptor, state: state, onAction: onAction)
                    if case .used(_, let at) = state {
                        Text(at.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
    }
}

struct LogActionButton: View {
    let descriptor: NoticeActionDescriptor
    let state: NoticeActionState
    let onAction: (NoticeAction) -> Void

    private var appearance: (role: ButtonRole?, tint: Color) {
        switch descriptor.role {
        case .cancel: (.cancel, .secondary)
        case .destructive: (.destructive, .red)
        case .primary: (nil, .white)
        case .standard: (nil, .primary)
        }
    }

    var body: some View {
        WidthLimit(maximum: 196) { button }
    }

    private var button: some View {
        Button(role: appearance.role) {
            guard state == .enabled else { return }
            onAction(descriptor.id)
        } label: {
            if case .used(let label, _) = state {
                Label(label, systemImage: "checkmark").foregroundStyle(.green)
            } else {
                Text(descriptor.title).foregroundStyle(appearance.tint).truncationMode(.middle)
            }
        }
        .buttonStyle(ReviewButtonStyle(primary: descriptor.role == .primary && state == .enabled,
                                       compact: true, rowHeight: 22))
        .disabled(state != .enabled)
        .help(descriptor.title)
        .accessibilityLabel(accessibleTitle)
        .accessibilityIdentifier("logs.action." + descriptor.id.logToken)
    }

    private var accessibleTitle: String {
        guard case .used(let label, let at) = state else { return descriptor.title }
        return "\(label) · \(at.formatted(date: .omitted, time: .shortened))"
    }
}

/// As wide as its content up to a limit, where a long folder name is cut in the middle.
private struct WidthLimit: Layout {
    let maximum: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first.map { $0.sizeThatFits(limited($0, height: proposal.height)) } ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }

    private func limited(_ view: LayoutSubview, height: CGFloat?) -> ProposedViewSize {
        ProposedViewSize(width: min(view.sizeThatFits(.unspecified).width, maximum), height: height)
    }
}

private struct LogPill: View {
    let pill: NoticeLogPill
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        switch pill {
        case .active: LogBadge(text: "ACTIVE", color: NoticeTone.warning(scheme))
        case .snoozed: LogBadge(text: "SNOOZED", color: .blue)
        case .closed: LogBadge(text: "CLOSED", color: .secondary)
        case .resolved: LogBadge(text: "RESOLVED", color: .green)
        }
    }
}
#endif
