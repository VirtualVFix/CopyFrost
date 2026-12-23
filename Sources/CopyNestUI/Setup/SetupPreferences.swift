// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyNestCore

struct SetupPreferences: View {
    @Binding var value: SetupSnapshot
    let step: SetupStep

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            switch step {
            case .layout: layout
            case .capture: capture
            case .privacy: privacy
            default: EmptyView()
            }
        }
    }

    var symbolPicker: MenuSymbolPicker {
        MenuSymbolPicker(selection: $value.settings.menuIconPreset, scope: .setup,
                         animationsEnabled: value.settings.captureAnimationEnabled)
    }

    @ViewBuilder private var layout: some View {
        SetupCards(choices: SetupLayout.allCases.map(\.choice), selected: [value.layout.rawValue]) { id in
            if let layout = SetupLayout(rawValue: id) { value.layout = layout }
        }
        Text(value.layout.choice.description).foregroundStyle(.secondary)
        symbolPicker
        SettingsGroup("History", compact: true) {
            SettingsSwitch("Paste on click", note: value.settings.autoPasteEnabled ?
                           "Click to paste. Use the arrows to select without pasting." :
                           "Click to copy for manual paste with ⌘V.", isOn: $value.pasteOnClick)
                .accessibilityIdentifier("setup.layout.pasteOnClick")
            if value.layout == .strip {
                SettingsRow("Row limit", note: "Empty rows take no space.") {
                    Picker("Row limit", selection: $value.settings.quickStripRows) {
                        ForEach(1...4, id: \.self) { Text(String($0)).tag($0) }
                    }.labelsHidden().frame(width: 80)
                }
                SettingsSwitch("Show item icons", isOn: $value.settings.quickStripShowsIcons)
            }
        }
        if value.layout == .list && value.pasteOnClick {
            Text("Click uses the item immediately. Press \(value.settings.shortcuts[.peek].label) to preview it.")
                .font(.caption).foregroundStyle(.secondary)
        }
        Picker("App appearance", selection: $value.settings.appAppearance) {
            ForEach(TourDraft.appearances, id: \.self) { Text($0.setupChoice.name).tag($0) }
        }.pickerStyle(.segmented)
    }

    @ViewBuilder private var capture: some View {
        SettingsGroup("Clipboard", compact: true) {
            SettingsSwitch("Save new copies to History",
                           note: value.captureEnabled ?
                           "Eligible new copies can be saved on this Mac after you finish and allow access." :
                           "Normal copy and paste still work. New copies won’t be saved.",
                           isOn: $value.captureEnabled)
                .accessibilityIdentifier("setup.capture.consent")
            SettingsSwitch("Capture media", note: "Keep your source choices when you turn this off.",
                           isOn: $value.settings.captureMediaEnabled)
            SettingsSwitch("Include images and videos", isOn: $value.settings.captureClipboardMedia)
            SettingsSwitch("Include audio", isOn: $value.settings.captureAudio)
        }
        SettingsGroup("Storage", compact: true) {
            SettingsRow("Unpinned items to keep", note: "Pins are kept separately.") {
                Picker("History size", selection: $value.settings.maxItems) {
                    ForEach(Set([15, 30, 50, 100, 256, value.settings.maxItems]).sorted(), id: \.self) {
                        Text(String($0)).tag($0)
                    }
                }.labelsHidden().frame(width: 90)
            }
            SettingsSwitch("Link to large files (proxy)", note: "Keep the original file available for reuse.",
                           isOn: $value.settings.proxyPolicy.largeFilesEnabled)
            if value.settings.proxyPolicy.largeFilesEnabled {
                SettingsRow("Link files at or above") {
                    Picker("Proxy threshold", selection: $value.settings.proxyPolicy.thresholdBytes) {
                        ForEach(Set([5_000_000, 10_000_000, 50_000_000, 100_000_000,
                                     value.settings.proxyPolicy.thresholdBytes]).sorted(), id: \.self) {
                            Text(ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .decimal)).tag($0)
                        }
                    }.labelsHidden().frame(width: 110)
                }
            }
        }
        SettingsGroup("Delivery", note: value.settings.autoPasteEnabled ?
                      "Automatic paste requires Accessibility access. Without it, use ⌘V." :
                      "Press ⌘V in the app where you want the item.", compact: true) {
            Picker("When I use an item", selection: $value.settings.autoPasteEnabled) {
                Text("Paste into last app").tag(true)
                Text("Copy to clipboard").tag(false)
            }
        }
    }

    @ViewBuilder private var privacy: some View {
        SettingsGroup("History access", compact: true) {
            SettingsSwitch("Lock CopyFrost when macOS locks",
                           note: "Require a separate unlock even when the inactivity timer is set to Never.",
                           isOn: $value.settings.lockOnScreenLock)
            SettingsRow("Auto-lock after inactivity") {
                Picker("Auto-lock after inactivity", selection: $value.settings.idleLockSeconds) {
                    ForEach(Set([0, 60, 300, 900, 3600, value.settings.idleLockSeconds]).sorted(), id: \.self) { time in
                        Text(time == 0 ? "Never" : time.isMultiple(of: 60) ?
                             TTLOption.minutes(time / 60).selectionTitle : TTLOption.seconds(time).selectionTitle)
                            .tag(time)
                    }
                }.labelsHidden().frame(width: 130)
            }
        }
        SettingsGroup("Secrets", note: "Expiration applies to newly saved secrets.", compact: true) {
            CategoryTTLRow(label: "Remove secrets after", binding: Binding(
                get: { value.settings.categoryTTLs[.credential] ?? .minutes(10) },
                set: { value.settings.categoryTTLs[.credential] = $0 }
            ), identifier: "setup.secretTTL")
            SettingsSwitch("Verify every reveal", note: value.settings.requireTouchIDForCredentials ?
                           "Otherwise verify once after unlocking." :
                           "Enable authentication for protected items in Security first.",
                           isOn: Binding(get: { value.settings.credentialRevealPolicy == .everyTime },
                                         set: { value.settings.credentialRevealPolicy = $0 ? .everyTime : .onceUntilLock }))
                .disabled(!value.settings.requireTouchIDForCredentials)
        }
        SettingsGroup("Screen recording", note: "Exclusion and detection depend on the recorder. Check before sharing.",
                      compact: true) {
            Picker("Recording policy", selection: $value.settings.recordingMode) {
                Text("Exclude from recordings").tag(RecordingMode.exclude)
                Text("Manual masking").tag(RecordingMode.manualMask)
                Text("Exclude and mask on detection").tag(RecordingMode.excludeAndMask)
            }.labelsHidden()
            if value.settings.recordingMode == .manualMask {
                SettingsSwitch("Mask all records", note: "Hide items even without recording detection.",
                               isOn: $value.settings.maskRecords)
            }
        }
    }
}
#endif
