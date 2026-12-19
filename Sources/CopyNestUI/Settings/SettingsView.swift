// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import CopyNestCore
import KeyboardShortcuts

public enum SettingsSection: String, CaseIterable, Identifiable, Sendable {
    case general, view, capture, security, transforms, sync, keyboard, permissions, logs
    #if DEBUG
    case telemetry
    #endif

    // Keep decoding saved Sync selections without exposing an unavailable section.
    public static let allCases: [SettingsSection] = {
        var sections: [SettingsSection] = [.general, .view, .capture, .security, .transforms, .keyboard, .permissions]
        #if DEBUG
        sections.append(.telemetry)
        #endif
        return sections + [.logs]
    }()
    var availableSection: Self { self == .sync ? .general : self }
    public var id: String { rawValue }

    /// The @AppStorage key for the persisted sidebar selection. Exposed as one constant (and public,
    /// so the app-module deep-link helper `AppDelegate.openSettings(to:)` and the @AppStorage write the
    /// SAME string). ui-15 reuses this + `openSettings(to: .permissions)` to land notices on the pane.
    public static let selectionDefaultsKey = "settings.selectedSection"

    var title: String {
        switch self {
        case .general:     return "General"
        case .view:        return "View"
        case .capture:     return "Capture"
        case .security:    return "Security"
        case .transforms:  return "Transforms"
        #if DEBUG
        case .telemetry:   return "Telemetry"
        #endif
        case .sync:        return "Sync"
        case .keyboard:    return "Keyboard"
        case .permissions: return "Permissions"
        case .logs:        return "Logs"
        }
    }

    var tint: Color {
        switch self {
        case .general, .logs: .blue
        case .view, .transforms: .purple
        case .security: .red
        case .capture: .green
        case .keyboard, .sync: .gray
        case .permissions: .indigo
        #if DEBUG
        case .telemetry: .teal
        #endif
        }
    }

    var systemImage: String {
        switch self {
        case .general:     return "gearshape"
        case .view:        return "slider.horizontal.3"
        case .capture:     return "doc.on.clipboard"
        case .security:    return "lock"
        case .transforms:  return "wand.and.stars"
        #if DEBUG
        case .telemetry:   return "chart.bar"
        #endif
        case .sync:        return "icloud"
        case .keyboard:    return "keyboard"
        case .permissions: return "checkmark.shield"
        case .logs:        return "list.bullet.rectangle"
        }
    }
}

public struct SettingsView: View {
    @Binding var settings: AppSettings
    // @AppStorage, NOT @SceneStorage: the visible Settings window is a hand-built NSWindow
    // hosting this view via NSHostingController (AppDelegate.openSettings), which has no
    // SwiftUI scene. @SceneStorage needs a scene to back it; without one it silently drops
    // selection writes, so the sidebar highlights a row but the detail snaps back to .general
    // and every tab past General appears to do nothing. @AppStorage is UserDefaults-backed,
    // works in a scene-less host, and still persists the choice across launches.
    @AppStorage(SettingsSection.selectionDefaultsKey) private var selectedSection: SettingsSection = .general

    /// ui-19: builds the Logs view model over the app's real LogStore + live notice center. Returns
    /// nil before bootstrap (the store isn't up yet); Settings can only open after bootstrap, so in
    /// practice it is non-nil. Defaulted so other call sites stay unchanged.
    private let makeLogsViewModel: @MainActor () -> LogsViewModel?

    /// ui-13: builds the Permissions view model over the app's real permission probes. Same
    /// nil-before-bootstrap shape as makeLogsViewModel; defaulted so other call sites stay unchanged.
    private let makePermissionsViewModel: @MainActor () -> PermissionsViewModel?

    private let onClearUnpinned: (@MainActor () -> Void)?
    private let onLimitChange: ((Int) -> Void)?
    private let onReset: (() -> Void)?
    private let onRestoreSize: (() -> Void)?
    private let onReviewTerminal: (() -> Void)?
    @Binding private var transforms: TransformConfig
    let contentBlocked: Bool

