// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import AppKit
import CopyFrostCore
import KeyboardShortcuts

public enum SettingsSection: String, CaseIterable, Identifiable, Sendable {
    case general, view, activities, filters, transforms, capture, cleanup, security, keyboard, permissions
    #if DEBUG && COPYFROST_TELEMETRY
    case telemetry
    #endif
    #if COPYFROST_LOGS
    case logs
    #endif

    // Keep decoding saved Sync selections without exposing an unavailable section.
    case sync

    public static let allCases: [SettingsSection] = {
        var sections: [SettingsSection] = [
            .general, .view, .activities, .filters, .transforms, .capture, .cleanup, .security, .keyboard, .permissions
        ]
        #if DEBUG && COPYFROST_TELEMETRY
        sections.append(.telemetry)
        #endif
        #if COPYFROST_LOGS
        sections.append(.logs)
        #endif
        return sections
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

    static let automaticLockNote = String(
        localized: "The timer starts when both History and the menu are closed. The default is Never.")

    public var id: String { rawValue }

    /// The @AppStorage key for the persisted sidebar selection. Exposed as one constant (and public,
    /// so the app-module deep-link helper `AppDelegate.openSettings(to:)` and the @AppStorage write the
    /// SAME string). ui-15 reuses this + `openSettings(to: .permissions)` to land notices on the pane.
    public static let selectionDefaultsKey = "settings.selectedSection"

    var title: String { String(localized: name) }

    var name: LocalizedStringResource {
        switch self {
        case .general:     return "General"
        case .view:        return "View"
        case .capture:     return "Capture"
        case .cleanup:     return "Clean Up History"
        case .security:    return "Security"
        case .activities:  return "Activity sets"
        case .filters:     return "Filters"
        case .transforms:  return "Transforms"
        #if DEBUG && COPYFROST_TELEMETRY
        case .telemetry:   return "Telemetry"
        #endif
        case .sync:        return "Sync"
        case .keyboard:    return "Keyboard"
        case .permissions: return "Permissions"
        #if COPYFROST_LOGS
        case .logs:        return "Logs"
        #endif
        }
    }

    var tint: Color {
        switch self {
        case .general: Color(red: 18/255, green: 134/255, blue: 239/255)
        case .view: Color(red: 99/255, green: 96/255, blue: 230/255)
        case .security: Color(red: 241/255, green: 80/255, blue: 71/255)
        case .capture: Color(red: 36/255, green: 191/255, blue: 84/255)
        case .cleanup: Color(red: 134/255, green: 137/255, blue: 144/255)
        case .keyboard, .sync: .gray
        #if COPYFROST_LOGS
        case .logs: .gray
        #endif
        case .activities: Color(red: 17/255, green: 123/255, blue: 214/255)
        case .filters: Color(red: 8/255, green: 167/255, blue: 144/255)
        case .permissions: Color(red: 161/255, green: 86/255, blue: 218/255)
        case .transforms: Color(red: 184/255, green: 91/255, blue: 222/255)
        #if DEBUG && COPYFROST_TELEMETRY
        case .telemetry: Color(.sRGB, red: 8/255, green: 158/255, blue: 170/255)
        #endif
        }
    }

    var sidebarImage: String {
        switch self {
        case .general: "gearshape"
        case .capture: "clipboard"
        case .filters: "tag"
        case .security: "checkmark.shield"
        case .permissions: "hand.raised"
        #if COPYFROST_LOGS
        case .logs: "list.bullet"
        #endif
        default: systemImage
        }
    }

    var systemImage: String {
        switch self {
        case .general:     return "gearshape"
        case .view:        return "slider.horizontal.3"
        case .capture:     return "doc.on.clipboard"
        case .cleanup:     return "trash"
        case .security:    return "lock"
        case .activities:  return "square.stack.3d.up"
        case .filters:     return "line.3.horizontal.decrease.circle"
        case .transforms:  return "wand.and.stars"
        #if DEBUG && COPYFROST_TELEMETRY
        case .telemetry:   return "chart.bar"
        #endif
        case .sync:        return "icloud"
        case .keyboard:    return "keyboard"
        case .permissions: return "checkmark.shield"
        #if COPYFROST_LOGS
        case .logs:        return "list.bullet.rectangle"
        #endif
        }
    }
}

/// One first responder for the whole subsection picker. Changing its selection
/// must not remove focus when the old detail view leaves the hierarchy.
@MainActor
final class SettingsPartFocus {
    fileprivate weak var responder: SettingsPartResponder?

    func activate() {
        guard let responder, let window = responder.window, window.isKeyWindow,
              window.firstResponder !== responder else { return }
        window.makeFirstResponder(responder)
    }
}

final class SettingsPartResponder: NSView {
    var move: ((Int) -> Void)?
    var indicate: ((Bool) -> Void)?

    override var acceptsFirstResponder: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        indicate?(true)
        return true
    }

    override func resignFirstResponder() -> Bool {
        guard super.resignFirstResponder() else { return false }
        indicate?(false)
        return true
    }

