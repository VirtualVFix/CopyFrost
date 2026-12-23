// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

struct EmptyHistoryPreview: View {
    let firstItem: Bool
    let iconAppearance: CopyNestAppearance

    var hint: String {
        firstItem ? "Your first saved item will appear here." : "Select an item to see it here."
    }

    var body: some View {
        VStack(spacing: 9) {
            CopyFrostMark(appearance: iconAppearance)
                .frame(width: 72, height: 72)
                .padding(.bottom, 8)
            Text("Preview").font(.title2.bold())
            Text(verbatim: hint)
                .font(.body)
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func standalone(_ row: HistoryRow) -> some View {
        if isMaskedForRecording || (row.isProtected && revealedText == nil) {
            MaskedBlocks(count: SecretMaskDefaults.hiddenCount)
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
        !vm.isLocked && !vm.isPanelHidden && vm.displayMode == .full && vm.selectedID == id &&
            (vm.settings.previewPaneEnabled || vm.peekedID == id) && vm.rows.contains(self) && isLive(at: Date())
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

    @MainActor func requestSave(in vm: HistoryPanelViewModel, controller: PreviewController, save: (RowActionTarget) -> Void) {
        guard !controller.isEditing, controller.showingDetails, isCurrent(in: vm), canSave else { return }
        controller.showingDetails = false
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

    @MainActor func requestTransform(_ id: TransformID, file: Bool, editable: Bool, in vm: HistoryPanelViewModel,
                                     reviewFile: (UUID, TransformID) -> Void) {
        guard isCurrent(in: vm), vm.availableTransforms.contains(where: { $0.id == id }),
              let target = transformTarget(file: file, editable: editable) else { return }
        switch target {
        case .file: reviewFile(row.id, id)
        case .text: vm.pasteWithTransform(rowID: row.id, transform: id)
        }
    }
}

private struct PreviewWorkspace: View {
    let row: HistoryRow
    @ObservedObject var vm: HistoryPanelViewModel
    @ObservedObject var controller: PreviewController
    @State private var media: HistoryMedia?
    @StateObject private var textFile = MediaPreviewModel()
    @State private var isTextFile = false
    @State private var companion: String?
    @State private var loading = false
    @State private var failed = false

    private var selected: Bool { row.isSelectedInPreview(vm) }

    private var revealed: Bool { vm.isRevealed(row.id) }
    private var covered: Bool { vm.isMaskedForRecording && !revealed }
    private var concealed: Bool { covered || (row.isProtected && (!revealed || vm.revealedContent[row.id] == nil)) }
    private var currentDetail: ItemDetail? { vm.detail.flatMap { $0.id == row.id ? $0 : nil } }
    private var isMedia: Bool { row.isProxy || row.hasFileURL || [.file, .image, .video, .music].contains(row.primaryType) }
    private var authorizedMedia: Bool { selected && !concealed && !row.isProtected && row.isAvailable && isMedia }
    private var peek: Bool { !vm.settings.previewPaneEnabled && vm.peekedID == row.id }
    private var showOrigin: Bool { !covered && !row.isProtected && !row.unreadable && !row.requiresRecopy }
    private var editing: Bool { controller.editing?.id == row.id && controller.editing?.revision == row.revision }
    private var current: Bool { selected && !controller.isEditing && vm.hasCurrentResults }
    private var access: PreviewActionAccess {
        PreviewActionAccess(row: row, recording: vm.isMaskedForRecording, revealed: revealed && !concealed)
    }

    private var canEdit: Bool {
        guard !vm.isMaskedForRecording, !concealed, row.isAvailable, row.revision != nil else { return false }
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
                        Divider()
                    }
                    if editing {
                        if !concealed && controller.editing == PreviewIdentity.selected(in: vm) {
                            PreviewEditor(controller: controller, row: row)
                        }
                    } else {
                        content.frame(maxWidth: .infinity, maxHeight: .infinity)
                        footer
                    }
                }
                .padding(.leading, peek ? 32 : 0)
                .padding(.trailing, peek ? 2 : 0)
            }
        }
        .environment(\.contentTypography, ContentTypography(vm.settings))
        .task(id: MediaLoadState(editing: editing, authorized: authorizedMedia,
                                 waitingForDetail: authorizedMedia && controller.loadMedia == nil && currentDetail == nil)) {
            clearMedia()
            if !editing && authorizedMedia { await load() }
        }
        .onDisappear { clearMedia() }
        .onChange(of: textFile.error != nil) { _, unavailable in
            if unavailable { controller.showingDetails = false }
        }
    }

    private struct MediaLoadState: Equatable {
        let editing: Bool
        let authorized: Bool
        let waitingForDetail: Bool
    }

    private var title: String {
        if covered { return "Masked record" }
        if row.unreadable { return "Can’t read this item" }
        if row.isProtected { return "Protected item" }
        if row.requiresRecopy { return "Copy the original again" }
        if let name = row.referenceName { return name }
        if row.originalUnavailable { return "Original unavailable" }
        if let name = textFile.preview?.metadata.fileName { return name }
        if row.primaryType == .code || row.primaryType == .data,
           let detail = currentDetail, case .text(let value) = detail.body,
           let syntax = PreviewText.language(value) {
            return syntax.name + (row.primaryType == .code ? " code" : " data")
        }
        if row.primaryType == .text { return "Text snippet" }
        if row.primaryType == .color { return "Color" }
        return row.fileName ?? CaptureAnimationCategoryList.settingsLabel(for: row.primaryType)
    }

    private var header: some View {
        HStack(spacing: 10) {
            if covered {
                Image(systemName: "ellipsis.rectangle")
                    .frame(width: 28, height: 28)
                    .background(.secondary.opacity(0.2), in: RoundedRectangle(cornerRadius: 6))
                    .accessibilityHidden(true)
            } else if row.isProtected && !vm.isMaskedForRecording {
                ClipCategoryChip(type: .credential, size: 28)
            } else if showOrigin {
                ClipCategoryChip(type: row.primaryType, size: 28)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    .accessibilityIdentifier("preview.title")
                if covered {
                    Text("Only one item can be revealed").font(.system(size: 11.5)).foregroundStyle(.secondary)
                } else if row.isProtected && !vm.isMaskedForRecording {
                    HStack(spacing: 6) {
                        Text(verbatim: PreviewRetention.origin(row.secretOrigin))
                            .lineLimit(1).truncationMode(.tail)
                            .accessibilityIdentifier("preview.secret.origin")
                        PreviewRetention(row: row)
                    }
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                } else if showOrigin {
                    HStack(spacing: 5) {
                        if let source = row.sourceAppName {
                            Text(verbatim: "from " + source).lineLimit(1)
                            Text("·")
                        }
                        RelativeAgeText(capturedAt: row.lastSeenAt ?? row.capturedAt).lineLimit(1).layoutPriority(1)
                        if row.originalUnavailable {
                            Text("·").accessibilityHidden(true)
                            PreviewRetention(row: row)
                        }
                    }
                    .font(.system(size: 11.5)).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if editing {
                Text("Editing").font(.system(size: 11, weight: .medium)).foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 5))
            } else {
                tools
            }
        }
        .padding(.horizontal, 15)
        .frame(minHeight: 60)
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
                PreviewInfo(row: row, detail: currentDetail, media: isTextFile ? nil : media,
                            verified: textFile.preview?.metadata, save: saveAction)
            }
        }
        .background(ProtectedWindowAttachment())
        .onExitCommand { controller.showingDetails = false }
    }

    @ViewBuilder private var tools: some View {
        if canEdit {
            icon("pencil", isTextFile ? "Edit file" : "Edit item") { perform(.editItem) }
                .accessibilityIdentifier("preview.edit")
        }
        if infoAccess != .hidden {
            icon("info.circle", "Show item details") { perform(.showDetails) }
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
        icon(revealed ? "eye.slash" : "eye", revealed ? "Hide item" : "Reveal item", action: toggleReveal)
            .disabled(!row.canRevealInPreview)
            .accessibilityIdentifier("preview.reveal")
    }

    private func icon(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(ReviewIconStyle()).help(title).accessibilityLabel(title)
    }

    @ViewBuilder private var content: some View {
        if covered {
            VStack(spacing: 12) {
                Image(systemName: "eye.slash").font(.system(size: 32, weight: .light))
                    .foregroundStyle(.secondary).accessibilityHidden(true)
                Text("Record masked").font(.system(size: 17, weight: .semibold))
                Text("Use the eye button to show this item. A camera or recorder can see what you reveal.")
                    .font(.system(size: 12)).lineSpacing(3)
                    .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 290)
            }.padding(.horizontal, 16)
        } else if row.unreadable {
            Text("Can’t read this item").foregroundStyle(.secondary)
        } else if row.isProtected {
            protectedContent
        } else if row.requiresRecopy {
            VStack {
                ContentUnavailableView("Original needs verification", systemImage: "doc.badge.clock",
                                       description: Text("This older file reference cannot verify the original. Copy the file again in Finder."))
                metadata(nil)
            }.padding(16)
        } else if row.originalUnavailable {
            missingOriginal
        } else if isTextFile {
            if let file = textFile.preview, let text = file.text {
                VStack(spacing: 8) {
                    textViewer(text, markdown: file.markdown, file: true)
                    if file.truncated {
                        Text("Preview may be shortened. The editor opens the full document.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    metadata(file.metadata.summary, media: true)
                }.padding(.horizontal, 15).padding(.vertical, 10)
            } else if textFile.error != nil {
                unavailable
            } else {
                loadingView("Opening document…")
            }
        } else if let media {
            VStack(alignment: .leading, spacing: 8) {
                MediaPreview(media: media, row: row) { info in
                    metadata(info?.summary, media: true)
                }
                if let companion {
                    textViewer(companion, markdown: false).frame(maxHeight: 90)
                }
            }
            .padding(.horizontal, row.primaryType == .file ? 14 : 16)
            .padding(.top, row.primaryType == .file ? 12 : 16)
            .padding(.bottom, peek ? 6 : row.primaryType == .file ? 12 : 16)
        } else if isMedia {
            if loading { loadingView("Loading preview…") }
            else if failed { unavailable }
        } else if let detail = currentDetail, case .text(let text) = detail.body {
            let markdown = [.text, .personalInfo].contains(row.primaryType) && PreviewText.markdown(text)
            VStack(alignment: .leading, spacing: markdown ? 8 : 12) {
                if row.primaryType == .color, let swatch = PreviewText.swatch(text) {
                    colorPreview(text, swatch: swatch)
                } else {
                    textViewer(text, markdown: markdown)
                }
                metadata(textSummary(detail, markdown: markdown))
            }
            .padding(.horizontal, markdown ? 15 : 16)
            .padding(.top, markdown ? 10 : 16)
            .padding(.bottom, peek ? 6 : markdown ? 10 : 16)
        } else {
            unavailable
        }
    }

    private struct MaskBottom: PreferenceKey {
        static var defaultValue: Anchor<CGPoint>? { nil }
        static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) {
            value = nextValue() ?? value
        }
    }

    private var protectedContent: some View {
        let text = revealed ? vm.revealedContent[row.id] : nil
        return VStack(spacing: peek ? 6 : 12) {
            if vm.isMaskedForRecording, let text {
                PreviewTextView(source: text, syntax: nil, markdown: false, sensitive: true)
            } else {
                Spacer(minLength: 0)
                if text == nil {
                    protectedMask
                } else {
                    protectedMask.hidden()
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
                Spacer(minLength: 0)
                if peek { metadata("Protected item") }
            }
        }
        .frame(maxWidth: .infinity)
        // Keep the scrolling reveal behind the controls so it cannot intercept correction clicks.
        .backgroundPreferenceValue(MaskBottom.self) { bottom in
            if let bottom, let text {
                GeometryReader { bounds in
                    VStack(spacing: peek ? 4 : 8) {
                        PreviewTextView(source: text, syntax: nil, markdown: false, sensitive: true)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        Text("Hidden again when you leave this item.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("preview.reveal.selection")
                    }
                    .frame(width: bounds.size.width, height: max(0, bounds[bottom].y))
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, peek ? 6 : 16)
    }

    private var protectedMask: some View {
        let spec = secretMaskSpec(charCount: nil, fragments: vm.detailMaskFragments)
        return VStack(spacing: peek ? 6 : 12) {
            Image(systemName: "lock").font(.title).foregroundStyle(.secondary)
            MaskedBlocks(count: spec.bulletCount, head: spec.head, tail: spec.tail)
            Text("Hidden from content search and transforms.")
                .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }

    @ViewBuilder private var secretActions: some View {
        if !vm.isMaskedForRecording {
            let title = revealed ? "Hide again" : "Reveal…"
            Button(action: toggleReveal) {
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
        Button {
            guard !controller.isEditing else { return }
            target.requestCorrection(in: vm)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "folder.badge.minus")
                Text("Move out of Secrets…")
            }
            .font(.system(size: 12, weight: .medium))
            .fixedSize()
            .foregroundStyle(Color.accentColor)
            .frame(width: 168, height: 28)
            .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor.opacity(0.3)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!current || !target.canCorrect)
        .accessibilityLabel("Move out of Secrets…")
        .accessibilityIdentifier("preview.correctSecret")
    }

    private var missingOriginal: some View {
        let inBin = row.fileAvailability == .inBin
        let deleted = row.fileAvailability == .deleted
        let message = inBin ? "Restore the original in Finder to use it again. The reference stays in History." :
            deleted ? "The reference stays in History. Locate a restored original to preview or paste again." :
            "Reconnect the drive, check access or locate the original. This reference stays in History."
        return VStack(spacing: 10) {
            Image(systemName: inBin ? "trash" : "exclamationmark.triangle")
                .font(.system(size: 32, weight: .light)).frame(width: 42, height: 42)
                .foregroundStyle(.secondary).accessibilityHidden(true)
            Text(inBin ? "Original in Bin" : deleted ? "Original deleted" : "Original file unavailable")
                .font(.system(size: 17, weight: .semibold))
            Text(message)
                .font(.system(size: 12)).lineSpacing(4).foregroundStyle(.secondary)
                .frame(maxWidth: 310).fixedSize(horizontal: false, vertical: true)
            if row.revision != nil {
                HStack(spacing: 9) {
                    PreviewProxyButton(unavailable: true, action: openProxy)
                    Button("Locate original…", action: openProxy)
                        .buttonStyle(ReviewButtonStyle(primary: true, width: 122))
                        .accessibilityIdentifier("preview.locate")
                }
                .padding(.top, 5)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16)
    }

    private var unavailable: some View {
        VStack {
            Text("Preview unavailable").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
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
        var formats = detail.formats.compactMap { format -> String? in
            switch format.uti {
            case PasteboardUTI.utf8PlainText: "Text"
            case PasteboardUTI.html: "HTML"
            case PasteboardUTI.rtf: "RTF"
            case PasteboardUTI.url: "URL"
            default: nil
            }
        }
        if markdown { formats.insert("Markdown", at: 0) }
        let size = PreviewMetadata.size(detail.byteSize)
        return formats.isEmpty ? size : formats.joined(separator: ", ") + " · " + size
    }

    private func colorPreview(_ text: String, swatch: Color) -> some View {
        let enabled = !vm.isMaskedForRecording && row.canTransformText && row.revision != nil &&
            vm.availableTransforms.contains { $0.id == BuiltinTransform.colorFormat.id }
        return GeometryReader { bounds in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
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
                                if format != .hex { Divider() }
                                Button {
                                    guard let revision = row.revision else { return }
                                    vm.reviewColor(format, id: row.id, revision: revision)
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(verbatim: format.rawValue).font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(.secondary).frame(width: 42, alignment: .leading)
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
                                .help(enabled ? "Review \(format.rawValue) conversion" : "Enable Color format in Transforms")
                            }
                        }
                    }
                    .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.secondary.opacity(0.22)).allowsHitTesting(false) }
                    Text("CMYK is approximate. No printer profile applied.").font(.caption).foregroundStyle(.secondary)
                }
                .frame(minHeight: bounds.size.height)
            }
        }
    }

    private func textViewer(_ text: String, markdown: Bool, file: Bool = false) -> some View {
        let language = markdown ? nil : PreviewText.language(text)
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
        return VStack(spacing: 8) {
            if markdown {
                MarkdownModeBar(preview: vm.settingsBinding.renderMarkdown)
            }
            PreviewTextView(source: text, syntax: language, markdown: markdown && vm.settings.renderMarkdown,
                            search: vm.searchText, block: markdown || file,
                            openLink: openLink, openEmbeddedLink: embedded, isCode: [.code, .data].contains(row.primaryType))
        }
    }

    private var transformTarget: PreviewActionAccess.TransformTarget? {
        guard current, !vm.availableTransforms.isEmpty else { return nil }
        return access.transformTarget(file: isTextFile, editable: canEdit)
    }

    private var footer: some View {
        Group(subviews: actions) { buttons in
            if !buttons.isEmpty {
                if !peek { Divider() }
                PreviewActionLayout {
                    ForEach(buttons) { $0 }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, peek ? 16 : 13)
                .padding(.top, peek ? 5 : 11).padding(.bottom, peek ? 15 : 11)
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
        }
    }

    @ViewBuilder private var deliveryButtons: some View {
        if row.isAvailable && vm.tapAction() != .paste {
            Button {
                guard current, !vm.isMaskedForRecording else { return }
                vm.pasteRow(id: row.id, asPlainText: false)
            } label: {
                Label(vm.settings.autoPasteEnabled ? "Paste" : "Copy",
                      systemImage: vm.settings.autoPasteEnabled ? "return" : "doc.on.doc")
            }
            .buttonStyle(ReviewButtonStyle.previewDelivery)
            .disabled(vm.isMaskedForRecording || !current)
            .accessibilityIdentifier("preview.paste")
            .help(vm.settings.shortcuts[.paste].label)
        }
        if !vm.isMaskedForRecording && row.hasPlainText && row.isAvailable {
            Button(vm.settings.autoPasteEnabled ? "Paste as text" : "Copy as text") {
                guard current, !vm.isMaskedForRecording else { return }
                vm.pasteRow(id: row.id, asPlainText: true)
            }
            .buttonStyle(ReviewButtonStyle.previewPlain)
            .disabled(!current)
            .accessibilityIdentifier("preview.plain")
            .help(vm.settings.shortcuts[.plain].label)
        }
    }

    private var mediaActions: [ActivityMediaAction] {
        guard current, vm.onActivityMedia != nil, !vm.isMaskedForRecording, !vm.isLocked,
              vm.displayMode == .full, transformTarget == nil else { return [] }
        let catalog = PaperNestCatalog.make(available: vm.availableTransforms)
        let pins = catalog.snapshot(vm.settings, captureEnabled: false).transforms.ids
        let available = ActivityMediaAction.available(for: row)
        return pins.compactMap { id in available.first { $0.rawValue == id } }
    }

    private func useMedia(_ action: ActivityMediaAction) {
        guard current, mediaActions.contains(action), action.isSelected(row, in: vm) else { return }
        vm.onActivityMedia?(row, action)
    }

    @ViewBuilder private var menus: some View {
        let media = mediaActions
        if transformTarget != nil || !media.isEmpty {
            Menu {
                let available = transformTarget == nil ? [] : vm.availableTransforms
                let pins = vm.settings.orderedTransforms(available, pinsOnly: true)
                ForEach(media, id: \.self) { action in
                    Button(action.title) { useMedia(action) }
                }
                ForEach(pins, id: \.id) { transform in
                    Button(transform.displayTitle) { perform(.pasteWithTransform(transform.id)) }
                }
                if !pins.isEmpty || !media.isEmpty { Divider() }
                if !available.isEmpty {
                    Menu("All transforms") {
                        ForEach(available, id: \.id) { transform in
                            Button(transform.displayTitle) { perform(.pasteWithTransform(transform.id)) }
                        }
                    }
                }
                Menu("Switch set") {
                    let catalog = vm.settings.historyCatalog
                    ForEach([catalog.basic] + catalog.activities) { activity in
                        Button(activity.choice.name) { vm.chooseTransformSet(activity.id) }
                    }
                    Divider()
                    Button("Custom") { vm.chooseTransformSet("custom") }
                        .disabled(vm.settings.activitySelections.customTransforms == nil)
                }
                if let manage = vm.onManageTransforms { Button("Edit pins…", action: manage) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "wand.and.stars")
                    Text("Transform")
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium))
                }
                .frame(width: ReviewButtonStyle.previewTransform.width, height: 28)
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Transform")
            }
            .menuStyle(.button).menuIndicator(.hidden).buttonStyle(ReviewButtonStyle.previewTransform).fixedSize()
            .accessibilityLabel("Transform")
            .accessibilityIdentifier("preview.transform")
        }
    }

    private func moreButton(header: Bool) -> some View {
        PreviewMoreButton(header: header, controller: controller) { window, frame in
            guard selected, !editing, vm.hasCurrentResults else { return }
            let recording = vm.isMaskedForRecording
            let wasRevealed = revealed
            let sections = PreviewMoreMenu.sections(
                row: row, locked: vm.isLocked, recording: recording, revealed: wasRevealed && !concealed,
                transforms: vm.availableTransforms, canEdit: canEdit, file: isTextFile,
                customExpiration: controller.onExpiration != nil
            )
            RowMenuPresenter.popUp(sections: sections, at: frame, in: window,
                                   preferences: vm.settings.shortcuts,
                                   onCustomExpiration: {
                                       guard selected, !editing else { return }
                                       controller.chooseExpiration(for: row)
                                   }) { action in
                guard recording == vm.isMaskedForRecording, wasRevealed == revealed else { return }
                perform(action)
            }
        }
        .disabled(!vm.hasCurrentResults)
    }

    private func perform(_ action: RowMenuAction) {
        guard current else { return }
        if case .pasteWithTransform(let id) = action {
            access.requestTransform(id, file: isTextFile, editable: canEdit, in: vm) { item, transform in
                vm.requestFileTransform(item, transform: transform)
            }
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
        companion = nil
        textFile.reset()
        isTextFile = false
        failed = false
        loading = false
        controller.showingDetails = false
    }
}

