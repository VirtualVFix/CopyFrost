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
    case general, view, capture, security, activities, filters, transforms, sync, keyboard, permissions, logs
    #if DEBUG
    case telemetry
    #endif

    // Keep decoding saved Sync selections without exposing an unavailable section.
    public static let allCases: [SettingsSection] = {
        var sections: [SettingsSection] = [.general, .view, .capture, .security, .activities, .filters, .transforms, .keyboard, .permissions]
        #if DEBUG
        sections.append(.telemetry)
        #endif
        return sections + [.logs]
    }()
    var availableSection: Self { self == .sync ? .general : self }
    func sidebarFocus(previous: Self?) -> Self? {
        previous == nil ? nil : availableSection
    }

    func adjacent(offset: Int) -> Self? {
        guard let index = Self.allCases.firstIndex(of: availableSection),
              Self.allCases.indices.contains(index + offset) else { return nil }
        return Self.allCases[index + offset]
    }

    static let automaticLockNote = "The timer starts when both History and the menu are closed. The default is Never."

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
        case .activities:  return "Activity sets"
        case .filters:     return "Filters"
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
        case .general: .blue
        case .view: .indigo
        case .security: .red
        case .capture: .green
        case .keyboard, .sync, .logs: .gray
        case .activities: .teal
        case .filters: .blue
        case .permissions, .transforms: .purple
        #if DEBUG
        case .telemetry: .teal
        #endif
        }
    }

    var sidebarImage: String {
        switch self {
        case .general: "sun.max"
        case .capture: "clipboard"
        case .security: "checkmark.shield"
        case .permissions: "hand.raised"
        case .logs: "list.bullet"
        default: systemImage
        }
    }

    var systemImage: String {
        switch self {
        case .general:     return "gearshape"
        case .view:        return "slider.horizontal.3"
        case .capture:     return "doc.on.clipboard"
        case .security:    return "lock"
        case .activities:  return "square.stack.3d.up"
        case .filters:     return "line.3.horizontal.decrease.circle"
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
    // The AppKit host has no SwiftUI scene. Deep links write the same defaults key.
    @AppStorage(SettingsSection.selectionDefaultsKey) private var selectedSection: SettingsSection = .general

    private let makeLogsViewModel: @MainActor () -> LogsViewModel?

    private let makePermissionsViewModel: @MainActor () -> PermissionsViewModel?

    private let onClearUnpinned: (@MainActor () -> Void)?
    private let onLimitChange: ((Int) -> Void)?
    private let onReset: (() -> Void)?
    @State private var recordingAccess: Bool?
    private let onRequestRecordingAccess: (() -> Void)?
    private let recordingAccessGranted: @MainActor () -> Bool
    private let onOpenHistory: (() -> Void)?
    private let onRestoreSize: (() -> Void)?
    private let onReviewTerminal: (() -> Void)?
    private let onSetup: (() -> Void)?
    private let onUpdates: (() -> Void)?
    private let onCleanup: (() -> Void)?
    private let onCapture: ((Bool) -> Void)?
    private let captureEnabled: Bool
    private let historyFull: Bool
    private static let navigate = Notification.Name("CopyNest.SettingsDestination")

    public static func reveal(_ id: String) {
        NotificationCenter.default.post(name: navigate, object: id)
    }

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
                onRestoreSize: (() -> Void)? = nil,
                onOpenHistory: (() -> Void)? = nil,
                recordingAccessGranted: @escaping @MainActor () -> Bool = { ScreenRecordingDetector().isScreenRecordingGranted() },
                onRequestRecordingAccess: (() -> Void)? = nil,
                contentBlocked: Bool = false, onSetup: (() -> Void)? = nil, onUpdates: (() -> Void)? = nil,
                onCleanup: (() -> Void)? = nil, historyFull: Bool = false,
                captureEnabled: Bool = false, onCapture: ((Bool) -> Void)? = nil) {
        self.onSetup = onSetup
        self.onUpdates = onUpdates
        self.onCleanup = onCleanup
        self.historyFull = historyFull
        self.captureEnabled = captureEnabled
        self.onCapture = onCapture
        self.onRequestRecordingAccess = onRequestRecordingAccess
        self.recordingAccessGranted = recordingAccessGranted
        self.contentBlocked = contentBlocked
        self._transforms = transforms
        self.onLimitChange = onLimitChange
        self.onReset = onReset
        self.onOpenHistory = onOpenHistory
        self.onRestoreSize = onRestoreSize
        self.onReviewTerminal = onReviewTerminal
        self._settings = settings
        self.onClearUnpinned = onClearUnpinned
        self.makeLogsViewModel = makeLogsViewModel
        self.makePermissionsViewModel = makePermissionsViewModel
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @FocusState private var focusedSection: SettingsSection?
    @State private var search = SettingsSearch()
    @State private var destination: SettingsSearch.Item?
    @State private var matchedHeading: String?

    public var body: some View {
        let selection = selectedSection.availableSection
        HStack(spacing: 0) {
            sidebar
                .frame(width: SettingsLayout.sidebarWidth)
                .background(.primary.opacity(0.055))
                .overlay(alignment: .trailing) { Divider() }
            ScrollViewReader { reader in
                detail(for: selection)
                    .id(selection)
                    .font(.system(size: 12.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .environment(\.settingsSearchTarget, destination)
                    .onPreferenceChange(SettingsSearchAnchor.self) { matchedHeading = $0 }
                    .onChange(of: matchedHeading) { _, heading in
                        if let heading, destination?.targets(heading) == true {
                            reader.scrollTo(heading, anchor: .top)
                        }
                    }
            }
            .opacity(search.isSearching ? 0 : 1)
            .disabled(search.isSearching)
            .accessibilityHidden(search.isSearching)
            .overlay {
                if search.isSearching {
                    SettingsSearchResults(search: search, choose: showResult)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(plate)
                        .onExitCommand(perform: cancelSearch)
                }
            }
        }
        .defaultFocus($focusedSection, selection)
        .onReceive(NotificationCenter.default.publisher(for: Self.navigate)) { notice in
            if let id = notice.object as? String, let item = SettingsSearch.catalog.first(where: { $0.id == id }) {
                showResult(item)
            }
        }
        .onChange(of: selection) { _, section in
            if !search.query.isEmpty { cancelSearch() }
            if destination?.section != section { destination = nil }
            if let focus = section.sidebarFocus(previous: focusedSection) { focusedSection = focus }
        }
        .task(id: selection) { refreshRecordingAccess() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshRecordingAccess()
        }
        .background(plate)
        .background(SettingsWindowTitle(title: selection.title))
        .frame(minWidth: SettingsLayout.windowMinWidth,
               idealWidth: SettingsLayout.windowIdealWidth,
               maxWidth: SettingsLayout.windowMaxWidth,
               minHeight: SettingsLayout.windowMinHeight,
               idealHeight: SettingsLayout.windowIdealHeight,
               maxHeight: SettingsLayout.windowMaxHeight)
        .paperNestAppearance(settings.appAppearance)
    }

    private var recordingRequest: (() -> Void)? {
        guard let onRequestRecordingAccess else { return nil }
        return {
            onRequestRecordingAccess()
            refreshRecordingAccess()
        }
    }

    private func refreshRecordingAccess() {
        guard selectedSection == .security || selectedSection == .permissions else { return }
        recordingAccess = recordingAccessGranted()
    }

    private var plate: Color {
        if contrast == .increased { return Color(nsColor: .windowBackgroundColor) }
        return PaperNestPalette(settings.appAppearance, system: colorScheme, contrast: contrast).plate
    }

    private func updateSearch(_ text: String) {
        destination = nil
        var unavailable: Set<String> = []
        if onReset == nil { unavailable.insert("general.reset") }
        if onClearUnpinned == nil { unavailable.insert("security.clear") }
        if onRestoreSize == nil { unavailable.insert("view.restore") }
        if onOpenHistory == nil { unavailable.insert("view.open") }
        search.update(text, excluding: unavailable)
    }

    private func cancelSearch() {
        updateSearch("")
        focusedSection = selectedSection.availableSection
    }

    private func showResult(_ item: SettingsSearch.Item) {
        search.update("")
        destination = item
        selectedSection = item.section
        focusedSection = item.section
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 3) {
            SettingsSearchBar(query: search.query, update: updateSearch, move: { search.move($0) },
                              submit: { if let item = search.selected { showResult(item) } },
                              cancel: cancelSearch)
                .padding(.bottom, 5)
            sectionButtons
            Spacer(minLength: 0)
            Text("CopyFrost · Local history")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .padding(.horizontal, 7).padding(.bottom, 5)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 13)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings sections")
    }

    private var sectionButtons: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(SettingsSection.allCases) { section in
                let selected = section == selectedSection.availableSection
                Button {
                    updateSearch("")
                    selectedSection = section
                    focusedSection = section
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: section.sidebarImage)
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 22, height: 22)
                            .foregroundStyle(.white)
                            .background(section.tint.gradient, in: RoundedRectangle(cornerRadius: 5))
                            .shadow(color: .black.opacity(0.12), radius: 1, y: 1)
                            .accessibilityHidden(true)
                        Text(section.title).font(.system(size: 13, weight: .medium))
                    }
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .background(selected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable()
                .focused($focusedSection, equals: section)
                .focusEffectDisabled()
                .overlay {
                    if focusedSection == section && !selected {
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                            .allowsHitTesting(false)
                    }
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("settings.section." + section.id)
            }
        }
        .onMoveCommand { direction in
            guard direction == .up || direction == .down,
                  let destination = selectedSection.adjacent(offset: direction == .up ? -1 : 1)
            else { return }
            selectedSection = destination
            focusedSection = destination
        }
    }

    @MainActor @ViewBuilder
    private func detail(for section: SettingsSection) -> some View {
        switch section {
        case .general, .sync: GeneralTab(settings: $settings, onReset: onReset, onSetup: onSetup, onUpdates: onUpdates)
        case .view:     ViewTab(settings: $settings, onRestoreSize: onRestoreSize, onOpenHistory: onOpenHistory)
        case .capture:
            CaptureTab(settings: $settings, onLimitChange: onLimitChange, onCleanup: onCleanup,
                       historyFull: historyFull, captureEnabled: captureEnabled, onCapture: onCapture,
                       blocked: contentBlocked)
        case .security: SecurityTab(settings: $settings, onClearUnpinned: onClearUnpinned, recordingAccess: recordingAccess)
        case .keyboard: KeyboardTab(settings: $settings)
        case .activities, .filters, .transforms:
            if contentBlocked {
                ContentUnavailableView("Settings are hidden", systemImage: "lock",
                                       description: Text("Unlock CopyFrost or turn off masking to review these settings."))
            } else {
                LibrarySettingsPane(settings: $settings, transforms: $transforms,
                                    mode: section == .activities ? .activities : section == .filters ? .filters : .transforms,
                                    onReviewTerminal: onReviewTerminal, onOpenHistory: onOpenHistory)
            }
        #if DEBUG
        case .telemetry: DebugUsagePane()
        #endif
        case .permissions:
            if let viewModel = makePermissionsViewModel() {
                PermissionsTab(settings: $settings, viewModel: viewModel, recordingAccess: recordingAccess,
                               onRequestRecordingAccess: recordingRequest)
            } else {
                ContentUnavailableView("Permissions unavailable", systemImage: "checkmark.shield")
            }
        case .logs:
            if contentBlocked {
                ContentUnavailableView("Logs are hidden", systemImage: "lock",
                                       description: Text("Unlock CopyFrost or turn off masking to review activity."))
            } else if let viewModel = makeLogsViewModel() {
                LogsTab(viewModel: viewModel)
            } else {
                ContentUnavailableView("Logs unavailable", systemImage: "list.bullet.rectangle")
            }
        }
    }
}

