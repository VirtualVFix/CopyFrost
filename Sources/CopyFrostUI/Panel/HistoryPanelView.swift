// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import AppKit
import CopyFrostCore

public extension Notification.Name {
    /// Post on the main thread with the visible PanelWindow as the object, or nil for a single panel.
    static let copyFrostShowViewOptions = Notification.Name("ai.copyfrost.history.showViewOptions")
    static let copyFrostFocusSearch = Notification.Name("ai.copyfrost.history.focusSearch")
}

enum HistoryPanelRequest: Equatable {
    case focusSearch, showViewOptions

    func allowed(visible: Bool, locked: Bool, editing: Bool, masked: Bool) -> Bool {
        visible && !locked && !editing && (!masked || self == .showViewOptions)
    }
}

@MainActor
enum HistoryFooterAction {
    case pin, delete, more

    func isVisible(in model: HistoryPanelViewModel) -> Bool {
        switch self {
        case .pin: !model.isMaskedForRecording && model.rows.first { $0.id == model.selectedID }?.isDamaged != true
        case .delete: !model.isMaskedForRecording && model.settings.previewPaneEnabled
        case .more: !model.isMaskedForRecording || model.settings.historyRowButtons[.more]
        }
    }

    func permits(_ target: RowActionTarget, in model: HistoryPanelViewModel, editing: Bool, blocked: Bool) -> Bool {
        !editing && !blocked && !model.isAuthenticating && model.displayMode == .full &&
            model.loadState == .loaded && isVisible(in: model) &&
            model.selectedID == target.id && model.permits(target)
    }
}

/// A retained hosting view can remain mounted while its panel is ordered out.
@MainActor
private final class HistoryWindowAnchor {
    weak var view: NSView?
    var panel: PanelWindow? { view?.window as? PanelWindow }
}

private struct HistoryWindowReader: NSViewRepresentable {
    let anchor: HistoryWindowAnchor

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { anchor.view = view }
}

public struct HistoryPanelView: View {
    @ObservedObject var viewModel: HistoryPanelViewModel
    @State private var showViewOptions = false
    @State private var stripOptions = StripOptionsPresentation()
    @State private var keyMonitor: Any?
    @State private var stripFocus: StripKeyboardFocus?
    @State private var peekTabStops: [PeekTabStop] = []
    @State private var peekTabEntry: UUID?
    @StateObject private var drag = ClipReorder()
    @StateObject private var previewController: PreviewController
    // The initial list uses 45% of the standard preview window. A saved divider stays in points.
    @AppStorage(PanelWindow.splitKey) private var splitWidth = Double(QuickStripView.fullWithPaneSize.width) * 0.45
    @State private var splitDrag: HistoryDivider.Drag?
    @FocusState private var searchFocused: Bool
    @State private var confirmationSheet = RowConfirmationSheet()
    @State private var awaitingInitialSearchFocus: Bool
    @FocusState private var categoryFocus: HistoryFilterFocus?
    @State private var windowAnchor = HistoryWindowAnchor()
    @State private var pendingRequest: HistoryPanelRequest?
    @State private var listHeight: CGFloat = 0
    @State private var footerWidth: CGFloat = 0
    /// The selected row's on-screen frame, fed by SelectedRowFrameKey, used only to
    /// place the ⌘. NSMenu. nil when no row is selected or the selected row is
    /// scrolled out of the lazy list; the presenter falls back to a header-relative point.
    @State private var selectedRowFrame: CGRect?
    @State private var headerThumbnail: LoadedThumbnail?

    private let mediaThumbnailProvider: (@MainActor (UUID) async -> NSImage?)?
    private let openSettings: (@MainActor (SettingsRoute) -> Void)?
    private let appearanceControl: (@MainActor (Binding<AppSettings>) -> AnyView)?

    public init(viewModel: HistoryPanelViewModel,
                mediaThumbnailProvider: (@MainActor (UUID) async -> NSImage?)? = nil,
                previewController: PreviewController? = nil,
                openSettings: (@MainActor (SettingsRoute) -> Void)? = nil,
                appearanceControl: (@MainActor (Binding<AppSettings>) -> AnyView)? = nil) {
        _previewController = StateObject(wrappedValue: previewController ?? PreviewController())
        _awaitingInitialSearchFocus = State(initialValue: !viewModel.searchText.isEmpty)
        self.viewModel = viewModel
        self.mediaThumbnailProvider = mediaThumbnailProvider
        self.openSettings = openSettings
        self.appearanceControl = appearanceControl
    }

