// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import AppKit
import CopyFrostCore

// Internal (not file-private) so the pure `appDisplayName(forBundleID:lookup:)` fallback can be
// unit-tested via @testable import; the SwiftUI body itself stays review-/live-verified.
struct CaptureTab: View {
    @Binding var settings: AppSettings
    var onLimitChange: ((Int) -> Void)?
    var onCleanup: (() -> Void)? = nil
    var historyFull = false
    var limitReceipt: String? = nil
    var historyCounts: ClipStore.CapacityCounts? = nil
    var blocked = false

    var proxySection: ProxyCaptureSection {
        ProxyCaptureSection(settings: $settings)
    }

    var limitSection: HistoryLimitSection {
        HistoryLimitSection(saved: settings.maxItems, receipt: limitReceipt, counts: historyCounts,
                            blocked: blocked, opensLocked: settings.requireTouchIDOnOpen) { value in
            if let onLimitChange { onLimitChange(value) } else { settings.maxItems = value }
        }
    }

    @Environment(\.settingsPart) private var part

    var body: some View {
        SettingsPage {
            if part == nil || part == "limits" { limits }
            if part == nil || part == "media" { media }
            if part == nil || part == "proxies" { proxySection }
            if part == nil || part == "excluded" { excluded }
        }
    }

    @ViewBuilder private var limits: some View {
        if let onCleanup {
            SettingsGroup(String(localized: "History storage"), compact: true) {
                SettingsRow(historyFull ? String(localized: "Not enough storage") : String(localized: "Clean Up History"),
                            note: historyFull ? String(localized: "Free up space to resume saving clipboard history.")
                                : String(localized: "Review records by age, type, app, text or file name.")) {
                    Button("Clean Up History…", action: onCleanup)
                        .buttonStyle(ReviewButtonStyle(.settingsSmall))
                        .disabled(blocked)
                        .accessibilityIdentifier("capture.cleanup")
                }
            }
        }
        limitSection
        SettingsGroup(String(localized: "Capture limits"),
                      note: String(localized: "CopyFrost can keep a supported format that fits when a sibling is oversized."), compact: true) {
            SizeLimitField(String(localized: "Maximum image size"), bytes: $settings.maxImageBytes,
                           maximumBytes: AppSettings.maximumImageBytes, identifier: "capture.size.image")
            SizeLimitField(String(localized: "Maximum text size"), bytes: $settings.maxInlineTextBytes,
                           maximumBytes: AppSettings.maximumTextBytes, identifier: "capture.size.text")
            SettingsSwitch(String(localized: "Capture file references"), isOn: $settings.captureFiles)
        }
    }

    @ViewBuilder private var media: some View {
        SettingsGroup(String(localized: "Menu bar"), compact: true) {
            CaptureMediaSwitch(settings: $settings)
                // Keep the group's insets but wrap the master caption like the other form controls.
                .transformEnvironment(\.settingsFormSpacing) { spacing in
                    if spacing == .captioned { spacing = .controls }
                }
        }
        SettingsGroup(String(localized: "Images"), compact: true) {
            SettingsSwitch(String(localized: "Save copied images"), note: String(localized: "Includes screenshots copied to the clipboard."),
                           isOn: $settings.captureClipboardImages)
                .accessibilityIdentifier("capture.visualMedia")
            SettingsSwitch(String(localized: "Watch folders for images"),
                           note: String(localized: "Save new or changed images from the folders you choose. Existing files are skipped."),
                           isOn: $settings.screenshotAutoCaptureEnabled)
                .accessibilityIdentifier("capture.watch")
            if settings.screenshotAutoCaptureEnabled {
                WatchedFoldersList(settings: $settings, media: .images)
            }
            SettingsSwitch(String(localized: "Search text in new images"),
                           note: String(localized: "Recognize text on this Mac with OCR. Text that looks like a credential is discarded."),
                           isOn: $settings.ocrImageText)
        }
        SettingsGroup(String(localized: "Videos"), compact: true) {
            SettingsSwitch(String(localized: "Save copied videos"), note: String(localized: "Includes screen recordings copied to the clipboard."),
                           isOn: $settings.captureVideo)
                .accessibilityIdentifier("capture.videos")
            SettingsSwitch(String(localized: "Watch folders for videos"),
                           note: String(localized: "Save new or changed videos from the folders you choose. Existing files are skipped."),
                           isOn: $settings.watchFolderVideos)
                .accessibilityIdentifier("capture.watch.videos")
            if settings.watchFolderVideos {
                WatchedFoldersList(settings: $settings, media: .videos)
            }
        }
        SettingsGroup(String(localized: "Audio"), compact: true) {
            SettingsSwitch(String(localized: "Save copied audio"), note: String(localized: "Preview music on this Mac without autoplay."),
                           isOn: $settings.captureAudio)
                .accessibilityIdentifier("capture.audio")
        }
    }

    private var excluded: some View {
        SettingsGroup(String(localized: "Never capture from these apps"),
                      note: String(localized: "A background app may not identify itself. Exclude sensitive apps and pause when needed.")) {
            let apps = IgnoredApp.rows(settings.deniedBundleIDs)
            ForEach(apps) { app in
                let identifiers = app.identifiers.joined(separator: ", ")
                HStack {
                    Image(systemName: "nosign").font(.system(size: 13)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.name).fixedSize(horizontal: false, vertical: true)
                        if let note = app.note { Text(note).settingsNote() }
                    }
                    .help(identifiers)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(identifiers)
                    Spacer()
                    Button { settings.deniedBundleIDs.subtract(app.identifiers) } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(ReviewIconStyle())
                    .accessibilityLabel(String(localized: "Stop ignoring \(app.name)"))
                }
            }
            SettingsRow("\(String(localized: "Ignored apps")) · \(apps.count)") {
                Button("+ Add app…", action: addDeniedApp)
                    .buttonStyle(ReviewButtonStyle(.settingsSmall))
                    .accessibilityLabel("Add app…")
                    .accessibilityIdentifier("capture.add-app")
            }
        }
    }

    /// Pick an app to add to the deny list. Reads the chosen bundle's identifier (the key the capture
    /// path matches on); a bundle with no identifier is ignored. The menu's per-row "Never capture
    /// from X" is the other entry point; this is the Settings-side manual add the design calls for.
    private func addDeniedApp() {
        guard let app = SourceApp.choose(
            prompt: String(localized: "Add"),
            message: String(localized: "Choose an app CopyFrost should never capture from.")) else { return }
        settings.deniedBundleIDs.formUnion(IgnoredApp.identifiers(for: app.bundleID))
    }

    /// A friendly name for a denied bundle id when the app is installed, else the bundle id itself
    /// (e.g. a default-list app the user hasn't installed). Metadata only; touches no clipboard data.
    /// `lookup` is injectable so the fallback branch is unit-testable without NSWorkspace; the call
    /// sites pass nothing and get the real resolver.
    static func appDisplayName(
        forBundleID bundleID: String,
        lookup: (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
    ) -> String {
        guard let url = lookup(bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path)
    }
}
#endif
