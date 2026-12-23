// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import AppKit
import CopyNestCore

public extension Notification.Name {
    /// Post on the main thread with the visible PanelWindow as the object, or nil for a single panel.
    static let copyNestShowViewOptions = Notification.Name("ai.copynest.history.showViewOptions")
    static let copyNestFocusSearch = Notification.Name("ai.copynest.history.focusSearch")
}

enum HistoryPanelRequest: Equatable {
    case focusSearch, showViewOptions

    func allowed(visible: Bool, locked: Bool, editing: Bool, masked: Bool) -> Bool {
        visible && !locked && !editing && (!masked || self == .showViewOptions)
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
    @State private var keyMonitor: Any?
    @StateObject private var drag = ClipReorder()
    @StateObject private var previewController: PreviewController
    @AppStorage(PanelWindow.splitKey) private var splitWidth = 340.0
    @State private var splitDrag: HistoryDivider.Drag?
    @FocusState private var searchFocused: Bool
    @State private var awaitingInitialSearchFocus: Bool
    @FocusState private var categoryFocus: HistoryFilterFocus?
    @State private var windowAnchor = HistoryWindowAnchor()
    @State private var pendingRequest: HistoryPanelRequest?
    @State private var listHeight: CGFloat = 0
    /// The selected row's on-screen frame, fed by SelectedRowFrameKey, used only to
    /// place the ⌘. NSMenu. nil when no row is selected or the selected row is
    /// scrolled out of the lazy list; the presenter falls back to a header-relative point.
    @State private var selectedRowFrame: CGRect?

    private let mediaThumbnailProvider: (@MainActor (UUID) async -> NSImage?)?
    private let appearanceControl: (@MainActor (Binding<AppSettings>) -> AnyView)?

    public init(viewModel: HistoryPanelViewModel,
                mediaThumbnailProvider: (@MainActor (UUID) async -> NSImage?)? = nil,
                previewController: PreviewController? = nil,
                appearanceControl: (@MainActor (Binding<AppSettings>) -> AnyView)? = nil) {
        _previewController = StateObject(wrappedValue: previewController ?? PreviewController())
        _awaitingInitialSearchFocus = State(initialValue: !viewModel.searchText.isEmpty)
        self.viewModel = viewModel
        self.mediaThumbnailProvider = mediaThumbnailProvider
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
            } else {
                switch viewModel.displayMode {
                case .strip:
                    QuickStripView(viewModel: viewModel, drag: drag,
                                   onCustomExpiration: { previewController.chooseExpiration(for: $0) })
                case .full:
                    fullBody
                }
            }
        }
        .background(HistoryWindowReader(anchor: windowAnchor).allowsHitTesting(false))
        .onReceive(NotificationCenter.default.publisher(for: .copyNestFocusSearch)) { notification in
            request(.focusSearch, sender: notification.object)
        }
        .onReceive(NotificationCenter.default.publisher(for: .copyNestShowViewOptions)) { notification in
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
        .onChange(of: viewModel.peekedID) { _, _ in previewController.reconcile() }
        .onChange(of: viewModel.displayMode) { before, mode in
            if mode == .strip {
                clearPresentation()
            } else if before == .strip, viewModel.peekedID != nil, !previewController.isEditing {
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
            CustomExpirationPicker(label: "Selected item", initial: .weeks(2)) {
                previewController.applyExpiration($0, to: target)
            }
            .background(ProtectedWindowAttachment())
        }
        .alert("Discard unsaved changes?", isPresented: $previewController.confirmDiscard) {
            Button("Keep editing", role: .cancel) {}
            Button("Discard changes", role: .destructive) { previewController.dismiss() }
        }
        .onPreferenceChange(SelectedRowFrameKey.self) { selectedRowFrame = $0 }
        .paperNestAppearance(viewModel.settings.appAppearance)
    }

    private func clearPresentation() {
        splitDrag = nil
        pendingRequest = nil
        showViewOptions = false
        searchFocused = false
        categoryFocus = nil
    }

    private func accepts(_ request: HistoryPanelRequest, in window: PanelWindow) -> Bool {
        request.allowed(visible: window.isVisible && !viewModel.isPanelHidden,
                        locked: viewModel.isLocked, editing: previewController.isEditing,
                        masked: viewModel.isMaskedForRecording) &&
            window.attachedSheet == nil && !viewModel.isAuthenticating && !drag.dragging
    }

    private func request(_ command: HistoryPanelRequest, sender: Any? = nil) {
        guard let window = windowAnchor.panel, accepts(command, in: window) else { return }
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
            Divider()
            let notices = HistoryPanelNotices(viewModel: viewModel)
            if notices.layout.full || notices.layout.setup {
                notices
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .disabled(previewController.isEditing || drag.dragging)
            }
            if !viewModel.isMaskedForRecording {
                HistoryFilters(viewModel: viewModel, focus: $categoryFocus)
                    .disabled(previewController.isEditing)
                Divider()
            }
            RecordingWarning(detected: viewModel.isRecordingDetected, masked: viewModel.isMaskedForRecording,
                             onSettings: previewController.isEditing ? nil : viewModel.onRecordingSettings)
            NoticeSummary(entries: viewModel.listedNotices.map { NoticeEntry(notice: $0) },
                          concealed: viewModel.isMaskedForRecording,
                          onOpen: { viewModel.onNoticeOpen?($0) },
                          onAction: { viewModel.onNoticeAction?($0, $1) })
            listArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { HistorySurface() }
    }

    private var paneOn: Bool { viewModel.settings.previewPaneEnabled }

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
                    Rectangle().fill(Color(nsColor: .separatorColor)).frame(width: 1)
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
    }

