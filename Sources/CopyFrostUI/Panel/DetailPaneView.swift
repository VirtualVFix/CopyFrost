// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

struct EmptyHistoryPreview: View {
    let firstItem: Bool
    let iconAppearance: AppearanceChoice

    var hint: String {
        firstItem ? String(localized: "Your first saved item will appear here.")
            : String(localized: "Select an item to see it here.")
    }

    var body: some View {
        VStack(spacing: 9) {
            CopyFrostMark(appearance: iconAppearance)
                .frame(width: 72, height: 72)
                .padding(.bottom, 8)
            Text("Preview").font(.system(size: 17, weight: .semibold))
            Text(verbatim: hint)
                .font(.system(size: 13)).lineSpacing(2)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 225)
        }
        .multilineTextAlignment(.center)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Shared by the side pane, Space peek and standalone fixture callers.
struct DetailPaneView: View {
    let detail: ItemDetail?
    let row: HistoryRow?
    let isMaskedForRecording: Bool
    var fixedPaneWidth = true
    var revealedText: String? = nil
    var fragments: MaskFragments? = nil
    var viewModel: HistoryPanelViewModel? = nil
    var controller: PreviewController? = nil

    var hidesMetadata: Bool {
        guard let detail, let row, row.id == detail.id, !isMaskedForRecording,
              !row.isProtected, row.isAvailable, revealedText == nil else { return true }
        if case .masked = detail.body { return true }
        return false
    }

    var allowsTextSelection: Bool { !hidesMetadata && row?.isProxy != true }

    var body: some View {
        Group {
            if let row, let viewModel, let controller {
                PreviewWorkspace(row: row, vm: viewModel, controller: controller)
                    .id(row.id)
                    .id(row.revision)
                    .id(row.fileAvailability)
                    .id(controller.generation)
                    .id(viewModel.isRevealed(row.id))
                    .id(viewModel.isMaskedForRecording)
            } else if let row {
                standalone(row)
            } else {
                EmptyHistoryPreview(firstItem: false, iconAppearance: viewModel?.settings.iconAppearance ?? .system)
            }
        }
        .frame(width: fixedPaneWidth ? QuickStripView.paneWidth : nil)
        .frame(maxWidth: .infinity, maxHeight: isPeek ? nil : .infinity)
    }

    private var isPeek: Bool {
        guard let viewModel, let row, controller != nil else { return false }
        return viewModel.allowsPeek && viewModel.peekedID == row.id
    }

    @ViewBuilder private func standalone(_ row: HistoryRow) -> some View {
        if isMaskedForRecording || (row.isProtected && revealedText == nil) {
            MaskedBlocks(count: isMaskedForRecording ? SecretMaskDefaults.recordingCount
                         : SecretMaskDefaults.hiddenCount)
        } else if !row.isAvailable {
            Text("Item unavailable")
        } else if let detail, detail.id == row.id {
            switch detailDisplay(for: detail, isMasked: isMaskedForRecording,
                                 revealedText: revealedText, fragments: fragments) {
            case .masked(let spec):
                MaskedBlocks(count: spec.bulletCount, head: spec.head, tail: spec.tail)
            case .text(let text):
                PreviewTextView(source: text, syntax: nil, markdown: false, sensitive: !allowsTextSelection,
                                isCode: [.code, .data].contains(row.primaryType))
                    .environment(\.contentTypography, ContentTypography(viewModel?.settings ?? .default))
            case .image:
                if case .image(let bytes) = detail.body, !hidesMetadata {
                    let uti = detail.formats.first { PasteboardUTI.mediaType(for: $0.uti) == .image }?.uti
                    MediaPreview(media: .inline(uti: uti ?? PasteboardUTI.png, data: bytes), type: .image)
                }
            case .unreadable: Text("Can’t read this item")
            }
        }
    }
}

extension HistoryRow {
    var canRevealInPreview: Bool {
        isAvailable && revision != nil && (!isProtected || hasPlainText)
    }

    @MainActor func isSelectedInPreview(_ vm: HistoryPanelViewModel) -> Bool {
        guard !vm.isLocked, !vm.isPanelHidden, vm.selectedID == id, isLive(at: Date()) else { return false }
        if vm.displayMode == .strip {
            return StripLayout.peekedCard(in: vm) == self
        }
        return (vm.settings.previewPaneEnabled || vm.peekedID == id) && vm.rows.contains(self)
    }
}

struct PreviewActionAccess {
    enum TransformTarget: Equatable { case text, file }

    let row: HistoryRow
    let recording: Bool
    let revealed: Bool

    private var available: Bool {
        row.revision != nil && row.isAvailable && row.isLive(at: Date())
    }

    var canSave: Bool { available && !recording && (!row.isProtected || (revealed && row.hasPlainText)) }
    var canCorrect: Bool { available && row.isProtected && (!recording || revealed) }

    private var target: RowActionTarget {
        RowActionTarget(row, recordingMask: recording, revealed: revealed)
    }

    @MainActor func isCurrent(in vm: HistoryPanelViewModel) -> Bool {
        row.isSelectedInPreview(vm) && vm.permits(target)
    }

    @MainActor func requestCorrection(in vm: HistoryPanelViewModel) {
        guard canCorrect, isCurrent(in: vm) else { return }
        vm.moveOutOfSecrets(rowID: row.id)
    }

    @MainActor func requestSave(in vm: HistoryPanelViewModel, controller: PreviewController,
                                fromHeader: Bool = false, save: (RowActionTarget) -> Void) {
        guard !controller.isEditing, isCurrent(in: vm), canSave else { return }
        if fromHeader {
            guard vm.displayMode == .full, vm.settings.previewPaneEnabled, !controller.showingDetails,
                  !vm.isAuthenticating else { return }
        } else {
            guard controller.showingDetails else { return }
            controller.showingDetails = false
        }
        save(target)
    }

    @MainActor func canOpenLink(_ text: String) -> Bool {
        guard available, !recording, row.primaryType == .link, row.canTransformText,
              let url = HistoryPanelViewModel.openableURL(from: text),
              url.host?.isEmpty == false else { return false }
        return !text.trimmingCharacters(in: .whitespacesAndNewlines).contains(where: \.isWhitespace)
    }

    func transformTarget(file: Bool, editable: Bool) -> TransformTarget? {
        guard available, !recording, !row.isProtected else { return nil }
        if file {
            guard editable, row.primaryType == .file, row.hasFileURL || row.isProxy else { return nil }
            return .file
        }
        return row.canTransformText ? .text : nil
    }

    // Media names and durations never come from the attached text, even without a review handler.
    func allowsTextTransform(_ id: TransformID) -> Bool {
        switch row.primaryType {
        case .image, .video, .music:
            return ![BuiltinTransform.fileName.id, BuiltinTransform.imageMd.id, BuiltinTransform.duration.id].contains(id)
        case .file: return id != BuiltinTransform.fileName.id
        default: return true
        }
    }

    @MainActor func transformChoices(file: Bool, editable: Bool, in vm: HistoryPanelViewModel,
                                     preview: MediaPreviewModel) -> PreviewTransformChoices {
        guard available, !recording, !row.isProtected, !vm.isAuthenticating, isCurrent(in: vm) else {
            return PreviewTransformChoices(media: [], text: [], pinIDs: [])
        }
        let media = ActivityMediaAction.available(for: row).filter {
            vm.onActivityMedia != nil && $0.isSelected(row, in: vm)
        }
        let text = transformTarget(file: file, editable: editable) == nil
            ? [] : vm.availableTransforms.filter { allowsTextTransform($0.id) }
        guard !text.isEmpty || !media.isEmpty else {
            return PreviewTransformChoices(media: [], text: [], pinIDs: [])
        }
        let catalog = PaperNestCatalog.make(available: vm.availableTransforms)
        let ids = catalog.snapshot(vm.settings).transforms.ids
        return PreviewTransformChoices(media: media, text: text, pinIDs: ids,
                                       mediaReady: preview.preview != nil, isCurrent: vm.mediaReviewTicket())
    }

    @MainActor func requestTransform(_ id: TransformID, file: Bool, editable: Bool, in vm: HistoryPanelViewModel,
                                     reviewFile: (UUID, TransformID) -> Void) {
        guard isCurrent(in: vm), allowsTextTransform(id), vm.availableTransforms.contains(where: { $0.id == id }),
              let target = transformTarget(file: file, editable: editable) else { return }
        switch target {
        case .file: reviewFile(row.id, id)
        case .text: vm.pasteWithTransform(rowID: row.id, transform: id)
        }
    }
}

struct PreviewTransformChoices {
    enum Choice: Identifiable {
        case media(ActivityMediaAction)
        case text(Transform)

        var id: String {
            switch self {
            case .media(let action): action.rawValue
            case .text(let transform): PaperNestCatalog.key(for: transform.id)
            }
        }

        var title: String {
            switch self {
            case .media(let action): action.title
            case .text(let transform): transform.displayTitle
            }
        }

        var menuID: TransformID {
            switch self {
            case .media(let action): TransformID("builtin." + action.rawValue)
            case .text(let transform): transform.id
            }
        }

        @MainActor func request(access: PreviewActionAccess, file: Bool, editable: Bool, in vm: HistoryPanelViewModel,
                                preview: MediaPreviewModel, controller: PreviewController) {
            guard !controller.isEditing, !vm.isMaskedForRecording, !vm.isAuthenticating,
                  vm.hasCurrentResults, access.isCurrent(in: vm) else { return }
            switch self {
            case .media(let action):
                action.request(for: access.row, in: vm, preview: preview)
            case .text(let transform):
                guard vm.availableTransforms.contains(transform) else { return }
                access.requestTransform(transform.id, file: file, editable: editable, in: vm) { item, id in
                    guard preview.verifyForTransform() else { return }
                    vm.requestFileTransform(item, transform: id)
                }
            }
        }
    }

    let pins: [Choice]
    let all: [Choice]
    let unpinned: [Choice]
    let hasMedia: Bool
    private let isCurrent: @Sendable () -> Bool

    // Resolve the original menu choice before dispatch so a revoked source cannot change routes.
    func choice(for action: RowMenuAction) -> Choice? {
        guard isCurrent(), case .pasteWithTransform(let id) = action else { return nil }
        return all.first { $0.menuID == id }
    }