    static func step(key: UInt16, flags: NSEvent.ModifierFlags) -> Int? {
        guard flags.intersection([.command, .option, .control, .shift]).isEmpty else { return nil }
        switch key {
        case 123: return -1
        case 124: return 1
        default: return nil
        }
    }

    override func keyDown(with event: NSEvent) {
        guard window?.firstResponder === self else { return super.keyDown(with: event) }
        if let offset = Self.step(key: event.keyCode, flags: event.modifierFlags) {
            move?(offset)
        } else if event.keyCode == 48, event.modifierFlags.intersection([.command, .control, .option]).isEmpty {
            if event.modifierFlags.contains(.shift) {
                window?.selectPreviousKeyView(self)
            } else {
                window?.selectNextKeyView(self)
            }
        } else {
            super.keyDown(with: event)
        }
    }
}

struct SettingsPartKeyboard: NSViewRepresentable {
    let focus: SettingsPartFocus
    let move: (Int) -> Void
    let indicate: (Bool) -> Void

    func makeNSView(context: Context) -> SettingsPartResponder {
        let view = SettingsPartResponder()
        view.focusRingType = .none
        view.setAccessibilityElement(false)
        return view
    }

    func updateNSView(_ view: SettingsPartResponder, context: Context) {
        focus.responder = view
        view.move = move
        view.indicate = indicate
    }

    static func dismantleNSView(_ view: SettingsPartResponder, coordinator: ()) {
        view.move = nil
        view.indicate = nil
    }
}

struct SettingsPartBar: View {
    let selection: SettingsPart
    let focus: SettingsPartFocus
    let choose: (SettingsPart) -> Void

    var body: some View {
        SettingsSegments(values: SettingsPart.parts(for: selection.section), selection: selection,
                         label: Text("\(selection.section.title) sections"), focus: focus,
                         identifier: { "settings." + $0.id }, choose: choose) { part in
            Text(verbatim: part.title)
        }
    }
}

/// The segmented control of the pane tabs. One focus stop, where the arrows change the choice.
/// The small form is as wide as its frame and keeps each name on one line. The fitted form, for filters
/// in a toolbar, makes each segment as wide as its name inside an edged box.
struct SettingsSegments<Value: Hashable>: View {
    let values: [Value]
    let selection: Value
    let label: Text
    let focus: SettingsPartFocus
    var compact = false
    var inset: CGFloat = 5
    var fontSize: CGFloat = 12
    var fitted = false
    let identifier: (Value) -> String
    let choose: (Value) -> Void
    let name: (Value) -> Text
    @State private var keyboardFocused = false
    @State private var hovered: Value?
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let box = RoundedRectangle(cornerRadius: 8)
        HStack(spacing: fitted ? 1 : 0) {
            ForEach(values, id: \.self) { segment($0) }
        }
        .fixedSize(horizontal: fitted, vertical: true)
        .padding(fitted ? 3 : 2)
        .background(fitted && contrast != .increased ? palette.subtle
                    : Color.primary.opacity(contrast == .increased ? 0.16 : 0.065), in: box)
        .overlay { if fitted { box.strokeBorder(palette.edge).allowsHitTesting(false) } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
        .background {
            SettingsPartKeyboard(focus: focus) { offset in
                guard let index = values.firstIndex(of: selection), values.indices.contains(index + offset) else { return }
                choose(values[index + offset])
            } indicate: { keyboardFocused = $0 }
        }
    }

    private func segment(_ value: Value) -> some View {
        let selected = selection == value
        let active = scheme == .dark ? Color(red: 83/255, green: 84/255, blue: 90/255) : .white
        return Button {
            choose(value)
            focus.activate()
        } label: {
            name(value)
                .font(.system(size: fitted ? 11 : fontSize, weight: .medium))
                .underline(keyboardFocused && selected)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: compact || fitted, vertical: true)
                .padding(.horizontal, fitted ? 6 : inset)
                .padding(.vertical, 4)
                .frame(minWidth: compact || fitted ? nil : 0, maxWidth: fitted ? nil : .infinity,
                       minHeight: fitted ? 22 : compact ? 24 : 26, maxHeight: .infinity)
                .foregroundStyle(selected || contrast == .increased ? Color.primary : palette.dim)
                .background {
                    RoundedRectangle(cornerRadius: fitted ? 5 : 6)
                        .fill(selected ? active : Color.primary.opacity(hovered == value ? 0.06 : 0))
                        .shadow(color: .black.opacity(selected ? 0.14 : 0), radius: 1.5, y: 1)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hovered = $0 ? value : nil }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier(value))
    }
}

public struct SettingsView: View {
    @Binding var settings: AppSettings
    // The AppKit host has no SwiftUI scene. Deep links write the same defaults key.
    @AppStorage(SettingsSection.selectionDefaultsKey) private var selectedSection: SettingsSection = .general

    #if COPYFROST_LOGS
    private var makeLogsViewModel: @MainActor () -> LogsViewModel? = { nil }
    #endif

    private let makePermissionsViewModel: @MainActor () -> PermissionsViewModel?

