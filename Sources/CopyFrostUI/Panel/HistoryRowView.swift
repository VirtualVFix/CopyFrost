// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import AppKit
import CopyFrostCore

enum HistorySelection {
    static let accent = Color(.sRGB, red: 10/255, green: 132/255, blue: 1)
    static let background = Color(nsColor: NSColor(name: nil) { appearance in
        if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
            return NSColor(srgbRed: 10/255, green: 132/255, blue: 1, alpha: 0.208)
        }
        return NSColor(srgbRed: 1/255, green: 127/255, blue: 1, alpha: 32/255)
    })
}

enum InlineRowAction: Equatable {
    case transform, edit, location
    case reveal(revealed: Bool)
    case moveToSecure
    case paste
    case pin(pinned: Bool)
    case delete, more

    var button: RowButton {
        switch self {
        case .transform: .transform
        case .edit: .edit
        case .location: .location
        case .reveal: .reveal
        case .moveToSecure: .moveToSecrets
        case .paste: .paste
        case .pin: .pin
        case .delete: .delete
        case .more: .more
        }
    }
}

func clipAccessibilityLabel(_ row: HistoryRow, masked: Bool, number: Int? = nil) -> String {
    var parts: [String] = []
    if let number, (1...9).contains(number), row.isAvailable { parts.append(String(localized: "Item \(number)")) }
    if row.pinned { parts.append(String(localized: "Pinned")) }
    if masked || row.isProtected {
        parts.append(String(localized: "Protected item"))
    } else if row.unreadable {
        parts.append(String(localized: "Can’t read this item"))
    } else {
        parts.append(CaptureAnimationCategoryList.settingsLabel(for: row.primaryType))
        if row.requiresRecopy { parts.append(String(localized: "Copy the original again")) }
        if let fileName = row.referenceName { parts.append(fileName) }
        if let label = row.proxyLabel(masked: masked) { parts.append(label) }
        if !row.preview.isEmpty, !row.isProxy, ![.image, .file, .video, .music].contains(row.primaryType) {
            parts.append(String(row.preview.prefix(120)))
        }
        if let source = WatcherSource.shownName(row.sourceAppName) { parts.append(source) }
    }
    return parts.asList
}

/// What sits between the number and the caption.
enum RowTypeTile: Equatable {
    case none, thumbnail
    case chip(PrimaryType)
}

struct ClipTransformOption: Identifiable, Equatable, Sendable {
    let id: TransformID
    let label: String

    init(_ transform: Transform) {
        id = transform.id
        label = transform.displayTitle
    }
}

/// A recording reveal changes the preview only. Keep the masked menu on both input paths.
enum RecordingRowMenu {
    static func sections(for row: HistoryRow, locked: Bool, revealed: Bool = false) -> [[RowMenuEntry]] {
        RowMenuModel.sections(for: row, isLocked: locked, isMasked: true, revealed: revealed).compactMap { section in
            let entries = section.filter { entry in
                switch entry.action {
                case .paste, .pastePlainText, .copyWithoutPasting, .pasteWithTransform: false
                default: true
                }
            }
            return entries.isEmpty ? nil : entries
        }
    }
}

struct HistoryRowView: View {
    let row: HistoryRow
    let isSelected: Bool
    let isMasked: Bool
    var density: RowDensity = .comfortable
    var typography = ContentTypography(.default)
    var typeIndicator: TypeIndicator = .chip
    var quickNumber: Int? = nil
    var inlineActions = false
    var rowButtons = RowButtonPreferences.history
    var revealedText: String? = nil
    var fragments: MaskFragments? = nil
    var onSelectRow: () -> Void = {}
    var onPasteRow: () -> Void = {}
    var onPinRow: () -> Void = {}
    var onMoveToSecureRow: () -> Void = {}
    var onDeleteRow: () -> Void = {}
    var onToggleReveal: () -> Void = {}
    var searchNeedle = ""
    var thumbnailProvider: (@MainActor (HistoryRow) async -> NSImage?)? = nil
    var thumbnailGeneration: UUID? = nil
    var thumbnails = true
    var pasteOnClick = false
    var autoPasteEnabled = true
    var isMenu = false
    var recordingMaskEnabled = false
    var revealed = false
    var onShowInFinder: () -> Void = {}
    var onRelink: () -> Void = {}
    var onEdit: () -> Void = {}
    var transformOptions: [ClipTransformOption] = []
    var onTransform: (TransformID) -> Void = { _ in }
    /// Set by History without a side preview. The chosen row then ends with More.
    var listMenu: RowContextMenuContent? = nil

