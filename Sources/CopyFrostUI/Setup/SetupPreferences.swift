// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyFrostCore

struct SetupPreferences: View {
    @Binding var value: SetupSnapshot
    let step: SetupStep
    var status = SetupStatus()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.paperNestPalette) private var palette
    @State private var appearanceFocus = SettingsPartFocus()

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            switch step {
            case .layout: layout
            case .capture: capture
            case .privacy: privacy
            default: EmptyView()
            }
        }
    }

    private var spacing: CGFloat {
        switch step {
        case .layout: 0
        case .capture: 8
        default: 11
        }
    }

    var symbolPicker: MenuSymbolPicker {
        MenuSymbolPicker(selection: $value.settings.menuIconPreset, scope: .setup,
                         animationsEnabled: value.settings.captureAnimationEnabled)
    }

    static func appearanceNote(_ choice: AppearanceChoice, dark: Bool) -> String {
        if choice == .system {
            return dark ? String(localized: "Follows macOS. Currently Dark.")
                : String(localized: "Follows macOS. Currently Light.")
        }
        return dark ? String(localized: "CopyFrost stays Dark when macOS changes.")
            : String(localized: "CopyFrost stays Light when macOS changes.")
    }

    @ViewBuilder private var layout: some View {
        SetupLayoutTiles(selected: value.layout) { value.layout = $0 }
        // Quick strip has more choices, and the step must not scroll.
        let strip = value.layout == .strip
        symbolPicker.padding(.top, strip ? 8 : 10).padding(.bottom, strip ? 5 : 7)
        VStack(spacing: 0) {
            if strip {
                HStack(spacing: 8) {
                    MenuField(String(localized: "Quick strip rows"), selection: $value.settings.quickStripRows,
                              choices: (1...4).map { ($0, $0 == 1 ? String(localized: "One row") : String(localized: "Up to \($0) rows")) })
                        .frame(width: 112)
                        .accessibilityIdentifier("setup.layout.rows")
                    Spacer()
                    Text("Show icons").accessibilityHidden(true)
                    Toggle("Show icons", isOn: $value.settings.quickStripShowsIcons)
                        .labelsHidden().toggleStyle(.switch).controlSize(.large).tint(tint)
                        .accessibilityIdentifier("setup.layout.icons")
                }
            }
            if strip {
                // One line leaves room for Appearance. A small window falls back to two.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 18) { pasteOnClick; automaticPeek }
                    VStack(spacing: 0) { pasteOnClick; automaticPeek }
                }
            } else {
                pasteOnClick
            }
            PaperNestFill(role: \.edge).frame(height: 1).padding(.top, strip ? 3 : 8).padding(.bottom, strip ? 5 : 10)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Appearance").font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                    SettingsSegments(values: TourDraft.appearances, selection: value.settings.appAppearance,
                                     label: Text("App appearance"), focus: appearanceFocus, compact: true, inset: 12.6,
                                     identifier: { "setup.layout.appearance." + $0.rawValue },
                                     choose: { value.settings.appAppearance = $0 }) { Text($0.setupChoice.name) }
                        .fixedSize()
                        .accessibilityHint(appearanceNote)
                }
                Text(appearanceNote).settingsNote()
            }
        }.font(.system(size: 12))
    }

    private var appearanceNote: String {
        let system = CopyFrostAppearance.shared.systemScheme ?? scheme
        return Self.appearanceNote(value.settings.appAppearance,
                                   dark: CopyFrostAppearance.resolve(value.settings.appAppearance, system: system) == .dark)
    }

    private var tint: Color { SettingsSwitch.tint(scheme, contrast) }

    static func clickOption(pastes: Bool) -> (title: String, symbol: String) {
        (pastes ? String(localized: "Paste on click") : String(localized: "Copy on click"), RowDeliveryLabels(autoPasteEnabled: pastes).symbol)
    }

    private var pasteOnClick: some View {
        let click = Self.clickOption(pastes: value.settings.pastes(allowed: status.canPaste))
        return option(click.title, click.symbol, $value.pasteOnClick, id: "pasteOnClick")
    }

    private var automaticPeek: some View {
        option(String(localized: "Automatic Peek"), "eye", $value.settings.stripAutomaticPeek, id: "automaticPeek")
    }

    private func option(_ title: String, _ symbol: String, _ isOn: Binding<Bool>, id: String) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 8) {
                GuideGlyph(symbol, side: 16).foregroundStyle(palette.dim)
                Text(title).fixedSize()
                Spacer()
            }
        }.toggleStyle(.switch).controlSize(.large).tint(tint).frame(minHeight: value.layout == .strip ? 24 : 28)
            .accessibilityLabel(title).accessibilityIdentifier("setup.layout." + id)
    }

    static let historySizes = [15, 25, 30, 50, 100, 256, 512]

    static func sizes(including current: Int) -> [Int] {
        Set(historySizes + [current]).sorted()
    }

    static func proxyNote(_ policy: ProxyPolicy) -> String {
        guard policy.largeFilesEnabled else { return String(localized: "Keep a full copy of eligible files, even large ones.") }
        return String(localized: "For files of \(policy.sizeLabel) or more, keep a link to the original.")
    }

    #if COPYFROST_AUTO_PASTE
    nonisolated static func deliveryNote(pastes: Bool, canPaste: Bool, asks: Bool) -> String {
        if !pastes { return String(localized: "CopyFrost copies the item. You press ⌘V to paste it.") }
        if canPaste { return String(localized: "CopyFrost presses ⌘V for you in the app you used last.") }
        return asks ? String(localized: "CopyFrost presses ⌘V for you. macOS asks for Accessibility when you finish setup.")
            : String(localized: "Until you allow Accessibility, CopyFrost copies the item for you to paste with ⌘V.")
    }
    #endif

    private func media(_ choice: WritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(get: { value.keepsMedia(choice) }, set: { value.keepMedia(choice, $0) })
    }

    @ViewBuilder private var capture: some View {
        let rows = SettingsRowMetrics(padding: 5.8)
        #if COPYFROST_AUTO_PASTE
        SettingsGroup(String(localized: "Using saved items"), compact: true, rows: rows) {
            SettingsSwitch(String(localized: "Paste into active app"),
                           note: Self.deliveryNote(pastes: value.settings.autoPasteEnabled, canPaste: status.canPaste,
                                                   asks: status.asksForPaste),
                           isOn: $value.settings.autoPasteEnabled)
                .accessibilityIdentifier("setup.capture.delivery")
        }
        #endif
        SettingsGroup(String(localized: "Clipboard"), compact: true, rows: rows) {
            SettingsSwitch(String(localized: "Include images"),
                           note: String(localized: "Save images you copy, including screenshots."),
                           isOn: media(\.captureClipboardImages))
                .accessibilityIdentifier("setup.capture.images")
            SettingsSwitch(String(localized: "Include videos"),
                           note: String(localized: "Save videos you copy, including screen recordings."),
                           isOn: media(\.captureVideo))
                .accessibilityIdentifier("setup.capture.videos")
            SettingsSwitch(String(localized: "Include audio"), note: value.keepsMedia(\.captureAudio) ?
                           String(localized: "Keep songs and voice notes you copy.") : String(localized: "Skip audio files you copy."),
                           isOn: media(\.captureAudio))
                .accessibilityIdentifier("setup.capture.audio")
        }
        SettingsGroup(String(localized: "Storage"), compact: true, rows: rows) {
            let limitNote = String(localized: "At the limit, the oldest unpinned copy is removed.")
            SettingsRow(String(localized: "Unpinned items to keep"), note: limitNote) {
                MenuField(String(localized: "History size"), selection: $value.settings.maxItems,
                          choices: Self.sizes(including: value.settings.maxItems).map { ($0, String($0)) })
                    .frame(width: value.settings.maxItems < 100 ? 60 : 72)
                    .accessibilityHint(limitNote)
                    .accessibilityIdentifier("setup.capture.limit")
            }
            SettingsSwitch(String(localized: "Link to large files (proxy)"), note: Self.proxyNote(value.settings.proxyPolicy),
                           isOn: $value.settings.proxyPolicy.largeFilesEnabled)
                .accessibilityIdentifier("setup.capture.proxy")
        }
    }

    static func secretTimes(including current: TTLOption) -> [TTLOption] {
        let choices: [TTLOption] = [.minutes(5), .minutes(10), .hours(1), .forever]
        guard !choices.contains(current) else { return choices }
        return (choices + [current]).sorted { ($0.ttl() ?? .infinity) < ($1.ttl() ?? .infinity) }
    }

    static func revealNote(_ settings: AppSettings) -> String {
        guard settings.requireTouchIDForCredentials else {
            return String(localized: "Enable authentication for protected items in Security first.")
        }
        return settings.credentialRevealPolicy == .everyTime
            ? String(localized: "Confirm your identity each time you reveal a secret.")
            : String(localized: "Confirm your identity once. Reveal other secrets until CopyFrost locks.")
    }

    static func recordingNote(_ settings: AppSettings) -> String {
        switch settings.recordingMode {
        case .exclude: String(localized: "Ask compatible recorders to omit CopyFrost. You can still use it on your Mac.")
        case .manualMask: settings.maskRecords ?
            String(localized: "Hide all items until you reveal one, even when no recording is detected. Turn masking off in the menu.") :
            String(localized: "Masking is off right now. Turn it on in the menu.")
        case .excludeAndMask: String(localized: "Request exclusion and hide items on your screen when CopyFrost detects a recording.")
        }
    }

    @ViewBuilder private var privacy: some View {
        let rows = SettingsRowMetrics(padding: 7)
        SettingsGroup(String(localized: "History access"), compact: true, rows: rows) {
            SettingsSwitch(String(localized: "Lock CopyFrost when macOS locks"),
                           note: value.settings.lockOnScreenLock ?
                           String(localized: "Unlock CopyFrost separately when you return, even if auto-lock is set to Never.") :
                           String(localized: "Turn on to require a separate unlock when you return to your Mac."),
                           isOn: $value.settings.lockOnScreenLock)
                .accessibilityIdentifier("setup.privacy.lock")
        }
        SettingsGroup(String(localized: "Secrets"), compact: true, rows: rows) {
            let time = value.settings.categoryTTLs[.credential] ?? .minutes(10)
            let note = time == .forever ? String(localized: "New secrets have no expiration timer.")
                : String(localized: "This timer applies to newly saved secrets.")
            SettingsRow(String(localized: "Remove secrets after"), note: note) {
                MenuField(String(localized: "Secret expiration"), selection: Binding(
                    get: { time }, set: { value.settings.categoryTTLs[.credential] = $0 }
                ), choices: Self.secretTimes(including: time).map { ($0, $0.selectionTitle) })
                    .fixedSize().accessibilityHint(note).accessibilityIdentifier("setup.secretTTL")
            }
            SettingsSwitch(String(localized: "Verify every reveal"), note: Self.revealNote(value.settings),
                           isOn: Binding(get: { value.settings.credentialRevealPolicy == .everyTime },
                                         set: { value.settings.credentialRevealPolicy = $0 ? .everyTime : .onceUntilLock }))
                .disabled(!value.settings.requireTouchIDForCredentials)
                .accessibilityIdentifier("setup.privacy.verify")
        }
        SettingsGroup(String(localized: "Screen recording"), compact: true, rows: .init(padding: 9)) {
            VStack(alignment: .leading, spacing: 10) {
                MenuField(String(localized: "Recording policy"), selection: $value.settings.recordingMode, choices: [
                    (.exclude, String(localized: "Exclude from recordings")),
                    (.manualMask, String(localized: "Mask all records")),
                    (.excludeAndMask, String(localized: "Exclude and mask on detection"))
                ]).accessibilityHint(Self.recordingNote(value.settings))
                    .accessibilityIdentifier("setup.privacy.recording")
                Text(Self.recordingNote(value.settings)).settingsNote()
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 3).padding(.bottom, 1)
        }
    }
}
#endif