    public var body: some View {
        // Keep the editor and event monitor alive across strip and full layout changes.
        ZStack {
            if viewModel.isLocked {
                VStack(spacing: 0) {
                    RecordingWarning(detected: viewModel.isRecordingDetected, masked: false)
                    LockView(viewModel: viewModel)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { HistorySurface() }
                .modifier(HistoryInk())
            } else {
                switch viewModel.displayMode {
                case .strip:
                    QuickStripView(viewModel: viewModel, drag: drag, previewController: previewController,
                                   editing: previewController.isEditing,
                                   panelOptions: $stripOptions,
                                   onCustomExpiration: { previewController.chooseExpiration(for: $0) },
                                   onNumberedShortcuts: openSettings.map { open in { open(.numberedShortcuts) } })
                case .full:
                    fullBody
                }
            }
        }
        .background(HistoryWindowReader(anchor: windowAnchor).allowsHitTesting(false))
        .onReceive(NotificationCenter.default.publisher(for: .copyFrostFocusSearch)) { notification in
            request(.focusSearch, sender: notification.object)
        }
        .onReceive(NotificationCenter.default.publisher(for: .copyFrostShowViewOptions)) { notification in
            request(.showViewOptions, sender: notification.object)
        }
        .onAppear {
            previewController.bind(to: viewModel)
            if let mediaThumbnailProvider, viewModel.mediaThumbnail == nil {
                viewModel.mediaThumbnail = { await mediaThumbnailProvider($0.id) }
            }
            viewModel.onAppear()
            installKeyMonitor()
        }
        .onDisappear { clearPresentation(); removeKeyMonitor(); previewController.dismiss() }
        .onChange(of: PreviewIdentity.selected(in: viewModel)) { _, _ in previewController.reconcile() }
        .onChange(of: viewModel.isPanelHidden) { _, hidden in if hidden { clearPresentation(); previewController.dismiss() } }
        .onChange(of: viewModel.isLocked) { _, locked in if locked { clearPresentation(); previewController.dismiss() } }
        .onChange(of: viewModel.isMaskedForRecording) { _, masked in
            if masked { clearPresentation() }
            previewController.dismiss()
        }
        .onChange(of: viewModel.selectedID) { _, _ in previewController.reconcile() }
        .onChange(of: viewModel.pendingConfirmation) { _, question in
            confirmationSheet.show(question, over: windowAnchor.panel, in: viewModel, onClose: focusList)
        }
        .onChange(of: viewModel.peekedID) { _, _ in previewController.reconcile() }
        .onChange(of: viewModel.displayMode) { before, mode in
            if before == .strip { stripOptions = StripOptionsPresentation() }
            if mode == .strip {
                clearPresentation()
            } else if before == .strip, viewModel.peekedID != nil, !previewController.isEditing,
                      viewModel.transformMenuRequest == nil {
                viewModel.closePeek()
                if paneOn, let row = selectedRow, row.isAvailable, viewModel.permits(viewModel.actionTarget(for: row)) {
                    viewModel.loadDetail(for: row.id)
                }
            }
            previewController.reconcile()
        }
        .onChange(of: viewModel.settings.previewPaneEnabled) { _, _ in previewController.reconcile() }
        .onChange(of: previewController.isEditing) { _, editing in
            if editing { clearPresentation() }
        }
        .sheet(item: $previewController.expirationTarget) { target in
            CustomExpirationPicker(label: Self.selectedItem, initial: .weeks(2)) {
                previewController.applyExpiration($0, to: target)
            }
            .background(ProtectedWindowAttachment())
        }
        .question(isPresented: $previewController.confirmDiscard,
                  while: previewController.$confirmDiscard.eraseToAnyPublisher(),
                  ask: { Self.discardQuestion },
                  onConfirm: { previewController.dismiss() })
        .onPreferenceChange(SelectedRowFrameKey.self) { selectedRowFrame = $0 }
        .onPreferenceChange(StripKeyboardFocus.self) { stripFocus = $0 }
        .onPreferenceChange(PeekTabStop.self) { peekTabStops = $0 }
        .onPreferenceChange(LoadedThumbnailKey.self) { headerThumbnail = $0 }
        .paperNestAppearance(viewModel.settings.appAppearance)
    }

    // These stand outside the body, which is too long for the type checker with them.
    private static let selectedItem = String(localized: "Selected item")
    private static var discardQuestion: NSAlert {
        let discard = String(localized: "Discard changes")
        return .question(String(localized: "Discard your changes?"), String(localized: "The stored item is unchanged."),
                         cancel: String(localized: "Keep editing"), choices: [discard], removing: discard)
    }

    private func clearPresentation() {
        peekTabEntry = nil
        viewModel.cancelTransformMenuRequest()
        stripFocus?.resign()
        stripFocus = nil
        splitDrag = nil
        pendingRequest = nil
        showViewOptions = false
        stripOptions = StripOptionsPresentation()
        searchFocused = false
        viewModel.cancelConfirmation()
        categoryFocus = nil
    }

    private func accepts(_ request: HistoryPanelRequest, in window: PanelWindow) -> Bool {
        request.allowed(visible: window.isVisible && !viewModel.isPanelHidden,
                        locked: viewModel.isLocked, editing: previewController.isEditing,
                        masked: viewModel.isMaskedForRecording) &&
            window.attachedSheet == nil && !viewModel.isAuthenticating && !drag.dragging
    }

    private func request(_ command: HistoryPanelRequest, sender: Any? = nil) {
        guard !stripOptions.isPresented, let window = windowAnchor.panel, accepts(command, in: window) else { return }
        if let sender {
            let target = sender as AnyObject
            guard target === window || target === viewModel else { return }
        }
        if command == .showViewOptions && (showViewOptions || pendingRequest == command) {
            pendingRequest = nil
            showViewOptions = false
            return
        }
        if viewModel.displayMode == .strip { viewModel.expandToFull() }
        categoryFocus = nil
        if command == .focusSearch { showViewOptions = false }
        pendingRequest = command
    }

    /// The search field and popover anchor exist only once the full header has mounted.
    private func applyPendingRequest() async {
        guard let command = pendingRequest else { return }
        await Task.yield()
        guard !Task.isCancelled, command == pendingRequest else { return }
        pendingRequest = nil
        guard let window = windowAnchor.panel, viewModel.displayMode == .full,
              accepts(command, in: window) else { return }
        if !window.isKeyWindow { window.makeKeyAndOrderFront(nil) }
        switch command {
        case .focusSearch: searchFocused = true
        case .showViewOptions: showViewOptions = true
        }
    }

    private func focusList() {
        searchFocused = false
        categoryFocus = nil
        if let panel = windowAnchor.panel, let editor = panel.firstResponder as? NSTextView, editor.isFieldEditor {
            panel.makeFirstResponder(nil)
        }
    }

    static func initialSearchSelection(query: String, current: NSRange) -> NSRange? {
        guard !query.isEmpty, current == NSRange(location: 0, length: query.utf16.count) else { return nil }
        return NSRange(location: query.utf16.count, length: 0)
    }

    private func searchFocusChanged(_ focused: Bool) {
        guard focused, awaitingInitialSearchFocus else { return }
        awaitingInitialSearchFocus = false
        // AppKit selects the entire prefilled query when it makes the field the
        // initial responder. Preserve explicit pointer and keyboard selections.
        guard let panel = windowAnchor.panel, panel.keyViewSelectionDirection == .directSelection,
              let editor = panel.firstResponder as? NSTextView, editor.isFieldEditor,
              !editor.hasMarkedText(), editor.string == viewModel.searchText,
              NSEvent.pressedMouseButtons == 0,
              let caret = Self.initialSearchSelection(query: editor.string, current: editor.selectedRange()) else { return }
        // Keep no String.Index across changes such as Clear or Reset Search.
        editor.setSelectedRange(caret)
    }

    private var fullBody: some View {
        VStack(spacing: 0) {
            searchHeader.task(id: pendingRequest) { await applyPendingRequest() }
            HistoryRule()
            aboveList
            listArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HistoryRule()
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { HistorySurface() }
        .modifier(HistoryInk())
    }

    /// Notices and filters between the search field and the list.
    @ViewBuilder var aboveList: some View {
        let notices = HistoryPanelNotices(viewModel: viewModel)
        if notices.layout.full || notices.layout.setup {
            notices
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .disabled(previewController.isEditing || drag.dragging)
        }
        recordingWarning
        if !viewModel.isMaskedForRecording {
            HistoryFilters(viewModel: viewModel, focus: $categoryFocus)
                .disabled(previewController.isEditing)
            HistoryRule()
        }
        NoticeSummary(entries: viewModel.listedNotices.map { NoticeEntry(notice: $0) },
                      concealed: viewModel.isMaskedForRecording,
                      onOpen: { viewModel.onNoticeOpen?($0) },
                      onAction: { viewModel.onNoticeAction?($0, $1) })
        // Without the filter bar the last notice would touch the first record.
        if viewModel.isMaskedForRecording { HistoryRule().padding(.top, HistoryNoticeLayout.spacing) }
    }

    private var recordingWarning: some View {
        var unmask: (() -> Void)?
        if !previewController.isEditing && viewModel.onTurnOffMasking != nil {
            unmask = { viewModel.turnOffMasking() }
        }
        return RecordingWarning(detected: viewModel.isRecordingDetected, masked: viewModel.isMaskedForRecording,
                                onSettings: previewController.isEditing ? nil : viewModel.onRecordingSettings,
                                onMaskingOff: unmask)
            .disabled(viewModel.isAuthenticating)
    }

    private var paneOn: Bool { viewModel.settings.previewPaneEnabled }

    /// Fill the list below the edited row. A short panel scrolls instead of squeezing the editor.
    static func editorHeight(list: CGFloat, row: CGFloat) -> CGFloat {
        max(320, list - row - 2)
    }

    static func listWidth(_ proposed: CGFloat, available: CGFloat) -> CGFloat {
        min(max(266, proposed), max(0, available - 300))
    }

    @ViewBuilder private var listArea: some View {
        if paneOn {
            GeometryReader { geo in
                let available = geo.size.width
                let width = Self.listWidth(splitDrag?.width ?? CGFloat(splitWidth), available: available)
                let commit: (CGFloat) -> Void = { proposed in
                    splitWidth = Double(Self.listWidth(proposed, available: available))
                }
                HStack(spacing: 0) {
                    historyList.frame(width: width)
                    HistoryRule().frame(width: 1)
                    Group {
                        if let row = selectedRow {
                            detail(for: row)
                        } else {
                            emptyPreview
                        }
                    }
                    .background { PaperNestFill(role: \.preview) }
                }
                .overlay(alignment: .leading) {
                    HistoryDivider(width: width, drag: $splitDrag, commit: commit)
                        .frame(width: 9, height: geo.size.height)
                        .focusable()
                        .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
                            guard splitDrag == nil,
                                  press.modifiers.intersection([.command, .option, .control, .shift]).isEmpty
                            else { return .ignored }
                            commit(width + (press.key == .rightArrow ? 10 : -10))
                            return .handled
                        }
                        .accessibilityElement()
                        .help("Drag the divider to resize the preview")
                        .accessibilityLabel("Resize preview")
                        .accessibilityValue("\(Int(width)) point list")
                        .accessibilityAdjustableAction { direction in
                            guard splitDrag == nil else { return }
                            commit(width + (direction == .increment ? 10 : -10))
                        }
                        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { note in
                            if note.object as? NSWindow === windowAnchor.panel { splitDrag = nil }
                        }
                        .onDisappear { splitDrag = nil }
                        .offset(x: width - 4)
                }
            }
        } else {
            historyList
        }
    }

    @ViewBuilder private var historyList: some View {
        if viewModel.rows.isEmpty { emptyState } else { rowList }
    }

    private func masked(_ row: HistoryRow) -> Bool {
        viewModel.isMaskedForRecording && !viewModel.isRevealed(row.id)
    }

    private func detail(for row: HistoryRow) -> some View {
        let hidden = masked(row)
        return DetailPaneView(detail: hidden ? nil : viewModel.detail, row: row,
                              isMaskedForRecording: hidden, fixedPaneWidth: false,
                              revealedText: hidden ? nil : viewModel.revealedContent[row.id],
                              fragments: hidden ? nil : viewModel.detailMaskFragments,
                              viewModel: viewModel, controller: previewController)
            .environment(\.rowThumbnail, hidden ? nil : headerThumbnail)
    }

    @ViewBuilder private var emptyState: some View {
        switch viewModel.loadState {
        case .loading:
            ProgressView("Loading history…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            HistoryEmptyState(icon: "exclamationmark.triangle", title: String(localized: "Couldn’t load history")) {
                Button("Try again") { Task { await viewModel.reload() } }
                    .buttonStyle(ReviewButtonStyle(primary: true))
            }
        case .loaded:
            let message = emptyMessage
            HistoryEmptyState(icon: hasSearchOrFilter ? "magnifyingglass" : "list.clipboard",
                              title: message.title, guidance: message.guidance) {
                if hasSearchOrFilter {
                    Button("Clear search and filters") {
                        viewModel.searchText = ""
                        viewModel.activeFilter = .all
                        searchFocused = true
                    }
                    .buttonStyle(ReviewButtonStyle(primary: true))
                    .accessibilityIdentifier("history.resetSearch")
                }
            }
        }
    }

    var emptyMessage: HistoryEmptyMessage {
        .make(filtered: hasSearchOrFilter,
              singleBestMatch: !viewModel.settings.allowMultipleFilterMatches && viewModel.activeFilter != .all,
              paused: viewModel.capturePaused, awaitingSetup: viewModel.awaitingSetup)
    }

    private var hasSearchOrFilter: Bool {
        viewModel.activeFilter != .all || !viewModel.searchText.isEmpty
    }

    var emptyPreview: EmptyHistoryPreview {
        let firstItem = viewModel.loadState == .loaded && viewModel.hasCurrentResults &&
            viewModel.rows.isEmpty && !hasSearchOrFilter && !viewModel.isMaskedForRecording
        return EmptyHistoryPreview(firstItem: firstItem, iconAppearance: viewModel.settings.iconAppearance)
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { event in
            let handled = MainActor.assumeIsolated {
                guard let window = windowAnchor.panel else { return false }
                if event.window !== window {
                    guard event.type == .keyDown, stripOptions.isPresented, window.attachedSheet == nil,
                          PanelWindow.keyWindowBelongsToPanel(event.window, panel: window) else { return false }
                }
                // Only the next forward Tab after keyboard expansion enters the peek.
                let entry = peekTabEntry
                if entry != nil { peekTabEntry = nil }
                guard event.type == .keyDown, viewModel.presentedTransformMenu == nil,
                      viewModel.pendingConfirmation == nil else { return false }
                let key = event.keyCode
                let flags = event.modifierFlags
                let characters = event.charactersIgnoringModifiers
                let editor = window.firstResponder as? NSTextView
                guard editor?.hasMarkedText() != true else { return false }
                let modifiers = flags.intersection([.command, .control, .option, .shift])
                switch stripOptions.route(key: key, characters: characters, modifiers: modifiers,
                                          preferences: viewModel.settings.shortcuts) {
                case .dismiss:
                    stripOptions.cancel()
                    return true
                case .focus(let option):
                    stripOptions.optionFocus?.wrappedValue = option
                    return true
                case .activate(let option):
                    if let option, !event.isARepeat {
                        stripOptions.isPresented = false
                        option.apply(to: viewModel)
                    }
                    return true
                case .blockMenuCommand: return true
                case .popover: return false
                case .history: break
                }
                if key == 53 && modifiers.isEmpty {
                    if window.cancelStripResize() { return true }
                    if splitDrag != nil {
                        splitDrag = nil
                        return true
                    }
                    if previewController.showingDetails {
                        previewController.showingDetails = false
                        return true
                    }
                    if showViewOptions {
                        showViewOptions = false
                        return true
                    }
                }
                if showViewOptions { return false }
                if previewController.isEditing {
                    // In a nonactivating panel the frontmost app may own the Edit menu.
                    if modifiers == .command, characters?.lowercased() == "a", let editor {
                        editor.selectAll(nil)
                        return true
                    }
                    guard let command = EditorCommand.resolve(key: key, characters: characters, modifiers: flags) else {
                        return false
                    }
                    switch command {
                    case .undo: previewController.undo()
                    case .redo: previewController.redo()
                    case .save: previewController.save()
                    case .cancel: previewController.requestClose()
                    }
                    return true
                }
                if searchFocused, modifiers == .command, characters?.lowercased() == "a",
                   let editor, editor.isFieldEditor {
                    editor.selectAll(nil)
                    return true
                }
                if key == 48, modifiers.isEmpty || modifiers == .shift,
                   !searchFocused, categoryFocus == nil, editor?.isEditable != true, editor?.isFieldEditor != true,
                   window.isKeyWindow, window.attachedSheet == nil,
                   !previewController.showingDetails, !drag.dragging, !viewModel.isLocked, !viewModel.isAuthenticating,
                   !viewModel.isMaskedForRecording, viewModel.hasCurrentResults,
                   let row = viewModel.peekedID, row == viewModel.selectedID,
                   let stop = PeekTabStop.destination(in: peekTabStops, row: row, current: stripFocus?.id,
                                                      entering: entry == row, backwards: modifiers == .shift) {
                    stop.focus()
                    return true
                }
                // Native button activation must not also deliver a record or toggle peek.
                if previewController.moreButtonFocused && modifiers.isEmpty &&
                    [UInt16(36), 49, 76, 124].contains(key) { return false }
                guard editor == nil || searchFocused,
                      let command = PanelKeyCommand.resolve(
                        key: key, characters: characters, flags: flags, mode: viewModel.displayMode,
                        editing: editor != nil || searchFocused, locked: viewModel.isLocked,
                        preferences: viewModel.settings.shortcuts, filterFocused: categoryFocus != nil,
                        emptySearch: searchFocused && viewModel.searchText.isEmpty && editor?.string.isEmpty != false,
                        peekEnabled: viewModel.canTogglePeek,
                        stripColumns: viewModel.stripLayout?.verticalStep(width: window.frame.width) ?? 1,
                        stripControlFocused: stripFocus != nil,
                        previewControlFocused: stripFocus?.isPreview == true
                      ) else { return false }
                if drag.dragging && command != .close { return true }
                if event.isARepeat {
                    guard case .navigate = command else { return true }
                }
                perform(command, in: window)
                return true
            }
            return handled ? nil : event
        }
    }

    private var selectedRow: HistoryRow? {
        guard let id = viewModel.selectedID else { return nil }
        return viewModel.rows.first { $0.id == id }
    }

    static func navigate(by offset: Int, in model: HistoryPanelViewModel, window: NSWindow,
                         stripFocus: inout StripKeyboardFocus?) {
        if let control = stripFocus {
            control.resign()
            stripFocus = nil
            // Unbound Space can reach AppKit before SwiftUI updates its focus.
            window.makeFirstResponder(nil)
        }
        model.moveSelection(by: offset)
    }

    private func perform(_ command: PanelKeyCommand, in window: NSWindow) {
        switch command {
        case .close, .unlock, .search: break
        default: guard viewModel.hasCurrentResults else { return }
        }
        switch command {
        case .close:
            if drag.dragging { drag.cancel() }
            else if viewModel.peekedID != nil { viewModel.closePeek() }
            else { viewModel.close() }
        case .unlock: viewModel.requestUnlock()
        case .search: request(.focusSearch)
        case .navigate(let offset):
            Self.navigate(by: offset, in: viewModel, window: window, stripFocus: &stripFocus)
        case .reorder(let offset):
            guard !viewModel.isMaskedForRecording, let id = viewModel.selectedID,
                  let index = viewModel.rows.firstIndex(where: { $0.id == id }),
                  viewModel.rows.indices.contains(index + offset) else { return }
            viewModel.moveRow(id: id, to: viewModel.rows[index + offset].id)
        case .actions: presentActionMenu(in: window)
        case .peek:
            togglePreview()
            peekTabEntry = viewModel.peekedID
        case .pin:
            if let row = selectedRow { viewModel.togglePin(rowID: row.id) }
        case .delete:
            if let row = selectedRow { viewModel.ask(.delete, rowID: row.id) }
        case .reveal:
            if let row = selectedRow, row.canRevealInRow(recording: viewModel.isMaskedForRecording) {
                viewModel.toggleReveal(rowID: row.id)
            }
        case .repeatTransform:
            guard let row = selectedRow, let last = viewModel.lastTransformID,
                  viewModel.rowTextTransforms(for: row).contains(where: { $0.id == last }) else { return }
            viewModel.pasteSelected(asPlainText: false, transform: last)
        case .paste(let index, let plain):
            guard !viewModel.isMaskedForRecording else { return }
            if let index {
                viewModel.pasteRow(at: index, asPlainText: plain)
            } else if let row = selectedRow, row.isAvailable, !plain || row.hasPlainText {
                viewModel.pasteRow(id: row.id, asPlainText: plain)
            }
        }
    }

    private func togglePreview() {
        guard !previewController.isEditing else { return }
        viewModel.togglePeek()
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    /// Pop the ⌘. menu for the selected row or strip card once the key-monitor closure has returned.
    @MainActor private func presentActionMenu(in window: NSWindow?, footerTarget: RowActionTarget? = nil) {
        guard let window,
              !viewModel.isLocked,
              let id = viewModel.selectedID
        else { return }
        let strip = viewModel.displayMode == .strip
        // A masked card has no More button, so the key opens nothing either.
        if strip, viewModel.isMaskedForRecording, !viewModel.isRevealed(id) { return }
        // In the strip the menu opens under the card's More button, in its title area.
        let frame = strip ? selectedRowFrame.map { CGRect(x: $0.maxX - 85, y: $0.minY, width: 0, height: 27) }
                          : selectedRowFrame
        OpenMenus.present { [viewModel, previewController] in
            guard window.isVisible, !viewModel.isLocked, !previewController.isEditing, viewModel.selectedID == id,
                  let row = viewModel.rows.first(where: { $0.id == id }) else { return }
            if let footerTarget, !allowsFooterAction(.more, on: footerTarget) { return }
            let sections = viewModel.rowMenuSections(for: row)
            let target = viewModel.actionTarget(for: row)
            RowMenuPresenter.popUp(sections: sections, at: frame, in: window,
                                   preferences: viewModel.settings.shortcuts,
                                   onCustomExpiration: {
                                       guard viewModel.permits(target), viewModel.selectedID == id else { return }
                                       previewController.chooseExpiration(for: row)
                                   }) { action in
                guard viewModel.permits(target), viewModel.selectedID == id else { return }
                viewModel.performMenuAction(action, rowID: id)
            }
        }
    }

    private var searchHeader: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .frame(width: 16)
                    .foregroundStyle(.secondary)
                TextField("", text: $viewModel.searchText)
                    .textFieldStyle(.plain)
                    .disabled(previewController.isEditing || viewModel.isMaskedForRecording)
                    .focused($searchFocused)
                    .onChange(of: searchFocused) { _, focused in searchFocusChanged(focused) }
                    .accessibilityLabel("Search history")
                    .accessibilityIdentifier("history.search")
                    .mutedPlaceholder("Search history…", shown: viewModel.searchText.isEmpty)
                    .font(.system(size: 13.5))
                if !viewModel.searchText.isEmpty && !previewController.isEditing {
                    Button {
                        viewModel.searchText = ""
                        searchFocused = true
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 9, weight: .medium))
                    }
                    .buttonStyle(ReviewIconStyle(size: 20))
                    .accessibilityLabel(String(localized: "clear.search", defaultValue: "Clear search",
                                               comment: "Button that empties the search field"))
                    .accessibilityIdentifier("history.clearSearch")
                } else if !previewController.isEditing && !viewModel.isMaskedForRecording {
                    Button { request(.focusSearch) } label: {
                        ShortcutHint(binding: viewModel.settings.shortcuts[.find].label)
                    }
                        .buttonStyle(.plain)
                        .font(.caption).foregroundStyle(.secondary)
                        .help("Find in History")
                        .accessibilityLabel("Find in History")
                        .accessibilityIdentifier("history.find")
                }
            }
            .historySearchField()
            viewOptionsButton.disabled(previewController.isEditing)
            closeButton
        }
        .font(.system(size: 13))
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
    }

    private var viewOptionsButton: some View {
        Button { showViewOptions.toggle() } label: {
            Image(systemName: "slider.horizontal.3")
        }
        .buttonStyle(ReviewIconStyle())
        .help("History layout")
        .accessibilityLabel("History layout")
        .accessibilityIdentifier("history.viewOptions")
        .popover(isPresented: $showViewOptions, arrowEdge: .top) {
            viewOptionsPopover.background(ProtectedWindowAttachment())
        }
    }

    private var closeButton: some View {
        Button { if previewController.requestClose() { viewModel.close() } } label: {
            Image(systemName: "xmark")
        }
        .buttonStyle(ReviewIconStyle())
        .accessibilityLabel("Close history")
    }

    /// Cancel stands beside it, and some languages have one word for both.
    private static var undoHint: String {
        String(localized: "editor.undo", defaultValue: "Undo",
               comment: "Key hint in the text editor. Cancel is next to it, so use a different word, such as Undo Typing")
    }

    private var compactEditorHints: String {
        let cancel = String(localized: "Cancel")
        let save = String(localized: "Save changes")
        return "Esc \(cancel)   ⌘S \(save)   ⌘Z \(Self.undoHint)"
    }

    private var viewOptionsPopover: some View {
        let binding = viewModel.settingsBinding
        let controls = ViewSettingsControls(settings: binding, canPaste: !viewModel.showsAccessibilityHint)
        let fontWidth: CGFloat = 108
        let sizeWidth: CGFloat = 71
        let fontGap: CGFloat = 5
        return VStack(spacing: 0) {
            HStack {
                Text("History layout").font(.system(size: 14, weight: .semibold))
                Spacer()
                Button { showViewOptions = false } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                }
                    .buttonStyle(ReviewIconStyle(size: 23))
                    .background { PaperNestFill(role: \.subtle).clipShape(Circle()) }
                    .accessibilityLabel("Close History layout")
                    .accessibilityIdentifier("history.viewOptions.close")
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 2)
            .padding(.bottom, 9)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HistoryLayoutChoices(settings: binding, showingFullHistory: true,
                                         canPaste: !viewModel.showsAccessibilityHint) { choice in
                        showViewOptions = false
                        // Selecting the strip again after a temporary expansion leaves its preference unchanged.
                        if choice == .strip { viewModel.displayMode = .strip }
                    }
                    .padding(.bottom, 2)
                    controls.appearanceRows(pickerWidth: 141).modifier(PopoverRow())
                    controls.clickSwitch.modifier(PopoverRow())
                    ViewRowButtonControls(settings: binding, canPaste: !viewModel.showsAccessibilityHint).historyTools
                        .padding(.vertical, 3)
                        .modifier(PopoverRow())
                    SettingsRow("Markdown") { controls.markdownPicker }.modifier(PopoverRow())
                    SettingsRow(String(localized: "Font and size")) {
                        HStack(spacing: fontGap) {
                            MenuField(String(localized: "Font"), selection: binding.contentFont,
                                      choices: ContentFont.allCases.map { ($0, $0.displayLabel) })
                                .frame(width: fontWidth)
                                .accessibilityIdentifier("view.font")
                            MenuField(String(localized: "Size"), selection: binding.contentFontSize,
                                      choices: AppSettings.contentFontSizeRange.map { ($0, String(localized: "\($0.formatted()) pt")) })
                                .frame(width: sizeWidth)
                                .accessibilityIdentifier("view.fontSize")
                        }
                    }
                    .modifier(PopoverRow())
                    SettingsRow(String(localized: "Appearance")) {
                        Group {
                            if let appearanceControl {
                                appearanceControl(binding)
                            } else {
                                controls.appearancePicker
                            }
                        }
                        .frame(minWidth: fontWidth + fontGap + sizeWidth)
                        .fixedSize(horizontal: true, vertical: false)
                        .font(.system(size: 11.5))
                    }
                    // The footer's line closes the last row.
                    .modifier(PopoverRow(ruled: false))
                }
                .padding(.horizontal, 2)
                .padding(.top, 1)
            }
            PaperNestFill(role: \.edge).frame(height: 1)
            SplitRow(spacing: 11) {
                Button("Reset font") { ContentFontControls(settings: binding).reset() }.buttonStyle(.link).foregroundStyle(LinkInk())
                HStack(spacing: 11) {
                    Button("Restore size") { windowAnchor.panel?.resetHistorySize() }.buttonStyle(.link).foregroundStyle(LinkInk())
                    Button("Done") { showViewOptions = false }
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("history.viewOptions.done")
                }
            }
            .padding(.horizontal, 2)
            .padding(.top, 6)
        }
        .font(.system(size: 12.5))
        .padding(EdgeInsets(top: 12, leading: 12, bottom: 10, trailing: 12))
        // Every row shows. Only a low screen makes them scroll above the buttons.
        .frame(width: 360, height: min(642, (windowAnchor.panel?.screen?.visibleFrame.height ?? 700) - 44))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("history.viewOptions.controls")
        // Outside the element, or the fill's overreach widens its frame.
        .popoverFill()
    }

    func historyRow(_ row: HistoryRow) -> HistoryRowView {
        let target = viewModel.actionTarget(for: row)
        let acceptsAction = { viewModel.permits(target) && !drag.blocksActivation }
        return HistoryRowView(
            row: row,
            isSelected: viewModel.selectedID == row.id,
            isMasked: masked(row),
            density: viewModel.settings.rowDensity,
            typography: ContentTypography(viewModel.settings),
            typeIndicator: viewModel.settings.typeIndicator,
            quickNumber: row.shortcutDigit,
            inlineActions: viewModel.settings.inlineActions,
            rowButtons: viewModel.settings.historyRowButtons,
            revealedText: viewModel.revealedContent[row.id],
            fragments: viewModel.rowMaskFragments(row),
            onSelectRow: {
                guard acceptsAction() else { return }
                focusList()
                if viewModel.isMaskedForRecording {
                    viewModel.select(row.id)
                } else if row.originalUnavailable && viewModel.tapAction() == .paste && !row.isProtected {
                    viewModel.relinkProxy(rowID: row.id)
                } else {
                    viewModel.clickRow(id: row.id)
                }
            },
            onPasteRow: {
                guard acceptsAction(), !viewModel.isMaskedForRecording else { return }
                viewModel.pasteRow(id: row.id, asPlainText: false)
            },
            onPinRow: { if acceptsAction() { viewModel.togglePin(rowID: row.id) } },
            onMoveToSecureRow: { if acceptsAction() { viewModel.ask(.moveToSecrets, rowID: row.id) } },
            onDeleteRow: { if acceptsAction() { viewModel.ask(.delete, rowID: row.id) } },
            onToggleReveal: { if acceptsAction() { viewModel.toggleReveal(target) } },
            searchNeedle: viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines),
            thumbnailProvider: { await viewModel.thumbnail(for: $0) },
            thumbnailGeneration: viewModel.thumbnailGeneration,
            thumbnails: viewModel.settings.showImageThumbnails,
            pasteOnClick: viewModel.tapAction() == .paste,
            autoPasteEnabled: viewModel.pastes,
            recordingMaskEnabled: viewModel.isMaskedForRecording,
            revealed: viewModel.isRevealed(row.id),
            onShowInFinder: { if acceptsAction() { viewModel.showInFinder(rowID: row.id) } },
            onRelink: { if acceptsAction() { viewModel.relinkProxy(rowID: row.id) } },
            onEdit: { if acceptsAction() { viewModel.editItem(rowID: row.id) } },
            transformOptions: viewModel.settings.historyRowButtons[.transform]
                ? viewModel.rowTextTransforms(for: row).map(ClipTransformOption.init) : [],
            onTransform: { choice in
                guard acceptsAction(), !previewController.isEditing, let revision = row.revision else { return }
                viewModel.reviewRowTransform(choice, id: row.id, revision: revision)
            },
            listMenu: paneOn ? nil : RowContextMenuContent(row: row, viewModel: viewModel,
                                                           onCustomExpiration: {
                                                               previewController.chooseExpiration(for: row)
                                                           })
        )
    }

    private struct PeekTarget: Hashable {
        let id: UUID
    }

    private var rowList: some View {
        // ScrollViewReader so ↑/↓ keyboard navigation can keep the selected row on screen
        // (the selection can otherwise move out of view in a long list).
        let ids = viewModel.rows.map(\.id)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(viewModel.rows) { row in
                        VStack(spacing: 0) {
                            let content = historyRow(row)
                            content
                                .contextMenu {
                                    if !previewController.isEditing {
                                        RowContextMenuContent(row: row, viewModel: viewModel,
                                                              onCustomExpiration: { previewController.chooseExpiration(for: row) })
                                    }
                                }
                                .disabled(previewController.isEditing)
                                .background {
                                    if viewModel.selectedID == row.id { PaperNestFill(role: \.selection) }
                                }
                                .background(
                                    viewModel.selectedID == row.id
                                        ? GeometryReader { proxy in
                                            Color.clear.preference(key: SelectedRowFrameKey.self,
                                                                   value: proxy.frame(in: .global))
                                          }
                                        : nil
                                )
                                .reorderItem(row.id, ids: ids, drag: drag)
                            RowSeparator(continuesLine: !paneOn && viewModel.peekedID == row.id &&
                                         viewModel.selectedID == row.id)
                            if !paneOn, viewModel.peekedID == row.id, viewModel.selectedID == row.id {
                                detail(for: row)
                                    .frame(height: previewController.isEditing
                                           ? Self.editorHeight(list: listHeight, row: selectedRowFrame?.height ?? 0) : nil)
                                    .background { PaperNestFill(role: \.preview) }
                                    .overlay(alignment: .leading) {
                                        HistorySelection.accent.frame(width: 3).allowsHitTesting(false)
                                    }
                                    .accessibilityElement(children: .contain)
                                    .accessibilityIdentifier("history.inlinePeek")
                                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { old, height in
                                        // Decoding an image and loading its caption can each grow the row.
                                        guard height > old, !previewController.isEditing,
                                              viewModel.peekedID == row.id, viewModel.selectedID == row.id else { return }
                                        proxy.scrollTo(PeekTarget(id: row.id))
                                    }
                                    .task(id: listHeight) {
                                        // Includes a preselected peek on first presentation and window resizing.
                                        // Wait for the expanded row to be laid out before measuring the scroll target.
                                        guard listHeight > 0 else { return }
                                        await Task.yield()
                                        guard !Task.isCancelled, viewModel.peekedID == row.id,
                                              viewModel.selectedID == row.id else { return }
                                        proxy.scrollTo(PeekTarget(id: row.id),
                                                       anchor: previewController.isEditing ? .top : nil)
                                    }
                                HistoryRule()
                            }
                        }
                        .id(PeekTarget(id: row.id))
                    }
                    if viewModel.hasMoreRows {
                        Button("Load more") { viewModel.loadMore() }
                            .buttonStyle(ReviewButtonStyle())
                            .padding(8)
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
            .modifier(ReorderRegion(drag: drag, ids: viewModel.rows.filter { !$0.isDamaged }.map(\.id), proxy: proxy,
                                    enabled: !previewController.isEditing && !viewModel.isMaskedForRecording && viewModel.hasCurrentResults,
                                    move: { viewModel.moveRow(id: $0, to: $1) }))
            .onChange(of: previewController.editing) { _, target in
                if let target, !paneOn { proxy.scrollTo(PeekTarget(id: target.id), anchor: .top) }
            }
            .onChange(of: viewModel.peekedID) { _, id in
                guard let id, !paneOn else { return }
                // Keep the row and its peek together, moving only as far as the viewport requires.
                proxy.scrollTo(PeekTarget(id: id), anchor: previewController.isEditing ? .top : nil)
            }
            .onChange(of: viewModel.detailsRequest) { _, request in
                // The popover hangs from the More button at the foot of the peek.
                guard request != nil, !paneOn, let id = viewModel.peekedID else { return }
                proxy.scrollTo(PeekTarget(id: id), anchor: .bottom)
            }
            .onChange(of: viewModel.transformMenuRequest, initial: true) { _, request in
                guard request != nil, !paneOn, let id = viewModel.peekedID else { return }
                proxy.scrollTo(PeekTarget(id: id), anchor: .bottom)
            }
            .onChange(of: selectedRow?.pinned) { previous, current in
                guard previous != nil, current != nil, let id = viewModel.selectedID else { return }
                proxy.scrollTo(PeekTarget(id: id))
            }
            .task {
                // A restored selection or a command from the menu can precede view construction.
                // Keep the selected row alongside its preview on the first frame too.
                guard let id = viewModel.selectedID, ids.first != id, viewModel.peekedID == nil else { return }
                await Task.yield()
                guard !Task.isCancelled, viewModel.selectedID == id, viewModel.peekedID == nil else { return }
                proxy.scrollTo(PeekTarget(id: id), anchor: .center)
            }
            .onChange(of: viewModel.selectedID) { _, id in
                guard let id, viewModel.peekedID != id else { return }
                if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    proxy.scrollTo(PeekTarget(id: id), anchor: .center)
                } else {
                    withAnimation(.easeInOut(duration: 0.12)) { proxy.scrollTo(PeekTarget(id: id), anchor: .center) }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 7) {
            if previewController.isEditing {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        ShortcutHint(binding: "Esc", action: String(localized: "Cancel"))
                        ShortcutHint(binding: "⌘S", action: String(localized: "Save changes"))
                        ShortcutHint(binding: "⌘Z", action: Self.undoHint)
                        ShortcutHint(binding: "⇧⌘Z", action: String(localized: "Redo"))
                    }.fixedSize()
                    Text(verbatim: compactEditorHints)
                }
                Spacer(minLength: 0)
            } else if viewModel.loadState == .loaded && viewModel.hasCurrentResults, let row = selectedRow {
                ViewThatFits(in: .horizontal) {
                    shortcuts(for: row, layout: .full)
                    shortcuts(for: row, layout: .compact)
                    shortcuts(for: row, layout: .keys)
                }
            } else if viewModel.loadState == .loaded && viewModel.hasCurrentResults &&
                        viewModel.rows.isEmpty && !viewModel.isMaskedForRecording {
                Text(itemCountLabel(0))
                    .accessibilityIdentifier("history.itemCount")
                Spacer(minLength: 0)
                footerLink(String(localized: "Capture settings"))
                    .accessibilityIdentifier("history.captureSettings")
            } else {
                Spacer()
            }
            #if COPYFROST_AUTO_PASTE
            // Without automatic paste nothing is missing, so there is nothing to point at.
            if viewModel.settings.autoPasteEnabled && !viewModel.pastes {
                PasteHint(spelledOut: footerWidth >= 780)
            }
            #endif
        }
        .font(.system(size: 11))
        .lineLimit(1)
        .foregroundStyle(.secondary)
        .padding(.horizontal, paneOn ? 10 : 8)
        .frame(height: 34)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { footerWidth = $0 }
        .environment(\.tightShortcutHints, !paneOn)
    }

    private func footerLink(_ title: String, for row: HistoryRow? = nil) -> some View {
        let target = row.map { viewModel.actionTarget(for: $0) }
        let binding = row == nil ? nil : viewModel.settings.shortcuts[.numbered].label
        return HistoryFooterLink(title: title, binding: binding) {
            guard viewModel.displayMode == .full, viewModel.loadState == .loaded, viewModel.hasCurrentResults,
                  !viewModel.isMaskedForRecording, !viewModel.isAuthenticating,
                  !previewController.isEditing, !drag.blocksActivation else { return }
            if let target {
                guard target.available, viewModel.selectedID == target.id, viewModel.permits(target) else { return }
                openSettings?(.numberedShortcuts)
            } else if viewModel.rows.isEmpty {
                openSettings?(.captureSettings)
            }
        }
        .disabled(openSettings == nil || viewModel.isAuthenticating || drag.dragging)
    }

    private func allowsFooterAction(_ action: HistoryFooterAction, on target: RowActionTarget) -> Bool {
        action.permits(target, in: viewModel, editing: previewController.isEditing, blocked: drag.blocksActivation)
    }

    private func footerButton(_ action: HistoryFooterAction, title: String, binding: String,
                              target: RowActionTarget, layout: FooterLayout) -> some View {
        HistoryFooterLink(title: title, binding: binding, showsTitle: layout != .keys,
                          helpTitle: action == .more ? String(localized: "More actions") : nil) {
            guard allowsFooterAction(action, on: target), let window = windowAnchor.panel,
                  window.isVisible, window.attachedSheet == nil else { return }
            switch action {
            case .pin: viewModel.togglePin(rowID: target.id)
            case .delete: viewModel.ask(.delete, rowID: target.id)
            case .more: presentActionMenu(in: window, footerTarget: target)
            }
        }
        .disabled(!action.permits(target, in: viewModel, editing: previewController.isEditing, blocked: drag.dragging))
    }

    private enum FooterLayout { case full, compact, keys }

    private func shortcuts(for row: HistoryRow, layout: FooterLayout) -> some View {
        let keys = viewModel.settings.shortcuts
        let target = viewModel.actionTarget(for: row)
        let verb = viewModel.pastes ? String(localized: "Paste") : String(localized: "Copy")
        let canDeliver = row.isAvailable && !viewModel.isMaskedForRecording
        let spacing: CGFloat = layout == .full ? (paneOn ? 12 : 6) : 4
        return HStack(spacing: spacing) {
            HStack(spacing: 3) {
                if layout == .full {
                    ShortcutHint(binding: "↑")
                    ShortcutHint(binding: "↓", action: String(localized: "Select"))
                } else {
                    ShortcutHint(binding: "↑↓")
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Select")
            .accessibilityValue("↑ ↓")
            .accessibilityIdentifier("history.selectHint")
            if canDeliver {
                ShortcutHint(binding: keys[.paste].label, action: layout == .keys ? nil : verb)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(verb)
                    .accessibilityValue(keys[.paste].label)
                    .accessibilityIdentifier("history.deliveryHint")
                if layout == .full && row.hasPlainText {
                    ShortcutHint(binding: keys[.plain].label, action: String(localized: "As text"))
                }
            }
            if viewModel.allowsPeek && row.isAvailable {
                let peek = PeekShortcut(binding: keys[.peek].label, expanded: viewModel.peekedID == row.id,
                                        action: togglePreview)
                if categoryFocus == nil && (!searchFocused || viewModel.searchText.isEmpty) {
                    peek.modifier(PreviewControlFocus(activate: togglePreview))
                        .accessibilityIdentifier("history.togglePeek")
                } else {
                    // A mouse-down can move focus out of search. Keep the other buttons under the pointer until mouse-up.
                    peek.hidden().disabled(true).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            if canDeliver {
                let title = viewModel.pastes ? String(localized: "Numbered paste shortcuts")
                    : String(localized: "Numbered copy shortcuts")
                footerLink(title, for: row)
                    .accessibilityIdentifier("history.numberedShortcuts")
            }
            if HistoryFooterAction.pin.isVisible(in: viewModel) {
                footerButton(.pin, title: row.pinned ? String(localized: "Unpin") : String(localized: "Pin"),
                             binding: keys[.pin].label,
                             target: target, layout: layout)
                    .accessibilityIdentifier("history.pinHint")
            }
            if HistoryFooterAction.delete.isVisible(in: viewModel) {
                footerButton(.delete, title: String(localized: "Delete"), binding: keys[.remove].label,
                             target: target, layout: layout)
                    .accessibilityIdentifier("history.deleteHint")
            }
            Spacer(minLength: 0)
            if layout != .keys && !viewModel.isMaskedForRecording {
                Text(itemCountLabel(viewModel.count(for: viewModel.activeFilter)))
                    .foregroundStyle(DimInk().opacity(0.83))
                    .fixedSize()
                    .accessibilityIdentifier("history.itemCount")
            }
            if HistoryFooterAction.more.isVisible(in: viewModel) {
                footerButton(.more, title: String(localized: "More"), binding: keys[.actions].label,
                             target: target, layout: layout)
                    .accessibilityIdentifier("history.moreHint")
            } else {
                ShortcutHint(binding: keys[.actions].label, action: layout == .keys ? nil : String(localized: "More"))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("More")
                    .accessibilityValue(keys[.actions].label)
                    .accessibilityIdentifier("history.moreHint")
            }
        }
    }
}

#if COPYFROST_AUTO_PASTE
/// What automatic paste still needs.
private struct PasteHint: View {
    let spelledOut: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let hint = Text("Allow Accessibility to paste")
        Group {
            if spelledOut { hint.fixedSize() }
            else { Image(systemName: "accessibility").accessibilityLabel(hint).help(hint) }
        }
        .foregroundStyle(NoticeTone.warning(scheme))
        .accessibilityIdentifier("history.pasteHint")
    }
}
#endif

private struct HistoryEmptyState<Action: View>: View {
    let icon: String
    let title: String
    var guidance: String? = nil
    @ViewBuilder var action: () -> Action
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        VStack(spacing: 10) {
            // The clipboard is drawn taller than the other symbols at one size.
            Image(systemName: icon)
                .font(.system(size: icon == "list.clipboard" ? 29 : 36,
                              weight: icon == "list.clipboard" ? .regular : .light))
                .foregroundStyle(MutedInk()).accessibilityHidden(true)
            Text(title).font(.system(size: 17, weight: .semibold))
            if let guidance {
                Text(guidance).font(.system(size: 12)).lineSpacing(3).foregroundStyle(palette.dim)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 310)
                    .padding(.vertical, 2)
            }
            action().padding(.top, 5)
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct HistoryEmptyMessage: Equatable {
    let title: String
    let guidance: String

    static func make(filtered: Bool, singleBestMatch: Bool, paused: Bool, awaitingSetup: Bool) -> Self {
        if filtered {
            return Self(title: String(localized: "No matching items"), guidance: singleBestMatch
                ? String(localized: "Each copy has one best filter. Check All or allow multiple matches in Filters.")
                : String(localized: "Try a different search or clear the selected category."))
        }
        return Self(title: String(localized: "No history yet"), guidance: awaitingSetup
            ? String(localized: "Finish or skip setup to start saving new copies.")
            : paused ? String(localized: "Choose Resume in the menu bar to save new copies.")
            : String(localized: "Copy something to see it here. Pinned items stay until you unpin them."))
    }
}

extension View {
    /// The field around the search text. The sample in Setup draws the same one.
    func historySearchField() -> some View { modifier(HistorySearchField()) }
}

private struct HistorySearchField: ViewModifier {
    @Environment(\.paperNestPalette) private var palette

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        content.padding(.horizontal, 10)
            .frame(height: 33)
            .background(palette.field, in: shape)
            .overlay { shape.strokeBorder(palette.edge).allowsHitTesting(false) }
    }
}

/// History draws in the design's two inks: `.primary` and `.secondary` inside it resolve to them.
/// A `Text` asked for `.secondary` only fades the main ink, so it takes `DimInk`, and a line takes `HistoryRule`.
struct HistoryInk: ViewModifier {
    @Environment(\.paperNestPalette) private var palette

    func body(content: Content) -> some View {
        content.foregroundStyle(palette.text, palette.dim)
    }
}

struct DimInk: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color { environment.paperNestPalette.dim }
}

struct LinkInk: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color { environment.paperNestPalette.link }
}

