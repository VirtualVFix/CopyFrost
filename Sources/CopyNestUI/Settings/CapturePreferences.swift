// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import CopyNestCore

struct HistoryLimitSection: View {
    let saved: Int
    let apply: (Int) -> Void
    @State private var draft = ""

    var body: some View {
        let bounds = AppSettings.historySliderRange
        let valid = Int(draft).map(AppSettings.maxItemsRange.contains) == true
        SettingsGroup("History size") {
            VStack(alignment: .leading, spacing: 7) {
                SettingsRow("Unpinned records") {
                    TextField("Items", text: $draft)
                        .labelsHidden().textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 75)
                        .onSubmit { commit() }
                        .accessibilityLabel("Unpinned history size")
                        .accessibilityIdentifier("capture.limit")
                }
                HStack(spacing: 10) {
                    Text(String(bounds.lowerBound))
                    Slider(value: Binding(get: {
                        Double(min(bounds.upperBound, max(bounds.lowerBound, Int(draft) ?? saved)))
                    }, set: { draft = String(Int($0.rounded())) }),
                           in: Double(bounds.lowerBound)...Double(bounds.upperBound))
                        .labelsHidden()
                        .accessibilityLabel("History size slider")
                        .accessibilityIdentifier("capture.limit-slider")
                    Text(String(bounds.upperBound))
                }
                .font(.system(size: 11)).foregroundStyle(.secondary)
                Text("Use the number field for the full range of 5–5,000. The default is 15. Pins don’t count.").settingsNote()
                HStack {
                    if valid {
                        Text("Current limit · \(saved.formatted())").settingsNote()
                    } else {
                        Text("Enter a whole number from 5 to 5,000.").foregroundStyle(.red)
                    }
                    Spacer()
                    Button("Apply limit") { commit() }
                        .buttonStyle(ReviewButtonStyle(primary: true, compact: true))
                        .disabled(!valid || Int(draft) == saved)
                        .accessibilityIdentifier("capture.apply-limit")
                }
            }
            .monospacedDigit()
        }
        .onAppear { draft = String(saved) }
        .onChange(of: saved) { _, value in draft = String(value) }
    }

    private func commit() {
        guard let value = Int(draft), AppSettings.maxItemsRange.contains(value), value != saved else { return }
        apply(value)
    }
}

struct CaptureMediaSwitch: View {
    @Binding var settings: AppSettings

    private var hasSources: Bool {
        settings.captureClipboardMedia || settings.captureAudio || settings.watchMediaFolders
    }

    var master: Binding<Bool> {
        Binding(get: { hasSources && settings.captureMediaEnabled }, set: { enabled in
            guard hasSources else { return }
            settings.captureMediaEnabled = enabled
        })
    }

    var body: some View {
        SettingsSwitch("Capture media", note: hasSources
                       ? "Turn the selected sources on or off together. Your choices are kept."
                       : "Choose a media source below to use this switch.", isOn: master)
            .disabled(!hasSources)
            .accessibilityIdentifier("capture.media")
    }
}

struct ProxyCaptureSection: View {
    @Binding var settings: AppSettings
    @State private var selectingTypes = false
    @State private var size = ""

    private enum Rule: String, CaseIterable {
        case off = "Off", all = "All media", specific = "Choose types"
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
        SettingsSwitch("Remove references when moved to Bin", note: "A later restore won’t bring a removed reference back.",
                       isOn: $settings.proxyPolicy.removeOnBin)
    }

    var removeOnDeleteSwitch: SettingsSwitch {
        SettingsSwitch("Remove references after deletion", note: "Only after the original is confirmed deleted.",
                       isOn: $settings.proxyPolicy.removeOnDelete)
    }

    var body: some View {
        SettingsGroup("Proxy copy", note: "Either rule can create a proxy. Only new copies are affected. Preview and paste need the original file. A missing path never triggers a full copy.") {
            SettingsSwitch("Large files", note: "At or above this size, store an encrypted reference without the file contents.",
                           isOn: $settings.proxyPolicy.largeFilesEnabled)
                .accessibilityIdentifier("capture.proxy.large")
            if settings.proxyPolicy.largeFilesEnabled {
                SettingsRow("Size limit", note: threshold == nil ? "Enter a positive whole number of megabytes." : nil) {
                    TextField("MB", text: $size).labelsHidden().textFieldStyle(.roundedBorder).frame(width: 70)
                        .multilineTextAlignment(.trailing)
                        .accessibilityLabel("Proxy size in MB")
                        .accessibilityIdentifier("capture.proxy.size")
                        .onSubmit { applySize() }
                    Text("MB").foregroundStyle(.secondary)
                    if threshold != settings.proxyPolicy.thresholdBytes {
                        Button("Apply") { applySize() }
                            .buttonStyle(ReviewButtonStyle(compact: true))
                            .disabled(threshold == nil)
                            .accessibilityIdentifier("capture.proxy.apply")
                    }
                }
            }
            SettingsRow("Media of any size", note: "Use proxies for images, videos and audio with a verified original file, even below the size limit.") {
                Picker("Media of any size", selection: rule) {
                    ForEach(Rule.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .accessibilityIdentifier("capture.proxy.media")
            }
            if rule.wrappedValue == .specific {
                HStack {
                    ForEach([PrimaryType.image, .video, .music], id: \.self) { type in
                        Toggle(type == .music ? "Audio" : CaptureAnimationCategoryList.settingsLabel(for: type),
                               isOn: Binding(get: { settings.proxyPolicy.mediaTypes.contains(type) }, set: { enabled in
                            if enabled { settings.proxyPolicy.mediaTypes.insert(type) }
                            else { settings.proxyPolicy.mediaTypes.remove(type) }
                        }))
                        .accessibilityIdentifier("capture.proxy.media." + type.rawValue)
                    }
                }
                .toggleStyle(.checkbox)
            }
        }
        .onAppear { size = String(settings.proxyPolicy.thresholdBytes / ProxyPolicy.bytesPerMB) }
        .onChange(of: settings.proxyPolicy.thresholdBytes) { _, value in size = String(value / ProxyPolicy.bytesPerMB) }
        SettingsGroup("Proxy cleanup", note: "Both start off. Keep unavailable references and pins. Cleanup affects future changes only and never deletes the original file.") {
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
