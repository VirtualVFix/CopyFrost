// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyNestCore

struct SetupPreferences: View {
    @Binding var value: SetupSnapshot
    let step: SetupStep
    var status = SetupStatus()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(alignment: .leading, spacing: step == .capture ? 8 : 12) {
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

    static func appearanceNote(_ choice: CopyNestAppearance, dark: Bool) -> String {
        let tone = dark ? "Dark" : "Light"
        return choice == .system ? "Follows macOS. Currently \(tone)." : "CopyFrost stays \(tone) when macOS changes."
    }

    @ViewBuilder private var layout: some View {
        SetupLayoutTiles(selected: value.layout) { value.layout = $0 }
        symbolPicker
        VStack(spacing: 8) {
            if value.layout == .strip {
                HStack {
                    Picker("Quick strip rows", selection: $value.settings.quickStripRows) {
                        Text("One row").tag(1)
                        ForEach(2...4, id: \.self) { Text("Up to \($0) rows").tag($0) }
                    }.labelsHidden().fixedSize().accessibilityLabel("Quick strip rows")
                        .accessibilityIdentifier("setup.layout.rows")
                    Spacer()
                    Text("Show icons").accessibilityHidden(true)
                    Toggle("Show icons", isOn: $value.settings.quickStripShowsIcons)
                        .labelsHidden().toggleStyle(.switch).controlSize(.small).tint(tint)
                        .accessibilityIdentifier("setup.layout.icons")
                }
            }
            if value.layout == .strip {
                // One line leaves room for Appearance. A small window falls back to two.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 18) { pasteOnClick; automaticPeek }
                    VStack(spacing: 8) { pasteOnClick; automaticPeek }
                }
            } else {
                pasteOnClick
            }
            Divider()
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Appearance").fontWeight(.semibold)
                    Spacer()
                    Picker("App appearance", selection: $value.settings.appAppearance) {
                        ForEach(TourDraft.appearances, id: \.self) { Text($0.setupChoice.name).tag($0) }
                    }.labelsHidden().pickerStyle(.segmented).fixedSize()
                        .accessibilityHint(appearanceNote).accessibilityIdentifier("setup.layout.appearance")
                }
                Text(appearanceNote).settingsNote()
            }
        }.font(.system(size: 12.5))
    }

    private var appearanceNote: String {
        let system = CopyFrostAppearance.shared.systemScheme ?? scheme
        return Self.appearanceNote(value.settings.appAppearance,
                                   dark: CopyFrostAppearance.resolve(value.settings.appAppearance, system: system) == .dark)
    }

    private var tint: Color { SettingsSwitch.tint(scheme, contrast) }

    private var pasteOnClick: some View {
        option("Paste on click", "return", $value.pasteOnClick, id: "pasteOnClick")
    }

    private var automaticPeek: some View {
        option("Automatic Peek", "eye", $value.settings.stripAutomaticPeek, id: "automaticPeek")
    }

    private func option(_ title: String, _ symbol: String, _ isOn: Binding<Bool>, id: String) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 7) {
                Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 16)
                Text(title).fixedSize()
                Spacer()
            }
        }.toggleStyle(.switch).controlSize(.small).tint(tint)
            .accessibilityLabel(title).accessibilityIdentifier("setup.layout." + id)
    }

    static let historySizes = [15, 25, 30, 50, 100, 256, 512]

    static func sizes(including current: Int) -> [Int] {
        Set(historySizes + [current]).sorted()
    }

    static func proxyNote(_ policy: ProxyPolicy) -> String {
        guard policy.largeFilesEnabled else { return "Keep a full copy of eligible files, even large ones." }
        return "For files of \(policy.sizeLabel) or more, keep a link to the original."
    }

    nonisolated static func deliveryNote(pastes: Bool, canPaste: Bool) -> String {
        if !pastes { return "Copy only. Switch to the destination app and press ⌘V." }
        return canPaste ? "Return to the previous app and paste automatically. Requires Accessibility access."
            : "Until you allow Accessibility, CopyFrost copies the item for you to paste with ⌘V."
    }

    private func media(_ choice: WritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(get: { value.keepsMedia(choice) }, set: { value.keepMedia(choice, $0) })
    }

    @ViewBuilder private var capture: some View {
        SettingsGroup("Clipboard", compact: true) {
            SettingsSwitch("Include images", note: "Save images you copy, including screenshots.",
                           isOn: media(\.captureClipboardImages))
                .accessibilityIdentifier("setup.capture.images")
            SettingsSwitch("Include videos", note: "Save videos you copy, including screen recordings.",
                           isOn: media(\.captureVideo))
                .accessibilityIdentifier("setup.capture.videos")
            SettingsSwitch("Include audio", note: value.keepsMedia(\.captureAudio) ?
                           "Keep songs and voice notes you copy." : "Skip audio files you copy.",
                           isOn: media(\.captureAudio))
                .accessibilityIdentifier("setup.capture.audio")
        }
        SettingsGroup("Storage", compact: true) {
            let limitNote = "At the limit, the oldest unpinned copy is removed."
            SettingsRow("Unpinned items to keep", note: limitNote) {
                Picker("History size", selection: $value.settings.maxItems) {
                    ForEach(Self.sizes(including: value.settings.maxItems), id: \.self) {
                        Text(String($0)).tag($0)
                    }
                }.labelsHidden().frame(width: 90)
                    .accessibilityHint(limitNote)
                    .accessibilityIdentifier("setup.capture.limit")
            }
            SettingsSwitch("Link to large files (proxy)", note: Self.proxyNote(value.settings.proxyPolicy),
                           isOn: $value.settings.proxyPolicy.largeFilesEnabled)
                .accessibilityIdentifier("setup.capture.proxy")
        }
        SettingsGroup("Using saved items", compact: true) {
            let note = Self.deliveryNote(pastes: value.settings.autoPasteEnabled, canPaste: status.canPaste)
            SettingsRow("Use a saved item", note: note) {
                Picker("How to use a saved item", selection: $value.settings.autoPasteEnabled) {
                    Text("Paste into last app").tag(true)
                    Text("Copy to clipboard").tag(false)
                }.labelsHidden().frame(width: 160)
                    .accessibilityHint(note)
                    .accessibilityIdentifier("setup.capture.delivery")
            }
        }
    }

    static func secretTimes(including current: TTLOption) -> [TTLOption] {
        let choices: [TTLOption] = [.minutes(5), .minutes(10), .hours(1), .forever]
        guard !choices.contains(current) else { return choices }
        return (choices + [current]).sorted { ($0.ttl() ?? .infinity) < ($1.ttl() ?? .infinity) }
    }

    static func revealNote(_ settings: AppSettings) -> String {
        guard settings.requireTouchIDForCredentials else {
            return "Enable authentication for protected items in Security first."
        }
        return settings.credentialRevealPolicy == .everyTime ? "Confirm your identity each time you reveal a secret."
            : "Confirm your identity once. Reveal other secrets until CopyFrost locks."
    }

    static func recordingNote(_ settings: AppSettings) -> String {
        switch settings.recordingMode {
        case .exclude: "Ask compatible recorders to omit CopyFrost. You can still use it on your Mac."
        case .manualMask: settings.maskRecords ?
            "Hide all items until you reveal one, even when no recording is detected. Turn masking off in the menu." :
            "Masking is off right now. Turn it on in the menu."
        case .excludeAndMask: "Request exclusion and hide items on your screen when CopyFrost detects a recording."
        }
    }

    @ViewBuilder private var privacy: some View {
        SettingsGroup("History access", compact: true) {
            SettingsSwitch("Lock CopyFrost when macOS locks",
                           note: value.settings.lockOnScreenLock ?
                           "Unlock CopyFrost separately when you return, even if auto-lock is set to Never." :
                           "Turn on to require a separate unlock when you return to your Mac.",
                           isOn: $value.settings.lockOnScreenLock)
                .accessibilityIdentifier("setup.privacy.lock")
        }
        SettingsGroup("Secrets", compact: true) {
            let time = value.settings.categoryTTLs[.credential] ?? .minutes(10)
            let note = time == .forever ? "New secrets have no expiration timer."
                : "This timer applies to newly saved secrets."
            SettingsRow("Remove secrets after", note: note) {
                Picker("Secret expiration", selection: Binding(
                    get: { time }, set: { value.settings.categoryTTLs[.credential] = $0 }
                )) {
                    ForEach(Self.secretTimes(including: time), id: \.self) { Text($0.selectionTitle).tag($0) }
                }.labelsHidden().fixedSize().accessibilityHint(note).accessibilityIdentifier("setup.secretTTL")
            }
            SettingsSwitch("Verify every reveal", note: Self.revealNote(value.settings),
                           isOn: Binding(get: { value.settings.credentialRevealPolicy == .everyTime },
                                         set: { value.settings.credentialRevealPolicy = $0 ? .everyTime : .onceUntilLock }))
                .disabled(!value.settings.requireTouchIDForCredentials)
                .accessibilityIdentifier("setup.privacy.verify")
        }
        SettingsGroup("Screen recording", compact: true) {
            VStack(alignment: .leading, spacing: 6) {
                Picker("Recording policy", selection: $value.settings.recordingMode) {
                    Text("Exclude from recordings").tag(RecordingMode.exclude)
                    Text("Mask all records").tag(RecordingMode.manualMask)
                    Text("Exclude and mask on detection").tag(RecordingMode.excludeAndMask)
                }.labelsHidden().accessibilityHint(Self.recordingNote(value.settings))
                    .accessibilityIdentifier("setup.privacy.recording")
                Text(Self.recordingNote(value.settings)).settingsNote()
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4)
        }
    }
}
#endif
