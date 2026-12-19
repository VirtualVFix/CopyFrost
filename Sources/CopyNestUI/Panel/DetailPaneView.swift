// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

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
                Text("No selection").foregroundStyle(.secondary)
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
                PreviewTextView(source: text, syntax: nil, markdown: false, sensitive: !allowsTextSelection)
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

    private var selected: Bool {
        !vm.isLocked && !vm.isPanelHidden && vm.displayMode == .full && vm.selectedID == row.id &&
            (vm.settings.previewPaneEnabled || vm.peekedID == row.id) && vm.rows.contains(row) && row.isLive(at: Date())
    }

    private var revealed: Bool { vm.isRevealed(row.id) }
    private var covered: Bool { vm.isMaskedForRecording && !revealed }
    private var concealed: Bool { covered || (row.isProtected && (!revealed || vm.revealedContent[row.id] == nil)) }
    private var currentDetail: ItemDetail? { vm.detail.flatMap { $0.id == row.id ? $0 : nil } }
    private var isMedia: Bool { row.isProxy || row.hasFileURL || [.file, .image, .video, .music].contains(row.primaryType) }
    private var authorizedMedia: Bool { selected && !concealed && !row.isProtected && row.isAvailable && isMedia }
    private var proxy: String? { row.proxyLabel(masked: covered) }
    private var editing: Bool { controller.editing?.id == row.id && controller.editing?.revision == row.revision }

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
                    header
                    Divider()
                    if editing {
                        if !concealed && controller.editing == PreviewIdentity.selected(in: vm) {
                            PreviewEditor(controller: controller, row: row)
                        }
                    } else {
                        content.frame(maxWidth: .infinity, maxHeight: .infinity)
                        Divider()
                        actions
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12).padding(.vertical, 10)
                    }
                }
            }
        }
        .task(id: MediaLoadState(editing: editing, authorized: authorizedMedia,
                                 waitingForDetail: controller.loadMedia == nil && currentDetail == nil)) {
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
           let syntax = PreviewText.language(value) { return syntax.name }
        if row.primaryType == .text { return "Text snippet" }
        if row.primaryType == .color { return "Color" }
        return row.fileName ?? CaptureAnimationCategoryList.settingsLabel(for: row.primaryType)
    }

    private var header: some View {
        HStack(spacing: 6) {
            if !concealed && !row.isProtected && row.isAvailable {
                ClipCategoryChip(type: row.primaryType, size: 28)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: title).font(.headline).lineLimit(1).truncationMode(.middle)
                if !concealed && !row.isProtected && row.isAvailable {
                    HStack(spacing: 5) {
                        if let source = row.sourceAppName {
                            Text(verbatim: source).lineLimit(1)
                            Text("·")
                        }
                        RelativeAgeText(capturedAt: row.lastSeenAt ?? row.capturedAt).lineLimit(1)
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if editing {
                Text("Editing").font(.caption)
            } else {
                if let proxy {
                    Button {
                        if row.originalUnavailable { vm.relinkProxy(rowID: row.id) }
                        else { vm.showInFinder(rowID: row.id) }
                    } label: {
                        ProxyBadge(label: proxy, unavailable: row.originalUnavailable)
                    }
                    .buttonStyle(.plain)
                    .help(row.originalUnavailable ? "Locate original" : "Go to Folder")
                    .accessibilityLabel(row.originalUnavailable ? "Locate original" : "Go to Folder")
                }
                if canEdit {
                    ClipActionButton(symbol: "pencil", title: isTextFile ? "Edit file" : "Edit item") {
                        vm.editItem(rowID: row.id)
                    }
                }
                if !concealed && !row.isProtected && row.isAvailable {
                    ClipActionButton(symbol: "info.circle", title: "Show item details") { controller.showingDetails.toggle() }
                        .popover(isPresented: $controller.showingDetails) {
                            if selected && !concealed && row.isAvailable {
                                PreviewInfo(row: row, detail: currentDetail, media: isTextFile ? nil : media,
                                            verified: textFile.preview?.metadata)
                                    .background(ProtectedWindowAttachment())
                                    .onExitCommand { controller.showingDetails = false }
                            }
                        }
                }
                if !covered {
                    Menu {
                        RowContextMenuContent(row: row, viewModel: vm,
                                              onCustomExpiration: { controller.chooseExpiration(for: row) })
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 22, height: 22)
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .help("More").accessibilityLabel("More item actions")
                }
                if vm.isMaskedForRecording || row.isProtected {
                    RevealButton(revealed: revealed) { vm.toggleReveal(rowID: row.id) }
                        .disabled(row.unreadable)
                }
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 60)
    }

    @ViewBuilder private var content: some View {
        if covered {
            VStack(spacing: 8) {
                Image(systemName: "eye.slash").font(.system(size: 30)).foregroundStyle(.secondary)
                Text("Record masked").font(.headline)
                Text("Use the eye to reveal one item. A camera or recorder may see it.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
            }.padding()
        } else if row.unreadable {
            Text("Can’t read this item").foregroundStyle(.secondary)
        } else if row.isProtected {
            VStack(spacing: 10) {
                if revealed, let text = vm.revealedContent[row.id] {
                    PreviewTextView(source: text, syntax: nil, markdown: false, sensitive: true)
                } else {
                    let spec = secretMaskSpec(charCount: nil, fragments: vm.detailMaskFragments)
                    MaskedBlocks(count: spec.bulletCount, head: spec.head, tail: spec.tail)
                }
                if row.isAvailable {
                    Button("Move out of Secrets…") { vm.moveOutOfSecrets(rowID: row.id) }
                }
            }.padding()
        } else if row.requiresRecopy {
            ContentUnavailableView("Original needs verification", systemImage: "doc.badge.clock",
                                   description: Text("This older file reference cannot verify the original. Copy the file again in Finder."))
        } else if row.originalUnavailable {
            VStack(spacing: 8) {
                Text(row.proxyLabel(masked: false) ?? "Unavailable").font(.headline)
                Text(row.fileAvailability == .inBin ? "Restore the original in Finder to use it again." :
                        "Locate the original to preview or paste it.")
                Button("Locate original…") { vm.relinkProxy(rowID: row.id) }
            }.padding()
        } else if isTextFile {
            if let file = textFile.preview, let text = file.text {
                VStack(spacing: 4) {
                    textViewer(text, markdown: file.markdown)
                    if text.count == 64 * 1024 && file.metadata.byteCount > text.utf8.count {
                        Text("Preview may be shortened. The editor opens the full document.")
                            .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
                    }
                }
            } else if textFile.error != nil {
                Text("Preview unavailable").foregroundStyle(.secondary)
            } else {
                ProgressView("Opening document…")
            }
        } else if let media {
            VStack(alignment: .leading, spacing: 6) {
                MediaPreview(media: media, row: row)
                if let companion {
                    textViewer(companion, markdown: false).frame(maxHeight: 90)
                }
            }.padding(14)
        } else if isMedia {
            if loading { ProgressView("Loading preview…") }
            else if failed { Text("Preview unavailable").foregroundStyle(.secondary) }
        } else if let detail = currentDetail, case .text(let text) = detail.body {
            VStack(alignment: .leading, spacing: 0) {
                if row.primaryType == .color, let swatch = PreviewText.swatch(text) {
                    colorPreview(text, swatch: swatch)
                } else {
                    textViewer(text, markdown: [.text, .personalInfo].contains(row.primaryType) && PreviewText.markdown(text))
                }
                if vm.settings.previewPaneEnabled && !vm.isMaskedForRecording && !row.isProtected {
                    textMetadata(detail)
                }
            }
        } else {
            Text("Preview unavailable").foregroundStyle(.secondary)
        }
    }

    private func textMetadata(_ detail: ItemDetail) -> some View {
        let formats = detail.formats.compactMap { format -> String? in
            switch format.uti {
            case PasteboardUTI.utf8PlainText: "Text"
            case PasteboardUTI.html: "HTML"
            case PasteboardUTI.rtf: "RTF"
            case PasteboardUTI.url: "URL"
            default: nil
            }
        }
        return HStack(spacing: 5) {
            if !formats.isEmpty { Text(formats.joined(separator: ", ")); Text("·") }
            Text(ByteSizeFormat.row.string(fromByteCount: Int64(detail.byteSize)))
            if row.pinned { Text("·"); Text("Pinned") }
            else if let expiry = row.expiresAt { Text("·"); DeadlineText(expiresAt: expiry) }
        }
        .font(.system(size: 11)).lineLimit(1).foregroundStyle(.secondary)
        .padding(.horizontal, 14).padding(.bottom, 13)
    }

    private func colorPreview(_ text: String, swatch: Color) -> some View {
        let enabled = !vm.isMaskedForRecording && row.canTransformText && row.revision != nil &&
            vm.availableTransforms.contains { $0.id == BuiltinTransform.colorFormat.id }
        return ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                RoundedRectangle(cornerRadius: 9)
                    .fill(swatch)
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.secondary.opacity(0.25)))
                    .frame(height: 90)
                    .overlay {
                        Text(verbatim: text).font(.system(.body, design: .monospaced))
                            .foregroundStyle(.white).lineLimit(1).padding(7)
                            .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
                    }
                    .accessibilityLabel("Color sample")
                VStack(spacing: 0) {
                    ForEach(TransformColorFormat.allCases, id: \.self) { format in
                        if let value = try? format.convert(text) {
                            if format != .hex { Divider() }
                            Button {
                                guard let revision = row.revision else { return }
                                vm.reviewColor(format, id: row.id, revision: revision)
                            } label: {
                                HStack(spacing: 5) {
                                    Text(verbatim: format.rawValue).font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary).frame(width: 42, alignment: .leading)
                                    Text(verbatim: value).font(.system(size: 11, design: .monospaced))
                                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                    if enabled { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary) }
                                }
                                .multilineTextAlignment(.leading)
                                .padding(.horizontal, 9).padding(.vertical, 7)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(!enabled)
                            .accessibilityIdentifier("preview.color." + format.rawValue)
                            .help(enabled ? "Review \(format.rawValue) conversion" : "Enable Color format in Transforms")
                        }
                    }
                }
                .background(.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.secondary.opacity(0.18)).allowsHitTesting(false) }
                Text("CMYK is approximate. No printer profile applied.").font(.caption).foregroundStyle(.secondary)
            }.padding(14)
        }
    }

    private func textViewer(_ text: String, markdown: Bool) -> some View {
        let language = markdown ? nil : PreviewText.language(text)
        return VStack(spacing: 3) {
            if markdown {
                Picker("Markdown", selection: vm.settingsBinding.renderMarkdown) {
                    Text("Raw").tag(false)
                    Text("Preview").tag(true)
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize().padding(.top, 6)
            }
            PreviewTextView(source: text, syntax: language, markdown: markdown && vm.settings.renderMarkdown,
                            search: vm.searchText)
        }
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { actionButtons }.fixedSize()
            HStack(spacing: 4) { actionButtons }.controlSize(.small)
        }
    }

    @ViewBuilder private var actionButtons: some View {
        if row.isAvailable && vm.tapAction() != .paste {
            Button {
                vm.pasteRow(id: row.id, asPlainText: false)
            } label: {
                Label(vm.settings.autoPasteEnabled ? "Paste" : "Copy",
                      systemImage: vm.settings.autoPasteEnabled ? "return" : "doc.on.doc")
            }
            .buttonStyle(.borderedProminent)
            .help(vm.settings.shortcuts[.paste].label)
        }
        if !concealed && row.hasPlainText && row.isAvailable {
            Button(vm.settings.autoPasteEnabled ? "Paste as text" : "Copy as text") {
                vm.pasteRow(id: row.id, asPlainText: true)
            }
            .help(vm.settings.shortcuts[.plain].label)
        }
        if !concealed && !vm.isMaskedForRecording && row.canTransformText && !vm.availableTransforms.isEmpty {
            Menu {
                ForEach(vm.availableTransforms, id: \.id) { transform in
                    Button(transform.displayTitle) { vm.pasteWithTransform(rowID: row.id, transform: transform.id) }
                }
            } label: {
                Label("Transform", systemImage: "wand.and.stars")
            }
            .fixedSize()
            .accessibilityIdentifier("preview.transform")
        }
        if row.primaryType == .link && !concealed && row.canTransformText && !vm.isMaskedForRecording {
            ClipActionButton(symbol: "arrow.up.right.square", title: "Open link") { vm.openLinkRow(id: row.id) }
        }
        if concealed || !row.isAvailable || !row.canTransformText {
            ClipActionButton(symbol: row.pinned ? "pin.fill" : "pin", title: row.pinned ? "Unpin" : "Pin",
                             emphasized: row.pinned) { vm.togglePin(rowID: row.id) }
        }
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

private struct PreviewInfo: View {
    let row: HistoryRow
    let detail: ItemDetail?
    let media: HistoryMedia?
    let verified: MediaMetadata?
    @State private var metadata: MediaMetadata?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Item details").font(.headline)
                if let metadata = verified ?? self.metadata {
                    if let name = metadata.fileName { Text(verbatim: name).lineLimit(2).truncationMode(.middle) }
                    Text(verbatim: metadata.details)
                } else if !row.isProxy && !row.hasFileURL, let detail {
                    Text(ByteSizeFormat.row.string(fromByteCount: Int64(detail.byteSize)))
                }
                if let detail, !row.isProxy {
                    if let name = detail.sourceAppName { Text(verbatim: name) }
                    let formats = detail.formats.map(\.uti).joined(separator: " + ")
                    if !formats.isEmpty { Text(verbatim: formats) }
                }
                Text(row.capturedAt.formatted(date: .abbreviated, time: .standard))
                if row.pinned { Text("Pinned") }
                else if let expiry = row.expiresAt { DeadlineText(expiresAt: expiry) }
                else { Text("Never") }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
        }
        .frame(width: 285, height: 240)
        .task {
            guard let media else { return }
            let info = try? await MediaPreviewSupport.metadata(for: media, type: row.primaryType)
            if !Task.isCancelled { metadata = info }
        }
        .onDisappear { metadata = nil }
    }
}
#endif