    @State private var isHovered = false
    @State private var narrow = false
    @Environment(\.paperNestPalette) private var palette

    private var metrics: RowDensityMetrics { RowDensityMetrics.forDensity(density) }
    private var active: Bool { isMenu || isSelected || isHovered }
    private var proxy: String? { row.proxyLabel(masked: isMasked) }
    private var showEye: Bool { recordingMaskEnabled || isMasked || row.isProtected }
    private var canShowMetadata: Bool { !isMasked && !row.isProtected && row.isAvailable }
    /// A missing original still says where it came from and when.
    private var showsOrigin: Bool {
        !isMasked && !row.isProtected && !row.unreadable && !row.requiresRecopy
    }
    private var surface: String { isMenu ? "menu" : "history" }
    private var canReveal: Bool { row.canRevealInRow(recording: recordingMaskEnabled) }
    private var usesFullCluster: Bool { inlineActions || showEye || isMenu }
    var pasteEnabled: Bool { row.isAvailable && !isMasked && !recordingMaskEnabled }
    var delivery: RowDeliveryLabels { RowDeliveryLabels(autoPasteEnabled: autoPasteEnabled) }
    private var usesProxyButton: Bool { proxy != nil && (isMenu || !row.isAvailable) }
    private var deliverySymbol: String { delivery.symbol }
    var deliveryIdentifier: String { "\(surface).\(usesProxyButton ? "proxy" : "row").paste" }

    var deliveryHint: String {
        if isMasked || recordingMaskEnabled { return delivery.masked }
        return row.isAvailable ? delivery.title : delivery.missingOriginal
    }

    private func selectRow() {
        if isMenu && recordingMaskEnabled && (pasteOnClick || row.originalUnavailable) { return }
        onSelectRow()
    }

    var reservesDeleteSlot: Bool {
        !active && row.pinned && rowButtons[.pin] && usesFullCluster && !recordingMaskEnabled && rowButtons[.delete]
    }

    /// A covered row gets no extra button.
    private var offersListMore: Bool {
        listMenu != nil && !recordingMaskEnabled && !isMasked && !row.isProtected
    }

    var reservesMoreSlot: Bool { !active && row.pinned && rowButtons[.pin] && offersListMore }

    private var canEdit: Bool {
        !recordingMaskEnabled && !isMasked && row.isAvailable && row.revision != nil &&
            row.canEditInline && (!row.isProtected || (revealed && !isMenu))
    }
    private var canTransform: Bool {
        !recordingMaskEnabled && canShowMetadata && row.canTransformText && row.revision != nil && !transformOptions.isEmpty
    }
    private var alignment: VerticalAlignment { isMenu || metrics.isSingleLine ? .center : .top }
    var captionLines: Int {
        // A wrapped line would break code and data in the middle of a token.
        // A covered row must lay out the same whatever its type.
        let code = !isMasked && !row.isProtected && [.code, .data].contains(row.primaryType)
        if isMenu || code { return 1 }
        return metrics.previewLineLimit
    }