    private let onLimitChange: ((Int) -> Void)?
    private let onReset: (() -> Void)?
    @State private var recordingAccess: Bool?
    private let onRequestRecordingAccess: (() -> Void)?
    private let recordingAccessGranted: @MainActor () -> Bool
    @State private var canPaste: Bool
    private let pasteAccessGranted: @MainActor () -> Bool
    private let onOpenHistory: (() -> Void)?
    private let onPreviewTransforms: (() -> Void)?
    private let onPreviewFilter: (@MainActor (String) -> Void)?
    private let onOpenQuickStrip: (() -> Void)?
    private let onRestoreSize: (() -> Void)?
    private let onReviewTerminal: (() -> Void)?
    private let onSetup: (() -> Void)?
    private let onUpdates: (() -> Void)?
    private let onAbout: (() -> Void)?
    private let cleanup: HistoryCleanupController?
    private let savesCopies: Bool
    private let historyFull: Bool
    private let limitReceipt: String?
    private let historyCounts: ClipStore.CapacityCounts?
    private let hidesCustomNames: Bool
    private let language: AppLanguageModel?
    public nonisolated static func hasPart(_ id: String, in section: SettingsSection) -> Bool {
        SettingsPart.slugs(for: section).contains(id)
    }

    public static let navigate = Notification.Name("CopyFrost.SettingsDestination")

    public static func reveal(_ id: String) {
        NotificationCenter.default.post(name: navigate, object: id)
    }

    @Binding private var transforms: TransformConfig
    let contentBlocked: Bool