    init(media: [ActivityMediaAction], text: [Transform], pinIDs: [String], mediaReady: Bool = true,
         isCurrent: @escaping @Sendable () -> Bool = { true }) {
        self.isCurrent = isCurrent
        hasMedia = !media.isEmpty
        // A named image with attached text can offer the same key on both routes.
        // Keep the verified media handler in both the shortcuts and the full menu.
        var seen = Set<String>()
        let choices = media.map(Choice.media) + text.map(Choice.text)
        all = choices.filter { choice in
            guard seen.insert(choice.id).inserted else { return false }
            // A failed media action must not silently switch to operating on a caption.
            if case .media = choice { return mediaReady }
            return true
        }
        var byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        pins = pinIDs.compactMap { byID.removeValue(forKey: $0) }
        unpinned = all.filter { byID[$0.id] != nil }
    }
}

struct PictureCaption: View {
    let caption: String?
    let search: String
    var underPoster = false
    /// A Peek centres it under the poster. History reads it from the leading edge.
    var centered = true
    @Environment(\.contentTypography) private var typography
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        if let caption, !caption.isEmpty {
            BoundedScrollView(maximumHeight: 90) {
                Text(PreviewText.styled(caption, syntax: nil, search: search, link: palette.link))
                    .font(typography.font(at: 13)).lineSpacing(3)
                    .foregroundStyle(.secondary).textSelection(.enabled)
                    .multilineTextAlignment(centered ? .center : .leading)
                    .frame(maxWidth: .infinity, minHeight: 18, alignment: centered ? .center : .leading)
                    .accessibilityIdentifier(centered ? "preview.peek.caption" : "preview.caption")
            }
            .padding(.top, underPoster ? 6 : 0)
        }
    }
}

/// Height that a Peek needs but the current frame cannot show. The strip adds it to grow toward the whole content.
struct PeekOverflow: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Reads the viewport in the same pass as the Peek's own frame, so the two never disagree for a frame.
private struct PeekOverflowReport: ViewModifier {
    /// The height the content wants at a given width.
    let wanted: (CGFloat) -> CGFloat

    func body(content: Content) -> some View {
        content.background {
            GeometryReader { bounds in
                Color.clear.preference(key: PeekOverflow.self,
                                       value: max(0, ceil(wanted(bounds.size.width) - bounds.size.height)))
            }
        }
    }
}

/// Strip Peek content is as tall as it needs. Once the screen has no more room it scrolls above the actions.
struct PeekReading<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var textHeight: CGFloat = 0

    var body: some View {
        ViewThatFits(in: .vertical) {
            content().fixedSize(horizontal: false, vertical: true)
            ScrollView { content() }
                .scrollBounceBehavior(.basedOnSize)
                .onScrollGeometryChange(for: CGFloat.self) { ceil($0.contentSize.height) } action: { _, height in
                    textHeight = height
                }
                .modifier(PeekOverflowReport { _ in textHeight })
        }
    }
}

struct PeekPhoto: View {
    let image: Image
    let caption: String?
    let width: Int
    let height: Int
    let row: HistoryRow
    let openProxy: () -> Void
    var search = ""
    /// The tallest a picture gets. It keeps its own shape and is never enlarged.
    var poster = StripLayout.poster

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            let limit = max(40, min(poster, CGFloat(height)))
            image.resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .frame(maxWidth: .infinity, minHeight: 40, maxHeight: limit)
                .modifier(PeekOverflowReport { min(limit, $0 * CGFloat(height) / CGFloat(max(1, width))) })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Media preview")
                .accessibilityIdentifier("preview.peek.poster")
            PictureCaption(caption: caption, search: search, underPoster: true)
            PreviewMetadata(row: row, summary: "\(width) × \(height) px", media: true, centered: true,
                            openProxy: openProxy)
                .frame(minHeight: 16)
                .padding(.top, caption?.isEmpty == false ? 0 : 6)
        }
    }
}

struct PeekImagePreview: View {
    @ObservedObject var model: MediaPreviewModel
    let media: HistoryMedia
    let row: HistoryRow
    let caption: String?
    let search: String
    var poster: CGFloat? = nil
    let openProxy: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let preview = model.preview, let image = preview.image,
               let width = preview.metadata.width, let height = preview.metadata.height {
                PeekPhoto(image: Image(decorative: image, scale: 1), caption: caption,
                          width: width, height: height, row: row, openProxy: openProxy, search: search,
                          poster: poster ?? StripLayout.poster)
            } else {
                VStack(spacing: 0) {
                    if let error = model.error {
                        Text(error == .tooLarge ? String(localized: "Too large to preview")
                             : String(localized: "Preview unavailable"))
                            .foregroundStyle(DimInk())
                    } else {
                        // The strip holds the poster's place, so the window does not jump twice.
                        ProgressView().controlSize(.small).accessibilityLabel("Loading preview")
                            .frame(maxWidth: .infinity).frame(height: poster)
                    }
                    PictureCaption(caption: caption, search: search, underPoster: poster != nil)
                    PreviewMetadata(row: row, summary: nil, media: true, centered: true, openProxy: openProxy)
                }
            }
        }
        .task { await model.load(media, type: .image) }
        .onDisappear { model.reset() }
    }
}

extension EnvironmentValues {
    @Entry fileprivate var peekTabRow: UUID? = nil
}

// Keep the order of the rendered controls, including links before the action row.
struct PeekTabStop: PreferenceKey, Equatable, Sendable {
    let row: UUID
    let id: UUID
    let focus: @MainActor @Sendable () -> Void

    static var defaultValue: [Self] { [] }

    static func reduce(value: inout [Self], nextValue: () -> [Self]) {
        value.append(contentsOf: nextValue())
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.row == rhs.row && lhs.id == rhs.id }

    static func destination(in stops: [Self], row: UUID, current: UUID?, entering: Bool, backwards: Bool) -> Self? {
        let controls = stops.filter { $0.row == row }
        if entering { return backwards ? nil : controls.first }
        guard let current, let index = controls.firstIndex(where: { $0.id == current }) else { return nil }
        let next = index + (backwards ? -1 : 1)
        return controls.indices.contains(next) ? controls[next] : nil
    }
}

struct PreviewControlFocus: ViewModifier {
    let activate: () -> Void
    var usesNativeFocus = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.peekTabRow) private var peekTabRow
    @FocusState private var focused: Bool
    @State private var tabbed = false
    @State private var id = UUID()

    private var tabStops: [PeekTabStop] {
        guard let peekTabRow, enabled, !usesNativeFocus else { return [] }
        return [PeekTabStop(row: peekTabRow, id: id) { [indicator = $tabbed, target = $focused] in
            indicator.wrappedValue = true
            target.wrappedValue = true
        }]
    }

    func body(content: Content) -> some View {
        let indicated = focused && tabbed
        let control = StripKeyboardFocus(id: id, isPreview: true) {
            tabbed = false
            focused = false
        }
        return Group {
            if usesNativeFocus { content }
            else { content.focusable() }
        }
            .focused($focused)
            .focusEffectDisabled()
            .onChange(of: focused) { _, active in
                // A requested focus change may complete after the Tab event has returned.
                tabbed = active && (tabbed || Self.isTabFocus(in: NSApp.keyWindow))
            }
            .preference(key: PeekTabStop.self, value: tabStops)
            .preference(key: StripKeyboardFocus.self, value: indicated ? control : nil)
            .overlay {
                if indicated {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }
            .onKeyPress(phases: [.down, .repeat]) { press in
                Self.handle(press.key, modifiers: press.modifiers, enabled: enabled, focused: indicated,
                            repeating: press.phase == .repeat, activate: activate) ? .handled : .ignored
            }
    }

    // Opening a peek can focus its first control without keyboard navigation.
    static func isTabFocus(in window: NSWindow?) -> Bool {
        let event = NSApp.currentEvent
        let tab = (event?.type == .keyDown || event?.type == .keyUp) && event?.keyCode == 48
        return tab || (window?.keyViewSelectionDirection ?? .directSelection) != .directSelection
    }

    static func handle(_ key: KeyEquivalent, modifiers: EventModifiers, enabled: Bool, focused: Bool,
                       repeating: Bool, activate: () -> Void) -> Bool {
        guard enabled, focused, modifiers.intersection([.command, .option, .control, .shift]).isEmpty,
              key == .return || key == .space || key == KeyEquivalent("\u{3}") else { return false }
        if !repeating { activate() }
        return true
    }
}

@MainActor @ViewBuilder
func previewButton<Label: View>(focusable: Bool = true, action: @escaping () -> Void,
                                @ViewBuilder label: () -> Label) -> some View {
    let button = Button(action: action, label: label)
    if focusable {
        button.modifier(PreviewControlFocus(activate: action))
    } else {
        button.focusable(false)
    }
}

private struct PreviewWorkspace: View {
    let row: HistoryRow
    @ObservedObject var vm: HistoryPanelViewModel
    @ObservedObject var controller: PreviewController
    @State private var media: HistoryMedia?
    @StateObject private var mediaModel = MediaPreviewModel()
    @StateObject private var textFile = MediaPreviewModel()
    @State private var isTextFile = false
    @State private var companion: String?
    @State private var loading = false
    @State private var failed = false
    @State private var readingHeight: CGFloat = 172
    @State private var settled: MediaLoadState?
    @State private var transformAnchor = PreviewMenuAnchor.Reference()
    @State private var transformButtonVisible = false
    @Environment(\.paperNestPalette) private var palette
    @Environment(\.rowThumbnail) private var rowThumbnail

    private var selected: Bool { row.isSelectedInPreview(vm) }

