// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import AppKit
import CopyNestCore

public struct HistoryPanelView: View {
    @ObservedObject var viewModel: HistoryPanelViewModel
    @State private var showViewOptions = false
    @State private var keyMonitor: Any?
    @FocusState private var searchFocused: Bool
    /// The selected row's on-screen frame, fed by SelectedRowFrameKey, used only to
    /// place the ⌘. NSMenu. nil when no row is selected or the selected row is
    /// scrolled out of the lazy list; the presenter falls back to a header-relative point.
    @State private var selectedRowFrame: CGRect?

    public init(viewModel: HistoryPanelViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        // One hosting view, two layouts over the same VM. The key monitor and
        // onAppear/onDisappear live on the outer Group so they install once for the
        // panel's lifetime and survive a strip↔full mode flip (a re-run on every flip
        // would tear down and re-add the monitor).
        Group {
            if viewModel.isLocked {
                LockView(viewModel: viewModel)
                    .frame(maxWidth: fullLayoutSize.width, maxHeight: fullLayoutSize.height)
                    .background(.regularMaterial)
            } else {
                switch viewModel.displayMode {
                case .strip:
                    QuickStripView(viewModel: viewModel)
                case .full:
                    fullBody
                }
            }
        }
        .onAppear { viewModel.onAppear(); installKeyMonitor() }
        .onDisappear { removeKeyMonitor() }
        .onPreferenceChange(SelectedRowFrameKey.self) { selectedRowFrame = $0 }
    }

    private var fullBody: some View {
        VStack(spacing: 0) {
            searchHeader
            Divider()
            categoryPills
            Divider()
            if viewModel.isMaskedForRecording {
                MaskedRecordingBanner()
            }
            if !viewModel.listedNotices.isEmpty {
                BoundedScrollView(maximumHeight: 128) {
                    VStack(spacing: 4) {
                        ForEach(viewModel.listedNotices) { notice in
                            NoticeBanner(
                                notice: notice,
                                onOpen: { [weak viewModel] in viewModel?.onNoticeOpen?(notice) },
                                onAction: { [weak viewModel] action, _ in viewModel?.onNoticeAction?(action, notice) }
                            )
                        }
                    }
                }
            }
            listArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            footer
        }
        .frame(maxWidth: fullLayoutSize.width, maxHeight: fullLayoutSize.height)
        .background(.regularMaterial)
    }

    private var paneOn: Bool { viewModel.settings.previewPaneEnabled }

    /// The full-layout window size (ui-06): full alone, or full + the pane. The hosted
    /// frame for both the lock screen and `fullBody` reads this, and it stays in step
    /// with the AppKit window size, which derives from the same `QuickStripView` constants.
    private var fullLayoutSize: CGSize {
        paneOn ? QuickStripView.fullWithPaneSize : QuickStripView.fullSize
    }