    public init(settings: Binding<AppSettings>,
                makePermissionsViewModel: @escaping @MainActor () -> PermissionsViewModel? = { nil },
                transforms: Binding<TransformConfig> = .constant(.empty),
                onReviewTerminal: (() -> Void)? = nil,
                onLimitChange: ((Int) -> Void)? = nil,
                onReset: (() -> Void)? = nil,
                onRestoreSize: (() -> Void)? = nil,
                onOpenHistory: (() -> Void)? = nil,
                onPreviewTransforms: (() -> Void)? = nil,
                onPreviewFilter: (@MainActor (String) -> Void)? = nil,
                onOpenQuickStrip: (() -> Void)? = nil,
                recordingAccessGranted: @escaping @MainActor () -> Bool = { ScreenRecordingDetector().isScreenRecordingGranted() },
                onRequestRecordingAccess: (() -> Void)? = nil,
                pasteAccessGranted: @escaping @MainActor () -> Bool = { AccessibilityPermission.isGranted },
                contentBlocked: Bool = false, onSetup: (() -> Void)? = nil, onUpdates: (() -> Void)? = nil,
                onAbout: (() -> Void)? = nil,
                cleanup: HistoryCleanupController? = nil, savesCopies: Bool = false, historyFull: Bool = false,
                limitReceipt: String? = nil, historyCounts: ClipStore.CapacityCounts? = nil,
                hidesCustomNames: Bool = false, language: AppLanguageModel? = nil,
                initialPart: String? = nil) {
        self.language = language
        self.onSetup = onSetup
        self.onUpdates = onUpdates
        self.onAbout = onAbout
        self.cleanup = cleanup
        self.savesCopies = savesCopies
        self.historyFull = historyFull
        self.limitReceipt = limitReceipt
        self.historyCounts = historyCounts
        self.hidesCustomNames = hidesCustomNames
        self.onRequestRecordingAccess = onRequestRecordingAccess
        self.recordingAccessGranted = recordingAccessGranted
        self.pasteAccessGranted = pasteAccessGranted
        _canPaste = State(initialValue: pasteAccessGranted())
        self.contentBlocked = contentBlocked
        self._transforms = transforms
        self.onLimitChange = onLimitChange
        self.onReset = onReset
        self.onOpenHistory = onOpenHistory
        self.onPreviewTransforms = onPreviewTransforms
        self.onPreviewFilter = onPreviewFilter
        self.onOpenQuickStrip = onOpenQuickStrip
        self.onRestoreSize = onRestoreSize
        self.onReviewTerminal = onReviewTerminal
        self._settings = settings
        self.makePermissionsViewModel = makePermissionsViewModel
        if let initialPart {
            _parts = State(initialValue: SettingsPartSelection(section: selectedSection.availableSection,
                                                             initialPart: initialPart))
        }
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @FocusState private var focusedSection: SettingsSection?
    /// Asks the sidebar to take the keyboard focus once the section is open. The count lets the same section ask again.
    @State private var focusRequest = (section: SettingsSection.general, count: 0)
    @State private var partFocus = SettingsPartFocus()
    /// Counts the clicks on the heading's New button, which the pane below answers.
    @State private var headingRequest = 0
    /// The pane that opens its New editor as soon as it is in view.
    @State private var newEditor: SettingsSection?
    /// Whether the sidebar's focus came from the keyboard. A click shows no ring.
    @State private var keyboardFocus = false
    @FocusState private var headingActionFocused: Bool
    @State private var hoveredSection: SettingsSection?
    @State private var parts = SettingsPartSelection()
    @State private var search = SettingsSearch()
    @State private var destination: SettingsSearch.Item?
    @State private var matchedHeading: String?

    #if COPYFROST_LOGS
    /// Not a parameter of `init`, because a parameter can't depend on the build.
    public func logs(_ make: @escaping @MainActor () -> LogsViewModel?) -> Self {
        var view = self
        view.makeLogsViewModel = make
        return view
    }

    func logsModel(in section: SettingsSection) -> LogsViewModel? {
        section == .logs && !contentBlocked ? makeLogsViewModel() : nil
    }
    #endif

    /// Logs and Clean Up History have an action in their own heading.
    private func hasOwnHeading(_ section: SettingsSection) -> Bool {
        #if COPYFROST_LOGS
        if logsModel(in: section) != nil { return true }
        #endif
        return section == .cleanup
    }

    /// Filter and transform names search may match. None while masked, locked or recording.
    var searchNames: [SettingsSection: [String]] {
        guard !contentBlocked, !hidesCustomNames else { return [:] }
        return [.filters: settings.customHistoryFilters.map(\.name), .transforms: transforms.recipes.map(\.name)]
    }

    func aboutAction(in section: SettingsSection) -> (() -> Void)? {
        section == .general ? onAbout : nil
    }

    public var body: some View {
        let selection = selectedSection.availableSection
        let part = parts.current(in: selection)
        GeometryReader { geometry in
            let compact = geometry.size.height < 540 || geometry.size.width <= 820
            HStack(spacing: 0) {
                sidebar(compact: compact)
                    .frame(width: SettingsLayout.sidebar(compact: compact))
                    .background(sidebarColor)
                    .overlay(alignment: .trailing) { Divider() }
                VStack(alignment: .leading, spacing: 0) {
                    if !hasOwnHeading(selection) {
                        heading(selection, part: part, compact: compact)
                    }
                    page(selection, part: part)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .defaultFocus($focusedSection, selection)
        .onChange(of: pastes) { _, _ in
            if search.isSearching { updateSearch(search.query) }
        }
        .onChange(of: searchNames) { _, _ in
            if search.isSearching { updateSearch(search.query) }
        }
        .onReceive(NotificationCenter.default.publisher(for: Self.navigate)) { notice in
            guard let id = notice.object as? String else { return }
            if let part = SettingsPart.link(id) {
                showPart(part)
            } else if let item = SettingsSearch.catalog.first(where: { $0.id == id }) {
                showResult(item)
            }
        }
        .onChange(of: selection) { _, section in
            if !search.query.isEmpty { cancelSearch() }
            if destination?.section != section { destination = nil }
            if let focus = section.sidebarFocus(previous: focusedSection) { focusedSection = focus }
        }
        .task(id: selection) {
            refreshRecordingAccess()
            refreshPasteAccess()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshRecordingAccess()
            refreshPasteAccess()
        }
        .onChange(of: focusRequest.count) { focusedSection = focusRequest.section }
        .onChange(of: focusedSection) { _, section in keyboardFocus = section != nil && Self.pressingKey }
        .background { WindowPlate() }
        .plateTitleBar()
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

    /// The answer can come from System Settings while this window stays open.
    private func refreshPasteAccess() {
        let granted = pasteAccessGranted()
        if granted != canPaste { canPaste = granted }
    }

    private func refreshRecordingAccess() {
        guard selectedSection == .security || selectedSection == .permissions else { return }
        recordingAccess = recordingAccessGranted()
    }

    private static var pressingKey: Bool { NSApp.currentEvent?.type == .keyDown }

    private var dark: Bool {
        settings.appAppearance == .dark || (settings.appAppearance == .system && colorScheme == .dark)
    }

    private var sidebarColor: Color {
        if contrast == .increased { return Color(nsColor: .windowBackgroundColor) }
        return dark ? Color(red: 48/255, green: 48/255, blue: 53/255)
                    : Color(red: 232/255, green: 232/255, blue: 237/255)
    }

    private func heading(_ section: SettingsSection, part: SettingsPart?, compact: Bool) -> some View {
        let available = section == .transforms && !contentBlocked
        let pinned = available && part?.slug == "pinned"
        let note = headingNote(section, part: part?.slug)
        let title = Text(section.title)
            .font(.system(size: 18, weight: .semibold))
            .tracking(-0.36)
            .accessibilityAddTraits(.isHeader)
        return VStack(alignment: .leading, spacing: compact ? 8 : (pinned ? 11 : 13)) {
            HStack(spacing: note == nil ? nil : 14) {
                if let note {
                    VStack(alignment: .leading, spacing: 5) {
                        title
                        Text(note)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier(pinned ? "activity.transforms.pinnedHint" : "")
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    if section != .activities {
                        LibrarySelectionView.addButton(for: pinned ? .transforms : .filters) { headingRequest += 1 }
                    }
                } else {
                    title
                    #if DEBUG && COPYFROST_TELEMETRY
                    if section == .telemetry {
                        SettingsBadge(text: "Debug", color: .orange)
                            .accessibilityIdentifier("settings.debugBadge")
                    }
                    #endif
                    #if DEBUG && COPYFROST_LOGS
                    if section == .logs { DebugPreviewBadge() }
                    #endif
                    Spacer()
                    #if COPYFROST_NEW_TRANSFORM
                    if available && part?.slug != "recipes" {
                        TransformsSettingsPane.newButton(primary: true, compact: false) { headingRequest += 1 }
                    }
                    #endif
                }
                if let onAbout = aboutAction(in: section) {
                    Button(action: onAbout) { Text("About CopyFrost").underline(headingActionFocused) }
                        .buttonStyle(ReviewButtonStyle(.settingsSmall))
                        .focused($headingActionFocused)
                        .focusEffectDisabled()
                        .accessibilityIdentifier("settings.about")
                } else if section == .view, let onOpenHistory {
                    Button(action: onOpenHistory) { Text("Open History").underline(headingActionFocused) }
                        .buttonStyle(ReviewButtonStyle(.settingsRow))
                        .focused($headingActionFocused)
                        .focusEffectDisabled()
                        .accessibilityIdentifier("settings.openHistory")
                }
            }
            // Recipes has no button here. Keep its tabs level with the others.
            .frame(minHeight: section == .transforms ? 28 : nil)
            if let part {
                SettingsPartBar(selection: part, focus: partFocus, choose: showPart)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, compact ? 11 : (note != nil ? 19 : 15))
    }

    /// The line under the window heading. Nil where the pane has none or its content is hidden.
    func headingNote(_ section: SettingsSection, part: String?) -> String? {
        guard !contentBlocked else { return nil }
        switch section {
        case .activities: return LibrarySelectionView.activitiesHint
        case .filters: return LibrarySelectionView.filtersHint
        case .transforms where part == "pinned": return LibrarySelectionView.pinnedHint
        default: return nil
        }
    }

    private func page(_ section: SettingsSection, part: SettingsPart?) -> some View {
        ScrollViewReader { reader in
            detail(for: section)
                .id(part?.id ?? section.id)
                .font(.system(size: 12.5))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .environment(\.settingsPart, part?.slug)
                .environment(\.settingsSearchTarget, destination)
                .onPreferenceChange(SettingsSearchAnchor.self) { matchedHeading = $0 }
                .onChange(of: matchedHeading) { _, heading in
                    if let heading, destination?.targets(heading) == true {
                        reader.scrollTo(heading, anchor: .top)
                    }
                }
        }
    }

    private var pastes: Bool { settings.pastes(allowed: canPaste) }

    private func updateSearch(_ text: String) {
        destination = nil
        var unavailable: Set<String> = []
        if onReset == nil { unavailable.insert("general.reset") }
        if cleanup == nil {
            unavailable.formUnion(["cleanup.clean", "cleanup.types", "cleanup.text", "cleanup.clear"])
        }
        if onRestoreSize == nil { unavailable.insert("view.restore") }
        if onOpenHistory == nil { unavailable.insert("view.open") }
        search.update(text, excluding: unavailable, autoPasteEnabled: pastes,
                      names: searchNames)
    }

    private func cancelSearch() {
        updateSearch("")
        focus(selectedSection.availableSection)
    }

    private func showResult(_ item: SettingsSearch.Item) {
        search.update("")
        if let part = item.part { parts.select(part) }
        destination = item
        selectedSection = item.section
        focus(item.section)
        if !contentBlocked, SettingsRoute.opensEditor(item.id) { newEditor = item.section }
    }

    private func showPart(_ part: SettingsPart) {
        updateSearch("")
        parts.select(part)
        if selectedSection != part.section { selectedSection = part.section }
    }

    private func chooseSection(_ section: SettingsSection) {
        updateSearch("")
        selectedSection = section
        focus(section)
    }

    /// Outside a search only the open section takes focus. Moving within the sidebar has to happen together with the
    /// selection, and coming from a tab only works once the section is open, so the focus is set at both times.
    /// Missing either one leaves the keyboard in the search field.
    private func focus(_ section: SettingsSection) {
        focusedSection = section
        focusRequest = (section, focusRequest.count + 1)
    }

    private func submitSearch() {
        if let item = search.selected {
            showResult(item)
        } else if let section = search.selectedSection {
            chooseSection(section)
        }
    }

    private func sidebar(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            SettingsSearchBar(query: search.query, update: updateSearch, move: { search.move($0) },
                              submit: submitSearch,
                              cancel: cancelSearch, windowClosed: {
                                  // AppKit reuses the same hosting controller after close.
                                  parts = SettingsPartSelection()
                                  destination = nil
                              }, focusSection: {
                                  guard let section = search.selectedSection else { return false }
                                  focusedSection = section
                                  return true
                              })
            if search.isSearching {
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            SettingsSearchResults(search: search, choose: showResult)
                            if !search.sections.isEmpty {
                                if !search.results.isEmpty { Divider().padding(.top, 7).padding(.bottom, 8) }
                                sectionButtons(compact: compact)
                            }
                        }
                    }
                    .onChange(of: focusedSection?.id ?? search.selected?.id ?? search.selectedSection?.id) { _, id in
                        if let id { reader.scrollTo(id) }
                    }
                }
                .onExitCommand(perform: cancelSearch)
            } else {
                sectionButtons(compact: compact)
                Spacer(minLength: 0)
            }
            Text("CopyFrost · Local history")
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
                .padding(.horizontal, 7)
        }
        .padding(.horizontal, 10)
        .padding(.top, compact ? 9 : 12)
        .padding(.bottom, compact ? 9 : 16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Settings sections")
    }

    private func sectionButtons(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(search.sections) { section in
                let target = search.isSearching ? focusedSection ?? search.selectedSection : nil
                let selected = section == (target ?? selectedSection.availableSection)
                let focused = keyboardFocus && focusedSection == section
                Button {
                    keyboardFocus = Self.pressingKey
                    chooseSection(section)
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: section.sidebarImage)
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 22, height: 22)
                            .foregroundStyle(.white)
                            .background(section.tint.gradient, in: RoundedRectangle(cornerRadius: 5.5))
                            .shadow(color: .black.opacity(0.12), radius: 1, y: 1)
                            .accessibilityHidden(true)
                        Text(section.title)
                            .font(.system(size: SettingsLayout.sidebarFontSize, weight: .medium))
                            .underline(focused && !selected)
                    }
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: compact ? 28 : 36, alignment: .leading)
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .background {
                        let tint = contrast == .increased ? Color.accentColor
                            : StripColors.peekLine(dark ? .dark : .light)
                        RoundedRectangle(cornerRadius: 7)
                            .fill(selected ? tint : Color.primary.opacity(focused || hoveredSection == section ? 0.07 : 0))
                        // Inside the row, so the search results' scroll view cannot clip it.
                        if focused {
                            RoundedRectangle(cornerRadius: 5)
                                .strokeBorder(selected ? Color.white : Color.primary, lineWidth: 2)
                                .padding(2)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(search.isSearching || section == selectedSection.availableSection, interactions: .edit)
                .focused($focusedSection, equals: section)
                .focusEffectDisabled()
                .onKeyPress(keys: [.return, .space], phases: .down) { key in
                    guard focusedSection == section,
                          key.modifiers.intersection([.command, .option, .shift, .control]).isEmpty
                    else { return .ignored }
                    chooseSection(section)
                    return .handled
                }
                .onHover { hoveredSection = $0 ? section : nil }
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("settings.section." + section.id)
                .id(section.id)
            }
        }
        .onMoveCommand { direction in
            if search.isSearching {
                guard direction == .up || direction == .down,
                      let current = focusedSection ?? search.selectedSection,
                      let next = search.moveInSidebar(from: current, offset: direction == .up ? -1 : 1)
                else { return }
                focusedSection = next
                return
            }
            if direction == .right, parts.current(in: selectedSection.availableSection) != nil {
                partFocus.activate()
                return
            }
            guard direction == .up || direction == .down,
                  let next = selectedSection.adjacent(offset: direction == .up ? -1 : 1)
            else { return }
            updateSearch("")
            selectedSection = next
            focus(next)
        }
    }

    func libraryPane(for section: SettingsSection) -> LibrarySettingsPane? {
        guard !contentBlocked else { return nil }
        let mode: ActivitySelectionPane.Mode
        switch section {
        case .activities: mode = .activities
        case .filters: mode = .filters
        case .transforms: mode = .transforms
        default: return nil
        }
        return LibrarySettingsPane(settings: $settings, transforms: $transforms, mode: mode, pastes: pastes,
                                   onReviewTerminal: onReviewTerminal, onOpenHistory: onOpenHistory,
                                   onPreviewTransforms: onPreviewTransforms, onPreviewFilter: onPreviewFilter,
                                   headingRequest: headingRequest,
                                   opensEditor: Binding(get: { newEditor == section },
                                                        set: { if !$0 { newEditor = nil } }))
    }

    @MainActor @ViewBuilder
    func detail(for section: SettingsSection) -> some View {
        switch section {
        case .general, .sync:
            GeneralTab(settings: $settings, contentBlocked: contentBlocked, onReset: onReset,
                       onSetup: onSetup, onUpdates: onUpdates, language: language)
        case .view:
            ViewTab(settings: $settings, onRestoreSize: onRestoreSize, onOpenHistory: onOpenHistory,
                    onOpenQuickStrip: onOpenQuickStrip, canPaste: canPaste)
        case .capture:
            CaptureTab(settings: $settings, onLimitChange: onLimitChange,
                       onCleanup: cleanup == nil ? nil : { SettingsRoute.cleanUpHistory.reveal() },
                       historyFull: historyFull, limitReceipt: limitReceipt, historyCounts: historyCounts,
                       blocked: contentBlocked)
        case .cleanup:
            if let cleanup {
                HistoryCleanupPane(controller: cleanup, historyFull: historyFull, savesCopies: savesCopies)
            } else {
                ContentUnavailableView("History unavailable", systemImage: "trash")
            }
        case .security: SecurityTab(settings: $settings, recordingAccess: recordingAccess)
        case .keyboard: KeyboardTab(settings: $settings, canPaste: canPaste)
        case .activities, .filters, .transforms:
            if let library = libraryPane(for: section) {
                library
            } else {
                ContentUnavailableView("Settings are hidden", systemImage: "lock",
                                       description: Text("Unlock CopyFrost or turn off masking to review these settings."))
            }
        #if DEBUG && COPYFROST_TELEMETRY
        case .telemetry: DebugUsagePane()
        #endif
        case .permissions:
            if let viewModel = makePermissionsViewModel() {
                PermissionsTab(settings: $settings, viewModel: viewModel, recordingAccess: recordingAccess,
                               onRequestRecordingAccess: recordingRequest)
            } else {
                ContentUnavailableView("Permissions unavailable", systemImage: "checkmark.shield")
            }
        #if COPYFROST_LOGS
        case .logs:
            if contentBlocked {
                ContentUnavailableView("Logs are hidden", systemImage: "lock",
                                       description: Text("Unlock CopyFrost or turn off masking to review activity."))
            } else if let logs = logsModel(in: section) {
                LogsTab(viewModel: logs)
            } else {
                ContentUnavailableView("Logs unavailable", systemImage: "list.bullet.rectangle")
            }
        #endif
        }
    }
}

struct GeneralTab: View {
    @Environment(\.paperNestPalette) private var palette
    @Binding var settings: AppSettings
    let contentBlocked: Bool
    let onReset: (() -> Void)?
    var onSetup: (() -> Void)? = nil
    var onUpdates: (() -> Void)? = nil
    var language: AppLanguageModel? = nil
    @Environment(\.settingsPart) private var part

    var body: some View {
        SettingsPage {
            if part == nil || part == "setup" { setup }
            if part == nil || part == "startup" { startup }
            if part == nil || part == "delivery" { delivery }
            if part == nil || part == "reset" { reset }
        }
    }

    @ViewBuilder private var setup: some View {
        SettingsGroup(String(localized: "Get started"), compact: true) {
            if let language { LanguageRows(model: language) }
            if let onSetup {
                SettingsRow(String(localized: "Set up CopyFrost"),
                            note: String(localized: "Review activities, layout and privacy choices.")) {
                    Button(settings.setupState == .finished ? String(localized: "Set Up CopyFrost…") : String(localized: "Continue setup…"),
                           action: onSetup)
                        .buttonStyle(ReviewButtonStyle(.settingsRow))
                        .accessibilityIdentifier("general.setup")
                }
            }
            if let onUpdates {
                SettingsRow(String(localized: "What’s New"), note: String(localized: "Watch the feature tour again at any time.")) {
                    Button("View slides…", action: onUpdates)
                        .buttonStyle(ReviewButtonStyle(.settingsRow))
                        .accessibilityIdentifier("general.updates")
                }
            }
            SettingsSwitch(String(localized: "Show What’s New after updates"), isOn: $settings.showUpdateNotesOnLaunch)
                .accessibilityIdentifier("general.showUpdates")
        }
        .modifier(SettingsSearchDestination(heading: String(localized: "Setup & updates")))
        let labels = activityLabels
        SettingsGroup(String(localized: "Activity sets"), compact: true) {
            activityLink(String(localized: "History filters"), label: labels.filters, destination: "filters.multiple")
            activityLink(String(localized: "Pinned transforms"), label: labels.transforms, destination: "transforms.pinned")
            let title = String(localized: "Browse built-in activities")
            let link = activitiesLink
            SettingsRow(title) {
                Button { SettingsView.reveal("activities.sets") } label: {
                    Text(verbatim: link)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 230, alignment: .trailing)
                }
                .buttonStyle(.link)
                .accessibilityLabel(title)
                .accessibilityValue(Text(verbatim: activityValue(link)))
                .accessibilityIdentifier("general.activities")
            }
        }
        ExportSettingsGroup(settings: $settings)
    }

    var activitiesLink: String { String(localized: "Activity sets…") }

    func activityValue(_ label: String) -> String { contentBlocked ? "" : label }

    var activityLabels: (filters: String, transforms: String) {
        guard !contentBlocked else { return (String(localized: "Filters"), String(localized: "Transforms")) }
        let selections = settings.activitySelections
        let catalog = PaperNestCatalog.make(available: [])
        func name(_ id: String, hasCustom: Bool) -> String {
            if id == "custom", hasCustom { return String(localized: "Custom") }
            return catalog.activity(id)?.choice.name ?? String(localized: "Unavailable set")
        }
        return (name(selections.filters, hasCustom: selections.customFilters != nil),
                name(selections.transforms, hasCustom: selections.customTransforms != nil))
    }

    private func activityLink(_ title: String, label: String, destination: String) -> some View {
        SettingsRow(title) {
            Button { SettingsView.reveal(destination) } label: {
                HStack(spacing: 6) {
                    Text(label)
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
            }
            .buttonStyle(ReviewButtonStyle(.settingsRow))
            .accessibilityLabel(title)
            .accessibilityValue(Text(verbatim: activityValue(label)))
            .accessibilityIdentifier("general." + destination)
        }
    }

    @ViewBuilder private var startup: some View {
        SettingsGroup(String(localized: "General")) {
            SettingsSwitch(String(localized: "Launch CopyFrost at login"), isOn: $settings.launchAtLogin)
            SettingsSwitch(String(localized: "Animate the menu icon on copy"), isOn: $settings.captureAnimationEnabled)
                .accessibilityIdentifier("general.animate")
            if CaptureAnimationCategoryList.controlsEnabled(settings) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .leading), count: 2),
                          alignment: .leading, spacing: 4) {
                    ForEach(CaptureAnimationCategoryList.displayTypes, id: \.self) { type in
                        Toggle(isOn: categoryToggleBinding($settings.captureAnimationCategories, type)) {
                            Text(CaptureAnimationCategoryList.settingsLabel(for: type)).padding(.leading, 2)
                        }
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
    }

    @ViewBuilder private var delivery: some View {
        #if COPYFROST_AUTO_PASTE
        SettingsGroup(String(localized: "After pasting")) {
            SettingsSwitch(String(localized: "Move pasted items below pins"),
                           note: String(localized: "After CopyFrost sends the Paste command, restart the saved lifetime when known, including for Secrets. Pins keep their positions and deadlines."),
                           isOn: $settings.promoteAfterPaste)
        }
        #endif
        SettingsGroup(String(localized: "Menu bar")) {
            SettingsRow(String(localized: "Recent items"),
                        note: String(localized: "Pinned clips come first and count toward the 0–15 limit. Set 0 to hide previews. The default is 5.")) {
                MenuField(String(localized: "Recent items"), selection: $settings.menuRecentItemCount,
                          choices: AppSettings.menuRecentItemRange.map { ($0, String($0)) })
                    .accessibilityIdentifier("general.recent")
            }
        }
        SettingsGroup(String(localized: "When I pick an item")) {
            #if COPYFROST_AUTO_PASTE
            SettingsRadioGroup(title: String(localized: "When I pick an item"), selection: $settings.autoPasteEnabled,
                               choices: SettingsChoices.delivery, titleWeight: .regular)
            #endif
            SettingsRow(String(localized: "Clicking a row"), note: settings.pastes(allowed: true)
                        ? String(localized: "Choose Paste button or Paste on click separately for History and the menu.")
                        : String(localized: "Choose Copy button or Copy on click separately for History and the menu.")) {
                Button("Row actions…") { SettingsView.reveal("view.actions") }
                    .buttonStyle(ReviewButtonStyle(.settingsSmall))
                    .accessibilityIdentifier("general.rowActions")
            }
        }
    }

    @ViewBuilder private var reset: some View {
        SettingsGroup(String(localized: "Updates and notifications")) {
            SettingsRow(String(localized: "Muted advisories"), note: settings.suppressedNotices.isEmpty
                        ? String(localized: "None. Permission and key warnings cannot be muted.")
                        : String(localized: "Show all previously dismissed advisories again.")) {
                Button("Show again") { settings.suppressedNotices.removeAll() }
                    .buttonStyle(ReviewButtonStyle(.settingsSmall))
                    .disabled(settings.suppressedNotices.isEmpty)
                    .accessibilityIdentifier("general.unmute")
            }
        }
        if let onReset {
            SettingsGroup(String(localized: "Reset")) {
                SettingsRow(String(localized: "Restore all preferences"), note: String(localized: "Keep history, pins and saved transforms.")) {
                    Button(role: .destructive, action: onReset) {
                        Text("Reset All Settings…").foregroundStyle(palette.danger)
                    }
                    .buttonStyle(ReviewButtonStyle(.settingsSmall))
                    .accessibilityIdentifier("general.reset")
                }
            }
        }
    }
}

private struct KeyboardTab: View {
    @Binding var settings: AppSettings
    let canPaste: Bool
    @Environment(\.settingsPart) private var part

    var body: some View {
        SettingsPage {
            if part == nil || part == "keys" {
                SettingsGroup(String(localized: "Global shortcuts"),
                              note: String(localized: "Select a keycap and press your preferred combination."), compact: true) {
                    SettingsRow(GlobalHotkey.title(.showHistory)) {
                        GlobalShortcutControl(name: .showHistory, history: settings.shortcuts)
                            .accessibilityIdentifier("keyboard.showHistory")
                    }
                    SettingsRow(GlobalHotkey.title(.panicLock)) {
                        GlobalShortcutControl(name: .panicLock, history: settings.shortcuts)
                            .accessibilityIdentifier("keyboard.panicLock")
                    }
                }
            }
            LocalShortcutSettings(preferences: $settings.shortcuts,
                                  peekEnabled: HistoryLayoutChoice(settings) != .side,
                                  autoPasteEnabled: settings.pastes(allowed: canPaste))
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
