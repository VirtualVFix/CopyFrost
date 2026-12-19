// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import AppKit
import CopyNestCore

/// The inline-action cluster's fixed content, one entry per rendered button. `reveal` and
/// `moveToSecure` are mutually exclusive (fix-09 #2): a row emits exactly one of them, always
/// in the leading slot, so the control never jumps position as a row's secret shape changes.
enum InlineRowAction: Equatable {
    case reveal(revealed: Bool)
    case moveToSecure
    case paste
    case pin(pinned: Bool)
    case delete
}

func clipAccessibilityLabel(_ row: HistoryRow, masked: Bool, number: Int? = nil) -> String {
    var parts: [String] = []
    if let number, (1...9).contains(number), row.isAvailable { parts.append("Item \(number)") }
    if row.pinned { parts.append("Pinned") }
    if masked || row.isProtected {
        parts.append("Protected item")
    } else if row.unreadable {
        parts.append("Can’t read this item")
    } else {
        parts.append(CaptureAnimationCategoryList.settingsLabel(for: row.primaryType))
        if row.requiresRecopy { parts.append("Copy the original again") }
        if let fileName = row.referenceName { parts.append(fileName) }
        if let label = row.proxyLabel(masked: masked) { parts.append(label) }
        if row.originalUnavailable { return parts.joined(separator: ", ") }
        if !row.preview.isEmpty, !row.isProxy, ![.image, .file, .video, .music].contains(row.primaryType) {
            parts.append(String(row.preview.prefix(120)))
        }
        if let source = row.sourceAppName { parts.append(source) }
    }
    return parts.joined(separator: ", ")
}

struct HistoryRowView: View {
    let row: HistoryRow
    let isSelected: Bool
    let isMasked: Bool
    var density: RowDensity = .comfortable
    var typeIndicator: TypeIndicator = .chip
    var quickNumber: Int? = nil
    var inlineActions = false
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
    var thumbnails = true
    var pasteOnClick = false
    var isMenu = false
    var recordingMaskEnabled = false
    var revealed = false
    var onShowInFinder: () -> Void = {}
    var onRelink: () -> Void = {}
    var onEdit: () -> Void = {}

    @State private var isHovered = false

    private var metrics: RowDensityMetrics { RowDensityMetrics.forDensity(density) }
    private var active: Bool { isMenu || isSelected || isHovered }
    private var proxy: String? { row.proxyLabel(masked: isMasked) }
    private var showEye: Bool { recordingMaskEnabled || isMasked || row.isProtected }
    private var canShowMetadata: Bool { !isMasked && !row.isProtected && row.isAvailable }

