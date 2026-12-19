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
        Section("History size") {
            HStack(spacing: 10) {
                Text("10")
                Slider(value: Binding(get: {
                    Double(min(bounds.upperBound, max(bounds.lowerBound, Int(draft) ?? saved)))
                }, set: { draft = String(Int($0.rounded())) }),
                       in: Double(bounds.lowerBound)...Double(bounds.upperBound))
                    .labelsHidden()
                    .frame(minWidth: 140, maxWidth: .infinity)
                    .accessibilityLabel("History size slider")
                Text("256")
                TextField("Items", text: $draft)
                    .labelsHidden().textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 68)
                    .onSubmit { commit() }
                    .accessibilityLabel("Unpinned history size")
                Button("Apply") { commit() }.disabled(!valid || Int(draft) == saved)
            }
            .monospacedDigit()
            if !valid && !draft.isEmpty {
                Text("Enter a whole number from 5 to 5,000.").foregroundStyle(.red)
            }
            Text("Enter 5–5,000 or use the slider for 10–256. Pinned items don’t count. The current limit is \(saved.formatted()).")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { draft = String(saved) }
        .onChange(of: saved) { _, value in draft = String(value) }
    }

    private func commit() {
        guard let value = Int(draft), AppSettings.maxItemsRange.contains(value), value != saved else { return }
        apply(value)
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

    var body: some View {
        Section("Proxy copy") {
            Toggle("Large files", isOn: $settings.proxyPolicy.largeFilesEnabled)
            if settings.proxyPolicy.largeFilesEnabled {
                LabeledContent("Size limit") {
                    TextField("MB", text: $size).labelsHidden().textFieldStyle(.roundedBorder).frame(width: 90)
                        .multilineTextAlignment(.trailing)
                        .accessibilityLabel("Proxy size in MB")
                        .onSubmit { applySize() }
                    Text("MB").foregroundStyle(.secondary)
                    Button("Apply") { applySize() }
                        .disabled(threshold == nil || threshold == settings.proxyPolicy.thresholdBytes)
                }
                if !size.isEmpty && threshold == nil {
                    Text("Enter a positive whole number of megabytes.").foregroundStyle(.red)
                }
            }
            Picker("Media of any size", selection: rule) {
                ForEach(Rule.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            if rule.wrappedValue == .specific {
                HStack {
                    ForEach([PrimaryType.image, .video, .music], id: \.self) { type in
                        Toggle(type == .music ? "Audio" : CaptureAnimationCategoryList.settingsLabel(for: type),
                               isOn: Binding(get: { settings.proxyPolicy.mediaTypes.contains(type) }, set: { enabled in
                            if enabled { settings.proxyPolicy.mediaTypes.insert(type) }
                            else { settings.proxyPolicy.mediaTypes.remove(type) }
                        }))
                    }
                }
                .toggleStyle(.checkbox)
            }
            Text("Either rule keeps only a reference to the original file. Preview and paste need the original. A proxy needs a file path. Changes affect new copies.")
                .preferenceNote()
        }
        .onAppear { size = String(settings.proxyPolicy.thresholdBytes / ProxyPolicy.bytesPerMB) }
        .onChange(of: settings.proxyPolicy.thresholdBytes) { _, value in size = String(value / ProxyPolicy.bytesPerMB) }
        Section("Proxy cleanup") {
            Toggle("Remove references when moved to Bin", isOn: $settings.proxyPolicy.removeOnBin)
            Toggle("Remove references after confirmed deletion", isOn: $settings.proxyPolicy.removeOnDelete)
            Text("Off by default. These rules apply to future changes. Pins and unavailable references stay in History. Cleanup never deletes a file.")
                .preferenceNote()
        }
        Section("Files and media") {
            Toggle("Capture file references", isOn: $settings.captureFiles)
            Toggle("Capture video", isOn: $settings.captureVideo)
            Toggle("Capture audio", isOn: $settings.captureAudio)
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
