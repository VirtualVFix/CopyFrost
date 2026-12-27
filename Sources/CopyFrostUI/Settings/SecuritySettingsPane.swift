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
        SettingsGroup(String(localized: "Lock and authentication"),
                      note: String(localized: "Changing to a less protective setting requires fresh macOS authentication.")) {
            SettingsSwitch(String(localized: "Require authentication to open history"), isOn: $settings.requireTouchIDOnOpen)
            SettingsSwitch(String(localized: "Require authentication for protected items"), isOn: $settings.requireTouchIDForCredentials)
                .accessibilityIdentifier("security.authenticate")
            SettingsRow(String(localized: "Auto-lock after"), note: SettingsSection.automaticLockNote) {
                MenuField(String(localized: "Auto-lock after"), selection: $settings.idleLockSeconds,
                          choices: [(60, TTLOption.minutes(1).selectionTitle), (300, TTLOption.minutes(5).selectionTitle),
                                    (900, TTLOption.minutes(15).selectionTitle), (0, TTLOption.forever.selectionTitle)])
            }
            SettingsSwitch(String(localized: "Lock CopyFrost when the screen locks"),
                           note: String(localized: "Works even when Auto-lock after is set to Never."),
                           isOn: $settings.lockOnScreenLock)
        }
        SettingsGroup(String(localized: "Reveal secrets"), note: revealNote) {
            SettingsRadioGroup(title: String(localized: "Reveal secrets"), selection: $settings.credentialRevealPolicy,
                               choices: SettingsChoices.reveal)
        }
        .disabled(!settings.requireTouchIDForCredentials)
    }

    private var revealNote: String {
        guard settings.requireTouchIDForCredentials else {
            return String(localized: "Turn on authentication for protected items to use these options.")
        }
        return AppSettings.offersAutoPaste
            ? String(localized: "Only the item you choose is shown. Paste and delete checks stay separate.")
            : String(localized: "Only the item you choose is shown. Copy and delete checks stay separate.")
    }

    private var expiration: some View {
        SettingsGroup(String(localized: "Expiration by type"), note: expirationNote, compact: true) {
            ForEach(CaptureAnimationCategoryList.displayTypes, id: \.self) { type in
                CategoryTTLRow(label: CaptureAnimationCategoryList.settingsLabel(for: type),
                               binding: ttlBinding(for: type), identifier: "security.expiration." + type.rawValue)
            }
        }
    }

    @ViewBuilder private var history: some View {
        SettingsGroup(String(localized: "Protected items"),
                      note: String(localized: "Partial masks store encrypted fragments and may show characters before reveal. Hide all starts removing those fragments. Recording masking hides the entire value.")) {
            SettingsRow(String(localized: "Mask style")) {
                MenuField(String(localized: "Secret mask style"), selection: $settings.secretMaskStyle,
                          choices: SecretMaskStyle.allCases.map { ($0, $0.displayLabel) })
                    .accessibilityIdentifier("security.maskStyle")
            }
            SettingsRow(String(localized: "Example")) { SecretMaskSampleText(style: settings.secretMaskStyle) }
        }
        SettingsGroup(String(localized: "File export")) {
            SettingsRow(String(localized: "Protected exports"), note: String(localized: "Authenticate, then confirm each unprotected copy.")) {
                SettingsBadge(text: String(localized: "Always confirm"), color: .secondary)
            }
        }
    }

    private var expirationNote: String {
        AppSettings.offersAutoPaste && settings.promoteAfterPaste
            ? String(localized: "Pinned items don’t expire. Never disables expiration for the selected type. New secrets default to 10 minutes. Changes apply to new items. Pasting renews a saved lifetime when it’s known.")
            : String(localized: "Pinned items don’t expire. Never disables expiration for the selected type. New secrets default to 10 minutes. Changes apply to new items.")
    }

    private var recording: some View {
        SettingsGroup(String(localized: "Screen recording"),
                      note: String(localized: "A recorder may still capture CopyFrost. Check its preview. A camera sees everything you reveal. Other apps control their own windows.")) {
            SettingsRadioGroup(title: String(localized: "Screen recording"), selection: $settings.recordingMode,
                               choices: SettingsChoices.recording)
            if settings.recordingMode == .manualMask {
                SettingsSwitch(String(localized: "Mask records"), note: String(localized: "Use the eye to reveal one item at a time."),
                               isOn: $settings.maskRecords)
                    .accessibilityIdentifier("security.mask")
            }
            SettingsRow(String(localized: "Recording detection"),
                        note: String(localized: "A warning appears in the menu and history when a recording is detected. Detection never locks the app or pauses capture.")) {
                if recordingAccess == true {
                    SettingsBadge(text: String(localized: "Available"), color: .green)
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
        case .hideAll: return String(localized: "Hide all")
        case .showTail: return String(localized: "Show tail")
        case .showHead: return String(localized: "Show head")
        case .showEnds: return String(localized: "Show both ends")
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
