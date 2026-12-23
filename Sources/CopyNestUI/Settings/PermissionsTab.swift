// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import AppKit
import CopyNestCore

struct PermissionsTab: View {
    @Binding var settings: AppSettings
    @StateObject private var viewModel: PermissionsViewModel
    @AppStorage(SettingsSection.selectionDefaultsKey) private var selectedSection: SettingsSection = .general
    let recordingAccess: Bool?
    let recordingRequest: (() -> Void)?

    init(settings: Binding<AppSettings>, viewModel: PermissionsViewModel, recordingAccess: Bool? = nil,
         onRequestRecordingAccess: (() -> Void)? = nil) {
        recordingRequest = recordingAccess == false ? onRequestRecordingAccess : nil
        _settings = settings
        _viewModel = StateObject(wrappedValue: viewModel)
        self.recordingAccess = recordingAccess
    }

    var body: some View {
        SettingsPage {
            ForEach(viewModel.sections) { section in
                SettingsGroup(section.group.title, note: section.group == .systemManaged
                              ? "Review opens System Settings. Only macOS can grant these permissions." : nil) {
                    ForEach(section.displayRows) { row in rowView(row) }
                    if section.group == .systemManaged {
                        permissionLine("Screen Recording", status: recordingAccess.map { $0 ? .on : .attention },
                                       detail: "Supports detection of some recorders. CopyFrost does not save a recording.", system: true) {
                            if let recordingRequest {
                                Button("Request…") { recordingRequest() }
                                    .accessibilityLabel("Request Screen Recording")
                                    .accessibilityIdentifier("permissions.request.recording")
                            }
                            Button("Review…") { viewModel.reviewScreenRecording() }
                                .accessibilityLabel("Review Screen Recording")
                                .accessibilityIdentifier("permissions.review.recording")
                        }
                    }
                }
            }
        }
        .task { viewModel.onAppear() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { @MainActor in viewModel.refresh() }
        }
    }

    @ViewBuilder
    private func rowView(_ row: PermissionRow) -> some View {
        switch row.control {
        case .toggle:
            if row.id == .launchAtLogin {
                permissionLine(row.title, status: row.status, detail: row.detail) {
                    Toggle(row.title, isOn: $settings.launchAtLogin)
                        .labelsHidden().toggleStyle(.switch).controlSize(.large).tint(.green)
                        .accessibilityIdentifier("permissions.launchAtLogin")
                }
            } else if let binding = binding(for: row.id) {
                let label = row.id == .captureImages ? settings.clipboardMediaTitle : row.title
                let note = visibleNote(for: row)
                SettingsSwitch(label, note: note, isOn: binding)
                    .accessibilityHint(note ?? row.detail)
                    .accessibilityIdentifier("permissions." + row.id.rawValue)
            }
        case .systemSettings, .requestAndSystemSettings:
            permissionLine(row.title, status: row.status, detail: row.detail, system: true) {
                if row.control == .requestAndSystemSettings {
                    Button("Request…") { viewModel.requestAccessibility() }
                        .accessibilityLabel("Request Accessibility")
                        .accessibilityIdentifier("permissions.request.accessibility")
                }
                Button("Review…") { viewModel.openSystemSettings(for: row) }
                    .accessibilityLabel("Review " + row.title)
                    .accessibilityIdentifier("permissions.review." + row.id.rawValue)
            }
        case .folderHealth:
            permissionLine(row.title, status: row.status, detail: row.detail) {
                Button("Manage…") { selectedSection = .capture }
                    .buttonStyle(.link)
                    .accessibilityLabel("Manage in Capture")
                    .accessibilityIdentifier("permissions.folders")
            }
        case .ignoreCount(let count):
            SettingsRow(row.title, note: count == 1 ? "1 app" : "\(count) apps") {
                Button("Edit…") { selectedSection = .capture }
                    .buttonStyle(.link)
                    .accessibilityLabel("Edit ignored apps")
                    .accessibilityIdentifier("permissions.ignored")
            }
        case .readOnly:
            SettingsRow(row.title, note: row.detail) {
                Image(systemName: row.systemImage).foregroundStyle(.secondary).accessibilityHidden(true)
            }
        }
    }

    private func visibleNote(for row: PermissionRow) -> String? {
        switch row.id {
        case .autoPaste: return row.detail
        case .captureImages: return settings.permissionsMediaNote
        default: return nil
        }
    }

    private func permissionLine<Controls: View>(_ title: String, status: PermissionStatus?, detail: String,
                                               system: Bool = false, @ViewBuilder controls: () -> Controls) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                if let status {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 5) {
                            Text(title)
                            StatusBadge(status: status, system: system)
                        }.fixedSize()
                        VStack(alignment: .leading, spacing: 3) {
                            Text(title)
                            StatusBadge(status: status, system: system)
                        }
                    }
                } else {
                    Text(title)
                }
                Text(detail).settingsNote()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) { controls() }
                .buttonStyle(ReviewButtonStyle(compact: true)).fixedSize()
        }
    }

    private func binding(for id: PermissionRowID) -> Binding<Bool>? {
        switch id {
        case .autoPaste:     return $settings.autoPasteEnabled
        case .captureImages: return $settings.captureClipboardMedia
        case .touchIDReveal: return $settings.requireTouchIDForCredentials
        default:             return nil
        }
    }
}

private extension PermissionGroupSection {
    var displayRows: [PermissionRow] {
        let order: [PermissionRowID] = [.clipboard, .accessibility, .autoPaste, .captureImages, .watchFolders,
                                        .ignoredApps, .launchAtLogin, .touchIDReveal]
        return rows.sorted { (order.firstIndex(of: $0.id) ?? order.count) < (order.firstIndex(of: $1.id) ?? order.count) }
    }
}

private struct StatusBadge: View {
    let status: PermissionStatus
    let system: Bool

    var body: some View {
        switch status {
        case .on: SettingsBadge(text: system ? "Allowed" : "On", color: .green)
        case .off: SettingsBadge(text: "Off", color: .secondary)
        case .attention: SettingsBadge(text: system ? "Access needed" : "Needs attention", color: .orange)
        case .ask: SettingsBadge(text: "Ask", color: .blue)
        case .unavailable: SettingsBadge(text: "Unavailable", color: .secondary)
        case .info: SettingsBadge(text: "Information", color: .secondary)
        }
    }
}
#endif