    private var revealed: Bool { vm.isRevealed(row.id) }
    private var covered: Bool { vm.isMaskedForRecording && !revealed }
    private var concealed: Bool { covered || (row.isProtected && (!revealed || vm.revealedContent[row.id] == nil)) }
    private var currentDetail: ItemDetail? { vm.detail.flatMap { $0.id == row.id ? $0 : nil } }
    private var isMedia: Bool { row.isProxy || row.hasFileURL || [.file, .image, .video, .music].contains(row.primaryType) }
    private var authorizedMedia: Bool { selected && !concealed && !row.isProtected && row.isAvailable && isMedia }
    private var peek: Bool { vm.allowsPeek && vm.peekedID == row.id }
    private var stripPeek: Bool { peek && vm.displayMode == .strip }
    /// A strip player holds its full height at once and settles on the media's own size.
    private var peekMediaHeight: CGFloat? {
        guard stripPeek, mediaModel.error == nil else { return 202 }
        // The audio player sizes itself once it is ready.
        if row.primaryType == .music { return mediaModel.preview == nil ? 270 : nil }
        guard row.primaryType == .video else { return 202 }
        var poster = StripLayout.poster
        if let size = mediaModel.preview?.metadata, let width = size.width, let height = size.height,
           width > 0, height > 0 {
            poster = min(poster, (StripLayout.player * CGFloat(height) / CGFloat(width)).rounded())
        }
        // The controls, the gap and the one-line summary under the picture.
        return poster + 34 + 12 + 16
    }
    /// The room the loaded picture or player takes, so the strip does not change its height twice.
    private var loadingHeight: CGFloat? {
        guard stripPeek else { return nil }
        if row.primaryType == .image { return bodyInsets.top + StripLayout.poster + 16 }
        return [.video, .music].contains(row.primaryType) ? peekMediaHeight.map { $0 + bodyInsets.top } : nil
    }
    private var peekTabRow: UUID? {
        // Markdown has its own native mode picker before the action row.
        guard peek, current, !vm.isMaskedForRecording, !row.isProtected, !isMedia, row.primaryType == .text,
              case .text(let text) = currentDetail?.body, !PreviewText.markdown(text) else { return nil }
        return row.id
    }

    private var showOrigin: Bool { !covered && !row.isProtected && !row.unreadable && !row.requiresRecopy }
    private var editing: Bool { controller.editing?.id == row.id && controller.editing?.revision == row.revision }
    private var current: Bool { selected && !controller.isEditing && vm.hasCurrentResults }
    private var access: PreviewActionAccess {
        PreviewActionAccess(row: row, recording: vm.isMaskedForRecording, revealed: revealed && !concealed)
    }

    private var canEdit: Bool {
        guard !vm.isMaskedForRecording, !concealed, row.isAvailable, row.revision != nil,
              vm.displayMode == .full || !row.isProtected else { return false }
        if isTextFile { return textFile.preview?.text != nil && controller.saveFile != nil }
        guard !row.isProxy else { return false }
        guard controller.saveText != nil, row.hasPlainText, !row.hasFileURL else { return false }
        return row.canEditInline || companion != nil
    }

    var body: some View {
        Group {
            if selected {
                VStack(spacing: 0) {
                    if !peek {
                        header
                        HistoryRule()
                    }
                    if editing {
                        if !concealed && controller.editing == PreviewIdentity.selected(in: vm) {
                            if stripPeek { stripEditorHeader }
                            PreviewEditor(controller: controller, row: row, strip: stripPeek)
                        }
                    } else {
                        content.frame(maxWidth: .infinity, maxHeight: peek ? nil : .infinity)
                        footer
                    }
                }
                .padding(.leading, peek ? 3 : 0)
                .environment(\.peekTabRow, peekTabRow)
            }
        }
        .environment(\.contentTypography, ContentTypography(vm.settings))
        .task(id: loadState) {
            clearMedia()
            settled = loadState
            if !editing && authorizedMedia { await load() }
        }
        .onDisappear { clearMedia() }
        .onChange(of: detailsReady, initial: true) { _, ready in
            guard ready, vm.takeDetailsRequest(for: row.id) else { return }
            controller.showingDetails = infoAccess != .hidden
        }
        .onChange(of: transformPreview.error) { _, error in
            guard error != nil else { return }
            if isTextFile { controller.showingDetails = false }
            vm.presentedTransformMenu?.cancelTracking()
        }
        .onChange(of: unavailableTransformRequest, initial: true) { _, request in
            if let request, vm.transformMenuRequest == request { vm.cancelTransformMenuRequest() }
        }
    }

    private struct MediaLoadState: Equatable {
        let editing: Bool
        let authorized: Bool
        let waitingForDetail: Bool
    }

    private var loadState: MediaLoadState {
        MediaLoadState(editing: editing, authorized: authorizedMedia,
                       waitingForDetail: authorizedMedia && controller.loadMedia == nil && currentDetail == nil)
    }

    // Loading closes an open popover, so a waiting "Show details" opens it only after that reset.
    private var detailsReady: Bool {
        vm.detailsRequest == row.id && selected && vm.hasCurrentResults &&
            settled == loadState && !loadState.waitingForDetail
    }

    private var title: String {
        if covered { return String(localized: "Masked record") }
        if row.unreadable { return String(localized: "Can’t read this item") }
        if row.isProtected { return String(localized: "Protected item") }
        if row.requiresRecopy { return String(localized: "Copy the original again") }
        if let name = row.referenceName { return name }
        if row.originalUnavailable { return String(localized: "Original unavailable") }
        if let name = textFile.preview?.metadata.fileName { return name }
        var text: String?
        if let detail = currentDetail, case .text(let value) = detail.body { text = value }
        if let kind = PreviewInfoFormats.kindName(row.primaryType, text: text) { return kind }
        return row.fileName ?? CaptureAnimationCategoryList.settingsLabel(for: row.primaryType)
    }

    private var header: some View {
        PreviewHeader(title: title) {
            if covered || (row.isProtected && !vm.isMaskedForRecording) {
                ClipCategoryChip(type: .credential, size: 28, hidden: !revealed)
            } else if showOrigin {
                originTile
            }
        } detail: {
            if covered {
                Text("Reveal to view this item").font(.system(size: 11.5)).foregroundStyle(DimInk())
            } else if row.isProtected && !vm.isMaskedForRecording {
                HStack(spacing: 5) {
                    Text(verbatim: PreviewRetention.origin(row.secretOrigin))
                        .lineLimit(1).truncationMode(.tail)
                        .accessibilityIdentifier("preview.secret.origin")
                    Text(verbatim: "·").accessibilityHidden(true)
                    PreviewRetention(row: row)
                }
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
            } else if showOrigin {
                PreviewOrigin(row: row)
            }
        } tools: {
            if editing {
                editingTag
            } else {
                tools
            }
        }
    }

    private var headerPicture: NSImage? {
        guard [.image, .video].contains(row.primaryType) else { return nil }
        if let loaded = rowThumbnail, loaded.id == row.id, loaded.revision == row.revision { return loaded.image }
        // Rows without thumbnails publish none, so the preview's own picture stands in.
        return mediaModel.preview?.image.map { NSImage(cgImage: $0, size: .zero) }
    }

    @ViewBuilder private var originTile: some View {
        if let headerPicture {
            Image(nsImage: headerPicture).resizable().aspectRatio(contentMode: .fill)
                .frame(width: 34, height: 28)
                .overlay {
                    if row.primaryType == .video {
                        PlayMark()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .accessibilityHidden(true)
        } else {
            ClipCategoryChip(type: row.primaryType, size: 28,
                             swatch: row.primaryType == .color ? PreviewText.swatch(row.preview) : nil)
        }
    }

    private var editingTag: some View {
        Text("Editing").font(.system(size: 11, weight: .medium)).foregroundStyle(palette.link)
            .padding(.horizontal, 6).padding(.vertical, 1.5)
            .background(palette.link.opacity(0.14), in: RoundedRectangle(cornerRadius: 5))
    }

    private var stripEditorHeader: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                ClipCategoryChip(type: row.primaryType, size: 20)
                Text(verbatim: title).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    .accessibilityIdentifier("preview.title")
                Spacer(minLength: 0)
                editingTag
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .frame(minHeight: 36)
            HistoryRule()
        }
    }

    private var infoAccess: PreviewInfoAccess {
        guard current else { return .hidden }
        return PreviewInfoAccess(row: row, recording: vm.isMaskedForRecording, revealed: revealed)
    }

    private var saveAction: (() -> Void)? {
        let target = access
        guard target.canSave else { return nil }
        return {
            target.requestSave(in: vm, controller: controller) { row in
                vm.requestSaveToFile(row.id)
            }
        }
    }

    @ViewBuilder private var details: some View {
        Group {
            switch infoAccess {
            case .hidden:
                EmptyView()
            case .protectedItem(let origin, let pinned, let expiresAt):
                ProtectedPreviewInfo(origin: origin, pinned: pinned, expiresAt: expiresAt, save: saveAction)
            case .ordinary:
                PreviewInfo(row: row, detail: currentDetail, isMedia: isMedia,
                            model: isTextFile ? textFile : mediaModel, save: saveAction)
            }
        }
        .background(ProtectedWindowAttachment())
        .onExitCommand { controller.showingDetails = false }
    }

    @ViewBuilder private var tools: some View {
        if canEdit {
            icon("pencil", isTextFile ? String(localized: "Edit file") : String(localized: "Edit item")) {
                perform(.editItem)
            }
                .accessibilityIdentifier("preview.edit")
        }
        let target = access
        if current, target.canSave, target.isCurrent(in: vm), vm.onRequestExport != nil {
            icon("square.and.arrow.down", String(localized: "Save to File…"), dims: !controller.showingDetails || vm.isAuthenticating) {
                target.requestSave(in: vm, controller: controller, fromHeader: true) { item in
                    vm.requestSaveToFile(item.id)
                }
            }
            .disabled(controller.showingDetails || vm.isAuthenticating)
            .accessibilityIdentifier("preview.save")
        } else if current, row.isProtected, row.hasPlainText, !vm.isMaskedForRecording, vm.onRequestExport != nil {
            // A covered secret shows where Save will be. Only Reveal makes it work.
            icon("square.and.arrow.down", String(localized: "Save to File…")) {}
                .disabled(true)
                .accessibilityIdentifier("preview.save")
        }
        if infoAccess != .hidden {
            icon("info.circle", String(localized: "Show item details")) { perform(.showDetails) }
                .accessibilityIdentifier("preview.info")
                .popover(isPresented: $controller.showingDetails) { details }
        }
        if vm.isMaskedForRecording { recordingEye }
        moreButton(header: true)
    }

    private func toggleReveal() {
        guard selected, !editing, row.canRevealInPreview else { return }
        vm.toggleReveal(rowID: row.id)
    }

