// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyFrostCore

struct HistoryLimitSection: View {
    let saved: Int
    var receipt: String? = nil
    var counts: ClipStore.CapacityCounts? = nil
    /// Locked or masked: a lower limit cannot be reviewed, so it cannot be applied either.
    var blocked = false
    /// Opening History needs authentication, so this section must not describe its records either.
    var opensLocked = false
    let apply: (Int) -> Void
    @State private var draft = ""
    @FocusState private var draftFocused: Bool

    private var hidesRecords: Bool { blocked || opensLocked }
    var shownCounts: ClipStore.CapacityCounts? { hidesRecords ? nil : counts }
    var shownReceipt: String? { hidesRecords ? nil : receipt }

    static func savedLine(_ saved: Int, counts: ClipStore.CapacityCounts?) -> String {
        let limit = String(localized: "Saved limit · \(saved.formatted())")
        guard let counts else { return limit }
        let unpinned = String(localized: "\(counts.unpinned) unpinned")
        let pinned = String(localized: "\(counts.pinned) pinned")
        return "\(limit) · \(unpinned) · \(pinned)"
    }

    static func limitNote(draft: Int, saved: Int, counts: ClipStore.CapacityCounts?) -> String {
        let excess = max(0, (counts?.unpinned ?? 0) - draft)
        if excess == 1 { return String(localized: "1 oldest unpinned record would be removed.") }
        guard excess == 0 else {
            return String(localized: "\(excess) oldest unpinned records would be removed.")
        }
        return String(localized: "Current limit · \(saved.formatted())")
    }

    var body: some View {
        let bounds = AppSettings.historySliderRange
        let valid = Int(draft).map(AppSettings.maxItemsRange.contains) == true
        let needsHistory = blocked && valid && (Int(draft) ?? saved) < saved
        SettingsGroup(String(localized: "History size")) {
            VStack(alignment: .leading, spacing: 7) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: Self.savedLine(saved, counts: shownCounts)).settingsNote()
                        .accessibilityIdentifier("capture.limit-saved")
                    SettingsRow(String(localized: "Unpinned records")) {
                        TextField("Items", text: $draft)
                            .settingsNumberBox(width: 75, focus: $draftFocused)
                            .onSubmit { commit() }
                            .accessibilityLabel("Unpinned history size")
                            .accessibilityIdentifier("capture.limit")
                    }
                }
                HStack(spacing: 10) {
                    Text(String(bounds.lowerBound))
                    Slider(value: Binding(get: {
                        Double(min(bounds.upperBound, max(bounds.lowerBound, Int(draft) ?? saved)))
                    }, set: { draft = String(Int($0.rounded())) }),
                           in: Double(bounds.lowerBound)...Double(bounds.upperBound))
                        .labelsHidden().controlSize(.small)
                        .accessibilityLabel("History size slider")
                        .accessibilityIdentifier("capture.limit-slider")
                    Text(String(bounds.upperBound))
                }
                .font(.system(size: 11)).foregroundStyle(.secondary)
                Text("Use the number field for the full range of 5–5,000. The default is 25. Pins don’t count. When a new copy exceeds the limit, the least recently seen unpinned records are removed automatically.").settingsNote()
                HStack {
                    if needsHistory {
                        Text("Unlock History and turn off masking to review the affected items.").settingsNote()
                            .accessibilityIdentifier("capture.limit-blocked")
                    } else if let shownReceipt, Int(draft) == saved {
                        Text(shownReceipt).settingsNote()
                            .accessibilityIdentifier("capture.limit-receipt")
                    } else if valid {
                        Text(verbatim: Self.limitNote(draft: Int(draft) ?? saved, saved: saved, counts: shownCounts))
                            .settingsNote()
                            .accessibilityIdentifier("capture.limit-note")
                    } else {
                        Text("Enter a whole number from 5 to 5,000.").foregroundStyle(.red)
                    }
                    Spacer()
                    Button("Apply limit") { commit() }
                        .buttonStyle(ReviewButtonStyle(.settingsSmall, primary: true))
                        .disabled(!valid || Int(draft) == saved || needsHistory)
                        .accessibilityIdentifier("capture.apply-limit")
                }
            }
            .monospacedDigit()
        }
        .onAppear { draft = String(saved) }
        .onChange(of: saved) { _, value in draft = String(value) }
        .onChange(of: receipt) { _, receipt in
            if let receipt, shownReceipt != nil { AccessibilityNotification.Announcement(receipt).post() }
        }
    }

    private func commit() {
        guard let value = Int(draft), AppSettings.maxItemsRange.contains(value), value != saved,
              !blocked || value > saved else { return }
        apply(value)
    }
}