    public init(settings: Binding<AppSettings>,
                onClearUnpinned: (@MainActor () -> Void)? = nil,
                makeLogsViewModel: @escaping @MainActor () -> LogsViewModel? = { nil },
                makePermissionsViewModel: @escaping @MainActor () -> PermissionsViewModel? = { nil },
                transforms: Binding<TransformConfig> = .constant(.empty),
                onReviewTerminal: (() -> Void)? = nil,
                onLimitChange: ((Int) -> Void)? = nil,
                onReset: (() -> Void)? = nil,
                onRestoreSize: (() -> Void)? = nil, contentBlocked: Bool = false) {
        self.contentBlocked = contentBlocked
        self._transforms = transforms
        self.onLimitChange = onLimitChange
        self.onReset = onReset
        self.onRestoreSize = onRestoreSize
        self.onReviewTerminal = onReviewTerminal
        self._settings = settings
        self.onClearUnpinned = onClearUnpinned
        self.makeLogsViewModel = makeLogsViewModel
        self.makePermissionsViewModel = makePermissionsViewModel
    }

    public var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: Binding<SettingsSection>(
                get: { selectedSection.availableSection },
                set: { selectedSection = $0.availableSection }
            )) { section in
                Label {
                    Text(section.title).font(.system(size: 13))
                } icon: {
                    Image(systemName: section.systemImage)
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 22, height: 22)
                        .foregroundStyle(.white)
                        .background(section.tint.gradient, in: RoundedRectangle(cornerRadius: 5))
                }
                    .tag(section)
            }
            // Pin the sidebar to a single width (min == ideal == max). A min..max range let the
            // split view reflow the sidebar when a detail pane (e.g. Logs, with fixed-size toolbar
            // pickers) demanded more width, so switching tabs visibly resized the left panel. A fixed
            // width keeps it identical for every section.
            .navigationSplitViewColumnWidth(SettingsLayout.sidebarWidth)
            .safeAreaInset(edge: .bottom, alignment: .leading) {
                Text("CopyNest · Local history")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .padding(.horizontal, 15).padding(.bottom, 14)
            }
        } detail: {
            detail(for: selectedSection.availableSection)
                .formStyle(.grouped)   // grouped-box look for every section (ux #11)
                .navigationTitle(selectedSection.availableSection.title)
                .font(.system(size: 13))
        }
        .frame(minWidth: SettingsLayout.windowMinWidth,
               idealWidth: SettingsLayout.windowIdealWidth,
               maxWidth: SettingsLayout.windowMaxWidth,
               minHeight: SettingsLayout.windowMinHeight,
               idealHeight: SettingsLayout.windowIdealHeight,
               maxHeight: SettingsLayout.windowMaxHeight)
    }

    @MainActor @ViewBuilder
    private func detail(for section: SettingsSection) -> some View {
        switch section {
        case .general, .sync: GeneralTab(settings: $settings, onReset: onReset)
        case .view:     ViewTab(settings: $settings, onRestoreSize: onRestoreSize)
        case .capture:  CaptureTab(settings: $settings, onLimitChange: onLimitChange)
        case .security: SecurityTab(settings: $settings, onClearUnpinned: onClearUnpinned)
        case .keyboard: KeyboardTab(settings: $settings)
        case .transforms:
            if contentBlocked {
                ContentUnavailableView("Transforms are hidden", systemImage: "lock",
                                       description: Text("Unlock CopyNest or turn off masking to review transform settings."))
            } else {
                TransformsSettingsPane(config: $transforms, onReviewTerminal: onReviewTerminal)
            }
        #if DEBUG
        case .telemetry: DebugUsagePane()
        #endif
        case .permissions:
            if let viewModel = makePermissionsViewModel() {
                PermissionsTab(settings: $settings, viewModel: viewModel)
            } else {
                ContentUnavailableView("Permissions unavailable", systemImage: "checkmark.shield")
            }
        case .logs:
            if contentBlocked {
                ContentUnavailableView("Logs are hidden", systemImage: "lock",
                                       description: Text("Unlock CopyNest or turn off masking to review activity."))
            } else if let viewModel = makeLogsViewModel() {
                LogsTab(viewModel: viewModel)
            } else {
                ContentUnavailableView("Logs unavailable", systemImage: "list.bullet.rectangle")
            }
        }
    }
}