    private var recordingEye: some View {
        icon(revealed ? "eye.slash" : "eye",
             revealed ? String(localized: "Hide item") : String(localized: "Reveal item"), action: toggleReveal)
            .disabled(!row.canRevealInPreview)
            .accessibilityIdentifier("preview.reveal")
    }

    private func icon(_ symbol: String, _ title: String, dims: Bool = true,
                      action: @escaping () -> Void) -> some View {
        previewButton(action: action) { Self.glyph(symbol) }
            .buttonStyle(ReviewIconStyle(dims: dims)).help(title).accessibilityLabel(title)
    }

    /// SF draws the pencil small and the eye heavy beside the other header symbols.
    @ViewBuilder private static func glyph(_ symbol: String) -> some View {
        switch symbol {
        case "pencil": Image(systemName: symbol).font(.system(size: 16, weight: .medium))
        case "eye", "eye.slash": Image(systemName: symbol).font(.system(size: 12))
        default: Image(systemName: symbol)
        }
    }

    private var bodyInsets: EdgeInsets {
        // A picture with a caption needs the last points to keep the pane's width.
        let captioned = row.primaryType == .image && companion?.isEmpty == false
        return EdgeInsets(top: peek ? 12 : 15, leading: 16, bottom: peek ? 0 : captioned ? 10 : 15, trailing: 16)
    }

    @ViewBuilder private var content: some View {
        if covered {
            VStack(spacing: 12) {
                Image(systemName: "eye.slash").font(.system(size: 32, weight: .light))
                    .foregroundStyle(.secondary).accessibilityHidden(true)
                Text("Record masked").font(.system(size: 13, weight: .semibold))
                Text("Only one item can be revealed at a time. A camera or recorder can see what you reveal.")
                    .font(.system(size: 12)).lineSpacing(3)
                    .multilineTextAlignment(.center).foregroundStyle(palette.dim).frame(maxWidth: 290)
            }.padding(.horizontal, 16).padding(.top, peek ? 12 : 0)
        } else if row.unreadable {
            Text("Can’t read this item").foregroundStyle(DimInk())
        } else if row.isProtected {
            protectedContent
        } else if row.requiresRecopy {
            VStack {
                ContentUnavailableView("Original needs verification", systemImage: "doc.badge.clock",
                                       description: Text("This older file reference cannot verify the original. Copy the file again in Finder."))
                metadata(nil)
            }.padding(16)
        } else if row.originalUnavailable {
            VStack(spacing: 8) {
                missingOriginal.frame(maxWidth: .infinity, maxHeight: .infinity)
                if current && !vm.isMaskedForRecording {
                    metadata(nil, media: true).padding(.horizontal, 16)
                }
            }
            .padding(.bottom, peek ? 6 : 16)
        } else if isTextFile {
            if let file = textFile.preview, let text = file.text {
                VStack(spacing: 12) {
                    textViewer(text, markdown: file.markdown, file: true)
                    if file.truncated {
                        Text("Preview may be shortened. The editor opens the full document.")
                            .font(.caption).foregroundStyle(DimInk())
                    }
                    metadata(file.metadata.summary, media: true)
                }.padding(bodyInsets)
            } else if textFile.error != nil {
                unavailable
            } else {
                loadingView(String(localized: "Opening document…"))
            }
        } else if let media, peek, row.primaryType == .image {
            PeekImagePreview(model: mediaModel, media: media, row: row, caption: companion,
                             search: vm.searchText, poster: stripPeek ? StripLayout.poster : nil, openProxy: openProxy)
                .padding(bodyInsets)
        } else if let media {
            VStack(alignment: .leading, spacing: 12) {
                MediaPreview(media: media, row: row, model: mediaModel, growing: stripPeek, peek: peek,
                             caption: PictureCaption(caption: companion, search: vm.searchText, centered: false)) { info in
                    // A picture names its pixel size right under itself, so the line names its formats instead.
                    let texts = row.primaryType == .image ? PreviewInfoFormats.textNames(currentDetail?.formats ?? []) : []
                    return metadata(info?.line(dimensions: row.primaryType != .image, also: texts), media: true)
                }
                .frame(idealHeight: peek ? peekMediaHeight : nil, maxHeight: peek ? peekMediaHeight : nil)
                .frame(maxWidth: peek && row.primaryType == .video ? (stripPeek ? StripLayout.player : 295) : .infinity)
                .frame(maxWidth: .infinity)
                .modifier(PeekOverflowReport { _ in stripPeek ? peekMediaHeight ?? 0 : 0 })
                .onChange(of: mediaModel.preview?.asset != nil, initial: true) { _, _ in startRequestedPlayback() }
                .onChange(of: vm.stripPlayback) { _, _ in startRequestedPlayback() }
            }
            .padding(bodyInsets)
        } else if isMedia {
            if loading {
                loadingView(String(localized: "Loading preview…"))
                    .frame(height: loadingHeight)
            } else if failed {
                unavailable
            }
        } else if let detail = currentDetail, case .text(let text) = detail.body {
            let markdown = [.text, .personalInfo].contains(row.primaryType) && PreviewText.markdown(text)
            VStack(alignment: .leading, spacing: 12) {
                if row.primaryType == .color, let swatch = PreviewText.swatch(text) {
                    if stripPeek {
                        PeekReading { colorPreview(text, swatch: swatch) }
                    } else {
                        GeometryReader { bounds in
                            ScrollView { colorPreview(text, swatch: swatch).frame(minHeight: bounds.size.height) }
                        }
                        .frame(height: peek ? 172 : nil)
                    }
                } else {
                    textViewer(text, markdown: markdown)
                }
                if !peek { metadata(textSummary(detail, markdown: markdown)) }
            }
            .padding(bodyInsets)
        } else {
            unavailable
        }
    }

    /// A card's play button can arrive before this Peek has prepared the asset.
    private func startRequestedPlayback() {
        guard mediaModel.preview?.asset != nil, vm.takeStripPlayback(for: row) else { return }
        if !mediaModel.playing { mediaModel.togglePlayback() }
    }