    var body: some View {
        HStack(spacing: 5) {
            HStack(spacing: 7) {
                if let quickNumber, (1...9).contains(quickNumber), row.isAvailable {
                    QuickNumberBadge(number: quickNumber, boxed: isMenu, selected: !isMenu && isSelected)
                } else {
                    Color.clear.frame(width: 15, height: 15)
                }
                indicator
                primaryColumn
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 22, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onSelectRow)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(clipAccessibilityLabel(row, masked: isMasked, number: quickNumber))
            .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
            .accessibilityAction { onSelectRow() }
            .accessibilityActions {
                if row.isAvailable && !pasteOnClick { Button("Paste", action: onPasteRow) }
                Button(row.pinned ? "Unpin" : "Pin", action: onPinRow)
                if showEye && !row.unreadable {
                    Button(revealed ? "Hide item" : "Reveal item", action: onToggleReveal)
                } else if canShowMetadata {
                    Button("Move to Secrets", action: onMoveToSecureRow)
                }
                Button("Delete", role: .destructive, action: onDeleteRow)
            }
            if !active && !isMenu && !row.pinned && !metrics.isSingleLine, let size = byteSizePretty {
                Text(size).font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary).fixedSize()
            }
            if active && (inlineActions || showEye || isMenu) {
                inlineActionCluster
            } else if row.pinned || (active && !pasteOnClick) {
                if active && !pasteOnClick && row.isAvailable { pasteButton }
                if row.pinned {
                    pinButton
                    Color.clear.frame(width: 22, height: 22)
                }
            }
        }
        .padding(.horizontal, isMenu ? 5 : 12)
        .padding(.vertical, isMenu ? 2 : metrics.verticalPadding)
        .contentShape(Rectangle())
        .frame(minHeight: isMenu ? 40 : metrics.isSingleLine ? 34 : 57)
        .onHover { isHovered = $0 }
        .background {
            if isHovered && !isSelected {
                Color.secondary.opacity(0.07).allowsHitTesting(false)
            }
        }
        .overlay(alignment: .leading) {
            if isSelected && !isMenu {
                Rectangle().fill(Color.accentColor).frame(width: 3).allowsHitTesting(false)
            }
        }
    }

    static func inlineActionOrder(
        isSecretShaped: Bool, revealed: Bool, pinned: Bool, pasteOnClick: Bool = false
    ) -> [InlineRowAction] {
        var result: [InlineRowAction] = [isSecretShaped ? .reveal(revealed: revealed) : .moveToSecure]
        if !pasteOnClick { result.append(.paste) }
        return result + [.pin(pinned: pinned), .delete]
    }

    private var pinButton: some View {
        ClipActionButton(symbol: row.pinned ? "pin.fill" : "pin", title: row.pinned ? "Unpin" : "Pin",
                         emphasized: row.pinned, action: onPinRow)
    }

    private var pasteButton: some View {
        ClipActionButton(symbol: "return", title: "Paste", action: onPasteRow)
    }

    private var inlineActionCluster: some View {
        HStack(spacing: 4) {
            if proxy != nil {
                if row.originalUnavailable {
                    ClipActionButton(symbol: "folder.badge.questionmark", title: "Locate original", action: onRelink)
                } else if isMenu {
                    ClipActionButton(symbol: "folder", title: "Go to Folder", action: onShowInFinder)
                }
            } else if row.canEditInline && !isMasked && !recordingMaskEnabled && (!row.isProtected || (revealed && !isMenu)) {
                ClipActionButton(symbol: "pencil", title: "Edit item", action: onEdit)
            }
            ForEach(Array(Self.inlineActionOrder(isSecretShaped: showEye, revealed: revealed,
                                                pinned: row.pinned, pasteOnClick: pasteOnClick).enumerated()),
                    id: \.offset) { _, action in
                switch action {
                case .reveal(let visible):
                    RevealButton(revealed: visible, action: onToggleReveal)
                        .disabled(row.unreadable || (!recordingMaskEnabled && !row.hasPlainText))
                case .moveToSecure:
                    ClipActionButton(symbol: "lock.shield", title: "Move to Secrets", action: onMoveToSecureRow)
                        .disabled(!row.isAvailable)
                case .paste:
                    if row.isAvailable { pasteButton } else { Color.clear.frame(width: 22, height: 22) }
                case .pin: pinButton
                case .delete: ClipActionButton(symbol: "trash", title: "Delete", action: onDeleteRow)
                }
            }
        }
    }

    @ViewBuilder private var indicator: some View {
        if row.showsThumbnail(enabled: thumbnails, masked: isMasked) {
            let side: CGFloat = isMenu || metrics.isSingleLine ? 24 : density == .rich ? 44 : 29
            ClipThumbnail(row: row, height: side, provider: thumbnailProvider)
                .id(row.revision)
                .frame(width: side * 1.16)
        } else if canShowMetadata {
            switch typeIndicator {
            case .chip:
                ClipCategoryChip(type: row.primaryType, size: isMenu ? 22 : metrics.typeSlotSize)
            case .bar:
                Capsule().fill(row.primaryType.indicatorColor).frame(width: 3, height: metrics.typeSlotSize)
            case .none: EmptyView()
            }
        }
    }

    private var primaryColumn: some View {
        let layout = metrics.isSingleLine ? AnyLayout(HStackLayout(spacing: 5)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
        return layout {
            ClipCaption(row: row, masked: isMasked, revealedText: revealedText,
                        fragments: fragments, needle: searchNeedle,
                        fontSize: isMenu ? 12 : metrics.previewFontSize, lines: isMenu ? 1 : metrics.previewLineLimit)
                .layoutPriority(1)
            if !isMasked && !row.unreadable {
                metadata
            }
        }
    }

    private var metadata: some View {
        HStack(spacing: 5) {
            if let proxy {
                ProxyBadge(label: proxy, unavailable: row.originalUnavailable).fixedSize()
            }
            if canShowMetadata {
                ViewThatFits(in: .horizontal) {
                    if let name = visibleSource {
                        HStack(spacing: 4) {
                            Text(verbatim: name)
                            Text("·")
                            RelativeAgeText(capturedAt: row.lastSeenAt ?? row.capturedAt)
                        }.fixedSize()
                    }
                    RelativeAgeText(capturedAt: row.lastSeenAt ?? row.capturedAt)
                }.layoutPriority(-1)
            }
            if !row.pinned, !row.originalUnavailable, let expiry = row.expiresAt {
                DeadlineText(expiresAt: expiry).layoutPriority(1)
            }
        }
        .lineLimit(1)
        .font(.system(size: isMenu || metrics.isSingleLine ? 10 : 11))
        .foregroundStyle(.secondary)
    }

    var visibleSource: String? { canShowMetadata ? row.sourceAppName : nil }

    var byteSizePretty: String? {
        guard canShowMetadata, !row.isProxy else { return nil }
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

    static let total: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useKB, .useMB]
        f.countStyle = .file
        return f
    }()
}
#endif
