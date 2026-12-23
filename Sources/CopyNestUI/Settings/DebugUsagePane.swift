// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG && canImport(SwiftUI)
import SwiftUI
import CopyNestCore

/// Compiled only in Debug. No network service, automatic export or recurring report.
struct DebugUsagePane: View {
    private enum Chart: String, CaseIterable { case copies = "Copy types", features = "Features" }
    private enum Filter: String, CaseIterable { case all = "All", used = "Used", unused = "Unused" }
    @ObservedObject private var usage = DebugUsage.shared
    @State private var days = 7
    @State private var chart: Chart = .copies
    @State private var filter: Filter = .all
    @State private var reviewing = false
    @State private var approvedTotals: DebugUsage.Report?
    @State private var permissionRevision: UInt64 = 0
    @State private var clearing = false

    var body: some View {
        let report = usage.report(days: days)
        SettingsPage {
            SettingsGroup("Usage on this Mac", badge: "Debug only") {
                SettingsSwitch("Collect usage statistics",
                               note: usage.enabled ? "Local counts for up to 90 days. Turning this off clears them."
                                                   : "Off by default. No usage data is collected.",
                               isOn: Binding(get: { usage.enabled }, set: { usage.setEnabled($0) }))
                    .disabled(usage.locked && !usage.enabled)
                    .accessibilityIdentifier("telemetry.collect")
                SettingsRow("Help improve CopyFrost", note: "Debug only. Review each report before sharing.") {
                    Button("Review report…") {
                        approvedTotals = report
                        permissionRevision = usage.permissionRevision
                        reviewing = true
                    }
                    .buttonStyle(ReviewButtonStyle(compact: true))
                    .disabled(report?.hasData != true)
                    .accessibilityIdentifier("telemetry.review")
                }
            }
            if let report {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Picker("View", selection: $chart) {
                            ForEach(Chart.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.labelsHidden().pickerStyle(.segmented).frame(maxWidth: 222)
                        Spacer()
                        Picker("Period", selection: $days) {
                            Text("Today").tag(1)
                            ForEach([7, 30, 90], id: \.self) { Text("Last \($0) days").tag($0) }
                        }.labelsHidden().fixedSize()
                    }
                    if chart == .features {
                        Picker("Filter", selection: $filter) {
                            ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                    }
                    chartContent(report)
                    Button("Clear data…", role: .destructive) { clearing = true }
                        .buttonStyle(ReviewButtonStyle(compact: true))
                        .accessibilityIdentifier("telemetry.clear")
                }
                .padding(12)
                .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
            } else {
                emptyState
            }
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "checkmark.shield").foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 7) {
                    Text("What gets counted?").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                    Text("Daily totals by type and feature only. No clipboard contents, filenames, URLs, source apps, searches, transform code or identifiers. Secrets and Personal clips are excluded.").settingsNote()
                    Text("No background sharing. A report contains only totals for the selected period.").settingsNote()
                }
            }
            .padding(.horizontal, 6)
        }
        .onChange(of: usage.enabled) { _, enabled in if !enabled { reviewing = false } }
        .onChange(of: usage.locked) { _, locked in if locked { reviewing = false } }
        .alert("Clear usage totals?", isPresented: $clearing) {
            Button("Cancel", role: .cancel) {}
            Button("Clear Data", role: .destructive) { usage.clear() }
        } message: { Text("Collection stays on. Your clips and preferences stay unchanged.") }
        .onChange(of: usage.permissionRevision) { _, _ in
            approvedTotals = nil
            reviewing = false
        }
        .sheet(isPresented: $reviewing, onDismiss: { approvedTotals = nil }) {
            if let approvedTotals, usage.allowsSharing(approvedTotals, revision: permissionRevision) {
                UsageReportSheet(report: approvedTotals, revision: permissionRevision)
            } else {
                VStack(spacing: 16) {
                    Text("The report changed. Review the current totals again.")
                    Button("Done") { reviewing = false }
                }.padding(24)
            }
        }
    }

    private var emptyState: some View {
        let locked = usage.locked && usage.enabled
        return VStack(spacing: 7) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 19)).foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(.teal.gradient, in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            Text(locked ? "Unlock to see usage" : "Telemetry is off")
                .font(.system(size: 14, weight: .semibold))
            Text(locked ? "Local counts are hidden while locked."
                        : "Turn it on to see copy types and which features you use. Earlier history is never scanned.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 330)
        }
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity)
        .background(.black.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
        .overlay {
            RoundedRectangle(cornerRadius: 11)
                .strokeBorder(.secondary.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
    }

    private func title(_ key: String) -> String {
        if chart == .copies, let type = PrimaryType(rawValue: key) {
            return CaptureAnimationCategoryList.settingsLabel(for: type)
        }
        return ["history":"Full history", "menu":"Status menu", "strip":"Quick strip", "filter":"Type filters",
                "plain":"Paste as text", "copy":"Copy to clipboard", "pin":"Pin and unpin", "move":"Reorder",
                "peek":"Space peek", "edit":"Edit in place", "markdown":"Markdown mode", "transform":"Transforms",
                "media":"Media playback"][key] ?? key.capitalized
    }

    @ViewBuilder private func chartContent(_ report: DebugUsage.Report) -> some View {
        let values = chart == .copies ? report.copies : report.features
        let ranked = values.keys.sorted { a, b in
            let left = values[a] ?? 0, right = values[b] ?? 0
            return left == right ? a < b : left > right
        }
        let visible = ranked.filter { key in
            chart == .copies || filter == .all || ((values[key] ?? 0) > 0) == (filter == .used)
        }
        let sum = values.values.reduce(0, +)
        let highest = max(1, values.values.max() ?? 1)
        let used = values.values.filter { $0 > 0 }.count
        HStack {
            Text(chart == .copies ? "\(sum) copies" : "\(used) / \(values.count) features used").font(.headline)
            Spacer()
            if let top = ranked.first, sum > 0 {
                Text("Most used · " + title(top)).font(.callout).foregroundStyle(.secondary)
            }
        }
        if visible.isEmpty { Text("No matching features in this period.").preferenceNote() }
        ForEach(visible, id: \.self) { key in
            let value = values[key] ?? 0
            HStack {
                Text(title(key)).frame(width: 128, alignment: .leading)
                ProgressView(value: Double(value), total: Double(highest))
                Text(value.formatted()).monospacedDigit().frame(minWidth: 35, alignment: .trailing)
                if chart == .copies {
                    Text((Double(value) / Double(max(sum, 1))).formatted(.percent.precision(.fractionLength(0))))
                        .monospacedDigit().foregroundStyle(.secondary).frame(width: 40, alignment: .trailing)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title(key))
            .accessibilityValue(value.formatted())
        }
    }
}

private struct DebugTag: View {
    var body: some View {
        Text("Debug only").font(.caption.bold()).foregroundStyle(.orange)
            .padding(.horizontal, 6).padding(.vertical, 2).background(.orange.opacity(0.13), in: Capsule())
    }
}

private struct UsageReportSheet: View {
    let report: DebugUsage.Report
    let revision: UInt64
    @ObservedObject private var usage = DebugUsage.shared
    @Environment(\.dismiss) private var dismiss

    private var payload: String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(report)).flatMap { String(data: $0, encoding: .utf8) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Text("Share a usage report?").font(.title3.bold()); DebugTag() }
            Text("Review the exact totals below. Share once opens the macOS sharing menu so you can choose a destination. Nothing is sent automatically.").preferenceNote()
            Text("No copied data, sources, paths, searches, personal records, Secrets, identifiers or event times.").preferenceNote()
            let text = payload
            ScrollView {
                Text(text ?? "Couldn’t prepare this report.").font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(10)
            }
            .frame(height: 215).background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 7))
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(ReviewButtonStyle()).keyboardShortcut(.cancelAction)
                Spacer()
                if let text, usage.allowsSharing(report, revision: revision) {
                    ShareLink(item: text) { Text("Share once") }.buttonStyle(ReviewButtonStyle(primary: true))
                }
            }
        }
        .frame(width: 460).padding(20)
    }
}
#endif