private struct GeneralTab: View {
    @Binding var settings: AppSettings
    let onReset: (() -> Void)?
    var onSetup: (() -> Void)? = nil
    var onUpdates: (() -> Void)? = nil
    @AppStorage(SettingsSection.selectionDefaultsKey) private var selectedSection: SettingsSection = .general

    var body: some View {
        SettingsPage {
            if onSetup != nil || onUpdates != nil {
                SettingsGroup("Setup & updates") {
                    if let onSetup {
                        SettingsRow("Set Up CopyFrost", note: "Choose activities, filters, actions and privacy preferences.") {
                            Button("Open setup…", action: onSetup)
                                .buttonStyle(ReviewButtonStyle(compact: true, width: 112))
                                .accessibilityIdentifier("general.setup")
                        }
                    }
                    if let onUpdates {
                        SettingsRow("What’s New", note: "See recent features and configure each one.") {
                            Button("Show tour…", action: onUpdates)
                                .buttonStyle(ReviewButtonStyle(compact: true, width: 112))
                                .accessibilityIdentifier("general.updates")
                        }
                    }
                }
            }
            ExportSettingsGroup(settings: $settings)
            SettingsGroup("General") {
                SettingsSwitch("Launch CopyFrost at login", isOn: $settings.launchAtLogin)
                SettingsSwitch("Animate the menu icon on copy", isOn: $settings.captureAnimationEnabled)
                    .accessibilityIdentifier("general.animate")
                if CaptureAnimationCategoryList.controlsEnabled(settings) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .leading), count: 2),
                              alignment: .leading, spacing: 4) {
                        ForEach(CaptureAnimationCategoryList.displayTypes, id: \.self) { type in
                            Toggle(CaptureAnimationCategoryList.settingsLabel(for: type),
                                   isOn: categoryToggleBinding($settings.captureAnimationCategories, type))
                                .frame(minHeight: 17)
                                .accessibilityIdentifier("general.animation." + type.rawValue)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .font(.system(size: 12))
                    .controlSize(.small)
                }
            }
            MenuSymbolPicker(selection: $settings.menuIconPreset, scope: .general,
                             animationsEnabled: settings.captureAnimationEnabled)
            SettingsGroup("After pasting") {
                SettingsSwitch("Move pasted items below pins",
                               note: "After CopyFrost sends the Paste command, restart the saved lifetime when known, including for Secrets. Pins keep their positions and deadlines.",
                               isOn: $settings.promoteAfterPaste)
            }
            SettingsGroup("Menu bar") {
                SettingsRow("Recent items", note: "Pinned clips come first and count toward the 0–15 limit. Set 0 to hide previews. The default is 5.") {
                    Picker("Recent items", selection: $settings.menuRecentItemCount) {
                        ForEach(AppSettings.menuRecentItemRange, id: \.self) { Text(String($0)).tag($0) }
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("general.recent")
                }
            }
            SettingsGroup("When I pick an item") {
                SettingsRadioGroup(title: "When I pick an item", selection: $settings.autoPasteEnabled,
                                   choices: SettingsChoices.delivery)
                SettingsRow("Clicking a row", note: "Choose Paste button or Paste on click separately for History and the menu.") {
                    Button("Row actions…") { selectedSection = .view }
                        .buttonStyle(ReviewButtonStyle(compact: true, width: 108))
                        .accessibilityIdentifier("general.rowActions")
                }
            }
            SettingsGroup("Updates and notifications") {
                SettingsSwitch("Show update notes after an upgrade", isOn: $settings.showUpdateNotesOnLaunch)
                SettingsRow("Muted advisories", note: settings.suppressedNotices.isEmpty
                            ? "None. Permission and key warnings cannot be muted."
                            : "Show all previously dismissed advisories again.") {
                    Button("Show again") { settings.suppressedNotices.removeAll() }
                        .buttonStyle(ReviewButtonStyle(compact: true))
                        .disabled(settings.suppressedNotices.isEmpty)
                        .accessibilityIdentifier("general.unmute")
                }
            }
            if let onReset {
                SettingsGroup("Reset") {
                    SettingsRow("Restore all preferences", note: "Review the changes first. Keep history, pins and saved transforms.") {
                        Button(role: .destructive, action: onReset) {
                            Text("Reset All Settings…").foregroundStyle(.red)
                        }
                        .buttonStyle(ReviewButtonStyle(compact: true, width: 130))
                        .accessibilityIdentifier("general.reset")
                    }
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
    var onCleanup: (() -> Void)? = nil
    var historyFull = false
    var captureEnabled = false
    var onCapture: ((Bool) -> Void)? = nil
    var blocked = false

    var proxySection: ProxyCaptureSection {
        ProxyCaptureSection(settings: $settings)
    }

    var body: some View {
        SettingsPage {
            if let onCapture {
                SettingsGroup("Clipboard") {
                    SettingsSwitch("Save new copies to History",
                                   note: "Keep eligible items copied on this Mac. Turning this off keeps saved records.",
                                   isOn: Binding(get: { captureEnabled }, set: { onCapture($0) }))
                        .disabled(blocked)
                        .accessibilityIdentifier("capture.enabled")
                }
            }
            if let onCleanup {
                SettingsGroup("History storage") {
                    SettingsRow(historyFull ? "History is full" : "Clean Up History",
                                note: historyFull ? "New copies are paused. Saved items are still available."
                                    : "Review records by age, type, app, text or file name.") {
                        Button("Clean Up History…", action: onCleanup)
                            .buttonStyle(ReviewButtonStyle(compact: true, width: 144))
                            .disabled(blocked)
                            .accessibilityIdentifier("capture.cleanup")
                    }
                }
            }
            HistoryLimitSection(saved: settings.maxItems) { value in
                if let onLimitChange { onLimitChange(value) } else { settings.maxItems = value }
            }
            proxySection
            SettingsGroup("Capture limits", note: "CopyFrost can keep a supported format that fits when a sibling is oversized.") {
                sizePicker("Maximum image size", sizes: [5, 10, 25, 50], selection: $settings.maxImageBytes)
                sizePicker("Maximum text size", sizes: [2, 4, 8, 16], selection: $settings.maxInlineTextBytes)
                SettingsSwitch("Capture file references", isOn: $settings.captureFiles)
            }
            SettingsGroup("Images and video") {
                CaptureMediaSwitch(settings: $settings)
                SettingsSwitch(settings.clipboardMediaTitle, note: settings.clipboardMediaNote,
                               isOn: $settings.captureClipboardMedia)
                    .accessibilityIdentifier("capture.visualMedia")
                if settings.captureVideo != settings.captureClipboardImages {
                    SettingsRow(settings.captureVideo ? "Videos only" : "Images only",
                                note: "Your earlier clipboard choice is still active.") {
                        Button("Enable both") { settings.captureClipboardMedia = true }
                            .buttonStyle(ReviewButtonStyle(compact: true, width: 102))
                            .accessibilityIdentifier("capture.enableBoth")
                    }
                }
                SettingsSwitch(settings.folderMediaTitle,
                               note: "Watch only folders you choose. New or changed files go to History. Existing files are skipped.",
                               isOn: $settings.watchMediaFolders)
                    .accessibilityIdentifier("capture.watch")
                if settings.watchMediaFolders {
                    if !settings.watchFolderVideos {
                        SettingsRow("Watching for images only", note: "Your earlier folder choice is still active.") {
                            Button("Include videos") { settings.watchFolderVideos = true }
                                .buttonStyle(ReviewButtonStyle(compact: true, width: 112))
                                .accessibilityIdentifier("capture.includeVideos")
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        if settings.watchedFolders.isEmpty { Text("No folders selected").settingsNote() }
                        WatchedFoldersList(folders: $settings.watchedFolders)
                    }
                }
                SettingsSwitch("Search text in new images", note: "Recognize text on this Mac with OCR. Text that looks like a credential is discarded.",
                               isOn: $settings.ocrImageText)
            }
            SettingsGroup("Audio") {
                SettingsSwitch("Save copied audio", note: "Preview music on this Mac without autoplay.", isOn: $settings.captureAudio)
                    .accessibilityIdentifier("capture.audio")
            }
            SettingsGroup("Never capture from these apps", note: "A background app may not identify itself. Exclude sensitive apps and pause when needed.") {
                ForEach(settings.deniedBundleIDs.sorted(), id: \.self) { bundle in
                    let name = Self.appDisplayName(forBundleID: bundle)
                    HStack {
                        Image(systemName: "nosign").foregroundStyle(.orange)
                        Text(name)
                        Spacer()
                        Button { settings.deniedBundleIDs.remove(bundle) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(ReviewIconStyle())
                            .accessibilityLabel("Stop ignoring " + name)
                    }
                }
                SettingsRow("Ignored apps · \(settings.deniedBundleIDs.count)") {
                    Button(action: addDeniedApp) { Label("Add app…", systemImage: "plus") }
                        .buttonStyle(ReviewButtonStyle(compact: true))
                        .accessibilityIdentifier("capture.add-app")
                }
            }
        }
    }

    private func sizePicker(_ title: String, sizes: [Int], selection: Binding<Int>) -> some View {
        SettingsRow(title) {
            Picker(title, selection: selection) {
                ForEach(sizes, id: \.self) { Text("\($0) MB").tag($0 * 1024 * 1024) }
            }.labelsHidden()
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
        panel.message = "Choose an app CopyFrost should never capture from."
        CopyFrostAppearance.prepare(panel)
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
    let recordingAccess: Bool?
    @AppStorage(SettingsSection.selectionDefaultsKey) private var selectedSection: SettingsSection = .general

    var body: some View {
        SettingsPage {
            recording
            SettingsGroup("Lock and authentication", note: "Changing to a less protective setting requires fresh macOS authentication.") {
                SettingsSwitch("Require authentication to open history", isOn: $settings.requireTouchIDOnOpen)
                SettingsSwitch("Require authentication for protected items", isOn: $settings.requireTouchIDForCredentials)
                    .accessibilityIdentifier("security.authenticate")
                SettingsRow("Auto-lock after", note: SettingsSection.automaticLockNote) {
                    Picker("Auto-lock after", selection: $settings.idleLockSeconds) {
                        Text("1 minute").tag(60)
                        Text("5 minutes").tag(300)
                        Text("15 minutes").tag(900)
                        Text("Never").tag(0)
                    }.labelsHidden()
                }
                SettingsSwitch("Lock CopyFrost when the screen locks", note: "Works even when Auto-lock after is set to Never.",
                               isOn: $settings.lockOnScreenLock)
            }
            SettingsGroup("Reveal secrets", note: settings.requireTouchIDForCredentials
                          ? "Only the item you choose is shown. Paste and delete checks stay separate."
                          : "Turn on authentication for protected items to use these options.") {
                SettingsRadioGroup(title: "Reveal secrets", selection: $settings.credentialRevealPolicy,
                                   choices: SettingsChoices.reveal)
            }
            .disabled(!settings.requireTouchIDForCredentials)
            SettingsGroup("Protected items", note: "Partial masks store encrypted fragments and may show characters before reveal. Hide all starts removing those fragments. Recording masking hides the entire value.") {
                SettingsRow("Mask style") {
                    Picker("Secret mask style", selection: $settings.secretMaskStyle) {
                        ForEach(SecretMaskStyle.allCases, id: \.self) { style in
                            Text(style.displayLabel).tag(style)
                        }
                    }.labelsHidden()
                }
                SettingsRow("Example") { SecretMaskSampleText(style: settings.secretMaskStyle) }
            }
            if let onClearUnpinned {
                SettingsGroup("History") {
                    SettingsRow("Remove unpinned records", note: "Review the count across every filter. Pins and the system clipboard stay unchanged.") {
                        Button("Clear unpinned history…", role: .destructive, action: onClearUnpinned)
                            .buttonStyle(ReviewButtonStyle(compact: true))
                            .accessibilityIdentifier("security.clear-unpinned")
                    }
                }
            }
            SettingsGroup("Expiration by type", note: expirationNote, compact: true) {
                ForEach(CaptureAnimationCategoryList.displayTypes, id: \.self) { type in
                    CategoryTTLRow(label: CaptureAnimationCategoryList.settingsLabel(for: type),
                                   binding: ttlBinding(for: type), identifier: "security.expiration." + type.rawValue)
                }
            }
        }
    }

    private var expirationNote: String {
        "Pinned items don’t expire. Never disables expiration for the selected type. New secrets default to 10 minutes. " +
            "Changes apply to new items." +
            (settings.promoteAfterPaste ? " Pasting renews a saved lifetime when it’s known." : "")
    }

    private var recording: some View {
        SettingsGroup("Screen recording", note: "A recorder may still capture CopyFrost. Check its preview. A camera sees everything you reveal.") {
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
                    Button("Review access") { selectedSection = .permissions }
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
private struct SecretMaskSampleText: View {
    let style: SecretMaskStyle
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
        SettingsPage {
            SettingsGroup("Global shortcuts", note: "Select a keycap and press your preferred combination.") {
                SettingsRow("Open history") {
                    KeyboardShortcuts.Recorder(for: .showHistory)
                        .accessibilityLabel("Open history")
                        .accessibilityIdentifier("keyboard.showHistory")
                }.frame(minHeight: 27)
                SettingsRow("Lock now") {
                    KeyboardShortcuts.Recorder(for: .panicLock)
                        .accessibilityLabel("Lock now")
                        .accessibilityIdentifier("keyboard.panicLock")
                }.frame(minHeight: 27)
            }
            LocalShortcutSettings(preferences: $settings.shortcuts,
                                  peekEnabled: settings.peekOnClick && !settings.previewPaneEnabled && !settings.pasteOnSelect)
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
