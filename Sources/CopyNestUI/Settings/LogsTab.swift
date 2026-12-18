// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import AppKit
import CopyNestCore

struct LogsTab: View {
    @StateObject private var viewModel: LogsViewModel
    @State private var confirmingClear = false

    init(viewModel: LogsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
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
                            .disabled(viewModel.isLoading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
            }
            Divider()
            content
            Divider()
            footer
        }
        .onAppear { viewModel.onAppear() }
    }

    // MARK: Toolbar (search + source + level)

    // Two rows: a full-width search field on top, the two segmented filters below. The Settings
    // detail pane is only ~490-630pt wide (820pt window minus the 190pt sidebar), but the search
    // field plus the two `.fixedSize()` segmented pickers (Level has up to five segments) don't fit
    // one non-shrinkable HStack — on one row they overflowed the pane and clipped "Warn"/"Error" AND
    // dragged the List rows past the right edge. Stacking keeps every segment visible at any window
    // width in range.
    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search messages…", text: $viewModel.searchText)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary))
            .frame(maxWidth: .infinity)

            HStack(spacing: 10) {
                Picker("Source", selection: $viewModel.sourceFilter) {
                    Text("All").tag(LogSource?.none)
                    Text("Notices").tag(LogSource?.some(.notice))
                    Text("App").tag(LogSource?.some(.app))
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()

                Picker("Level", selection: $viewModel.levelFilter) {
                    Text("All").tag(LogLevel?.none)
                    if viewModel.showsDebugLevel { Text("Debug").tag(LogLevel?.some(.debug)) }
                    Text("Info").tag(LogLevel?.some(.info))
                    Text("Warn").tag(LogLevel?.some(.warning))
                    Text("Error").tag(LogLevel?.some(.error))
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
    }

    // MARK: Content (loading / empty / list)

    @ViewBuilder private var content: some View {
        // Only the FIRST load (nothing to show yet) gets the full-screen spinner. A reload while the
        // List is already up (clear, a notice dispatch) refreshes in place instead of swapping the List
        // out for a spinner and back, which both flickers and adds table-update churn.
        if viewModel.isLoading && viewModel.timeline.isEmpty {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if viewModel.loadFailed && viewModel.entries.isEmpty {
            Spacer()
        } else if viewModel.timeline.isEmpty {
            placeholder
        } else {
            List {
                ForEach(viewModel.timeline) { item in
                    row(for: item)
                }
            }
            .listStyle(.inset)
        }
    }

    private var placeholder: some View {
        VStack(spacing: 6) {
            Image(systemName: "list.bullet.rectangle").font(.system(size: 28)).foregroundStyle(.tertiary)
            Text(viewModel.entries.isEmpty ? "No activity logged yet." : "No matching entries.")
                .font(.headline).foregroundStyle(.secondary)
            if viewModel.entries.isEmpty {
                Text("Captures, pastes, expiries, and notices show up here.")
                    .font(.callout).foregroundStyle(.tertiary)
            }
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

    private var footer: some View {
        HStack(spacing: 8) {
            Text(viewModel.buildChipText)
                .font(.system(size: 10, weight: .bold))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(.quaternary))
            Text(viewModel.retentionText)
                .font(.callout).foregroundStyle(.secondary)
                .lineLimit(1).truncationMode(.tail)
                .layoutPriority(-1)   // truncate the retention line before pushing Clear off
            Spacer(minLength: 8)
            Button("Clear All…", role: .destructive) { confirmingClear = true }
                .disabled(viewModel.isLoading || viewModel.loadFailed || viewModel.entries.isEmpty)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .confirmationDialog("Clear all log entries?", isPresented: $confirmingClear) {
            Button("Clear All", role: .destructive) { viewModel.clear() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes the activity log. It can't be undone.")
        }
    }
}

private struct AppLogRow: View {
    let entry: LogEntry
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(entry.timestamp.formatted(date: .omitted, time: .standard))
                .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                .frame(width: 76, alignment: .leading)
            LevelBadge(level: entry.level)
            Text(entry.category).font(.system(size: 11, weight: .medium)).foregroundStyle(.tertiary)
            Text(entry.message).font(.system(size: 12)).lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }
}

/// One notice thread: icon + headline + lifecycle pill + count, the metadata message, and the SAME
/// action loop as the live notice with the per-action overlay (used = disabled + past tense, live
/// Active/Snoozed = enabled, otherwise hidden).
private struct NoticeThreadRow: View {
    let thread: NoticeThread
    let onAction: (NoticeAction) -> Void
    let stateProvider: (NoticeAction) -> NoticeActionState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: thread.displayNotice.iconName).foregroundStyle(thread.displayNotice.accent)
                Text(thread.displayNotice.title).font(.system(size: 13, weight: .semibold))
                LogPill(pill: thread.pill)
                Text(thread.newestTimestamp.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(.tertiary)
                Spacer(minLength: 0)
            }
            Text(thread.headline).font(.system(size: 12)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                NoticeActionButtons(
                    notice: thread.displayNotice,
                    actionState: stateProvider,
                    onAction: { action, _ in onAction(action) }
                )
            }
            .controlSize(.small)
        }
        .padding(.vertical, 4)
    }
}

/// The level chip (Debug/Info/Warning/Error). Color is severity, never content.
private struct LevelBadge: View {
    let level: LogLevel
    var body: some View {
        Text(level.rawValue.capitalized)
            .font(.system(size: 10, weight: .bold))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(Capsule().fill(color.opacity(0.18)))
            .foregroundStyle(color)
    }
    private var color: Color {
        switch level {
        case .debug:   return .secondary
        case .info:    return .blue
        case .warning: return .orange
        case .error:   return .red
        }
    }
}

/// The four-state lifecycle pill (Active/Snoozed/Closed/Resolved).
private struct LogPill: View {
    let pill: NoticeLogPill
    var body: some View {
        Text(label)
            .font(.system(size: 10, weight: .medium))
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(Capsule().fill(color.opacity(0.18)))
            .foregroundStyle(color)
    }
    private var label: String {
        switch pill {
        case .active:   return "Active"
        case .snoozed:  return "Snoozed"
        case .closed:   return "Closed"
        case .resolved: return "Resolved"
        }
    }
    private var color: Color {
        switch pill {
        case .active:   return .orange
        case .snoozed:  return .secondary
        case .closed:   return .secondary
        case .resolved: return .green
        }
    }
}
#endif