extension ReviewButtonStyle {
    static var previewDelivery: Self { Self(primary: true, width: 80) }
    static var previewPlain: Self { Self(width: 104) }
    static var previewTransform: Self { Self(width: 120) }
}

enum PreviewMoreMenu {
    @MainActor static func sections(row: HistoryRow, locked: Bool, recording: Bool, revealed: Bool,
                                    transforms: [Transform], canEdit: Bool, file: Bool,
                                    customExpiration: Bool) -> [[RowMenuEntry]] {
        guard !locked else { return [] }
        let restricted = recording || (row.isProtected && !revealed) || !row.isAvailable
        let access = PreviewActionAccess(row: row, recording: recording, revealed: revealed)
        let target = access.transformTarget(file: file, editable: canEdit)
        var tools: [RowMenuEntry] = []
        if PreviewInfoAccess(row: row, recording: recording, revealed: revealed) != .hidden {
            tools.append(RowMenuEntry(id: "details", title: "Show item details", systemImage: "info.circle",
                                      action: .showDetails))
        }
        if !restricted && canEdit && row.revision != nil {
            tools.append(RowMenuEntry(id: "edit", title: file ? "Edit file" : "Edit item", systemImage: "pencil",
                                      action: .editItem))
        }
        if target == .file, !transforms.isEmpty {
            let choices = transforms.map {
                RowMenuEntry(id: "transform-" + $0.id.rawValue, title: $0.displayTitle,
                             systemImage: "wand.and.stars", action: .pasteWithTransform($0.id))
            }
            tools.append(RowMenuEntry(id: "transform", title: "Transform",
                                      systemImage: "wand.and.stars", submenu: choices))
        }
        var result = tools.isEmpty ? [] : [tools]
        if restricted {
            // Do not build the ordinary menu from a covered row's source or formats.
            if !recording && row.isAvailable {
                result.append([RowMenuEntry(id: "copy", title: "Copy without pasting", systemImage: "doc.on.doc",
                                            action: .copyWithoutPasting)])
            } else if !recording && !row.isProtected && !row.unreadable && !row.requiresRecopy &&
                        row.originalUnavailable && row.revision != nil {
                result.append([RowMenuEntry(id: "relink", title: "Locate original…",
                                            systemImage: "folder.badge.questionmark", action: .relinkProxy)])
            }
            let expiration = RowMenuModel.expirationItems.filter {
                !$0.isCustomExpiration || (!recording && customExpiration && row.revision != nil)
            }
            result.append([
                RowMenuEntry(id: "pin", title: row.pinned ? "Unpin" : "Pin", systemImage: "pin", action: .togglePin),
                RowMenuEntry(id: "ttl", title: "Expiration", systemImage: "timer", submenu: expiration)
            ])
            result.append([RowMenuEntry(id: "delete", title: "Delete", systemImage: "trash",
                                        isDestructive: true, action: .delete)])
        } else {
            let sections = RowMenuModel.sections(for: row, isLocked: locked,
                                                 transforms: target == .text ? transforms : [], revealed: revealed)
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
                    HStack(spacing: 6) { Image(systemName: "ellipsis"); Text("More") }
                        .frame(width: 76, height: 28)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("More")
                }
                .buttonStyle(ReviewButtonStyle(width: 76))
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

struct PreviewProxyButton: View {
    let unavailable: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let title = unavailable ? "Locate original" : "Go to Folder"
        let tint: Color = unavailable
            ? (scheme == .dark ? .orange : Color(red: 0.65, green: 0.32, blue: 0))
            : .accentColor
        let shape = RoundedRectangle(cornerRadius: 5)
        return Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "arrow.up.forward.square")
                Text("Proxy")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 74, height: 26)
            .background(tint.opacity(0.12), in: shape)
            .overlay(shape.strokeBorder(tint.opacity(0.28)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).fixedSize()
        .help(title).accessibilityLabel(title).accessibilityIdentifier("preview.proxy")
    }
}

