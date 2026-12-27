// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

struct PreviewIdentity: Equatable, Hashable {
    let id: UUID
    let revision: UUID
    let protected: Bool
    let recordingMask: Bool
    let revealed: Bool

    init?(_ row: HistoryRow, masked: Bool, revealed: Bool) {
        guard let revision = row.revision, row.isAvailable,
              (!row.isProtected && !masked) || revealed else { return nil }
        id = row.id
        self.revision = revision
        protected = row.isProtected
        recordingMask = masked
        self.revealed = revealed
    }

    static func matchesMedia(_ media: HistoryMedia, row: HistoryRow) -> Bool {
        guard row.isAvailable, !row.isProtected else { return false }
        switch media {
        case .proxy: return row.isProxy
        case .original: return !row.isProxy && row.hasFileURL
        case .inline: return !row.isProxy && !row.hasFileURL
        }
    }

    @MainActor static func selected(in vm: HistoryPanelViewModel) -> Self? {
        guard !vm.isLocked, !vm.isPanelHidden, let id = vm.selectedID,
              let row = vm.rows.first(where: { $0.id == id }), row.isLive(at: Date()) else { return nil }
        return Self(row, masked: vm.isMaskedForRecording, revealed: vm.isRevealed(id))
    }
}

/// Undo history is local to one draft. Count and bound retained UTF-8 bytes, including large replacements.
struct PreviewDraft {
    let original: String
    private(set) var text: String
    private var previous: [String] = []
    private var next: [String] = []

    init(_ text: String) {
        self.text = text
        original = text
    }

    var changed: Bool { !original.utf8.elementsEqual(text.utf8) }
    var canUndo: Bool { !previous.isEmpty }
    var canRedo: Bool { !next.isEmpty }

    mutating func replace(with value: String) {
        guard !text.utf8.elementsEqual(value.utf8) else { return }
        previous.append(text)
        var bytes = previous.reduce(0) { $0 + $1.utf8.count }
        while previous.count > 1 && (previous.count > 100 || bytes > 16 * 1024 * 1024) {
            bytes -= previous.removeFirst().utf8.count
        }
        next.removeAll()
        text = value
    }

    mutating func undo() {
        guard let value = previous.popLast() else { return }
        next.append(text)
        text = value
    }

    mutating func redo() {
        guard let value = next.popLast() else { return }
        previous.append(text)
        text = value
    }

    func problem(for type: PrimaryType, file: Bool, limit: Int) -> String? {
        guard !text.utf8.contains(0) else { return String(localized: "Remove the null character before saving.") }
        if file { return text.utf8.count > 1_048_576 ? String(localized: "File is too large to save.") : nil }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return String(localized: "Enter some text before saving.")
        }
        guard text.utf8.count <= limit else { return String(localized: "Text exceeds the current capture limit.") }
        if type == .link {
            guard !text.contains(where: \.isWhitespace), let link = URLComponents(string: text),
                  let scheme = link.scheme?.lowercased(), ["https", "http"].contains(scheme),
                  link.host?.isEmpty == false else { return String(localized: "Enter a complete HTTP or HTTPS link.") }
        }
        if type == .color, (try? TransformColorFormat.hex.convert(text)) == nil { return String(localized: "Enter a valid color.") }
        return nil
    }
}

@MainActor
public final class PreviewController: ObservableObject {
    public var loadMedia: (@MainActor (HistoryRow) async -> HistoryMedia?)?
    public var loadAttachedText: (@MainActor (HistoryRow) async -> String?)?
    public var saveText: (@MainActor (HistoryRow, String) async -> Bool)?
    public var saveFile: (@MainActor (HistoryRow, MediaTextDocument, String) async -> Bool)?
    public var onExpiration: (@MainActor (UUID, TTLOption) -> Void)?

    struct ExpirationTarget: Identifiable {
        let id: UUID
        let revision: UUID
    }
    @Published var expirationTarget: ExpirationTarget?
    @Published var showingDetails = false
    @Published private(set) var editing: PreviewIdentity?
    @Published private(set) var draft: PreviewDraft?
    @Published private(set) var issue: String?
    @Published public private(set) var isSaving = false
    @Published var confirmDiscard = false
    @Published private(set) var generation = UUID()
    private(set) var document: MediaTextDocument?
    private weak var vm: HistoryPanelViewModel?
    private(set) var operation: Task<Void, Never>?
    private var moreButtonOwner: UUID?
    private var openedTemporaryPeek = false
    private var pendingViewSettings: AppSettings?