    private struct MaskBottom: PreferenceKey {
        static var defaultValue: Anchor<CGPoint>? { nil }
        static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) {
            value = nextValue() ?? value
        }
    }

    private var protectedContent: some View {
        let text = revealed ? vm.revealedContent[row.id] : nil
        return VStack(spacing: peek ? 6 : 10) {
            if vm.isMaskedForRecording, let text {
                PreviewTextView(source: text, syntax: nil, markdown: false, sensitive: true)
                    .frame(idealHeight: peek ? 110 : nil, maxHeight: peek ? 110 : nil)
            } else {
                if !peek { Spacer(minLength: 0) }
                if text == nil {
                    protectedCover
                } else {
                    protectedCover.hidden()
                        .anchorPreference(key: MaskBottom.self, value: .bottom) { $0 }
                }
            }
            if row.isAvailable && (!vm.isMaskedForRecording || text != nil) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { secretActions }.fixedSize()
                    VStack(spacing: 8) { secretActions }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if !vm.isMaskedForRecording {
                if peek { metadata(nil) }
                else { Spacer(minLength: 0) }
            }
        }
        .frame(maxWidth: .infinity)
        // Keep the scrolling reveal behind the controls so it cannot intercept correction clicks.
        .backgroundPreferenceValue(MaskBottom.self) { bottom in
            if let bottom, let text {
                GeometryReader { bounds in
                    RevealedText(text: text, spacing: peek ? 4 : 8)
                        .frame(width: bounds.size.width, height: max(0, bounds[bottom].y), alignment: .bottom)
                }
            }
        }
        .padding(bodyInsets)
    }

    private var protectedCover: some View {
        VStack(spacing: peek ? 6 : 10) {
            Image(systemName: "lock").font(.system(size: 26)).foregroundStyle(.secondary).frame(height: 32)
            Text("Protected item").font(.system(size: 13, weight: .semibold))
            Text("Hidden from content search and transforms.")
                .font(.system(size: 12)).foregroundStyle(DimInk()).multilineTextAlignment(.center)
        }
    }

    @ViewBuilder private var secretActions: some View {
        if !vm.isMaskedForRecording {
            let title = revealed ? String(localized: "Hide again") : String(localized: "Reveal…")
            previewButton(action: toggleReveal) {
                HStack(spacing: 5) {
                    Image(systemName: revealed ? "eye.slash" : "eye")
                    Text(title)
                }
                .font(.system(size: 12, weight: .medium))
                .fixedSize()
            }
            .buttonStyle(ReviewButtonStyle(width: 104))
            .disabled(!row.canRevealInPreview)
            .accessibilityLabel(title)
            .accessibilityIdentifier("preview.reveal")
        }
        let target = access
        previewButton {
            guard !controller.isEditing else { return }
            target.requestCorrection(in: vm)
        } label: {
            HStack(spacing: 5) {
                MoveOutGlyph()
                    .stroke(style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
                    .frame(width: 14, height: 14)
                Text("Move out of Secrets…")
            }
            .font(.system(size: 12, weight: .medium))
            .fixedSize()
        }
        .buttonStyle(ReviewButtonStyle(width: 168))
        .disabled(!current || !target.canCorrect)
        .accessibilityLabel("Move out of Secrets…")
        .accessibilityIdentifier("preview.correctSecret")
    }

    private var missingOriginal: some View {
        let inBin = row.fileAvailability == .inBin
        let deleted = row.fileAvailability == .deleted
        let message = inBin
            ? String(localized: "Restore the original in Finder to use it again. The reference stays in History.")
            : deleted
            ? String(localized: "The reference stays in History. Locate a restored original to preview or paste again.")
            : String(localized: "Reconnect the drive, check access or locate the original. This reference stays in History.")
        return VStack(spacing: 10) {
            Image(systemName: inBin ? "trash" : "exclamationmark.triangle")
                .font(.system(size: 32, weight: .light)).frame(width: 42, height: 42)
                .foregroundStyle(.secondary).accessibilityHidden(true)
            Text(inBin ? String(localized: "Original in Bin") : deleted ? String(localized: "Original deleted")
                 : String(localized: "Original file unavailable"))
                .font(.system(size: 17, weight: .semibold))
            Text(message)
                .font(.system(size: 12)).lineSpacing(4).foregroundStyle(.secondary)
                .frame(maxWidth: 310).fixedSize(horizontal: false, vertical: true)
            if row.revision != nil {
                previewButton(action: openProxy) { Text("Locate original…") }
                    .buttonStyle(ReviewButtonStyle(width: 122))
                    .accessibilityIdentifier("preview.locate")
                    .padding(.top, 5)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16)
    }

    private var unavailable: some View {
        VStack {
            Text("Preview unavailable").foregroundStyle(DimInk()).frame(maxWidth: .infinity, maxHeight: .infinity)
            metadata(nil)
        }.padding(16)
    }

    private func loadingView(_ label: String) -> some View {
        VStack {
            ProgressView(label).frame(maxWidth: .infinity, maxHeight: .infinity)
            metadata(nil)
        }.padding(16)
    }

    private func openProxy() {
        guard selected, showOrigin, row.isProxy, row.revision != nil else { return }
        if row.originalUnavailable { vm.relinkProxy(rowID: row.id) }
        else { vm.showInFinder(rowID: row.id) }
    }

    private func metadata(_ summary: String?, media: Bool = false) -> PreviewMetadata {
        PreviewMetadata(row: row, summary: summary, media: media, openProxy: openProxy)
    }

    private func textSummary(_ detail: ItemDetail, markdown: Bool) -> String {
        var formats = PreviewInfoFormats.textNames(detail.formats)
        if markdown { formats.insert("Markdown", at: 0) }
        let size = PreviewMetadata.size(detail.byteSize)
        return formats.isEmpty ? size : formats.asList + " · " + size
    }

    private func colorPreview(_ text: String, swatch: Color) -> some View {
        let enabled = !vm.isMaskedForRecording && row.canTransformText && row.revision != nil &&
            vm.availableTransforms.contains { $0.id == BuiltinTransform.colorFormat.id }
        return VStack(alignment: .leading, spacing: 12) {
            RoundedRectangle(cornerRadius: 9)
                .fill(swatch)
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.secondary.opacity(0.25)))
                .frame(minHeight: 76, maxHeight: .infinity)
                .overlay {
                    Text(verbatim: text).font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white).multilineTextAlignment(.center)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 6))
                        .padding(.horizontal, 12)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Color sample").accessibilityValue(Text(verbatim: text))
                .accessibilityIdentifier("preview.color.sample")
            VStack(spacing: 0) {
                ForEach(TransformColorFormat.allCases, id: \.self) { format in
                    if let value = try? format.convert(text) {
                        if format != .hex { HistoryRule() }
                        previewButton {
                            guard let revision = row.revision else { return }
                            vm.reviewColor(format, id: row.id, revision: revision)
                        } label: {
                            HStack(spacing: 6) {
                                Text(verbatim: format.rawValue).font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(DimInk()).frame(width: 42, alignment: .leading)
                                Text(verbatim: value).font(.system(size: 11.5, design: .monospaced))
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                                if enabled { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary) }
                            }
                            .multilineTextAlignment(.leading)
                            .padding(.horizontal, 8).padding(.vertical, 7).frame(minHeight: 29)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!enabled)
                        .accessibilityIdentifier("preview.color." + format.rawValue)
                        .help(format.previewHelp(enabled: enabled))
                        .accessibilityHint(format.previewHelp(enabled: enabled))
                    }
                }
            }
            .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.secondary.opacity(0.22)).allowsHitTesting(false) }
        }
    }

    private func textViewer(_ text: String, markdown: Bool, file: Bool = false) -> some View {
        // A file is prose or Markdown by its name, so its text is not guessed to be code.
        let language = markdown || file ? nil : PreviewText.language(text)
        let openLink: (() -> Void)? = access.canOpenLink(text) ? {
            guard current, access.canOpenLink(text), currentDetail?.body == .text(text) else { return }
            vm.openLinkRow(id: row.id)
        } : nil
        let embedded: ((String) -> Void)?
        if !markdown, !file, language == nil, !vm.isMaskedForRecording,
           current, row.primaryType == .text, !row.isProtected, row.canTransformText,
           let revision = row.revision {
            embedded = { address in
                guard current, currentDetail?.body == .text(text) else { return }
                vm.openEmbeddedLink(address, id: row.id, revision: revision)
            }
        } else {
            embedded = nil
        }
        let reader = PreviewTextView(source: text, syntax: language, markdown: markdown && vm.settings.renderMarkdown,
                                     search: vm.searchText, block: markdown, openLink: openLink,
                                     openEmbeddedLink: embedded, isCode: [.code, .data].contains(row.primaryType))
        return VStack(spacing: 12) {
            if markdown {
                MarkdownModeBar(preview: vm.settingsBinding.renderMarkdown)
            }
            if !peek {
                reader
            } else if !reader.block, !reader.isCode, language == nil, openLink == nil {
                let reading = Group {
                    if let links = reader.embeddedLinks {
                        links
                    } else {
                        Text(PreviewText.styled(text, syntax: nil, search: vm.searchText, link: palette.link))
                            .textSelection(.enabled)
                            .accessibilityIdentifier("preview.peek.reading")
                    }
                }
                .font(ContentTypography(vm.settings).font(at: PreviewTextView.readingSize)).lineSpacing(5)
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
                if stripPeek {
                    PeekReading { reading }
                } else {
                    BoundedScrollView(maximumHeight: 172) { reading }
                }
            } else {
                // History stops at its reading limit. The strip takes the whole text and lets its layout decide.
                let limit: CGFloat = stripPeek ? .infinity : 172
                reader
                    .onScrollGeometryChange(for: CGFloat.self) { geometry in
                        min(limit, ceil(geometry.contentSize.height))
                    } action: { _, height in
                        if height > 0 { readingHeight = height }
                    }
                    .frame(idealHeight: readingHeight, maxHeight: readingHeight)
                    .modifier(PeekOverflowReport { _ in stripPeek ? readingHeight : 0 })
            }
        }
    }

    private var transformTarget: PreviewActionAccess.TransformTarget? {
        guard current, !vm.availableTransforms.isEmpty else { return nil }
        return access.transformTarget(file: isTextFile, editable: canEdit)
    }

    private var footer: some View {
        Group(subviews: actions) { buttons in
            if !buttons.isEmpty {
                if !peek { HistoryRule() } else { HistoryRule().padding(.horizontal, 16).padding(.top, 8) }
                PreviewActionLayout {
                    ForEach(buttons) { $0 }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, peek ? 16 : 13)
                .padding(.vertical, 11)
            }
        }
    }

    @ViewBuilder private var actions: some View {
        deliveryButtons
        menus
        if peek {
            moreButton(header: false)
                .popover(isPresented: $controller.showingDetails) { details }
            if vm.isMaskedForRecording { recordingEye }
            if !vm.isMaskedForRecording, !row.isProtected, !isMedia, row.isAvailable, case .text = currentDetail?.body,
               !row.pinned, row.expiresAt != nil {
                PreviewRetention(row: row, header: false).font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var deliveryButtons: some View {
        // The strip keeps its explicit action next to Paste on click. A masked record offers neither.
        if !covered && row.isAvailable && (vm.displayMode == .strip || vm.tapAction() != .paste) {
            previewButton {
                guard current, !vm.isMaskedForRecording else { return }
                vm.pasteRow(id: row.id, asPlainText: false)
            } label: {
                HStack(spacing: 5) {
                    if vm.pastes {
                        Image(systemName: "return").font(.system(size: 9, weight: .medium))
                    } else {
                        Image(systemName: "doc.on.doc")
                    }
                    Text(vm.pastes ? String(localized: "Paste") : String(localized: "Copy"))
                }
                .font(.system(size: 12, weight: .medium))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(vm.pastes ? String(localized: "Paste") : String(localized: "Copy"))
            }
            .buttonStyle(ReviewButtonStyle.previewDelivery)
            .disabled(vm.isMaskedForRecording || !current)
            .accessibilityIdentifier("preview.paste")
            .help(vm.settings.shortcuts[.paste].label)
        }
        if !vm.isMaskedForRecording && row.hasPlainText && row.isAvailable {
            previewButton {
                guard current, !vm.isMaskedForRecording else { return }
                vm.pasteRow(id: row.id, asPlainText: true)
            } label: {
                Text(vm.pastes ? String(localized: "Paste as text") : String(localized: "Copy as text"))
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(ReviewButtonStyle.previewPlain)
            .disabled(!current)
            .accessibilityIdentifier("preview.plain")
            .help(vm.settings.shortcuts[.plain].label)
        }
    }

    private var transformPreview: MediaPreviewModel {
        isTextFile ? textFile : mediaModel
    }

    private var transformChoices: PreviewTransformChoices? {
        guard canUseTransformMenu else { return nil }
        let choices = access.transformChoices(file: isTextFile, editable: canEdit, in: vm, preview: transformPreview)
        // Reserve the button's layout during loading, but remove it on failure without a text route.
        return choices.all.isEmpty && !(choices.hasMedia && waitingForMedia) ? nil : choices
    }

    @ViewBuilder private func transformButtons(_ choices: [PreviewTransformChoices.Choice]) -> some View {
        ForEach(choices) { choice in
            Button(choice.title) { requestTransform(choice) }
        }
    }

    private func requestTransform(_ choice: PreviewTransformChoices.Choice) {
        choice.request(access: access, file: isTextFile, editable: canEdit, in: vm,
                       preview: transformPreview, controller: controller)
    }

    private var canUseTransformMenu: Bool {
        current && !vm.isMaskedForRecording && !vm.isAuthenticating && access.isCurrent(in: vm)
    }

    @ViewBuilder private func transformMenu(_ choices: PreviewTransformChoices) -> some View {
        if !choices.pins.isEmpty {
            transformButtons(choices.pins)
            Divider()
        }
        if transformTarget != nil {
            Menu("All transforms…") { transformButtons(choices.all) }
        } else if !choices.unpinned.isEmpty {
            transformButtons(choices.unpinned)
            Divider()
        }
        if let manage = vm.onManageTransforms {
            Button("Edit pinned transforms…") { if canUseTransformMenu { manage() } }
        }
        Menu("Switch set…") {
            let catalog = vm.settings.historyCatalog
            Button(catalog.basic.choice.name) {
                if canUseTransformMenu { vm.chooseTransformSet(catalog.basic.id) }
            }
            Button("Custom") { if canUseTransformMenu { vm.chooseTransformSet("custom") } }
            ForEach(catalog.activities) { activity in
                Button(activity.choice.name) {
                    if canUseTransformMenu { vm.chooseTransformSet(activity.id) }
                }
            }
        }
    }

    // A cold menu request must wait for media even when caption actions are already available.
    private var waitingForMedia: Bool {
        authorizedMedia && !failed && transformPreview.preview == nil && transformPreview.error == nil
    }

    private var unavailableTransformRequest: UUID? {
        guard let request = vm.transformMenuRequest, authorizedMedia, canUseTransformMenu,
              controller.loadMedia != nil || currentDetail != nil,
              failed || transformPreview.error != nil, transformChoices == nil else { return nil }
        return request
    }

    private func presentTransformMenu(_ request: UUID) async {
        guard await vm.takeTransformMenuRequest(request, for: row, using: controller) else { return }
        OpenMenus.present { popUpTransformMenu() }
    }

    private func popUpTransformMenu() {
        guard vm.presentedTransformMenu == nil, transformButtonVisible, let view = transformAnchor.view,
              !view.isHiddenOrHasHiddenAncestor, !view.visibleRect.isEmpty,
              let window = view.window, window.isVisible, window.isKeyWindow, window.attachedSheet == nil,
              let choices = transformChoices, !choices.all.isEmpty else { return }
        let menu = NSHostingMenu(rootView: transformMenu(choices))
        vm.presentedTransformMenu = menu
        defer { vm.presentedTransformMenu = nil }
        menu.popUp(positioning: nil, at: NSPoint(x: view.bounds.minX, y: view.bounds.minY), in: view)
    }

    @ViewBuilder private var menus: some View {
        if let choices = transformChoices {
            let request = transformButtonVisible && !waitingForMedia ? vm.transformMenuRequest : nil
            Menu { transformMenu(choices) } label: {
                PreviewTransformLabel()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Transform")
            }
            .menuStyle(.button).menuIndicator(.hidden).buttonStyle(ReviewButtonStyle.previewTransform).fixedSize()
            .modifier(PreviewControlFocus(activate: popUpTransformMenu))
            .disabled(choices.all.isEmpty)
            .accessibilityLabel("Transform")
            .accessibilityIdentifier("preview.transform")
            .background(PreviewMenuAnchor(reference: transformAnchor).allowsHitTesting(false).accessibilityHidden(true))
            .onGeometryChange(for: Bool.self) { geometry in
                let button = CGRect(origin: .zero, size: geometry.size)
                return !button.isEmpty && (geometry.bounds(of: .scrollView)?.intersects(button) ?? true)
            } action: { transformButtonVisible = $0 }
            .task(id: request) {
                if let request { await presentTransformMenu(request) }
            }
        }
    }

    private func moreButton(header: Bool) -> some View {
        PreviewMoreButton(header: header, controller: controller) { window, frame in
            guard current else { return }
            let recording = vm.isMaskedForRecording
            let wasRevealed = revealed
            let choices = transformChoices
            let sections = PreviewMoreMenu.sections(
                row: row, locked: vm.isLocked, recording: recording, revealed: wasRevealed && !concealed,
                canEdit: canEdit, file: isTextFile, customExpiration: controller.onExpiration != nil,
                autoPasteEnabled: vm.pastes, choices: choices
            )
            RowMenuPresenter.popUp(sections: sections, at: frame, in: window,
                                   preferences: vm.settings.shortcuts,
                                   onCustomExpiration: {
                                       guard selected, !editing else { return }
                                       controller.chooseExpiration(for: row)
                                   }) { action in
                guard recording == vm.isMaskedForRecording, wasRevealed == revealed else { return }
                perform(action, choices: choices)
            }
        }
        .disabled(!vm.hasCurrentResults)
    }

    private func perform(_ action: RowMenuAction, choices: PreviewTransformChoices? = nil) {
        guard current else { return }
        if case .pasteWithTransform = action {
            if let choice = choices?.choice(for: action) { requestTransform(choice) }
            return
        }
        if action == .moveOutOfSecrets {
            access.requestCorrection(in: vm)
            return
        }
        if action == .showDetails {
            if infoAccess != .hidden { controller.showingDetails.toggle() }
            return
        }
        if action == .editItem && !canEdit { return }
        vm.performMenuAction(action, rowID: row.id)
    }

    private func load() async {
        guard let target = PreviewIdentity.selected(in: vm), target.id == row.id else { return }
        loading = true
        defer { if !Task.isCancelled { loading = false } }
        let value: HistoryMedia?
        if let provider = controller.loadMedia {
            value = await provider(row)
        } else if let detail = currentDetail, case .image(let bytes) = detail.body, !row.isProxy && !row.hasFileURL {
            let uti = detail.formats.first { PasteboardUTI.mediaType(for: $0.uti) == .image }?.uti
            value = .inline(uti: uti ?? PasteboardUTI.png, data: bytes)
        } else {
            value = nil
        }
        guard stillVisible(target) else { return }
        guard let value, PreviewIdentity.matchesMedia(value, row: row) else { failed = true; return }
        if row.primaryType == .file && (row.hasFileURL || row.isProxy) {
            let info = try? await MediaPreviewSupport.metadata(for: value, type: .file)
            guard stillVisible(target) else { return }
            if let info, ["TXT", "MD", "MARKDOWN"].contains(info.format.uppercased()) {
                // Use the media model's live lease and bounded preview. The editor reopens the full file.
                isTextFile = true
                await textFile.load(value, type: .file)
                return
            }
        }
        media = value
        if row.primaryType == .image && row.hasPlainText && !row.isProxy && !row.hasFileURL {
            let text = await controller.loadAttachedText?(row)
            if stillVisible(target) { companion = text }
        }
    }

    private func stillVisible(_ target: PreviewIdentity) -> Bool {
        !Task.isCancelled && !editing && authorizedMedia && target == PreviewIdentity.selected(in: vm)
    }

    private func clearMedia() {
        media = nil
        mediaModel.reset()
        companion = nil
        textFile.reset()
        isTextFile = false
        failed = false
        loading = false
        controller.showingDetails = false
    }
}

/// The tile, title and origin above a preview. The sample in Setup uses it with its own rows.
struct PreviewHeader<Tile: View, Detail: View, Tools: View>: View {
    let title: String
    @ViewBuilder let tile: Tile
    @ViewBuilder let detail: Detail
    @ViewBuilder let tools: Tools

    var body: some View {
        HStack(spacing: 6) {
            tile.padding(.trailing, 4)
            VStack(alignment: .leading, spacing: 3.5) {
                Text(verbatim: title).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    .accessibilityIdentifier("preview.title")
                detail
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            tools
        }
        .padding(.leading, 15).padding(.trailing, 12)
        .frame(minHeight: 60)
    }
}

struct PreviewOrigin: View {
    let row: HistoryRow

    var body: some View {
        HStack(spacing: 5) {
            if let source = WatcherSource.shownName(row.sourceAppName) {
                Text(verbatim: String(localized: "from \(source)", comment: "The app a record was copied from"))
                    .lineLimit(1)
                Text("·")
            }
            RelativeAgeText(capturedAt: row.lastSeenAt ?? row.capturedAt).lineLimit(1).layoutPriority(1)
        }
        .font(.system(size: 11.5)).foregroundStyle(.secondary)
    }
}

struct PreviewTransformLabel: View {
    var body: some View {
        DesignWidth(120) {
            HStack(spacing: 5) {
                Image(systemName: "wand.and.stars").font(.system(size: 14))
                Text("Transform").font(.system(size: 12, weight: .medium))
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium))
            }
        }
        .frame(height: 28)
        .contentShape(Rectangle())
    }
}

extension ReviewButtonStyle {
    static var previewDelivery: Self { Self(primary: true, width: 80) }
    static var previewPlain: Self { Self(width: 104) }
    static var previewTransform: Self { filled(minWidth: 120) }
}

enum PreviewMoreMenu {
    @MainActor static func sections(row: HistoryRow, locked: Bool, recording: Bool, revealed: Bool,
                                    transforms: [Transform] = [], canEdit: Bool, file: Bool,
                                    customExpiration: Bool, autoPasteEnabled: Bool = true,
                                    choices: PreviewTransformChoices? = nil) -> [[RowMenuEntry]] {
        guard !locked else { return [] }
        if row.isDamaged { return RowMenuModel.damaged }
        let restricted = recording || (row.isProtected && !revealed) || !row.isAvailable
        let access = PreviewActionAccess(row: row, recording: recording, revealed: revealed)
        let target = access.transformTarget(file: file, editable: canEdit)
        var tools: [RowMenuEntry] = []
        if PreviewInfoAccess(row: row, recording: recording, revealed: revealed) != .hidden {
            tools.append(RowMenuEntry(id: "details", title: String(localized: "Show item details"),
                                      systemImage: "info.circle", action: .showDetails))
        }
        if !restricted && canEdit && row.revision != nil {
            tools.append(RowMenuEntry(id: "edit", title: file ? String(localized: "Edit file")
                                        : String(localized: "Edit item…"),
                                      systemImage: "pencil", action: .editItem))
        }
        var result = tools.isEmpty ? [] : [tools]
        if restricted {
            // Do not build the ordinary menu from a covered row's source or formats.
            if !recording && row.isAvailable {
                let labels = RowDeliveryLabels(autoPasteEnabled: autoPasteEnabled)
                result.append([labels.explicitCopy(alongsidePrimary: false)])
            } else if !recording && !row.isProtected && !row.unreadable && !row.requiresRecopy &&
                        row.originalUnavailable && row.revision != nil {
                result.append([RowMenuEntry(id: "relink", title: String(localized: "Locate original…"),
                                            systemImage: "folder.badge.questionmark", action: .relinkProxy)])
            }
            let expiration = RowMenuModel.expirationItems(pinned: row.pinned).filter {
                !$0.isCustomExpiration || (!recording && customExpiration && row.revision != nil)
            }
            result.append([
                RowMenuEntry(id: "pin", title: row.pinned ? String(localized: "Unpin") : String(localized: "Pin"),
                             systemImage: "pin", action: .togglePin),
                RowMenuEntry(id: "ttl", title: String(localized: "Set expiration"), systemImage: "timer",
                             submenu: expiration)
            ])
            result.append([RowMenuEntry(id: "delete", title: String(localized: "Delete"), systemImage: "trash",
                                        isDestructive: true, action: .delete)])
        } else {
            let ordered = choices.map { $0.pins + $0.unpinned } ?? transforms.map(PreviewTransformChoices.Choice.text)
            let children = ordered.compactMap { choice -> (id: TransformID, title: String, isMedia: Bool)? in
                switch choice {
                case .media(let action):
                    guard ActivityMediaAction.available(for: row).contains(action) else { return nil }
                    return (choice.menuID, choice.title, true)
                case .text(let transform):
                    guard target != nil, access.allowsTextTransform(transform.id) else { return nil }
                    return (choice.menuID, choice.title, false)
                }
            }
            let sections = RowMenuModel.sections(for: row, isLocked: locked,
                                                 revealed: revealed, autoPasteEnabled: autoPasteEnabled,
                                                 previewTransforms: children)
            for section in sections {
                let entries = section.filter {
                    $0.action != .showDetails && $0.action != .editItem &&
                        ($0.action != .moveOutOfSecrets || access.canCorrect)
                }
                if !entries.isEmpty { result.append(entries) }
            }
        }
        return result
    }
}

private struct PreviewMenuAnchor: NSViewRepresentable {
    final class Reference { weak var view: NSView? }
    let reference: Reference

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        reference.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { reference.view = view }
}

struct PreviewMoreButton: View {
    let header: Bool
    let controller: PreviewController
    let open: (NSWindow, CGRect) -> Void
    @State private var anchor = PreviewMenuAnchor.Reference()
    @State private var focusOwner = UUID()
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Group {
            if header {
                Button(action: present) { Image(systemName: "ellipsis") }
                    .buttonStyle(ReviewIconStyle())
                    .accessibilityLabel("More item actions")
            } else {
                Button(action: present) {
                    DesignWidth(76) { HStack(spacing: 5) { Image(systemName: "ellipsis"); Text("More") } }
                        .frame(height: 28)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("More")
                }
                .buttonStyle(ReviewButtonStyle.filled(minWidth: 76))
                .accessibilityLabel("More")
            }
        }
        .accessibilityIdentifier("preview.more")
        .fixedSize()
        .focusable()
        .focused($focused)
        .onChange(of: focused) { _, active in updateFocus(active) }
        .onDisappear { controller.setMoreButtonFocus(false, owner: focusOwner) }
        .background(PreviewMenuAnchor(reference: anchor).allowsHitTesting(false).accessibilityHidden(true))
        .help("More")
        .accessibilityHint("Press Return, Space or Right Arrow to open the menu")
        .onKeyPress(phases: .down) { press in
            guard enabled, focused, Self.accepts(press.key, modifiers: press.modifiers) else { return .ignored }
            present()
            return .handled
        }
    }

    static func accepts(_ key: KeyEquivalent, modifiers: EventModifiers) -> Bool {
        modifiers.intersection([.command, .option, .control, .shift]).isEmpty &&
            (key == .return || key == .space || key == .rightArrow || key == KeyEquivalent("\u{3}"))
    }

    private func updateFocus(_ active: Bool) {
        guard active else {
            controller.setMoreButtonFocus(false, owner: focusOwner)
            return
        }
        guard enabled, let view = anchor.view, !view.isHiddenOrHasHiddenAncestor,
              let window = view.window, window.isVisible, window.isKeyWindow else { return }
        // SwiftUI may assign focus when a peek first appears, before the user tabs to More.
        let event = NSApp.currentEvent
        let tab = (event?.type == .keyDown || event?.type == .keyUp) &&
            event?.keyCode == 48 && event?.window === window
        guard tab || window.keyViewSelectionDirection != .directSelection else { return }
        controller.setMoreButtonFocus(true, owner: focusOwner)
    }

    private func present() {
        guard enabled, let view = anchor.view, !view.isHiddenOrHasHiddenAncestor,
              let window = view.window, window.isVisible, let content = window.contentView else { return }
        if focused { controller.setMoreButtonFocus(true, owner: focusOwner) }
        let rect = view.convert(view.bounds, to: content)
        let y = content.isFlipped ? rect.minY : content.bounds.height - rect.maxY
        open(window, CGRect(x: rect.minX, y: y, width: rect.width, height: rect.height))
    }
}

/// Wrap whole controls without duplicating menu or popover hosts on resize.
struct PreviewActionLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity, origin: nil)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        _ = arrange(subviews, width: bounds.width, origin: bounds.origin)
    }

    private func arrange(_ subviews: Subviews, width: CGFloat, origin: CGPoint?) -> CGSize {
        var x: CGFloat = 0, y: CGFloat = 0, used: CGFloat = 0, height: CGFloat = 0
        for item in subviews {
            let size = item.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                y += height + 7
                x = 0
                height = 0
            }
            if let origin {
                item.place(at: CGPoint(x: origin.x + x, y: origin.y + y + max(0, (28 - size.height) / 2)),
                           anchor: .topLeading, proposal: ProposedViewSize(size))
            }
            height = max(height, size.height, 28)
            used = max(used, x + size.width)
            x += size.width + 7
        }
        return CGSize(width: width.isFinite ? width : used, height: y + height)
    }
}