/// The view-settings controls, shared verbatim between the Settings View tab and the
/// panel's view-options popover so the two surfaces can never drift. Both bind to the
/// same `AppSettings`; the popover's binding routes writes through the panel view model.
struct ViewSettingsControls: View {
    @Binding var settings: AppSettings
    var body: some View {
        Section {
            Picker("History", selection: Binding(get: { settings.pasteOnSelect }, set: { enabled in
                var next = settings
                next.pasteOnSelect = enabled
                if enabled { next.peekOnClick = false }
                settings = next
            })) {
                Text("Paste button").tag(false)
                Text("Paste on click").tag(true)
            }
            Picker("Menu", selection: $settings.menuPasteOnSelect) {
                Text("Paste button").tag(false)
                Text("Paste on click").tag(true)
            }
        } header: {
            Text("Row actions")
        } footer: {
            Text("Paste on click hides the paste button. Pins and other actions stay separate.")
                .preferenceNote()
        }
        Section("History appearance") { appearance }
        Section("Quick strip") {
            Toggle("Open as quick strip", isOn: $settings.quickStripMode)
            Picker("Row limit", selection: $settings.quickStripRows) {
                Text("One row").tag(1)
                ForEach(2...4, id: \.self) { Text("Up to \($0) rows").tag($0) }
            }
            Toggle("Show item icons", isOn: $settings.quickStripShowsIcons)
            Text("Scroll horizontally with one row and vertically with multiple rows. Thumbnails keep their previews.")
                .preferenceNote()
        }
    }

    @ViewBuilder private var appearance: some View {
        Picker("Row density", selection: $settings.rowDensity) {
            Text("Compact").tag(RowDensity.compact)
            Text("Comfortable").tag(RowDensity.comfortable)
            Text("Rich").tag(RowDensity.rich)
        }
        Picker("Type indicator", selection: $settings.typeIndicator) {
            Text("Icon chip").tag(TypeIndicator.chip)
            Text("Color bar").tag(TypeIndicator.bar)
            Text("None").tag(TypeIndicator.none)
        }
        Toggle(isOn: $settings.showImageThumbnails) {
            Text("Image thumbnails")
            Text("Show images, videos and PDFs at every density. Quick strip keeps its previews.")
                .font(.caption).foregroundStyle(.secondary)
        }.accessibilityLabel("Image thumbnails")
        Toggle(isOn: $settings.inlineActions) {
            Text("Inline actions")
            Text("The pin button stays in its usual place.").font(.caption).foregroundStyle(.secondary)
        }.accessibilityLabel("Inline actions")
        Toggle("Preview pane", isOn: Binding(get: { settings.previewPaneEnabled }, set: { enabled in
            var next = settings
            next.previewPaneEnabled = enabled
            if enabled { next.peekOnClick = false }
            settings = next
        }))
        .accessibilityLabel("Preview pane")
        .accessibilityIdentifier("view.preview-pane")
        Toggle("Space peek", isOn: Binding(get: { settings.peekOnClick }, set: { enabled in
            var next = settings
            next.peekOnClick = enabled
            if enabled { next.previewPaneEnabled = false }
            settings = next
        }))
        .disabled(settings.pasteOnSelect)
        .accessibilityLabel("Space peek")
        .accessibilityIdentifier("view.space-peek")
        Text(settings.pasteOnSelect ? "Choose Paste button to expand a row on click." : "Click to expand one row in place of the side pane. Space also works in list view.")
            .preferenceNote()
        Picker("Markdown", selection: $settings.renderMarkdown) {
            Text("Raw").tag(false)
            Text("Preview").tag(true)
        }
        .pickerStyle(.segmented)
    }
}

private struct ViewTab: View {
    @Binding var settings: AppSettings
    let onRestoreSize: (() -> Void)?
    var body: some View {
        Form {
            ViewSettingsControls(settings: $settings)
            if let onRestoreSize {
                Section("Window layout") {
                    Button("Restore history and preview size", action: onRestoreSize)
                }
            }
        }
    }
}

