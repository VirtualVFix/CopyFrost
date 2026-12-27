// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import AppKit
import CopyFrostCore

struct PermissionsTab: View {
    @Binding var settings: AppSettings
    @StateObject private var viewModel: PermissionsViewModel
    @Environment(\.settingsPart) private var part
    let recordingAccess: Bool?
    private let onRequestRecordingAccess: (() -> Void)?
    var recordingRequest: (() -> Void)? {
        recordingAccess == false ? onRequestRecordingAccess : nil
    }

    init(settings: Binding<AppSettings>, viewModel: PermissionsViewModel, recordingAccess: Bool? = nil,
         onRequestRecordingAccess: (() -> Void)? = nil) {
        self.onRequestRecordingAccess = onRequestRecordingAccess
        _settings = settings
        _viewModel = StateObject(wrappedValue: viewModel)
        self.recordingAccess = recordingAccess
    }

    var body: some View {
        SettingsPage {
            ForEach(viewModel.sections(for: settings).filter { part == nil || part == $0.group.permissionPart }) { section in
                SettingsGroup(section.group.title, note: section.group == .systemManaged
                              ? "Review opens System Settings. Only macOS can grant these permissions." : nil) {
                    ForEach(section.displayRows) { row in rowView(row) }
                    if section.group == .systemManaged {
                        permissionLine("Screen Recording", status: recordingAccess.map { $0 ? .on : .attention },
                                       detail: "Supports detection of some recorders. CopyFrost does not save a recording.", system: true) {
                            if recordingAccess != nil, onRequestRecordingAccess != nil {
                                Button("Request…") { recordingRequest?() }
                                    .disabled(recordingRequest == nil)
                                    .accessibilityLabel("Request Screen Recording")
                                    .accessibilityIdentifier("permissions.request.recording")
                            }
                            Button("Review…") { viewModel.reviewScreenRecording() }
                                .accessibilityLabel("Review Screen Recording")
                                .accessibilityIdentifier("permissions.review.recording")
                        }
                    }
                }
                if section.group == .systemManaged {
                    SettingsGroup("Save to File") {
                        SettingsRow("Folder access", note: "Choose a destination. Grant access to an original only when needed.") {
                            SettingsBadge(text: "On request", color: .secondary)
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
                SettingsSwitch(row.title, warning: Self.launchWarning(row.status), isOn: $settings.launchAtLogin)
                    .accessibilityIdentifier("permissions.launchAtLogin")
            } else if let binding = binding(for: row.id) {
                let note = visibleNote(for: row)
                SettingsSwitch(row.title, note: note, isOn: binding)
                    .accessibilityHint(note ?? row.detail)
                    .accessibilityIdentifier("permissions." + row.id.rawValue)
            }
        case .systemSettings, .requestAndSystemSettings:
            permissionLine(row.title, status: row.status, badge: row.badge, detail: row.detail, system: true) {
                if row.control == .requestAndSystemSettings {
                    Button("Request…") { viewModel.requestAccessibility() }
                        .disabled(!row.canRequest)
                        .accessibilityLabel("Request Accessibility")
                        .accessibilityIdentifier("permissions.request.accessibility")
                }
                Button("Review…") { viewModel.openSystemSettings(for: row) }
                    .accessibilityLabel("Review " + row.title)
                    .accessibilityIdentifier("permissions.review." + row.id.rawValue)
            }
        case .folderHealth:
            permissionLine(row.title, status: Self.folderBadge(row.status), detail: row.detail) {
                Button("Manage…") { SettingsView.reveal("capture.folders") }
                    .buttonStyle(.link).fontWeight(.medium)
                    .accessibilityLabel("Manage in Capture")
                    .accessibilityIdentifier("permissions.folders")
            }
        case .ignoreCount(let count):
            SettingsRow(row.title, note: count == 1 ? "1 app" : "\(count) apps") {
                Button("Edit…") { SettingsView.reveal("capture.ignored") }
                    .buttonStyle(.link).fontWeight(.medium)
                    .accessibilityLabel("Edit ignored apps")
                    .accessibilityIdentifier("permissions.ignored")
            }
        case .readOnly:
            SettingsRow(row.title, note: row.detail) {
                if let badge = row.badge {
                    SettingsBadge(text: badge, color: .secondary)
                } else {
                    Image(systemName: row.systemImage).font(.system(size: 15)).accessibilityHidden(true)
                }
            }
        }
    }

    /// The switch already says on or off. Only an approval that macOS still needs adds a label.
    static func launchWarning(_ status: PermissionStatus?) -> String? {
        status == .attention ? "Needs attention" : nil
    }

    /// The line under the title counts the folders and says which list is off.
    static func folderBadge(_ status: PermissionStatus?) -> PermissionStatus? {
        status == .attention ? status : nil
    }

    private func visibleNote(for row: PermissionRow) -> String? {
        switch row.id {
        case .autoPaste, .captureImages, .captureVideos: return row.detail
        default: return nil
        }
    }

    private func permissionLine<Controls: View>(_ title: String, status: PermissionStatus?, badge: String? = nil, detail: String,
                                               system: Bool = false, @ViewBuilder controls: () -> Controls) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                if let status {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 5) {
                            Text(title)
                            StatusBadge(status: status, system: system, text: badge)
                        }.fixedSize()
                        VStack(alignment: .leading, spacing: 3) {
                            Text(title)
                            StatusBadge(status: status, system: system, text: badge)
                        }
                    }
                } else {
                    Text(title)
                }
                Text(detail).settingsNote()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) { controls() }
                .buttonStyle(ReviewButtonStyle(.settingsSmall)).fixedSize()
        }
        .settingsControl(title)
    }

    private func binding(for id: PermissionRowID) -> Binding<Bool>? {
        switch id {
        case .autoPaste:     return $settings.autoPasteEnabled
        case .captureImages: return $settings.captureClipboardImages
        case .captureVideos: return $settings.captureVideo
        case .touchIDReveal: return $settings.requireTouchIDForCredentials
        default:             return nil
        }
    }
}

private extension PermissionGroup {
    var permissionPart: String? {
        switch self {
        case .systemManaged: "macos"
        case .appManaged: "app"
        case .alwaysOn: "protection"
        case .notInUse: nil
        }
    }
}

private extension PermissionGroupSection {
    var displayRows: [PermissionRow] {
        let order: [PermissionRowID] = [.clipboard, .accessibility, .autoPaste, .captureImages, .captureVideos, .watchFolders,
                                        .ignoredApps, .launchAtLogin, .touchIDReveal]
        return rows.sorted { (order.firstIndex(of: $0.id) ?? order.count) < (order.firstIndex(of: $1.id) ?? order.count) }
    }
}

private struct StatusBadge: View {
    let status: PermissionStatus
    let system: Bool
    /// Replaces the usual word.
    var text: String?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        switch status {
        case .on: SettingsBadge(text: system ? "Allowed" : "On", color: .green)
        case .off: SettingsBadge(text: "Off", color: .secondary)
        case .attention: SettingsBadge(text: text ?? (system ? "Access needed" : "Needs attention"), color: NoticeTone.warning(scheme))
        case .ask: SettingsBadge(text: "Ask", color: .blue)
        case .blocked: SettingsBadge(text: "Blocked", color: NoticeTone.warning(scheme))
        case .unavailable: SettingsBadge(text: "Unavailable", color: .secondary)
        case .notNeeded: SettingsBadge(text: "Not needed", color: .secondary)
        case .info: SettingsBadge(text: "Information", color: .secondary)
        }
    }
}
#endif