    var body: some View {
        let actions = actionSlots
        HStack(alignment: alignment, spacing: isMenu ? 7 : 5) {
            HStack(alignment: alignment, spacing: isMenu ? 7 : 9) {
                if let quickNumber, (1...9).contains(quickNumber), row.isAvailable {
                    QuickNumberBadge(number: quickNumber, boxed: isMenu, selected: !isMenu && isSelected)
                        .frame(height: isMenu ? 20 : metrics.typeSlotSize)
                } else {
                    Color.clear.frame(width: isMenu ? 18 : 15, height: isMenu ? 20 : metrics.typeSlotSize)
                }
                indicator
                primaryColumn
            }
            .padding(.leading, typeBar == nil ? 0 : 5)
            .overlay(alignment: .leading) {
                if let type = typeBar {
                    Capsule().fill(type.indicatorColor)
                        .frame(width: 4).frame(minHeight: 25)
                        .offset(x: -5)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: selectRow)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenLabel)
            .accessibilityIdentifier("\(surface).row.\(row.shortcutDigit.map(String.init) ?? "unnumbered")")
            .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
            .accessibilityHint(pasteOnClick && pasteEnabled ? delivery.title : "")
            .accessibilityAction { selectRow() }
            .accessibilityActions {
                if pasteEnabled && !pasteOnClick { Button(delivery.title, action: onPasteRow) }
                if !row.isDamaged {
                    Button(row.pinned ? String(localized: "Unpin") : String(localized: "Pin"), action: onPinRow)
                }
                revealCommand
                if !showEye && canShowMetadata {
                    Button("Move to Secrets", action: onMoveToSecureRow)
                }
                Button("Delete", role: .destructive, action: onDeleteRow)
            }
            if !active && !row.pinned && inlineActions, let size = byteSizePretty {
                Text(size).font(.system(size: 10.5)).monospacedDigit()
                    .foregroundStyle(palette.dim).fixedSize()
                    // Its smaller line sits on the title's line, not above it.
                    .padding(.top, alignment == .top ? 1.5 : 0)
            }
            if !isMenu && narrow && actions.count > 4 {
                // Keep the existing Pin under the pointer when the other buttons wrap.
                let pinFirst = row.pinned && rowButtons[.pin]
                VStack(alignment: .trailing, spacing: 4) {
                    actionLine(pinFirst ? actions.suffix(3) : actions.dropLast(3))
                    actionLine(pinFirst ? actions.dropLast(3) : actions.suffix(3))
                }
            } else if !actions.isEmpty {
                actionLine(actions[...])
            }
        }
        .padding(.horizontal, isMenu ? 5 : 13)
        .padding(.vertical, isMenu ? 2 : metrics.verticalPadding)
        .padding(.vertical, !isMenu && density == .comfortable ? 1 : 0)
        .contentShape(Rectangle())
        .frame(minHeight: isMenu ? 44 : metrics.isSingleLine ? 38 : density == .rich ? 74 : 58)
        .onGeometryChange(for: Bool.self) { $0.size.width < 320 } action: { narrow = $0 }
        .onHover { isHovered = $0 }
        .background {
            if isHovered && !isSelected {
                Color.secondary.opacity(0.07).allowsHitTesting(false)
            }
        }
        .overlay(alignment: .leading) {
            if isSelected && !isMenu {
                Rectangle().fill(HistorySelection.accent).frame(width: 3).allowsHitTesting(false)
            }
        }
    }

    private func actionLine(_ actions: ArraySlice<InlineRowAction>) -> some View {
        HStack(spacing: 3) {
            ForEach(actions, id: \.button) { action in
                if recordingMaskEnabled && !active && !visibleActions.contains(action) {
                    Color.clear.frame(width: 22, height: 23).allowsHitTesting(false)
                } else {
                    inlineButton(action)
                }
            }
            if reservesDeleteSlot {
                Color.clear.frame(width: 22, height: 23).allowsHitTesting(false)
            }
            if reservesMoreSlot {
                Color.clear.frame(width: 22, height: 23).allowsHitTesting(false)
            }
        }
    }

    static func inlineActionOrder(
        isSecretShaped: Bool, revealed: Bool, pinned: Bool, pasteOnClick: Bool = false, masked: Bool = false
    ) -> [InlineRowAction] {
        var result: [InlineRowAction] = [isSecretShaped || masked ? .reveal(revealed: revealed) : .moveToSecure]
        if !pasteOnClick { result.append(.paste) }
        return result + [.pin(pinned: pinned), masked ? .more : .delete]
    }

    // Invisible slots keep the eye and pinned state stationary when hover adds
    // Paste or More. Only eligible, configured actions reserve space.
    var actionSlots: [InlineRowAction] { actions(active: active || recordingMaskEnabled) }

    var visibleActions: [InlineRowAction] { actions(active: active) }