/// A typed size in whole megabytes. An older saved size between two of them stays until it is edited.
struct MegabyteDraft: Equatable {
    let maximum: Int
    private(set) var saved: Int
    var text: String

    init(saved: Int, maximum: Int) {
        self.maximum = maximum
        self.saved = saved
        text = Self.label(saved)
    }

    private var megabytes: Int? {
        guard !text.isEmpty, text.allSatisfy({ ("0"..."9").contains($0) }),
              let value = Int(text), (1...maximum).contains(value) else { return nil }
        return value
    }

    var isValid: Bool { text == Self.label(saved) || megabytes != nil }

    var note: String {
        isValid ? String(localized: "1–\(maximum) MB")
                : String(localized: "Enter a whole number from 1 to \(maximum) MB.")
    }

    /// The size to store, or nil when there is nothing valid to change.
    mutating func commit() -> Int? {
        guard text != Self.label(saved), let megabytes else { return nil }
        let bytes = megabytes * AppSettings.bytesPerMegabyte
        let changed = bytes != saved
        refresh(saved: bytes)
        return changed ? bytes : nil
    }

    mutating func restore() { text = Self.label(saved) }

    mutating func refresh(saved bytes: Int) {
        saved = bytes
        restore()
    }

    private static func label(_ bytes: Int) -> String {
        (Double(bytes) / Double(AppSettings.bytesPerMegabyte))
            .formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "en_US")))
    }
}

struct SizeLimitField: View {
    let title: String
    let identifier: String
    @Binding var bytes: Int
    @State private var draft: MegabyteDraft
    @FocusState private var focused: Bool

    init(_ title: String, bytes: Binding<Int>, maximumBytes: Int, identifier: String) {
        self.title = title
        self.identifier = identifier
        _bytes = bytes
        _draft = State(initialValue: MegabyteDraft(saved: bytes.wrappedValue,
                                                   maximum: maximumBytes / AppSettings.bytesPerMegabyte))
    }

    var body: some View {
        SettingsRow(title, note: draft.note, noteIsError: !draft.isValid) {
            TextField("MB", text: $draft.text)
                .settingsNumberBox(width: 75, focus: $focused)
                .onSubmit { commit() }
                .onKeyPress(.escape) {
                    draft.restore()
                    return .handled
                }
                .accessibilityLabel(String(localized: "\(title), MB"))
                .accessibilityHint(draft.note)
                .accessibilityIdentifier(identifier)
            Text("MB").accessibilityHidden(true)
        }
        .onChange(of: focused) { _, focused in if !focused { commit() } }
        .onChange(of: bytes) { _, value in draft.refresh(saved: value) }
        // Choosing another tab removes the field before it reports the lost focus.
        .onDisappear { commit() }
    }

    private func commit() {
        if let value = draft.commit() { bytes = value }
    }
}

extension CaptureSource {
    var menuName: String {
        switch self {
        case .images: String(localized: "Images")
        case .videos: String(localized: "Videos")
        case .audio: String(localized: "Audio")
        case .imageFolders: String(localized: "Image folders")
        case .videoFolders: String(localized: "Video folders")
        }
    }
}

struct CaptureMediaSwitch: View {
    @Binding var settings: AppSettings

    private var configured: Bool { !settings.mediaSources.isEmpty }

    var note: String {
        configured
            ? String(localized: "capture.media.configured",
                     defaultValue: "The menu switch turns your chosen sources on or off together. Your choices below are kept.",
                     comment: "Capture settings note and spoken hint for the media master switch.")
            : String(localized: "capture.media.noSources",
                     defaultValue: "Choose a media source below to use this switch.",
                     comment: "Capture settings note and spoken hint when no media source is chosen.")
    }

    var master: Binding<Bool> {
        Binding(get: { configured && settings.captureMediaEnabled }, set: { enabled in
            guard configured else { return }
            settings.captureMediaEnabled = enabled
        })
    }

    var body: some View {
        SettingsSwitch(String(localized: "Capture media"), note: note, isOn: master)
            .disabled(!configured)
            .accessibilityIdentifier("capture.media")
    }
}

struct ProxyCaptureSection: View {
    @Binding var settings: AppSettings
    @State private var selectingTypes = false
    @State private var size = ""
    @FocusState private var sizeFocused: Bool

    private enum Rule: String, CaseIterable {
        case off, all, specific

        var title: String {
            switch self {
            case .off: String(localized: "Off")
            case .all: String(localized: "All media")
            case .specific: String(localized: "Choose types")
            }
        }
    }