private struct GeneralTab: View {
    @Binding var settings: AppSettings
    let onReset: (() -> Void)?
    var body: some View {
        Form {
            Section {
                Toggle("Launch CopyNest at login", isOn: $settings.launchAtLogin)
                Toggle("Animate menu-bar icon on copy", isOn: $settings.captureAnimationEnabled)
            }
            Section("Animation categories") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), alignment: .leading, spacing: 9) {
                    ForEach(CaptureAnimationCategoryList.displayTypes, id: \.self) { type in
                        Toggle(CaptureAnimationCategoryList.settingsLabel(for: type),
                               isOn: categoryToggleBinding($settings.captureAnimationCategories, type))
                    }
                }
                .toggleStyle(.checkbox)
            }
            .disabled(!CaptureAnimationCategoryList.controlsEnabled(settings))
            Section("After pasting") {
                Toggle("Move pasted items below pins", isOn: $settings.promoteAfterPaste)
                Text("Restart the saved expiration after each successful paste, including Secrets. Pinned items keep their positions and deadlines.").preferenceNote()
            }
            Section("Updates") {
                // Opt-OUT: ticked = don't auto-pop. Binds to the INVERSE of the stored
                // preference, the same inversion the What's New window's checkbox uses, so
                // the two never disagree (both write settings.showUpdateNotesOnLaunch).
                Toggle("Never show update notes again", isOn: Binding(
                    get: { !settings.showUpdateNotesOnLaunch },
                    set: { settings.showUpdateNotesOnLaunch = !$0 }
                ))
                Text("Turning this on stops the pop-up. What's New stays in the menu-bar icon, badged, until you've seen the latest notes.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("Notifications") {
                // Suppression is never a one-way trap: this re-enables every advisory the user
                // muted with "Don't show this again". Disabled when nothing is muted.
                Button("Show all notifications again") {
                    settings.suppressedNotices.removeAll()
                }
                .disabled(settings.suppressedNotices.isEmpty)
                Text("Re-enables advisories you dismissed with \u{201C}Don\u{2019}t show this again\u{201D}. Action-needed alerts (like a lost folder) can\u{2019}t be muted.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section("Menu bar") {
                Stepper(value: $settings.menuRecentItemCount, in: AppSettings.menuRecentItemRange) {
                    Text("Recent items in menu: \(settings.menuRecentItemCount)")
                }
                Text("Pins come first and count toward the 0–15 limit. Set it to 0 to hide the list.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if let onReset {
                Section("Reset") {
                    Button("Reset All Settings…", action: onReset)
                    Text("Review the changes before restoring defaults. History and pins are kept.").preferenceNote()
                }
            }
            Section("When I pick an item") {
                Picker("", selection: $settings.autoPasteEnabled) {
                    Text("Auto-paste into the active app").tag(true)
                    Text("Copy to clipboard, I'll press ⌘V").tag(false)
                }
                .pickerStyle(.radioGroup)
                // ui-13 moved the Accessibility GRANT status to Settings ▸ Permissions (single home,
                // no drift). General keeps only the auto-paste PREFERENCE + a pointer to it.
                if settings.autoPasteEnabled {
                    Text("Auto-paste needs Accessibility. See Settings ▸ Permissions for its status.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// Internal (not file-private) so the pure `appDisplayName(forBundleID:lookup:)` fallback can be
// unit-tested via @testable import; the SwiftUI body itself stays review-/live-verified.
struct CaptureTab: View {
    @Binding var settings: AppSettings
    var onLimitChange: ((Int) -> Void)?
    var body: some View {
        Form {
            HistoryLimitSection(saved: settings.maxItems) { value in
                if let onLimitChange { onLimitChange(value) } else { settings.maxItems = value }
            }
            ProxyCaptureSection(settings: $settings)
            Section("Maximum image size") {
                Picker("", selection: $settings.maxImageBytes) {
                    Text("5 MB").tag(5 * 1024 * 1024)
                    Text("10 MB").tag(10 * 1024 * 1024)
                    Text("25 MB").tag(25 * 1024 * 1024)
                    Text("50 MB").tag(50 * 1024 * 1024)
                }
                .pickerStyle(.menu)
                Text("Larger images are skipped.")
                    .foregroundStyle(.secondary).font(.callout)
            }
            // fix-19's MEDIUM finding: the oversized-text notice's "Raise limit" action opens
            // Settings ▸ Capture, so this control has to exist for that action to land anywhere.
            // Tiers mirror the image picker (one below default, two above): default is 4 MB.
            Section("Maximum text size") {
                Picker("", selection: $settings.maxInlineTextBytes) {
                    Text("2 MB").tag(2 * 1024 * 1024)
                    Text("4 MB").tag(4 * 1024 * 1024)
                    Text("8 MB").tag(8 * 1024 * 1024)
                    Text("16 MB").tag(16 * 1024 * 1024)
                }
                .pickerStyle(.menu)
                Text("Larger copies (text, HTML, RTF) are skipped.")
                    .foregroundStyle(.secondary).font(.callout)
            }
            Section("Screenshots") {
                Toggle("Capture screenshots & images copied to the clipboard", isOn: $settings.captureClipboardImages)
                Text("Clipboard screenshots (⌘⇧⌃3 / ⌘⇧⌃4) and any copied image. Turn off to skip images entirely. Independent of the folder option below.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Toggle("Auto-capture screenshots saved to disk", isOn: $settings.screenshotAutoCaptureEnabled)
                if settings.screenshotAutoCaptureEnabled {
                    if settings.watchedFolders.isEmpty {
                        Text("No folders watched yet. Add one below.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    WatchedFoldersList(folders: $settings.watchedFolders)
                }
            }

            Section("Image text") {
                Toggle("Make image text searchable (OCR)", isOn: $settings.ocrImageText)
                Text("Recognizes text inside newly captured images, on this Mac only, so search can find them. Applies to new captures; text that looks like a credential is discarded.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section("Never capture from these apps") {
                if settings.deniedBundleIDs.isEmpty {
                    Text("No apps ignored yet. Add one to stop capturing anything copied from it. Password managers are usually added here.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(settings.deniedBundleIDs).sorted(), id: \.self) { bundle in
                        HStack {
                            Image(systemName: "nosign").foregroundStyle(.orange)
                            Text(Self.appDisplayName(forBundleID: bundle))
                            Spacer()
                            Button {
                                settings.deniedBundleIDs.remove(bundle)
                            } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Stop ignoring \(Self.appDisplayName(forBundleID: bundle))")
                        }
                    }
                }
                Button {
                    addDeniedApp()
                } label: {
                    Label("Add app…", systemImage: "plus")
                }
            }
        }
    }

    /// Pick an app to add to the deny list. Reads the chosen bundle's identifier (the key the capture
    /// path matches on); a bundle with no identifier is ignored. The menu's per-row "Never capture
    /// from X" is the other entry point; this is the Settings-side manual add the design calls for.
    private func addDeniedApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        panel.message = "Choose an app CopyNest should never capture from."
        guard panel.runModal() == .OK, let url = panel.url,
              let bundleID = Bundle(url: url)?.bundleIdentifier else { return }
        settings.deniedBundleIDs.insert(bundleID)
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

private struct SecurityTab: View {
    @Binding var settings: AppSettings
    let onClearUnpinned: (@MainActor () -> Void)?
    var body: some View {
        Form {
            Section {
                Picker("Auto-lock after", selection: $settings.idleLockSeconds) {
                    Text("1 minute").tag(60)
                    Text("5 minutes").tag(300)
                    Text("15 minutes").tag(900)
                    Text("Never").tag(0)
                }
                Toggle("Require Touch ID to open the panel", isOn: $settings.requireTouchIDOnOpen)
                Toggle("Authenticate to reveal Secrets", isOn: $settings.requireTouchIDForCredentials)
                Toggle("Lock when the screen locks", isOn: $settings.lockOnScreenLock)
                Picker("Ask to reveal Secrets", selection: $settings.credentialRevealPolicy) {
                    Text("Once until lock").tag(CredentialRevealPolicy.onceUntilLock)
                    Text("Every reveal").tag(CredentialRevealPolicy.everyTime)
                }.disabled(!settings.requireTouchIDForCredentials)
            }
            Section("Screen recording") {
                Picker("Protection", selection: $settings.recordingMode) {
                    Text("Exclude from recordings").tag(RecordingMode.exclude)
                    Text("Manual masking").tag(RecordingMode.manualMask)
                    Text("Exclude and mask on detection").tag(RecordingMode.excludeAndMask)
                }.pickerStyle(.radioGroup)
                if settings.recordingMode == .manualMask {
                    Toggle("Mask records", isOn: $settings.maskRecords)
                    Text("Mask every item even without detection. Use the eye to reveal one at a time. The switch is also in the menu.").preferenceNote()
                } else {
                    Text("CopyNest asks compatible recorders to omit its windows. Recording detection and exclusion can miss some apps and external cameras.").preferenceNote()
                }
            }
            // feature-17: conservative-by-default disclosures (CLAUDE.md §6). The style picker's
            // rows render STATIC sample previews built from a hard-coded literal, never a real
            // clip -- see `SecretMaskSampleText`.
            Section("Secret display") {
                Text("Partial styles can save encrypted fragments of secrets and show some characters without unlocking each item. Choosing Hide all conceals those characters and starts removing saved fragments.")
                    .fixedSize(horizontal: false, vertical: true)
                    .font(.callout).foregroundStyle(.secondary)
                Picker("Secret mask style", selection: $settings.secretMaskStyle) {
                    ForEach(SecretMaskStyle.allCases, id: \.self) { style in
                        Text(style.displayLabel).tag(style)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(SecretMaskStyle.allCases, id: \.self) { style in
                        HStack(spacing: 8) {
                            Text(style.displayLabel)
                                .foregroundStyle(.secondary)
                                .frame(width: 90, alignment: .leading)
                            SecretMaskSampleText(style: style)
                        }
                    }
                }
                .font(.system(size: 11))
            }
            if let onClearUnpinned {
                Section("History") {
                    Button("Clear unpinned history…", role: .destructive, action: onClearUnpinned)
                    Text("Clears unpinned items across all filters. Pinned items and the system clipboard stay unchanged.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Section("Expiration by type") {
                ForEach(CaptureAnimationCategoryList.displayTypes, id: \.self) { type in
                    CategoryTTLRow(label: CaptureAnimationCategoryList.settingsLabel(for: type),
                                   binding: ttlBinding(for: type))
                }
                Text("Pins do not expire. Changes affect new items only. Secrets start at 10 minutes.").preferenceNote()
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

/// feature-17: one style's STATIC sample rendering for the Secret display picker. Built from a
/// hard-coded literal (`sampleLiteral`), NEVER a real clip -- the settings screen must not
/// decrypt or display any actual clipboard content (CLAUDE.md §6). Reuses the exact same pure
/// `SecretMaskPolicy.storedFragments` -> `renderFragments` -> `secretMaskSpec` pipeline the real
/// capture-to-render path uses, so the preview can never drift from what the user will actually
/// see.
private struct SecretMaskSampleText: View {
    let style: SecretMaskStyle
    /// 16 digits: Decision 3's own worked example (hideAll = 16 bullets, tail = 13+3, head =
    /// 4+12, ends = 4+8+4), so this literal's sample matches the plan's documented lengths.
    static let sampleLiteral = "1234567890123456"

    var body: some View {
        let stored = SecretMaskPolicy.storedFragments(text: Self.sampleLiteral, style: style)
        let fragments = SecretMaskPolicy.renderFragments(
            style: style, head: stored?.head, tail: stored?.tail, charCount: Self.sampleLiteral.count
        )
        let spec = secretMaskSpec(charCount: nil, fragments: fragments)
        MaskedBlocks(count: spec.bulletCount, head: spec.head, tail: spec.tail, fontSize: 11)
    }
}

private struct KeyboardTab: View {
    @Binding var settings: AppSettings
    var body: some View {
        Form {
            Section("Global shortcuts") {
                HStack {
                    Text("Open history panel").frame(width: SettingsLayout.shortcutLabelColumnWidth, alignment: .leading)
                    KeyboardShortcuts.Recorder(for: .showHistory)
                }
                HStack {
                    Text("Lock now (panic)").frame(width: SettingsLayout.shortcutLabelColumnWidth, alignment: .leading)
                    KeyboardShortcuts.Recorder(for: .panicLock)
                }
            }
            LocalShortcutSettings(preferences: $settings.shortcuts)
        }
    }
}

private func categoryToggleBinding(_ categories: Binding<Set<PrimaryType>>, _ type: PrimaryType) -> Binding<Bool> {
    Binding(
        get: { categories.wrappedValue.contains(type) },
        set: { enabled in
            if enabled { categories.wrappedValue.insert(type) }
            else { categories.wrappedValue.remove(type) }
        }
    )
}
#endif