    private func actions(active: Bool) -> [InlineRowAction] {
        let full = active && usesFullCluster
        var actions: [InlineRowAction] = []
        if row.isDamaged {
            if active && rowButtons[.delete] { actions.append(.delete) }
            return active && offersListMore ? actions + [.more] : actions
        }
        if active && proxy != nil && !recordingMaskEnabled && (full || row.originalUnavailable) {
            actions.append(.location)
        }
        if full {
            if canTransform { actions.append(.transform) }
            if canEdit { actions.append(.edit) }
            actions += Self.inlineActionOrder(isSecretShaped: showEye, revealed: revealed,
                                              pinned: row.pinned, pasteOnClick: pasteOnClick, masked: recordingMaskEnabled)
        } else {
            if recordingMaskEnabled { actions.append(.reveal(revealed: revealed)) }
            if active && !pasteOnClick { actions.append(.paste) }
            if row.pinned { actions.append(.pin(pinned: true)) }
        }
        let shown = actions.filter { action in
            guard rowButtons[action.button] else { return false }
            switch action {
            case .reveal: return canReveal
            case .moveToSecure: return row.isAvailable
            case .paste: return row.isAvailable || proxy != nil
            default: return true
            }
        }
        // No setting hides this More. "More when masked" covers the recording mask only.
        return active && offersListMore ? shown + [.more] : shown
    }

    private var pinButton: some View {
        ClipActionButton.pin(row.pinned, action: onPinRow)
            .accessibilityIdentifier("\(surface).row.pin")
    }

    @ViewBuilder private var pasteButton: some View {
        if usesProxyButton {
            // Keep the help target enabled even when the button cannot be pressed.
            HStack(spacing: 0) {
                ClipActionButton(symbol: deliverySymbol, title: delivery.title, action: onPasteRow)
                    .disabled(!pasteEnabled)
                    .accessibilityIdentifier(deliveryIdentifier)
                    .accessibilityHint(pasteEnabled ? "" : deliveryHint)
            }
            .contentShape(Rectangle())
            .help(deliveryHint)
        } else if row.isAvailable {
            ClipActionButton(symbol: deliverySymbol, title: delivery.title, action: onPasteRow)
                .disabled(!pasteEnabled)
                .help(deliveryHint)
                .accessibilityHint(pasteEnabled ? "" : deliveryHint)
                .accessibilityIdentifier(deliveryIdentifier)
        }
    }