    private var rule: Binding<Rule> {
        Binding(get: {
            let types = settings.proxyPolicy.mediaTypes
            if selectingTypes { return .specific }
            if types == ProxyPolicy.supportedMedia { return .all }
            return types.isEmpty ? .off : .specific
        }, set: { newValue in
            selectingTypes = newValue == .specific
            if newValue == .off { settings.proxyPolicy.mediaTypes = [] }
            if newValue == .all { settings.proxyPolicy.mediaTypes = ProxyPolicy.supportedMedia }
        })
    }

    private var threshold: Int? {
        guard let value = Int(size), value >= 1, value <= Int.max / ProxyPolicy.bytesPerMB else { return nil }
        return value * ProxyPolicy.bytesPerMB
    }

    var removeOnBinSwitch: SettingsSwitch {
        SettingsSwitch(String(localized: "Remove references when moved to Bin"),
                       note: String(localized: "A later restore won’t bring a removed reference back."),
                       isOn: $settings.proxyPolicy.removeOnBin)
    }

    var removeOnDeleteSwitch: SettingsSwitch {
        SettingsSwitch(String(localized: "Remove references after deletion"),
                       note: String(localized: "Only after the original is confirmed deleted."),
                       isOn: $settings.proxyPolicy.removeOnDelete)
    }

    var body: some View {
        SettingsGroup(String(localized: "Proxy copy"),
                      note: String(localized: "Either rule can create a proxy. Only new copies are affected. Preview and paste need the original file. A missing path never triggers a full copy. Click Proxy in the preview to show the file in Finder.")) {
            SettingsSwitch(String(localized: "Large files"),
                           note: String(localized: "At or above this size, store an encrypted reference without the file contents."),
                           isOn: $settings.proxyPolicy.largeFilesEnabled)
                .accessibilityIdentifier("capture.proxy.large")
            if settings.proxyPolicy.largeFilesEnabled {
                SettingsRow(String(localized: "Size limit"),
                            note: threshold == nil ? String(localized: "Enter a positive whole number of megabytes.") : nil) {
                    TextField("MB", text: $size).settingsNumberBox(width: 70, focus: $sizeFocused)
                        .accessibilityLabel("Proxy size in MB")
                        .accessibilityIdentifier("capture.proxy.size")
                        .onSubmit { applySize() }
                    Text("MB").foregroundStyle(.secondary)
                    if threshold != settings.proxyPolicy.thresholdBytes {
                        Button("Apply") { applySize() }
                            .buttonStyle(ReviewButtonStyle(.settingsSmall))
                            .disabled(threshold == nil)
                            .accessibilityIdentifier("capture.proxy.apply")
                    }
                }
            }
            SettingsRow(String(localized: "Media of any size"),
                        note: String(localized: "Use proxies for images, videos and audio with a verified original file, even below the size limit.")) {
                MenuField(String(localized: "Media of any size"), selection: rule, choices: Rule.allCases.map { ($0, $0.title) })
                    .accessibilityIdentifier("capture.proxy.media")
            }
            if rule.wrappedValue == .specific {
                HStack(spacing: 12) {
                    ForEach([PrimaryType.image, .video, .music], id: \.self) { type in
                        Toggle(type == .music ? String(localized: "Audio") : CaptureAnimationCategoryList.settingsLabel(for: type),
                               isOn: Binding(get: { settings.proxyPolicy.mediaTypes.contains(type) }, set: { enabled in
                            if enabled { settings.proxyPolicy.mediaTypes.insert(type) }
                            else { settings.proxyPolicy.mediaTypes.remove(type) }
                        }))
                        .accessibilityIdentifier("capture.proxy.media." + type.rawValue)
                    }
                }
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .font(.system(size: 12))
            }
        }
        .onAppear { size = String(settings.proxyPolicy.thresholdBytes / ProxyPolicy.bytesPerMB) }
        .onChange(of: settings.proxyPolicy.thresholdBytes) { _, value in size = String(value / ProxyPolicy.bytesPerMB) }
        SettingsGroup(String(localized: "Proxy cleanup"),
                      note: String(localized: "Both start off. Keep unavailable references and pins. Cleanup affects future changes only and never deletes the original file.")) {
            removeOnBinSwitch
                .accessibilityIdentifier("capture.proxy.removeOnBin")
            removeOnDeleteSwitch
                .accessibilityIdentifier("capture.proxy.removeOnDelete")
        }
    }

    private func applySize() {
        guard let threshold else { return }
        settings.proxyPolicy.thresholdBytes = threshold
    }
}

extension Text {
    func preferenceNote() -> some View {
        font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
#endif