    public init() {}

    var moreButtonFocused: Bool {
        moreButtonOwner != nil && !isEditing && vm?.isPanelHidden != true && vm?.isLocked != true
    }

    // Both More buttons can exist at once. A late resignation must not clear the new owner.
    func setMoreButtonFocus(_ focused: Bool, owner: UUID) {
        if focused {
            guard !isEditing, vm?.isPanelHidden != true, vm?.isLocked != true else { return }
            moreButtonOwner = owner
        } else if moreButtonOwner == owner {
            moreButtonOwner = nil
        }
    }

    public var isEditing: Bool { editing != nil }
    public var hasUnsavedChanges: Bool { draft?.changed == true }
    public var canUndo: Bool { !isSaving && draft?.canUndo == true }
    public var canRedo: Bool { !isSaving && draft?.canRedo == true }
    public var canSave: Bool {
        guard hasUnsavedChanges, !isSaving, validation == nil, currentRow != nil,
              vm?.hasCurrentResults == true else { return false }
        return document == nil ? saveText != nil : saveFile != nil
    }

    var validation: String? {
        guard let row = currentRow, let vm else { return nil }
        return draft?.problem(for: row.primaryType, file: document != nil, limit: vm.settings.maxInlineTextBytes)
    }

    private var currentRow: HistoryRow? {
        guard let editing, let vm, editing == PreviewIdentity.selected(in: vm),
              let row = vm.rows.first(where: { $0.id == editing.id }), vm.hostsEditor(for: row) else { return nil }
        return row
    }

    func bind(to model: HistoryPanelViewModel) {
        if vm !== model { dismiss() }
        vm = model
    }

    /// An independent Settings or What's New window may change the library while
    /// the editor is open. Keep the edit surface stable, applying protection now.
    public func applyPanelSettings(_ value: AppSettings, to panel: HistoryPanelViewModel) {
        guard vm === panel, isEditing else { panel.settings = value; return }
        var live = value
        live.activitySelections.filters = panel.settings.activitySelections.filters
        live.activitySelections.customFilters = panel.settings.activitySelections.customFilters
        live.customHistoryFilters = panel.settings.customHistoryFilters
        live.allowMultipleFilterMatches = panel.settings.allowMultipleFilterMatches
        live.previewPaneEnabled = panel.settings.previewPaneEnabled
        live.quickStripMode = panel.settings.quickStripMode
        live.pasteOnSelect = panel.settings.pasteOnSelect
        live.peekOnClick = panel.settings.peekOnClick
        // These two exclude each other, so the second assignment keeps the pair the panel already has.
        live.stripAutomaticPeek = panel.settings.stripAutomaticPeek
        live.stripPasteOnClick = panel.settings.stripPasteOnClick
        pendingViewSettings = live == value ? nil : value
        panel.settings = live
    }

    func reconcile() {
        if isEditing && currentRow == nil {
            // A committed save empties its row until the reload. The editor closes now,
            // and the save task goes on to load the new text.
            let refreshing = isSaving && (vm?.isRefreshingSave == true || vm?.rows.isEmpty == true) &&
                vm?.isPanelHidden == false &&
                vm?.isLocked == false && vm?.isMaskedForRecording == false
            clear(cancelOperation: !refreshing)
        }
        if let expirationTarget, !matches(expirationTarget) { self.expirationTarget = nil }
    }

    private func matches(_ target: ExpirationTarget) -> Bool {
        guard let vm, !vm.isLocked, !vm.isPanelHidden, !vm.isMaskedForRecording,
              vm.selectedID == target.id, !isEditing else { return false }
        return vm.rows.contains { $0.id == target.id && $0.revision == target.revision && $0.isLive(at: Date()) }
    }

    func chooseExpiration(for row: HistoryRow) {
        guard let vm, !isEditing, vm.hasCurrentResults, !vm.isMaskedForRecording,
              let revision = row.revision, vm.rows.contains(row), onExpiration != nil else { return }
        let target = ExpirationTarget(id: row.id, revision: revision)
        vm.select(row.id)
        if matches(target) { expirationTarget = target }
    }

    func applyExpiration(_ option: TTLOption, to target: ExpirationTarget) {
        guard expirationTarget?.id == target.id, expirationTarget?.revision == target.revision,
              matches(target), vm?.hasCurrentResults == true, option.isValid else { return }
        expirationTarget = nil
        onExpiration?(target.id, option)
    }