struct PreviewMetadata: View {
    let row: HistoryRow
    let summary: String?
    let media: Bool
    let openProxy: () -> Void

    nonisolated static func size(_ bytes: Int) -> String {
        bytes < 1000 ? "\(bytes) B" : ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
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
            VStack(alignment: .leading, spacing: 4) {
                if let summary { summaryLabel(summary) }
                HStack(spacing: 6) {
                    proxy
                    retention
                }
            }
        }
        .font(.system(size: 11)).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summaryLabel(_ text: String) -> some View {
        Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(media ? "preview.media.summary" : "preview.summary")
    }

    @ViewBuilder private var proxy: some View {
        if row.revision != nil && !row.requiresRecopy && row.proxyLabel(masked: false) != nil {
            PreviewProxyButton(unavailable: row.originalUnavailable, action: openProxy)
            Text("·").accessibilityHidden(true)
        }
    }

    private var retention: some View { PreviewRetention(row: row) }
}

struct PreviewRetention: View {
    let row: HistoryRow

    static func origin(_ source: SecretOrigin?) -> String {
        switch source {
        case .manual: "Marked by you"
        case .automatic: "Detected automatically"
        case .legacy, nil: "Origin unknown"
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            if row.pinned { Text("Pinned").font(.system(size: 11, weight: .medium)) }
            else if let expiry = row.expiresAt {
                Image(systemName: "timer").accessibilityHidden(true)
                DeadlineText(expiresAt: expiry)
            } else { Text("Never") }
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
        VStack(spacing: 12) {
            PreviewInfoHeader()
            Text("Identifying details are hidden.").font(.system(size: 12)).foregroundStyle(.secondary)
            Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 7) {
                GridRow {
                    Text("Type").foregroundStyle(.secondary)
                    Text("Protected item").accessibilityIdentifier("preview.info.protected.type")
                }
                GridRow {
                    Text("Protection").foregroundStyle(.secondary)
                    Text(origin).accessibilityIdentifier("preview.info.protected.origin")
                }
                GridRow {
                    Text("Pinned").foregroundStyle(.secondary)
                    Text(pinned ? "Yes" : "No").accessibilityIdentifier("preview.info.protected.pinned")
                }
                GridRow {
                    Text("Expiry").foregroundStyle(.secondary)
                    Group {
                        if pinned { Text("Overridden by pin") }
                        else if let expiresAt { DeadlineText(expiresAt: expiresAt) }
                        else { Text("Never") }
                    }
                    .accessibilityIdentifier("preview.info.protected.expiry")
                }
            }
            .font(.system(size: 12))
            PreviewInfoActions(save: save)
        }
        .padding(16).frame(width: 320)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("preview.info.protected")
    }
}