/// History's line, in the design's line color. It lies along its stack as a `Divider` does, which would
/// take the window's inks.
struct HistoryRule: View {
    @Environment(\.paperNestPalette) private var palette

    var body: some View { Divider().hidden().overlay(palette.edge) }
}

/// The hairline between a row and what follows it. An open Peek keeps the row's blue line unbroken.
struct RowSeparator: View {
    var continuesLine = false

    var body: some View {
        HistoryRule()
            .padding(.leading, continuesLine ? 3 : 0)
            .background(alignment: .leading) {
                if continuesLine { HistorySelection.accent.frame(width: 3) }
            }
    }
}

enum PanelKeyCommand: Equatable {
    case close, unlock, search, actions, peek, pin, delete, reveal, repeatTransform
    case navigate(Int), reorder(Int)
    case paste(index: Int?, plain: Bool)

    static func resolve(key: UInt16, characters: String?, flags: NSEvent.ModifierFlags,
                        mode: PanelDisplayMode, editing: Bool, locked: Bool,
                        preferences: ShortcutPreferences = .init(), filterFocused: Bool = false,
                        emptySearch: Bool = false, peekEnabled: Bool = true, stripColumns: Int = 1,
                        stripControlFocused: Bool = false, previewControlFocused: Bool = false) -> Self? {
        let modifiers = flags.intersection([.command, .option, .shift, .control])
        if key == 53, modifiers.isEmpty { return .close }
        if locked { return (key == 36 || key == 76) && modifiers.isEmpty ? .unlock : nil }
        if filterFocused && modifiers.isEmpty { return nil }
        if modifiers == .option && !editing && !filterFocused {
            if key == 123 || key == 126 { return .reorder(-1) }
            if key == 124 || key == 125 { return .reorder(1) }
        }
        if modifiers.isEmpty {
            if previewControlFocused, key == 36 || key == 76 || key == 49 { return nil }
            if mode == .strip, key == 49, stripControlFocused { return nil }
            if mode == .strip, !editing, key == 125 || key == 126 {
                return .navigate((key == 125 ? 1 : -1) * max(1, stripColumns))
            }
            if let offset = ArrowNavigation.selectionOffset(keyCode: key, mode: mode) {
                return .navigate(offset)
            }
            if mode == .strip, !editing, let digit = characters.flatMap({ Int($0) }), (1...9).contains(digit) {
                return .paste(index: digit - 1, plain: false)
            }
        }
        guard let command = preferences.command(key: key, characters: characters, flags: flags) else { return nil }
        if editing && (key == 49 || key == 51 || key == 117) {
            guard command == .peek, key == 49, emptySearch else { return nil }
        }
        switch command {
        case .paste: return .paste(index: nil, plain: false)
        case .plain: return .paste(index: nil, plain: true)
        case .repeatTransform: return .repeatTransform
        case .find: return .search
        case .pin: return .pin
        case .actions: return .actions
        case .reveal: return .reveal
        case .peek: return peekEnabled && (!editing || emptySearch) ? .peek : nil
        case .remove: return editing ? nil : .delete
        case .numbered, .numberedPlain:
            guard let digit = characters.flatMap({ Int($0) }), (1...9).contains(digit) else { return nil }
            return .paste(index: digit - 1, plain: command == .numberedPlain)
        }
    }
}

/// Carries the selected row's frame up to the view so the ⌘. menu can pop at it. Only
/// the selected row writes it (one source per change), so reduce keeps the first
/// non-nil; the menu's correctness never depends on the value (it falls back to a
/// header point), only its placement.
struct SelectedRowFrameKey: PreferenceKey {
    static let defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        value = value ?? nextValue()
    }
}

/// A ruled line of the History layout popover.
private struct PopoverRow: ViewModifier {
    var ruled = true

    func body(content: Content) -> some View {
        content.padding(.vertical, 5.5)
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            .overlay(alignment: .bottom) { if ruled { PaperNestFill(role: \.edge).frame(height: 1) } }
    }
}

#endif