    /// Pane on: the list and the detail pane side by side. Pane off: the list alone (the
    /// peek renders inline inside `rowList`).
    @ViewBuilder private var listArea: some View {
        if viewModel.rows.isEmpty {
            emptyState
        } else if paneOn {
            HStack(spacing: 0) {
                rowList
                Divider()
                DetailPaneView(
                    detail: viewModel.detail,
                    row: selectedRow,
                    isMaskedForRecording: viewModel.isMaskedForRecording,
                    revealedText: viewModel.detail.flatMap { viewModel.revealedContent[$0.id] },
                    fragments: viewModel.detailMaskFragments
                )
            }
        } else {
            rowList
        }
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
            }
        case .loaded:
            if viewModel.activeFilter != .all || !viewModel.searchText.isEmpty {
                ContentUnavailableView {
                    Label("No matching items", systemImage: "magnifyingglass")
                } actions: {
                    Button("Clear search and filters") {
                        viewModel.searchText = ""
                        viewModel.activeFilter = .all
                        searchFocused = true
                    }
                    .accessibilityIdentifier("history.resetSearch")
                }
            } else {
                ContentUnavailableView("No history yet", systemImage: "doc.on.clipboard",
                                       description: Text("New copies appear here when capture is enabled."))
            }
        }
    }

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let window = event.window as? PanelWindow else { return event }
            let key = event.keyCode
            let flags = event.modifierFlags
            let characters = event.charactersIgnoringModifiers
            let handled = MainActor.assumeIsolated {
                let editor = window.firstResponder as? NSTextView
                guard editor?.hasMarkedText() != true,
                      let command = PanelKeyCommand.resolve(
                        key: key, characters: characters, flags: flags, mode: viewModel.displayMode,
                        editing: editor != nil || searchFocused, locked: viewModel.isLocked
                      ) else { return false }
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
        case .close: viewModel.close()
        case .unlock: viewModel.requestUnlock()
        case .search:
            if viewModel.displayMode == .strip {
                viewModel.expandToFull()
                DispatchQueue.main.async { searchFocused = true }
            } else {
                searchFocused = true
            }
        case .navigate(let offset): viewModel.moveSelection(by: offset)
        case .actions: presentActionMenu(in: window)
        case .peek: viewModel.togglePeek()
        case .pin:
            if let row = selectedRow { viewModel.togglePin(rowID: row.id) }
        case .delete:
            if let row = selectedRow { viewModel.delete(rowID: row.id) }
        case .reveal:
            if let row = selectedRow, row.isProtected, row.hasPlainText {
                viewModel.toggleReveal(rowID: row.id)
            }
        case .repeatTransform:
            guard let row = selectedRow, row.canTransformText, let last = viewModel.lastTransformID,
                  viewModel.availableTransforms.contains(where: { $0.id == last }) else { return }
            viewModel.pasteSelected(asPlainText: false, transform: last)
        case .paste(let index, let plain):
            let target: HistoryRow?
            if let index {
                guard viewModel.rows.indices.contains(index) else { return }
                target = viewModel.rows[index]
            } else {
                target = selectedRow
            }
            guard let row = target, !row.unreadable, !plain || row.hasPlainText else { return }
            viewModel.pasteRow(id: row.id, asPlainText: plain)
        }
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
        DispatchQueue.main.async { [viewModel] in
            guard window.isVisible, !viewModel.isLocked, viewModel.selectedID == id,
                  let row = viewModel.rows.first(where: { $0.id == id }) else { return }
            let sections = RowMenuModel.sections(for: row, isLocked: viewModel.isLocked,
                                                 transforms: viewModel.availableTransforms,
                                                 isMasked: viewModel.isMaskedForRecording)
            RowMenuPresenter.popUp(sections: sections, at: frame, in: window) { action in
                viewModel.performMenuAction(action, rowID: id)
            }
        }
    }

    private var searchHeader: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search history…", text: $viewModel.searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .focused($searchFocused)
                .accessibilityLabel("Search history")
                .accessibilityIdentifier("history.search")
            if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.searchText = ""
                    searchFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Clear search")
            }
            viewOptionsButton
            closeButton
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var viewOptionsButton: some View {
        Button { showViewOptions.toggle() } label: {
            Image(systemName: "slider.horizontal.3")
        }
        .buttonStyle(.borderless)
        .help("View options")
        .accessibilityLabel("View options")
        .popover(isPresented: $showViewOptions, arrowEdge: .top) {
            viewOptionsPopover
        }
    }

    private var closeButton: some View {
        Button { viewModel.close() } label: {
            Image(systemName: "xmark")
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Close history")
    }

    /// Same controls as the Settings View tab, writing through the view model so a
    /// change here re-renders the panel immediately and propagates to the app.
    private var viewOptionsPopover: some View {
        Form {
            ViewSettingsControls(settings: viewModel.settingsBinding)
        }
        .padding(12)
        .frame(width: 280)
    }

    private var visibleFilters: [CategoryFilter] {
        CategoryFilter.allCases.filter { filter in
            filter != .code || viewModel.activeFilter == filter || viewModel.count(for: filter) > 0
        }
    }

    private var categoryPills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(visibleFilters) { filter in
                    CategoryPill(
                        filter: filter,
                        isSelected: viewModel.activeFilter == filter,
                        count: viewModel.count(for: filter)
                    ) {
                        viewModel.activeFilter = filter
                    }
                }
            }
            .padding(.horizontal, 14)
        }
        .padding(.vertical, 8)
    }

    private var rowList: some View {
        // ScrollViewReader so ↑/↓ keyboard navigation can keep the selected row on screen
        // (the selection can otherwise move out of view in a long list).
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(viewModel.rows.enumerated()), id: \.element.id) { index, row in
                        HistoryRowView(
                            row: row,
                            isSelected: viewModel.selectedID == row.id,
                            isMasked: viewModel.isMaskedForRecording,
                            density: viewModel.settings.rowDensity,
                            typeIndicator: viewModel.settings.typeIndicator,
                            quickNumber: index < 9 ? index + 1 : nil,
                            inlineActions: viewModel.settings.inlineActions,
                            revealedText: viewModel.revealedContent[row.id],
                            fragments: viewModel.rowMaskFragments(row),
                            onSelectRow: { viewModel.select(row.id) },
                            onPasteRow: { viewModel.pasteRow(id: row.id, asPlainText: false) },
                            onPinRow: { viewModel.togglePin(rowID: row.id) },
                            onMoveToSecureRow: { viewModel.moveToSecure(rowID: row.id) },
                            onDeleteRow: { viewModel.delete(rowID: row.id) },
                            onToggleReveal: { viewModel.toggleReveal(rowID: row.id) },
                            searchNeedle: viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines),
                            thumbnailProvider: { await viewModel.thumbnail(for: $0) }
                        )
                        .onTapGesture {
                            // A click on the row BODY: select today; paste-and-close only in
                            // the paste-on-select + preview-off corner (ui-05 makes it
                            // reachable). The inline buttons consume their own hits, so this
                            // never fires for a Paste/Pin/Delete press.
                            searchFocused = false
                            viewModel.tapAction() == .paste && !row.unreadable
                                ? viewModel.pasteRow(id: row.id, asPlainText: false)
                                : viewModel.select(row.id)
                        }
                        .contextMenu { RowContextMenuContent(row: row, viewModel: viewModel) }
                        .background(viewModel.selectedID == row.id ? Color.accentColor.opacity(0.12) : Color.clear)
                        // Track the selected row's frame so the ⌘. menu can pop at it. The
                        // GeometryReader renders only behind the selected row (one writer of
                        // the preference); the model and routing never depend on this frame.
                        .background(
                            viewModel.selectedID == row.id
                                ? GeometryReader { proxy in
                                    Color.clear.preference(key: SelectedRowFrameKey.self,
                                                           value: proxy.frame(in: .global))
                                  }
                                : nil
                        )
                        .id(row.id)
                        Divider()
                        // Pane-off Space peek: the same DetailPaneView, inline under its
                        // row. The detail?.id == row.id guard is belt-and-braces so a
                        // stale detail can never render under the wrong row.
                        if viewModel.peekedID == row.id, viewModel.detail?.id == row.id {
                            DetailPaneView(
                                detail: viewModel.detail,
                                row: row,
                                isMaskedForRecording: viewModel.isMaskedForRecording,
                                fixedPaneWidth: false,
                                revealedText: viewModel.detail.flatMap { viewModel.revealedContent[$0.id] },
                                fragments: viewModel.detailMaskFragments
                            )
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.secondary.opacity(0.06))
                            Divider()
                        }
                    }
                    if viewModel.hasMoreRows {
                        Button("Load more") { viewModel.loadMore() }
                            .padding(8)
                    }
                }
            }
            .onChange(of: viewModel.selectedID) { _, id in
                guard let id else { return }
                withAnimation(.easeInOut(duration: 0.12)) { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if viewModel.loadState == .loaded {
                Text(itemCountLabel(viewModel.count(for: viewModel.activeFilter)))
            }
            if let row = selectedRow {
                if !row.unreadable {
                    Text("↩ Paste")
                    if row.hasPlainText { Text("⌥↩ Plain text") }
                }
                Text("⌘. Actions")
            }
            Spacer(minLength: 0)
            if viewModel.showsAccessibilityHint {
                Text("Enable one-key paste in Settings")
                    .foregroundStyle(.orange)
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }
}

enum PanelKeyCommand: Equatable {
    case close, unlock, search, actions, peek, pin, delete, reveal, repeatTransform
    case navigate(Int)
    case paste(index: Int?, plain: Bool)

    static func resolve(key: UInt16, characters: String?, flags: NSEvent.ModifierFlags,
                        mode: PanelDisplayMode, editing: Bool, locked: Bool) -> Self? {
        let modifiers = flags.intersection([.command, .option, .shift, .control])
        if key == 53, modifiers.isEmpty { return .close }
        let enter = key == 36 || key == 76
        if locked { return enter && modifiers.isEmpty ? .unlock : nil }
        if enter {
            if modifiers == [.option, .command] { return .repeatTransform }
            if modifiers.isEmpty || modifiers == .option {
                return .paste(index: nil, plain: modifiers == .option)
            }
            return nil
        }
        if modifiers == .command {
            switch characters?.lowercased() {
            case "f": return .search
            case "p": return .pin
            case "r": return .reveal
            case "." where mode == .full: return .actions
            default: break
            }
        }
        if modifiers.isEmpty {
            if let offset = ArrowNavigation.selectionOffset(keyCode: key, mode: mode) {
                return .navigate(offset)
            }
            guard !editing else { return nil }
            if key == 51 || key == 117 { return .delete }
            if key == 49, mode == .full { return .peek }
        }
        guard modifiers == .command || modifiers == [.option, .command] ||
              (mode == .strip && modifiers.isEmpty && !editing),
              let digit = characters.flatMap({ Int($0) }), (1...9).contains(digit) else { return nil }
        return .paste(index: digit - 1, plain: modifiers.contains(.option))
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

private struct MaskedRecordingBanner: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text("Possible recording detected. Previews hidden.")
                .font(.system(size: 12, weight: .medium))
            Spacer()
        }
        .foregroundStyle(.orange)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color.orange.opacity(0.08))
    }
}
#endif