    @ViewBuilder private var emptyState: some View {
        switch viewModel.loadState {
        case .loading:
            ProgressView("Loading history…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            ContentUnavailableView {
                Label("Couldn’t load history", systemImage: "exclamationmark.triangle")
            } actions: {
                Button("Try again") { Task { await viewModel.reload() } }
                    .buttonStyle(ReviewButtonStyle())
            }
        case .loaded:
            if hasSearchOrFilter {
                ContentUnavailableView {
                    Label("No matching items", systemImage: "magnifyingglass")
                } actions: {
                    Button("Clear search and filters") {
                        viewModel.searchText = ""
                        viewModel.activeFilter = .all
                        searchFocused = true
                    }
                    .buttonStyle(ReviewButtonStyle())
                    .accessibilityIdentifier("history.resetSearch")
                }
            } else {
                ContentUnavailableView("No history yet", systemImage: "doc.on.clipboard",
                                       description: Text("New copies appear here when capture is enabled."))
            }
        }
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
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let window = event.window as? PanelWindow else { return event }
            let key = event.keyCode
            let flags = event.modifierFlags
            let characters = event.charactersIgnoringModifiers
            let handled = MainActor.assumeIsolated {
                guard window === windowAnchor.panel else { return false }
                let editor = window.firstResponder as? NSTextView
                guard editor?.hasMarkedText() != true else { return false }
                let modifiers = flags.intersection([.command, .control, .option, .shift])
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
                // A focused More button owns its native activation keys. Let SwiftUI
                // open that menu without also pasting a record or dismissing the peek.
                if previewController.moreButtonFocused && modifiers.isEmpty &&
                    [UInt16(36), 49, 76, 124].contains(key) { return false }
                guard editor == nil || searchFocused,
                      let command = PanelKeyCommand.resolve(
                        key: key, characters: characters, flags: flags, mode: viewModel.displayMode,
                        editing: editor != nil || searchFocused, locked: viewModel.isLocked,
                        preferences: viewModel.settings.shortcuts, filterFocused: categoryFocus != nil,
                        emptySearch: searchFocused && viewModel.searchText.isEmpty && editor?.string.isEmpty != false,
                        peekEnabled: viewModel.allowsPeek && viewModel.hasCurrentResults && selectedRow?.isAvailable == true,
                        stripColumns: viewModel.stripLayout?.verticalStep(width: window.frame.width) ?? 1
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
        case .navigate(let offset): viewModel.moveSelection(by: offset)
        case .reorder(let offset):
            guard !viewModel.isMaskedForRecording, let id = viewModel.selectedID,
                  let index = viewModel.rows.firstIndex(where: { $0.id == id }),
                  viewModel.rows.indices.contains(index + offset) else { return }
            viewModel.moveRow(id: id, to: viewModel.rows[index + offset].id)
        case .actions: presentActionMenu(in: window)
        case .peek: togglePreview()
        case .pin:
            if let row = selectedRow { viewModel.togglePin(rowID: row.id) }
        case .delete:
            if let row = selectedRow { viewModel.delete(rowID: row.id) }
        case .reveal:
            if let row = selectedRow, row.canRevealInRow(recording: viewModel.isMaskedForRecording) {
                viewModel.toggleReveal(rowID: row.id)
            }
        case .repeatTransform:
            guard !viewModel.isMaskedForRecording, let row = selectedRow, row.canTransformText, let last = viewModel.lastTransformID,
                  viewModel.availableTransforms.contains(where: { $0.id == last }) else { return }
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

    /// Pop the ⌘. menu for the selected row. Async dispatch lets the key-monitor
    /// closure return before NSMenu's tracking loop starts. Full mode only (the strip
    /// is the glance surface; see the plan's Non-goals).
    @MainActor private func presentActionMenu(in window: NSWindow?) {
        guard let window,
              !viewModel.isLocked,
              viewModel.displayMode == .full,
              let id = viewModel.selectedID
        else { return }
        let frame = selectedRowFrame
        DispatchQueue.main.async { [viewModel, previewController] in
            guard window.isVisible, !viewModel.isLocked, !previewController.isEditing, viewModel.selectedID == id,
                  let row = viewModel.rows.first(where: { $0.id == id }) else { return }
            let sections = viewModel.isMaskedForRecording
                ? RecordingRowMenu.sections(for: row, locked: viewModel.isLocked)
                : RowMenuModel.sections(for: row, isLocked: viewModel.isLocked,
                                        transforms: viewModel.availableTransforms, revealed: viewModel.isRevealed(id))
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
                TextField("Search history…", text: $viewModel.searchText,
                          prompt: Text("Search history…").foregroundColor(.secondary))
                    .textFieldStyle(.plain)
                    .disabled(previewController.isEditing || viewModel.isMaskedForRecording)
                    .font(.system(size: 13.5))
                    .focused($searchFocused)
                    .onChange(of: searchFocused) { _, focused in searchFocusChanged(focused) }
                    .accessibilityLabel("Search history")
                    .accessibilityIdentifier("history.search")
                if !viewModel.searchText.isEmpty && !previewController.isEditing {
                    Button {
                        viewModel.searchText = ""
                        searchFocused = true
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(ReviewIconStyle(size: 20))
                    .accessibilityLabel("Clear search")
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
            .padding(.horizontal, 10)
            .frame(height: 33)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.72), in: RoundedRectangle(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.secondary.opacity(0.17)).allowsHitTesting(false) }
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

    private var viewOptionsPopover: some View {
        let binding = viewModel.settingsBinding
        let controls = ViewSettingsControls(settings: binding)
        return VStack(spacing: 10) {
            HStack {
                Text("History layout").font(.system(size: 14, weight: .semibold))
                Spacer()
                Button { showViewOptions = false } label: { Image(systemName: "xmark") }
                    .buttonStyle(ReviewIconStyle(size: 22))
                    .accessibilityLabel("Close History layout")
                    .accessibilityIdentifier("history.viewOptions.close")
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    HistoryLayoutChoices(settings: binding, showingFullHistory: true) { choice in
                        showViewOptions = false
                        // Selecting the strip again after a temporary expansion leaves its preference unchanged.
                        if choice == .strip { viewModel.displayMode = .strip }
                    }
                    controls.appearanceRows
                    SettingsSwitch("Paste on click", isOn: controls.historyAction)
                    Divider()
                    ViewRowButtonControls(settings: binding).historyTools
                    Divider()
                    SettingsRow("Markdown") { controls.markdownPicker }
                    SettingsRow("Font and size") {
                        Picker("Font", selection: binding.contentFont) {
                            ForEach(ContentFont.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                        }.labelsHidden().frame(width: 114)
                        Picker("Size", selection: binding.contentFontSize) {
                            ForEach(AppSettings.contentFontSizeRange, id: \.self) { Text("\($0) pt").tag($0) }
                        }.labelsHidden().frame(width: 76)
                    }
                    SettingsRow("Appearance") {
                        if let appearanceControl {
                            appearanceControl(binding)
                        } else {
                            controls.appearancePicker
                        }
                    }
                }
                .padding(2)
            }
            Divider()
            HStack(spacing: 11) {
                Button("Reset font") { ContentFontControls(settings: binding).reset() }.buttonStyle(.link)
                Spacer()
                Button("Restore size") { windowAnchor.panel?.resetHistorySize() }.buttonStyle(.link)
                Button("Done") { showViewOptions = false }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("history.viewOptions.done")
            }
        }
        .font(.system(size: 12.5))
        .padding(12)
        .frame(width: 360, height: min(598, (windowAnchor.panel?.screen?.visibleFrame.height ?? 700) - 60))
        .background { PaperNestFill(role: \.plate) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("history.viewOptions.controls")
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
            onMoveToSecureRow: { if acceptsAction() { viewModel.moveToSecure(rowID: row.id) } },
            onDeleteRow: { if acceptsAction() { viewModel.delete(rowID: row.id) } },
            onToggleReveal: { if acceptsAction() { viewModel.toggleReveal(target) } },
            searchNeedle: viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines),
            thumbnailProvider: { await viewModel.thumbnail(for: $0) },
            thumbnailGeneration: viewModel.thumbnailGeneration,
            thumbnails: viewModel.settings.showImageThumbnails,
            pasteOnClick: viewModel.tapAction() == .paste,
            recordingMaskEnabled: viewModel.isMaskedForRecording,
            revealed: viewModel.isRevealed(row.id),
            onShowInFinder: { if acceptsAction() { viewModel.showInFinder(rowID: row.id) } },
            onRelink: { if acceptsAction() { viewModel.relinkProxy(rowID: row.id) } },
            onEdit: { if acceptsAction() { viewModel.editItem(rowID: row.id) } },
            transformOptions: !viewModel.settings.historyRowButtons[.transform] ||
                viewModel.isMaskedForRecording || !row.canTransformText
                ? [] : viewModel.availableTransforms.map(ClipTransformOption.init),
            onTransform: { choice in
                guard acceptsAction(), !previewController.isEditing, let revision = row.revision else { return }
                viewModel.reviewRowTransform(choice, id: row.id, revision: revision)
            }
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
                                        content.revealCommand
                                        if viewModel.isMaskedForRecording {
                                            RecordingRowMenu(row: row, viewModel: viewModel)
                                        } else {
                                            RowContextMenuContent(row: row, viewModel: viewModel,
                                                                  onCustomExpiration: { previewController.chooseExpiration(for: row) })
                                        }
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
                            Divider()
                            if !paneOn, viewModel.peekedID == row.id, viewModel.selectedID == row.id {
                                detail(for: row)
                                    .frame(height: previewController.isEditing ? 320 : min(248, max(208, listHeight - 80)))
                                    .background { PaperNestFill(role: \.preview) }
                                    .overlay(alignment: .leading) {
                                        Color.accentColor.frame(width: 3).allowsHitTesting(false)
                                    }
                                    .accessibilityElement(children: .contain)
                                    .accessibilityIdentifier("history.inlinePeek")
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
                                Divider()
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
            .modifier(ReorderRegion(drag: drag, ids: ids, proxy: proxy,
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
        HStack(spacing: 10) {
            if previewController.isEditing {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        ShortcutHint(binding: "Esc", action: "Cancel")
                        ShortcutHint(binding: "⌘S", action: "Save")
                        ShortcutHint(binding: "⌘Z", action: "Undo")
                        ShortcutHint(binding: "⇧⌘Z", action: "Redo")
                    }.fixedSize()
                    Text("Esc Cancel   ⌘S Save   ⌘Z Undo")
                }
            } else if let row = selectedRow {
                if viewModel.allowsPeek && row.isAvailable && viewModel.hasCurrentResults &&
                    categoryFocus == nil && (!searchFocused || viewModel.searchText.isEmpty) {
                    PeekShortcut(binding: viewModel.settings.shortcuts[.peek].label,
                                 expanded: viewModel.peekedID == row.id, action: togglePreview)
                        .accessibilityIdentifier("history.togglePeek")
                }
                ViewThatFits(in: .horizontal) {
                    shortcuts(for: row, expanded: true)
                    shortcuts(for: row, expanded: false)
                    Color.clear.frame(width: 0, height: 1)
                }
                Spacer(minLength: 0)
                if paneOn && viewModel.loadState == .loaded && !viewModel.isMaskedForRecording {
                    Text(itemCountLabel(viewModel.count(for: viewModel.activeFilter)))
                }
                ShortcutHint(binding: viewModel.settings.shortcuts[.actions].label, action: "More")
            } else {
                Spacer()
            }
            if viewModel.showsAccessibilityHint {
                Text("Enable one-key paste in Settings").foregroundStyle(.orange)
            }
        }
        .font(.system(size: 11))
        .lineLimit(1)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .frame(height: 34)
    }

    private func shortcuts(for row: HistoryRow, expanded: Bool) -> some View {
        let keys = viewModel.settings.shortcuts
        let verb = viewModel.settings.autoPasteEnabled ? "Paste" : "Copy"
        return HStack(spacing: 10) {
            if row.isAvailable && !viewModel.isMaskedForRecording {
                ShortcutHint(binding: keys[.paste].label, action: verb)
            }
            if expanded {
                if !viewModel.isMaskedForRecording {
                    if row.isAvailable && row.hasPlainText {
                        ShortcutHint(binding: keys[.plain].label, action: "As text")
                    }
                    ShortcutHint(binding: keys[.numbered].label, action: verb)
                }
                ShortcutHint(binding: keys[.pin].label, action: row.pinned ? "Unpin" : "Pin")
                ShortcutHint(binding: keys[.remove].label, action: "Delete")
            }
        }.fixedSize()
    }
}

enum PanelKeyCommand: Equatable {
    case close, unlock, search, actions, peek, pin, delete, reveal, repeatTransform
    case navigate(Int), reorder(Int)
    case paste(index: Int?, plain: Bool)

    static func resolve(key: UInt16, characters: String?, flags: NSEvent.ModifierFlags,
                        mode: PanelDisplayMode, editing: Bool, locked: Bool,
                        preferences: ShortcutPreferences = .init(), filterFocused: Bool = false,
                        emptySearch: Bool = false, peekEnabled: Bool = true, stripColumns: Int = 1) -> Self? {
        let modifiers = flags.intersection([.command, .option, .shift, .control])
        if key == 53, modifiers.isEmpty { return .close }
        if locked { return (key == 36 || key == 76) && modifiers.isEmpty ? .unlock : nil }
        if filterFocused && modifiers.isEmpty { return nil }
        if modifiers == .option && !editing && !filterFocused {
            if key == 123 || key == 126 { return .reorder(-1) }
            if key == 124 || key == 125 { return .reorder(1) }
        }
        if modifiers.isEmpty {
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
        case .actions: return mode == .full ? .actions : nil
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
private struct SelectedRowFrameKey: PreferenceKey {
    static let defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        value = value ?? nextValue()
    }
}

#endif
