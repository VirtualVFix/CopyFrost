// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG && COPYFROST_TELEMETRY && canImport(SwiftUI)
import SwiftUI
import CopyNestCore

struct UsageBreakdown {
    enum Filter: String, CaseIterable { case all = "All", used = "Used", unused = "Unused" }

    let counts: [String: Int]
    let total: Int
    private let ranked: [String]

    init(_ counts: [String: Int]) {
        self.counts = counts
        total = counts.values.reduce(0, +)
        ranked = counts.sorted {
            $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value
        }.map(\.key)
    }

    var top: String? { total == 0 ? nil : ranked.first }
    var copyUnit: String { total == 1 ? "copy" : "copies" }

    func keys(for filter: Filter) -> [String] {
        switch filter {
        case .all: ranked
        case .used: ranked.filter { counts[$0, default: 0] > 0 }
        case .unused: ranked.filter { counts[$0] == 0 }
        }
    }

    func filterTitle(_ filter: Filter) -> String {
        "\(filter.rawValue) \(keys(for: filter).count.formatted())"
    }
}

/// Compiled only in Debug. No network service, automatic export or recurring report.
struct DebugUsagePane: View {
    private enum Chart: String, CaseIterable { case copies = "Copy types", features = "Features" }
    private static let rowHeight: CGFloat = 22
    @Environment(\.paperNestPalette) private var palette
    @ObservedObject private var usage = DebugUsage.shared
    @State private var days = 7
    @State private var chart: Chart = .copies
    @State private var filter: UsageBreakdown.Filter = .all
    @State private var reviewing = false
    @State private var approvedTotals: DebugUsage.Report?
    @State private var permissionRevision: UInt64 = 0
    @State private var clearing = false

    var body: some View {
        let report = usage.report(days: days)
        // Clearing removes every retained day, so it does not depend on the shown period.
        let clearable = usage.report(days: 90)?.hasData == true
        SettingsPage {
            SettingsGroup("Usage on this Mac") {
                SettingsSwitch("Collect usage statistics",
                               note: usage.enabled ? "Local counts for up to 90 days. Turning this off clears them."
                                                   : "Off by default. No usage data is collected.",
                               isOn: Binding(get: { usage.enabled }, set: { usage.setEnabled($0) }))
                    .disabled(usage.locked && !usage.enabled)
                    .accessibilityIdentifier("telemetry.collect")
                SettingsRow("Help improve CopyFrost", note: "Review the totals before sharing a single report.") {
                    Button {
                        approvedTotals = report
                        permissionRevision = usage.permissionRevision
                        reviewing = true
                    } label: {
                        actionLabel("Review report…")
                    }
                    .buttonStyle(ReviewButtonStyle(compact: true, rowHeight: 26))
                    .disabled(report?.hasData != true)
                    .accessibilityIdentifier("telemetry.review")
                }
            }
            if let report {
                chartContent(UsageBreakdown(chart == .copies ? report.copies : report.features),
                             clearable: clearable)
            } else {
                emptyState
            }
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "checkmark.shield").foregroundStyle(Color.accentColor).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text("What gets counted?").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                    Text("Daily totals by type and feature only. No clipboard contents, filenames, URLs, source apps, searches, transform code or identifiers. Secrets and Personal clips are excluded.").settingsNote()
                    Text("No background sharing. A report contains only totals for the selected period.").settingsNote()
                }
            }
            .padding(.horizontal, 4)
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
                .background(SettingsSection.telemetry.tint.gradient, in: RoundedRectangle(cornerRadius: 9))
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
        .padding(.vertical, 22).padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
        .modifier(SettingsSurface())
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

    private func actionLabel(_ text: String) -> some View {
        // With the compact padding this makes a button at least 118 pt wide.
        Text(text).frame(minWidth: 102)
    }

    private func chartContent(_ summary: UsageBreakdown, clearable: Bool) -> some View {
        let copies = chart == .copies
        let visible = summary.keys(for: copies ? .all : filter)
        let highest = max(1, summary.counts.values.max() ?? 1)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                UsageSegments(label: "Statistics", identifier: "telemetry.view", values: Chart.allCases,
                              width: 222, title: \.rawValue, selection: $chart)
                Spacer(minLength: 0)
                Picker("Period", selection: $days) {
                    Text("Today").tag(1)
                    ForEach([7, 30, 90], id: \.self) { Text("Last \($0) days").tag($0) }
                }
                .labelsHidden().fixedSize()
                .accessibilityIdentifier("telemetry.period")
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            Divider()
            HStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(copies ? summary.total.formatted() : "\(summary.keys(for: .used).count) / \(summary.counts.count)")
                        .font(.system(size: 22, weight: .semibold)).tracking(-0.4).monospacedDigit().fixedSize()
                    Text(copies ? summary.copyUnit : "features used").settingsNote()
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(copies ? "Most copied" : "Most used").settingsNote()
                    Text(summary.top.map(title) ?? "—")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.accentColor)
                }
                .accessibilityElement(children: .combine)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            if !copies {
                UsageSegments(label: "Feature use", identifier: "telemetry.filter",
                              values: UsageBreakdown.Filter.allCases, width: 300,
                              title: summary.filterTitle, selection: $filter)
                    .padding(.horizontal, 12).padding(.bottom, 8)
            }
            if copies && summary.total == 0 {
                Text("No copies in this period. Counting starts when you turn it on.").settingsNote()
                    .padding(.horizontal, 12).padding(.vertical, 14)
            } else if visible.isEmpty {
                Text("No features match this filter.").settingsNote()
                    .padding(.horizontal, 12).padding(.vertical, 14)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(visible, id: \.self) { key in
                            usageRow(key, value: summary.counts[key, default: 0], highest: highest,
                                     total: summary.total)
                        }
                    }
                    .padding(.horizontal, 12)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(copies ? "Copies by type" : "Feature counts")
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(CGFloat(visible.count) * Self.rowHeight, 198))
                .accessibilityIdentifier("telemetry.rows")
            }
            Divider().padding(.top, 10)
            HStack(spacing: 8) {
                Text("Only activity since opt-in").font(.system(size: 11.5)).foregroundStyle(.secondary)
                Spacer()
                Button(role: .destructive) { clearing = true } label: {
                    actionLabel("Clear data…").foregroundStyle(palette.danger)
                }
                .buttonStyle(ReviewButtonStyle(compact: true, rowHeight: 26))
                .disabled(!clearable)
                .accessibilityIdentifier("telemetry.clear")
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
        }
        .modifier(SettingsSurface())
    }

    private func usageRow(_ key: String, value: Int, highest: Int, total: Int) -> some View {
        let copies = chart == .copies
        let amount = !copies && value == 0 ? "Unused" : value.formatted()
        let type = copies ? PrimaryType(rawValue: key) : nil
        let share = (Double(value) / Double(max(total, 1))).formatted(.percent.precision(.fractionLength(0)))
        return HStack(spacing: 10) {
            Text(title(key)).font(.system(size: 12))
                .frame(width: copies ? 94 : 124, alignment: .leading)
            GeometryReader { proxy in
                let fraction = value == 0 ? 0 : max(0.01, CGFloat(value) / CGFloat(highest))
                RoundedRectangle(cornerRadius: 4).fill(type?.indicatorColor ?? Color.accentColor)
                    .frame(width: proxy.size.width * fraction)
            }
            .frame(minWidth: 30).frame(height: 6)
            .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
            Text(amount).fontWeight(.medium).fixedSize()
                .frame(minWidth: copies ? 44 : 56, alignment: .trailing)
            if copies {
                Text(share).foregroundStyle(.secondary).fixedSize().frame(minWidth: 40, alignment: .trailing)
            }
        }
        .frame(height: Self.rowHeight)
        .font(.system(size: 11.5)).monospacedDigit()
        .foregroundStyle(value == 0 ? Color.secondary : Color.primary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title(key))
        .accessibilityValue(copies ? "\(amount), \(share)" : amount)
    }
}