extension TransformColorFormat {
    /// What a row of the color table does. The CMYK row says that its numbers are approximate.
    func previewHelp(enabled: Bool) -> String {
        if self == .cmyk { return String(localized: "CMYK is approximate. No printer profile applied.") }
        return enabled ? String(localized: "Review \(rawValue) conversion")
            : String(localized: "Enable Color format in Transforms")
    }
}

/// A one-line value stands above its reminder, where the cover was. Anything longer reads from the top.
struct RevealedText: View {
    let text: String
    let spacing: CGFloat
    @Environment(\.contentTypography) private var typography

    var oneLine: String? {
        let line = text.trimmingCharacters(in: .newlines)
        return line.contains(where: \.isNewline) ? nil : line
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            if let oneLine {
                VStack(spacing: spacing) {
                    // VoiceOver doesn't read a secret aloud, as in the reading view.
                    Text(verbatim: oneLine).font(typography.font(at: 13)).fontWeight(.semibold)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .accessibilityHidden(true)
                    reminder
                }
                .frame(maxWidth: .infinity)
            }
            VStack(spacing: spacing) {
                PreviewTextView(source: text, syntax: nil, markdown: false, sensitive: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                reminder
            }
        }
    }

    private var reminder: some View {
        Text("Hidden again when you leave this item.")
            .font(.system(size: 12))
            .foregroundStyle(DimInk())
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("preview.reveal.selection")
    }
}