private struct PreviewInfo: View {
    let row: HistoryRow
    let detail: ItemDetail?
    let media: HistoryMedia?
    let verified: MediaMetadata?
    let save: (() -> Void)?
    @State private var metadata: MediaMetadata?
    @State private var detailsHeight: CGFloat = 294

    var body: some View {
        VStack(spacing: 12) {
            PreviewInfoHeader()
            ScrollView {
                Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 7) {
                    field("Type", CaptureAnimationCategoryList.settingsLabel(for: row.primaryType))
                    if row.isProxy || row.hasFileURL {
                        field("Storage", row.isProxy ? "Proxy" : "File reference")
                    }
                    if let source = detail?.sourceAppName ?? row.sourceAppName { field("Source", source) }
                    if let metadata = verified ?? self.metadata {
                        if let name = metadata.fileName { field("Original", name) }
                        let fields = metadata.detailFields
                        ForEach(fields.indices, id: \.self) { index in
                            field(fields[index].label, fields[index].value)
                        }
                    } else if !row.isProxy && !row.hasFileURL {
                        field("Size", PreviewMetadata.size(detail?.byteSize ?? row.byteSize))
                    }
                    if let detail, !row.isProxy && !row.hasFileURL {
                        let formats = detail.formats.map(\.uti).joined(separator: " + ")
                        if !formats.isEmpty { field("Formats", formats) }
                    }
                    field("Captured", row.capturedAt.formatted(date: .abbreviated, time: .standard))
                    field("Pinned", row.pinned ? "Yes" : "No")
                    GridRow {
                        Text("Expiry").foregroundStyle(.secondary)
                        if row.pinned { Text("Overridden by pin") }
                        else if let expiry = row.expiresAt { DeadlineText(expiresAt: expiry) }
                        else { Text("Never") }
                    }
                }
                .font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { ceil($0.size.height) } action: { detailsHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(386, detailsHeight + 3))
            PreviewInfoActions(save: save)
        }
        .padding(16).frame(width: 320)
        .task(id: media != nil) {
            guard let media else { return }
            let info = try? await MediaPreviewSupport.metadata(for: media, type: row.primaryType)
            if !Task.isCancelled { metadata = info }
        }
        .onDisappear { metadata = nil }
    }

    private func field(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary).fixedSize()
            Text(verbatim: value).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct PreviewInfoHeader: View {
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 20)).foregroundStyle(Color.accentColor).accessibilityHidden(true)
            Text("Item details").font(.system(size: 14, weight: .semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PreviewInfoActions: View {
    let save: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(spacing: 7) {
            if let save {
                Button("Save to File…", action: save)
                    .buttonStyle(ReviewButtonStyle(width: 112))
                    .accessibilityIdentifier("preview.info.save")
            }
            Button("Done") { dismiss() }
                .buttonStyle(ReviewButtonStyle(primary: true, width: 72))
                .accessibilityIdentifier("preview.info.done")
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
#endif