    public func startEdit(id: UUID, revision: UUID) {
        guard !isEditing, let vm, !vm.isMaskedForRecording, vm.hasCurrentResults, let target = PreviewIdentity.selected(in: vm),
              target.id == id, target.revision == revision,
              let row = vm.rows.first(where: { $0.id == id }), vm.displayMode == .full || !row.isProtected else { return }
        let file = row.primaryType == .file && (row.hasFileURL || row.isProxy) && !row.isProtected
        if file {
            guard saveFile != nil, loadMedia != nil else { return }
        } else {
            guard !row.isProxy, row.hasPlainText, !row.hasFileURL, saveText != nil,
                  row.primaryType != .image || loadAttachedText != nil else { return }
        }
        // The editor takes over the Peek or the side pane. A Peek opened only for it closes with it.
        openedTemporaryPeek = !vm.hostsEditor(for: row)
        vm.showDetails(rowID: id)
        moreButtonOwner = nil
        editing = target
        let token = generation
        operation = Task { [weak self, weak vm] in
            guard let self, let vm, generation == token, !Task.isCancelled else { return }
            guard currentRow != nil else { return }
            if file {
                guard let media = await loadMedia?(row), currentRow != nil, generation == token, !Task.isCancelled,
                      PreviewIdentity.matchesMedia(media, row: row),
                      let file = try? await MediaTextDocument.open(media) else {
                    failLoading(token)
                    return
                }
                guard currentRow != nil, generation == token, !Task.isCancelled else { return }
                document = file
                draft = PreviewDraft(file.text)
                return
            }
            let value: String?
            if row.isProtected {
                value = vm.revealedContent[id]
            } else if row.primaryType == .image {
                value = await loadAttachedText?(row)
            } else {
                value = await vm.editingText(for: id, revision: revision)
            }
            guard currentRow != nil, generation == token, !Task.isCancelled else { return }
            guard let value, !value.isEmpty else { failLoading(token); return }
            draft = PreviewDraft(value)
        }
    }

    private func failLoading(_ token: UUID) {
        guard generation == token, !Task.isCancelled else { return }
        issue = String(localized: "This item can’t be opened for editing. Check its format and access.")
    }

    func replaceDraft(_ value: String) {
        guard !isSaving, currentRow != nil, draft != nil else { return }
        issue = nil
        draft?.replace(with: value)
    }

    public func undo() {
        guard canUndo, currentRow != nil else { return }
        issue = nil
        draft?.undo()
    }

    public func redo() {
        guard canRedo, currentRow != nil else { return }
        issue = nil
        draft?.redo()
    }

    public func save() {
        guard canSave, let row = currentRow, let text = draft?.text else { return }
        let token = generation
        issue = nil
        isSaving = true
        operation = Task { [weak self] in
            guard let self, self.generation == token, !Task.isCancelled, self.currentRow != nil else { return }
            let saved: Bool
            if let document {
                saved = await saveFile?(row, document, text) == true
            } else {
                saved = await saveText?(row, text) == true
            }
            guard generation == token, !Task.isCancelled else { return }
            if saved || currentRow == nil {
                if saved && row.isProtected, let vm, vm.isRevealed(row.id) {
                    vm.toggleReveal(rowID: row.id)
                }
                dismiss()
            } else {
                isSaving = false
                issue = String(localized: "Changes weren’t saved. Your draft is still open.")
            }
        }
    }

    @discardableResult public func requestClose() -> Bool {
        guard !isSaving else { return false }
        if hasUnsavedChanges {
            confirmDiscard = true
            return false
        }
        clear(cancelOperation: true)
        return true
    }

    public func dismiss() { clear(cancelOperation: true) }

    private func clear(cancelOperation: Bool) {
        moreButtonOwner = nil
        if cancelOperation { operation?.cancel() }
        operation = nil
        generation = UUID()
        showingDetails = false
        expirationTarget = nil
        editing = nil
        draft = nil
        document = nil
        isSaving = false
        issue = nil
        confirmDiscard = false
        let pending = pendingViewSettings
        pendingViewSettings = nil
        defer { openedTemporaryPeek = false }
        guard let vm else { return }
        if openedTemporaryPeek { vm.closePeek() }
        if let pending { vm.settings = pending }
    }
}
#endif