struct PreviewProxyButton: View {
    let action: () -> Void
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        previewButton(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "folder")
                Text("Proxy")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(palette.link)
        }
        .buttonStyle(ReviewButtonStyle(rowHeight: 26, width: 77)).fixedSize()
        .help("Go to Folder").accessibilityLabel("Go to Folder").accessibilityIdentifier("preview.proxy")
    }
}

struct PreviewMetadata: View {
    let row: HistoryRow
    private let loadedSummary: String?
    let media: Bool
    /// Under a Peek's picture.
    let centered: Bool
    let openProxy: () -> Void
    @Environment(\.paperNestPalette) private var palette

    init(row: HistoryRow, summary: String?, media: Bool, centered: Bool = false, openProxy: @escaping () -> Void) {
        self.row = row
        self.loadedSummary = summary
        self.media = media
        self.centered = centered
        self.openProxy = openProxy
    }

    var summary: String? {
        guard row.originalUnavailable else { return loadedSummary }
        guard media, row.revision != nil, row.isLive(at: Date()), !row.isProtected,
              !row.unreadable, !row.requiresRecopy else { return nil }
        let kind: String = switch row.primaryType {
        case .image: String(localized: "Image")
        case .video: String(localized: "Video")
        case .music: String(localized: "Audio")
        default: String(localized: "File")
        }
        // The row has the original's size only where its reference was opened, which also gives the name.
        guard let name = row.referenceName, !name.isEmpty else { return kind }
        return row.byteSize > 0 ? "\(kind) · \(name) · \(Self.size(row.byteSize))" : "\(kind) · \(name)"
    }

    nonisolated static func size(_ bytes: Int) -> String {
        bytes < 1000 ? ByteSizeFormat.bytes(bytes) : ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                proxy
                if let summary {
                    summaryLabel(summary)
                    Text("·").accessibilityHidden(true)
                }
                retention
            }
            .fixedSize()
            VStack(alignment: centered ? .center : .leading, spacing: 4) {
                if let summary { summaryLabel(summary) }
                HStack(spacing: 6) {
                    proxy
                    retention
                }
            }
        }
        .font(.system(size: 11.5)).foregroundStyle(palette.dim)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: row.originalUnavailable ? 26 : nil,
               alignment: centered ? .center : .leading)
    }

    private func summaryLabel(_ text: String) -> some View {
        // En spaces give the joined parts the same gap as the dots between the views.
        Text(verbatim: text.replacingOccurrences(of: " · ", with: "\u{2002}·\u{2002}"))
            .accessibilityLabel(Text(verbatim: text))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(media ? "preview.media.summary" : "preview.summary")
    }

    @ViewBuilder private var proxy: some View {
        // A missing original has one recovery button, above this line.
        if !row.originalUnavailable && row.revision != nil && !row.requiresRecopy
            && row.proxyLabel(masked: false) != nil {
            PreviewProxyButton(action: openProxy).padding(.trailing, 2)
        }
    }

    private var retention: some View { PreviewRetention(row: row, header: false) }
}

struct PreviewRetention: View {
    let row: HistoryRow
    /// The header's own size and ink. The line under the content and Peek pass theirs on.
    var header = true
    @Environment(\.paperNestPalette) private var palette

    static func origin(_ source: SecretOrigin?) -> String {
        switch source {
        case .manual: String(localized: "Marked by you")
        case .automatic: String(localized: "Detected automatically")
        case .legacy, nil: String(localized: "Origin unknown")
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            if row.pinned {
                if header { Text("Pinned").font(.system(size: 11, weight: .medium)) } else { Text("Pinned") }
            }
            else if let expiry = row.expiresAt {
                DeadlineText(expiresAt: expiry, neutral: header ? .secondary : palette.dim)
            } else { Text("Never expires") }
        }
        .fixedSize().accessibilityElement(children: .combine)
        .accessibilityIdentifier("preview.retention")
    }
}