/// Equal parts at a fixed width. One focus stop, where the arrows change the choice.
private struct UsageSegments<Value: Hashable>: View {
    let label: String
    let identifier: String
    let values: [Value]
    let width: CGFloat
    let title: (Value) -> String
    @Binding var selection: Value
    // AppKit first responder: the search field keeps the keys when only SwiftUI focus moves.
    @State private var keyboard = SettingsPartFocus()
    @State private var focused = false
    @State private var pointerFocus = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7)
        let ring = focused && !pointerFocus
        HStack(spacing: 2) {
            ForEach(values, id: \.self) { segment($0) }
        }
        .padding(2)
        .background(.primary.opacity(0.055), in: shape)
        .overlay {
            shape.strokeBorder(Color(nsColor: ring ? .keyboardFocusIndicatorColor : .separatorColor),
                               lineWidth: ring ? 2 : 1)
                .allowsHitTesting(false)
        }
        .frame(width: width)
        .background {
            SettingsPartKeyboard(focus: keyboard) { offset in
                guard let index = values.firstIndex(of: selection) else { return }
                pointerFocus = false
                selection = values[(index + offset + values.count) % values.count]
            } indicate: {
                focused = $0
                if !$0 { pointerFocus = false }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func segment(_ value: Value) -> some View {
        let selected = selection == value
        let shape = RoundedRectangle(cornerRadius: 5)
        return Button {
            pointerFocus = true
            keyboard.activate()
            selection = value
        } label: {
            Text(title(value))
                .font(.system(size: 12, weight: .medium)).monospacedDigit().lineLimit(1)
                .foregroundStyle(selected ? Color.primary : .secondary)
                .frame(maxWidth: .infinity, minHeight: 22)
                .background {
                    if selected {
                        shape.fill(scheme == .dark ? Color.white.opacity(0.14) : .white)
                            .shadow(color: .black.opacity(0.14), radius: 1, y: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier + "." + String(describing: value))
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