    @ViewBuilder private func inlineButton(_ action: InlineRowAction) -> some View {
        switch action {
        case .location:
            if row.originalUnavailable {
                ClipActionButton(symbol: "folder.badge.questionmark", title: String(localized: "Locate original"),
                                 accented: true, action: onRelink)
                    .accessibilityIdentifier("\(surface).proxy.locate")
            } else {
                ClipActionButton(symbol: "folder", title: String(localized: "Go to Folder"), accented: true,
                                 action: onShowInFinder)
                    .accessibilityIdentifier("\(surface).proxy.finder")
            }
        case .transform:
            Menu {
                transformChoices
            } label: { actionGlyph("wand.and.stars", title: String(localized: "Transform text")) }
            .menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain).fixedSize()
            .accessibilityLabel("Transform text")
            .accessibilityIdentifier("\(surface).transform")
            .help("Transform text")
        case .edit:
            ClipActionButton(symbol: "pencil", title: String(localized: "Edit item"), action: onEdit)
                .accessibilityIdentifier("\(surface).row.edit")
        case .reveal(let visible):
            RevealButton(revealed: visible, action: onToggleReveal)
                .disabled(!canReveal)
                .accessibilityIdentifier("\(surface).row.reveal")
        case .moveToSecure:
            ClipActionButton(symbol: "checkmark.shield", title: String(localized: "Move to Secrets"),
                             action: onMoveToSecureRow)
                .disabled(!row.isAvailable)
                .accessibilityIdentifier("\(surface).row.moveToSecrets")
        case .paste: pasteButton
        case .pin: pinButton
        case .delete:
            ClipActionButton(symbol: "trash", title: String(localized: "Delete"), action: onDeleteRow)
                .accessibilityIdentifier("\(surface).row.delete")
        case .more:
            Menu {
                if offersListMore { listMenu } else { itemCommands }
            } label: { actionGlyph("ellipsis", title: String(localized: "Item actions")) }
            .menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain).fixedSize()
            .accessibilityLabel("Item actions")
            .accessibilityIdentifier("\(surface).row.more")
            .help("Item actions")
        }
    }

    private var transformChoices: some View {
        ForEach(transformOptions) { choice in
            Button(choice.label) { onTransform(choice.id) }
                .accessibilityIdentifier("row.choose." + choice.id.rawValue)
        }
    }

    @ViewBuilder var revealCommand: some View {
        if canReveal {
            Button(revealed ? String(localized: "Hide item") : String(localized: "Reveal item"), action: onToggleReveal)
        }
    }

    // The menu's secondary click and masked More button remain independent of inline visibility.
    @ViewBuilder var itemCommands: some View {
        if row.isAvailable && !pasteOnClick { Button(delivery.title, action: onPasteRow).disabled(!pasteEnabled) }
        revealCommand
        if canTransform { Menu("Transform") { transformChoices } }
        if canEdit { Button("Edit item…", action: onEdit) }
        if !recordingMaskEnabled && proxy != nil {
            if row.originalUnavailable { Button("Locate original…", action: onRelink) }
            else { Button("Go to Folder", action: onShowInFinder) }
        }
        if !showEye && canShowMetadata { Button("Move to Secrets…", action: onMoveToSecureRow) }
        if !row.isDamaged {
            Button(row.pinned ? String(localized: "Unpin") : String(localized: "Pin"), action: onPinRow)
        }
        Divider()
        Button("Delete", role: .destructive, action: onDeleteRow)
    }

    private func actionGlyph(_ symbol: String, title: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 22, height: 23)
            .contentShape(Rectangle())
            .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
            .overlay {
                RoundedRectangle(cornerRadius: 5).strokeBorder(.secondary.opacity(0.18)).allowsHitTesting(false)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
    }

    @ViewBuilder private var indicator: some View {
        switch typeTile {
        case .thumbnail:
            ClipThumbnail(row: row, height: thumbnailSize.height, provider: thumbnailProvider,
                          generation: thumbnailGeneration, publishes: isSelected && !isMenu)
                .id(row.revision)
                .frame(width: thumbnailSlot)
        case .chip(let type):
            ClipCategoryChip(type: type, size: isMenu ? 22 : metrics.typeSlotSize, swatch: swatch,
                             hidden: !revealed && (isMasked || row.isProtected))
        case .none: EmptyView()
        }
    }

    private var primaryColumn: some View {
        let layout = metrics.isSingleLine
            ? AnyLayout(HStackLayout(spacing: 5))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: isMenu ? 1 : 5))
        return layout {
            ClipCaption(row: row, masked: isMasked, revealedText: revealedText,
                        fragments: fragments, needle: searchNeedle,
                        fontSize: isMenu ? 12 : metrics.previewFontSize, lines: captionLines, dimMask: isMenu)
                .environment(\.contentTypography, typography)
                .frame(minHeight: isMenu ? 17 : nil)
                .layoutPriority(1)
            if let maskedNote {
                Text(verbatim: maskedNote).font(.system(size: 11.5)).foregroundStyle(palette.dim)
            } else if !isMasked && !row.unreadable && (!metrics.isSingleLine || proxy != nil) {
                metadata.frame(minHeight: isMenu ? 15 : nil)
            }
            if let detailLine {
                Text(verbatim: detailLine).font(.system(size: 11)).foregroundStyle(palette.dim).lineLimit(1)
            }
        }
    }

    private var metadata: some View {
        HStack(spacing: 5) {
            if let proxy {
                ProxyBadge(label: proxy, unavailable: row.originalUnavailable,
                           deleted: row.fileAvailability == .deleted, menu: isMenu)
            }
            if row.isProtected {
                let state = row.secretOrigin == .manual ? String(localized: "Marked by you") : String(localized: "Protected")
                if let deadline {
                    // A cut word says nothing, and the lock marks the row already. The time stays.
                    DeadlineText(expiresAt: deadline, neutral: palette.dim, state: state)
                } else {
                    Text(state)
                }
            }
            if showsOrigin {
                // A narrow line drops the age before it cuts the app name.
                ViewThatFits(in: .horizontal) {
                    origin(withAge: true)
                    origin(withAge: visibleSource == nil)
                }.layoutPriority(-1)
            }
            if !row.isProtected, let deadline {
                HStack(spacing: 5) {
                    Text("·").accessibilityHidden(true)
                    DeadlineText(expiresAt: deadline, neutral: palette.dim)
                }.layoutPriority(1)
            }
        }
        .lineLimit(1)
        .font(.system(size: isMenu || metrics.isSingleLine ? 10.5 : 11.5))
        .foregroundStyle(palette.dim)
    }

    /// A protected row always shows when it goes, any other one only in its last ten minutes.
    private var deadline: Date? {
        guard !row.pinned, !row.originalUnavailable, let expiry = row.expiresAt,
              row.isProtected || expiry.timeIntervalSinceNow <= 600 else { return nil }
        return expiry
    }

    private func origin(withAge: Bool) -> some View {
        HStack(spacing: 4) {
            if let name = visibleSource {
                Text(HistoryMatch.styled(name, needle: searchNeedle))
                if withAge { Text("·").fixedSize() }
            }
            if withAge { RelativeAgeText(capturedAt: row.lastSeenAt ?? row.capturedAt) }
        }
    }

    /// One fixed line under a masked History row. It takes nothing from the record.
    var maskedNote: String? { isMasked && !isMenu && !metrics.isSingleLine ? String(localized: "Masked record") : nil }

    var typeBar: PrimaryType? {
        guard !isMenu, typeIndicator == .bar, !isMasked, !row.isProtected, !row.unreadable else { return nil }
        return row.primaryType
    }

    var swatch: Color? { row.colorSwatch(masked: isMasked) }

    var typeTile: RowTypeTile {
        // A covered history row shows the lock, so no color or picture gives its type away.
        if !isMenu && (isMasked || row.isProtected) { return .chip(.credential) }
        if row.showsThumbnail(enabled: thumbnails, masked: isMasked) { return .thumbnail }
        guard !isMasked, !row.unreadable, typeIndicator == .chip else { return .none }
        return .chip(row.isProtected ? .credential : row.primaryType)
    }

    var visibleSource: String? { showsOrigin ? WatcherSource.shownName(row.sourceAppName) : nil }

    /// The third line of a Rich History row. A covered or unreadable record names neither its type nor its size.
    var detailLine: String? {
        guard density == .rich, !isMenu, !isMasked, !recordingMaskEnabled, !row.isProtected, !row.unreadable,
              !row.requiresRecopy else { return nil }
        return [row.displayKind, byteSizePretty].compactMap { $0 }.joined(separator: " · ")
    }

    var spokenLabel: String {
        [clipAccessibilityLabel(row, masked: isMasked, number: quickNumber), detailLine]
            .compactMap { $0 }.asList
    }

    var thumbnailSize: CGSize {
        if isMenu { return row.primaryType == .music ? CGSize(width: 22, height: 22) : CGSize(width: 32, height: 27) }
        if density == .rich { return CGSize(width: 50, height: 44) }
        let side: CGFloat = metrics.isSingleLine ? 22 : 28
        return CGSize(width: side * 1.16, height: side)
    }

    /// A note or a page stands in the width of a type tile, so its text starts where other rows' text does.
    var thumbnailSlot: CGFloat {
        guard isMenu || density != .rich, [.music, .file].contains(row.primaryType) else { return thumbnailSize.width }
        return isMenu ? 22 : thumbnailSize.height
    }

    var byteSizePretty: String? {
        guard canShowMetadata, row.byteSize > 0 else { return nil }
        if row.byteSize < 1_000 { return ByteSizeFormat.bytes(row.byteSize) }
        return ByteSizeFormat.row.string(fromByteCount: Int64(row.byteSize))
    }
}

/// Shared formatters. `ByteCountFormatter` is expensive to allocate and rows
/// render frequently in the panel's scrolling list. MainActor-isolated because
/// `ByteCountFormatter` is not `Sendable` and all callers run on the main actor.
@MainActor
enum ByteSizeFormat {
    static let row: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useBytes, .useKB, .useMB]
        f.countStyle = .file
        return f
    }()

    /// The exact number. The system formatter writes the whole word for it.
    nonisolated static func bytes(_ count: Int) -> String {
        String(localized: "size.bytes", defaultValue: "\(count.formatted()) B", comment: "Number of bytes with the short unit, such as 384 B")
    }
}
#endif
