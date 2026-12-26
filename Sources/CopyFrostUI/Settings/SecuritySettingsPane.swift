// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyFrostCore

struct SecurityTab: View {
    @Binding var settings: AppSettings
    let recordingAccess: Bool?
    @Environment(\.settingsPart) private var part

    var body: some View {
        SettingsPage {
            if part == nil || part == "recording" { recording }
            if part == nil || part == "lock" { lock }
            if part == nil || part == "expiration" { expiration }
            if part == nil || part == "history" { history }
        }
    }

    @ViewBuilder private var lock: some View {
        SettingsGroup("Lock and authentication", note: "Changing to a less protective setting requires fresh macOS authentication.") {
            SettingsSwitch("Require authentication to open history", isOn: $settings.requireTouchIDOnOpen)
            SettingsSwitch("Require authentication for protected items", isOn: $settings.requireTouchIDForCredentials)
                .accessibilityIdentifier("security.authenticate")
            SettingsRow("Auto-lock after", note: SettingsSection.automaticLockNote) {
                MenuField("Auto-lock after", selection: $settings.idleLockSeconds,
                          choices: [(60, "1 minute"), (300, "5 minutes"), (900, "15 minutes"), (0, "Never")])
            }
            SettingsSwitch("Lock CopyFrost when the screen locks", note: "Works even when Auto-lock after is set to Never.",
                           isOn: $settings.lockOnScreenLock)
        }
        SettingsGroup("Reveal secrets", note: settings.requireTouchIDForCredentials
                      ? "Only the item you choose is shown. \(AppSettings.offersAutoPaste ? "Paste" : "Copy") and delete checks stay separate."
                      : "Turn on authentication for protected items to use these options.") {
            SettingsRadioGroup(title: "Reveal secrets", selection: $settings.credentialRevealPolicy,
                               choices: SettingsChoices.reveal)
        }
        .disabled(!settings.requireTouchIDForCredentials)
    }

    private var expiration: some View {
        SettingsGroup("Expiration by type", note: expirationNote, compact: true) {
            ForEach(CaptureAnimationCategoryList.displayTypes, id: \.self) { type in
                CategoryTTLRow(label: CaptureAnimationCategoryList.settingsLabel(for: type),
                               binding: ttlBinding(for: type), identifier: "security.expiration." + type.rawValue)
            }
        }
    }

    @ViewBuilder private var history: some View {
        SettingsGroup("Protected items", note: "Partial masks store encrypted fragments and may show characters before reveal. Hide all starts removing those fragments. Recording masking hides the entire value.") {
            SettingsRow("Mask style") {
                MenuField("Secret mask style", selection: $settings.secretMaskStyle,
                          choices: SecretMaskStyle.allCases.map { ($0, $0.displayLabel) })
                    .accessibilityIdentifier("security.maskStyle")
            }
            SettingsRow("Example") { SecretMaskSampleText(style: settings.secretMaskStyle) }
        }
        SettingsGroup("File export") {
            SettingsRow("Protected exports", note: "Authenticate, then confirm each unprotected copy.") {
                SettingsBadge(text: "Always confirm", color: .secondary)
            }
        }
    }

    private var expirationNote: String {
        "Pinned items don’t expire. Never disables expiration for the selected type. New secrets default to 10 minutes. " +
            "Changes apply to new items." +
            (AppSettings.offersAutoPaste && settings.promoteAfterPaste ? " Pasting renews a saved lifetime when it’s known." : "")
    }

    private var recording: some View {
        SettingsGroup("Screen recording", note: "A recorder may still capture CopyFrost. Check its preview. A camera sees everything you reveal. Other apps control their own windows.") {
            SettingsRadioGroup(title: "Screen recording", selection: $settings.recordingMode,
                               choices: SettingsChoices.recording)
            if settings.recordingMode == .manualMask {
                SettingsSwitch("Mask records", note: "Use the eye to reveal one item at a time.", isOn: $settings.maskRecords)
                    .accessibilityIdentifier("security.mask")
            }
            SettingsRow("Recording detection", note: "A warning appears in the menu and history when a recording is detected. Detection never locks the app or pauses capture.") {
                if recordingAccess == true {
                    SettingsBadge(text: "Available", color: .green)
                } else {
                    Button("Review access") { SettingsView.reveal("permissions.recording") }
                        .buttonStyle(.link)
                        .accessibilityIdentifier("security.review-access")
                }
            }
        }
    }

    private func ttlBinding(for type: PrimaryType) -> Binding<TTLOption> {
        Binding(
            get: { settings.categoryTTLs[type] ?? .forever },
            set: { settings.categoryTTLs[type] = $0 }
        )
    }
}

private extension SecretMaskStyle {
    var displayLabel: String {
        switch self {
        case .hideAll: return "Hide all"
        case .showTail: return "Show tail"
        case .showHead: return "Show head"
        case .showEnds: return "Show both ends"
        }
    }
}

/// Run the production mask renderer on a fixed sample without reading any clips.
struct SecretMaskSampleText: View {
    let style: SecretMaskStyle
    static let sampleLiteral = "1234567890123456"

    var body: some View {
        let stored = SecretMaskPolicy.storedFragments(text: Self.sampleLiteral, style: style)
        let fragments = SecretMaskPolicy.renderFragments(
            style: style, head: stored?.head, tail: stored?.tail, charCount: Self.sampleLiteral.count
        )
        let spec = secretMaskSpec(charCount: nil, fragments: fragments)
        MaskedBlocks(count: spec.bulletCount, head: spec.head, tail: spec.tail, fontSize: 12, dim: true)
            .monospaced().tracking(1)
    }
}
#endif
