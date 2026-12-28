// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import CopyFrostCore
import SwiftUI
import UniformTypeIdentifiers

struct SourceApp: Equatable {
    let bundleID: String
    let name: String

    /// Shared by Ignored apps and transform rules. A bundle without an identifier is ignored.
    @MainActor
    static func choose(prompt: String, message: String) -> SourceApp? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = prompt
        panel.message = message
        CopyFrostAppearance.prepare(panel)
        guard panel.runModal() == .OK, let url = panel.url,
              let bundleID = Bundle(url: url)?.bundleIdentifier else { return nil }
        return SourceApp(bundleID: bundleID, name: FileManager.default.displayName(atPath: url.path))
    }
}

struct SourceAppRule: Identifiable, Equatable {
    let id: String
    let name: String
    let transform: TransformID
    let note: String?

    @MainActor
    static func rows(in config: TransformConfig,
                     lookup: (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
    ) -> [SourceAppRule] {
        config.rulesByBundleID.map { bundleID, transform in
            let installed = CaptureTab.appDisplayName(forBundleID: bundleID, lookup: lookup)
            let known = installed == bundleID ? config.ruleAppNames[bundleID] : installed
            let paused: String? = config.transform(withID: transform) == nil
                ? String(localized: "Paused while this transform is off.") : nil
            let note: String? = if known != nil {
                paused
            } else if let paused {
                [String(localized: "Not installed."), paused].asSentences
            } else {
                String(localized: "Not installed")
            }
            return SourceAppRule(id: bundleID, name: known ?? bundleID, transform: transform, note: note)
        }
        .sorted {
            let order = $0.name.localizedCaseInsensitiveCompare($1.name)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
    }
}

struct TransformRuleDraft: Equatable {
    var app: SourceApp?
    var transform: TransformID?

    func issue(in config: TransformConfig) -> String? {
        guard let app, config.rulesByBundleID[app.bundleID] != nil else { return nil }
        return String(localized: "This app already has a rule.")
    }

    func applied(to config: TransformConfig) -> TransformConfig? {
        guard let app, let transform, config.transform(withID: transform) != nil, issue(in: config) == nil,
              !app.bundleID.isEmpty, app.bundleID.utf8.count <= 255,
              // The identifier is only a dictionary key and is shown verbatim, so any printable one works.
              app.bundleID.rangeOfCharacter(from: .controlCharacters) == nil
        else { return nil }
        var next = config
        next.setRule(transform, for: app.bundleID, appName: app.name)
        return next
    }
}

struct TransformRulePrompt: View {
    @Binding var config: TransformConfig
    @State private var draft: TransformRuleDraft
    @Environment(\.dismiss) private var dismiss

    init(config: Binding<TransformConfig>) {
        _config = config
        _draft = State(initialValue: TransformRuleDraft(
            transform: config.wrappedValue.availableTransforms().first?.id))
    }

    var body: some View {
        let result = draft.applied(to: config)
        VStack(spacing: 10) {
            TransformTile(symbol: "wand.and.stars", size: 35)
            Text("Add a transform rule").font(.system(size: 15, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text("Choose the app you copied from. You can review each result before pasting.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                row(String(localized: "Source app")) {
                    Button(draft.app?.name ?? String(localized: "Choose…")) {
                        if let app = SourceApp.choose(prompt: String(localized: "Choose"),
                                                      message: String(localized: "Choose the app you copied from.")) {
                            draft.app = app
                        }
                    }
                    .buttonStyle(ReviewButtonStyle(compact: true))
                    .accessibilityLabel("Source app")
                    .accessibilityValue(draft.app?.name ?? "")
                    .accessibilityIdentifier("transforms.rule.choose")
                }
                Divider().padding(.horizontal, 10)
                row(String(localized: "Transform")) {
                    Picker("Transform to apply", selection: $draft.transform) {
                        ForEach(config.availableTransforms(), id: \.id) { transform in
                            Text(transform.displayTitle).tag(Optional(transform.id))
                        }
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("transforms.rule.transform")
                }
            }
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            if let issue = draft.issue(in: config) {
                Text(issue).foregroundStyle(.red).accessibilityIdentifier("transforms.rule.issue")
            }
            VStack(spacing: 8) {
                Button("Add rule") {
                    if let next = draft.applied(to: config) { config = next }
                    dismiss()
                }
                .buttonStyle(ReviewButtonStyle(primary: true, rowHeight: 30, width: 294))
                .disabled(result == nil)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("transforms.rule.save")
                Button("Cancel") { dismiss() }
                    .buttonStyle(ReviewButtonStyle(rowHeight: 30, width: 294))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("transforms.rule.cancel")
            }
            .padding(.top, 4)
        }
        .font(.system(size: 12))
        .multilineTextAlignment(.center)
        .padding(20).frame(width: 334)
        .transformSurface(.plate)
    }

    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 8) {
            Text(title)
            Spacer(minLength: 0)
            control().frame(maxWidth: 162, alignment: .trailing)
        }
        .padding(.horizontal, 10).frame(minHeight: 38)
    }
}
#endif