enum PreviewInfoAccess: Equatable {
    case hidden
    case protectedItem(origin: String, pinned: Bool, expiresAt: Date?)
    case ordinary

    @MainActor init(row: HistoryRow, recording: Bool, revealed: Bool) {
        guard row.isAvailable, !recording || revealed else { self = .hidden; return }
        if row.isProtected {
            guard !recording else { self = .hidden; return }
            self = .protectedItem(origin: PreviewRetention.origin(row.secretOrigin),
                                  pinned: row.pinned, expiresAt: row.expiresAt)
        } else {
            self = .ordinary
        }
    }
}

// Keep the full row, detail and media providers out of the protected popover.
private struct ProtectedPreviewInfo: View {
    let origin: String
    let pinned: Bool
    let expiresAt: Date?
    let save: (() -> Void)?

    var body: some View {
        PreviewInfoSheet(subtitle: String(localized: "Identifying details are hidden."), save: save) {
            previewInfoRow(String(localized: "Type")) {
                Text("Protected item").accessibilityIdentifier("preview.info.protected.type")
            }
            previewInfoRow(String(localized: "Protection")) {
                Text(origin).accessibilityIdentifier("preview.info.protected.origin")
            }
            previewInfoRow(String(localized: "Pinned")) {
                Text(pinned ? String(localized: "Yes") : String(localized: "No")).accessibilityIdentifier("preview.info.protected.pinned")
            }
            previewInfoRow(String(localized: "Expiry")) {
                PreviewInfoExpiry(pinned: pinned, expiresAt: expiresAt)
                    .accessibilityIdentifier("preview.info.protected.expiry")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("preview.info.protected")
    }
}

private struct PreviewInfo: View {
    let row: HistoryRow
    let detail: ItemDetail?
    let isMedia: Bool
    // Observe the preview's verified lifetime, including late loads and revoked file access.
    @ObservedObject var model: MediaPreviewModel
    let save: (() -> Void)?

    private var typeField: String {
        var text: String?
        if let detail, case .text(let value) = detail.body { text = value }
        return PreviewInfoFormats.kindName(row.primaryType, text: text)
            ?? PreviewInfoFormats.typeName(row.primaryType)
    }

    var body: some View {
        let reference = row.isProxy || row.hasFileURL
        let preview = model.preview
        let fields = preview?.metadata.detailFields ?? []
        let subtitle = reference ? String(localized: "File reference on this Mac.")
            : String(localized: "Stored on this Mac.")
        PreviewInfoSheet(subtitle: subtitle, save: save) {
            field(String(localized: "Type"), typeField)
            if reference {
                field(String(localized: "Storage"),
                      row.isProxy ? String(localized: "Proxy") : String(localized: "File reference"))
                if let name = preview?.metadata.fileName { field(String(localized: "Original"), name) }
                if row.isProxy, preview != nil {
                    field(String(localized: "Availability"), String(localized: "Available"))
                }
            }
            if let source = WatcherSource.shownName(detail?.sourceAppName ?? row.sourceAppName) { field(String(localized: "Source"), source) }
            if let format = fields.first {
                field(format.label, format.value, identifier: "details.media")
            }
            if !reference, let detail {
                let names = PreviewInfoFormats.names(detail.formats.map(\.uti), verifiedUTI: preview?.source.uti)
                if !names.isEmpty { field(String(localized: "Formats"), names.asList) }
            }
            if fields.count > 1 {
                field(fields[1].label, fields[1].value)
            } else if !isMedia {
                field(String(localized: "Size"), PreviewMetadata.size(detail?.byteSize ?? row.byteSize))
            }
            field(String(localized: "Captured"), row.capturedAt.formatted(date: .abbreviated, time: .standard))
            ForEach(fields.indices.dropFirst(2), id: \.self) { index in
                field(fields[index].label, fields[index].value)
            }
            field(String(localized: "Pinned"), row.pinned ? String(localized: "Yes") : String(localized: "No"))
            previewInfoRow(String(localized: "Expiry")) {
                PreviewInfoExpiry(pinned: row.pinned, expiresAt: row.expiresAt)
            }
        }
    }

    private func field(_ label: String, _ value: String, identifier: String? = nil) -> some View {
        previewInfoRow(label) {
            let text = Text(verbatim: value)
            if let identifier { text.accessibilityIdentifier(identifier) }
            else { text }
        }
    }
}

@MainActor
private func previewInfoRow<Value: View>(_ label: String, @ViewBuilder value: () -> Value) -> some View {
    GridRow {
        Text(label).foregroundStyle(DimInk()).fixedSize().frame(minHeight: 17)
        value().fixedSize(horizontal: false, vertical: true).frame(minHeight: 17)
    }
}

enum PreviewInfoFormats {
    static func typeName(_ type: PrimaryType) -> String {
        switch type {
        case .image: String(localized: "Image")
        case .video: String(localized: "Video")
        case .file: String(localized: "File")
        default: CaptureAnimationCategoryList.settingsLabel(for: type)
        }
    }

    /// The words for a record with no file name of its own.
    static func kindName(_ type: PrimaryType, text: String?) -> String? {
        switch type {
        case .text: String(localized: "Text snippet")
        case .color: String(localized: "Color")
        case .link: String(localized: "Web link")
        case .personalInfo: String(localized: "Personal info")
        case .code, .data: text.flatMap(PreviewText.language).map {
            type == .code ? String(localized: "\($0.name) code") : String(localized: "\($0.name) data")
        }
        default: nil
        }
    }

    static func textNames(_ formats: [ItemDetail.Format]) -> [String] {
        formats.compactMap { format in
            switch format.uti {
            case PasteboardUTI.utf8PlainText: String(localized: "Text")
            case PasteboardUTI.html: "HTML"
            case PasteboardUTI.rtf: "RTF"
            case PasteboardUTI.url: "URL"
            default: nil
            }
        }
    }

    static func names(_ types: [String], verifiedUTI: String?) -> [String] {
        types.filter { $0 != verifiedUTI }.map { uti in
            switch uti {
            case PasteboardUTI.utf8PlainText: String(localized: "Text")
            case PasteboardUTI.html: "HTML"
            case PasteboardUTI.rtf: "RTF"
            case PasteboardUTI.url: "URL"
            default: PasteboardUTI.fileExtension(forUTI: uti)?.uppercased()
                ?? PasteboardUTI.mediaType(for: uti).map(typeName) ?? uti
            }
        }
    }
}

private struct PreviewInfoExpiry: View {
    let pinned: Bool
    let expiresAt: Date?

    var body: some View {
        if pinned { Text("Overridden by pin") }
        else if let expiresAt { DeadlineText(expiresAt: expiresAt) }
        else { Text("Never") }
    }
}

private struct PreviewInfoSheet<Fields: View>: View {
    let subtitle: String
    let save: (() -> Void)?
    @ViewBuilder let fields: Fields
    @State private var detailsHeight: CGFloat = 4 * 17 + 3 * 7

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "info.circle")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(Color.blue.gradient, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
                .padding(.bottom, 13)
            Text("Item details")
                .font(.system(size: 15, weight: .semibold))
                .frame(minHeight: 20)
                .padding(.bottom, 7)
            Text(verbatim: subtitle)
                .font(.system(size: 12))
                .foregroundStyle(DimInk())
                .multilineTextAlignment(.center)
                .frame(minHeight: 17)
                .padding(.bottom, 14)
            ScrollView {
                Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 7) {
                    fields
                }
                .font(.system(size: 12))
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { ceil($0.size.height) } action: { detailsHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(386, detailsHeight))
            PreviewInfoActions(save: save)
                .padding(.top, 18)
        }
        .padding(20.5)
        .frame(width: 334)
        .popoverFill()
    }
}

struct PreviewInfoActions: View {
    let save: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PreviewInfoActionLayout {
            if let save {
                Button(action: save) {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.down").accessibilityHidden(true)
                        Text("Save to File…")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(ReviewButtonStyle())
                .accessibilityIdentifier("preview.info.save")
            }
            Button { dismiss() } label: {
                Text("Done").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(ReviewButtonStyle(primary: true))
            .accessibilityIdentifier("preview.info.done")
        }
    }
}

private struct PreviewInfoActionLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let compact: CGFloat = subviews.count == 1 ? 72 : 112 + 7 + 72
        let width = min(293, max(compact, proposal.width ?? compact))
        return CGSize(width: width, height: width > compact ? 30 : 28)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if subviews.count == 1 {
            subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
            return
        }
        let wide = bounds.width >= 2 * 112 + 8
        let half = wide ? (bounds.width - 8) / 2 : 112
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        // Two equal buttons, until a long translation needs a part of the other half.
        let spare = bounds.width - 8 - ideal[1]
        let first = !wide ? half : ideal[1] > half ? max(min(ideal[0], half), spare) : max(half, min(ideal[0], spare))
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: first, height: bounds.height))
        subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.minY), anchor: .topTrailing,
                          proposal: ProposedViewSize(width: wide ? bounds.width - 8 - first : 72, height: bounds.height))
    }
}

/// A folder with an arrow leaving it, drawn on a 24 point grid. SF Symbols has no such folder.
private struct MoveOutGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 21, y: 12))
        path.addLine(to: CGPoint(x: 21, y: 9))
        path.addQuadCurve(to: CGPoint(x: 19, y: 7), control: CGPoint(x: 21, y: 7))
        path.addLine(to: CGPoint(x: 12, y: 7))
        path.addLine(to: CGPoint(x: 10, y: 5))
        path.addLine(to: CGPoint(x: 5, y: 5))
        path.addQuadCurve(to: CGPoint(x: 3, y: 7), control: CGPoint(x: 3, y: 5))
        path.addLine(to: CGPoint(x: 3, y: 18))
        path.addQuadCurve(to: CGPoint(x: 5, y: 20), control: CGPoint(x: 3, y: 20))
        path.addLine(to: CGPoint(x: 11, y: 20))
        path.move(to: CGPoint(x: 13, y: 16))
        path.addLine(to: CGPoint(x: 21, y: 16))
        path.move(to: CGPoint(x: 18, y: 13))
        path.addLine(to: CGPoint(x: 21, y: 16))
        path.addLine(to: CGPoint(x: 18, y: 19))
        return path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
    }
}
#endif
