// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

extension HistoryRow {
    var originalUnavailable: Bool { isProxy && fileAvailability != .available }

    var shortcutDigit: Int? {
        guard isAvailable, let quickNumber, (1...9).contains(quickNumber) else { return nil }
        return quickNumber
    }

    func proxyLabel(masked: Bool) -> String? {
        guard isProxy, !masked, !isProtected, !unreadable else { return nil }
        switch fileAvailability {
        case .available: return "Proxy"
        case .inBin: return "In Bin"
        case .deleted: return "Deleted"
        case .unavailable, nil: return "Unavailable"
        }
    }

    func showsThumbnail(enabled: Bool, masked: Bool) -> Bool {
        guard enabled, !masked, !isProtected, isAvailable else { return false }
        if primaryType == .file {
            // Inline PDF data is the only file payload without a locator.
            if let name = referenceName ?? fileName { return name.lowercased().hasSuffix(".pdf") }
            return !isProxy && !hasFileURL
        }
        return [.image, .video, .music].contains(primaryType)
    }

    var canEditInline: Bool {
        hasPlainText && !isProxy && !hasFileURL && !unreadable && ![.image, .music, .video, .file].contains(primaryType)
    }
}

struct ProxyBadge: View {
    let label: String
    let unavailable: Bool

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "arrow.up.forward.square").accessibilityHidden(true)
            Text(label)
        }
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(unavailable ? Color.orange : Color.accentColor)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background((unavailable ? Color.orange : Color.accentColor).opacity(0.13),
                        in: RoundedRectangle(cornerRadius: 4))
            .accessibilityLabel(unavailable ? "Proxy, \(label)" : label)
    }
}

struct ClipActionButton: View {
    let symbol: String
    let title: String
    var emphasized = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .rotationEffect(.degrees(symbol == "pin" || symbol == "pin.fill" ? 36 : 0))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(emphasized ? Color.orange : Color.secondary)
        .background((emphasized ? Color.orange : Color.secondary).opacity(emphasized ? 0.15 : 0.08),
                    in: RoundedRectangle(cornerRadius: 5))
        .overlay {
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder((emphasized ? Color.orange : Color.secondary).opacity(emphasized ? 0.35 : 0.18))
                .allowsHitTesting(false)
        }
        .help(title)
        .accessibilityLabel(title)
    }
}

struct RevealButton: View {
    let revealed: Bool
    let action: () -> Void

    var body: some View {
        ClipActionButton(symbol: revealed ? "eye.slash" : "eye",
                         title: revealed ? "Hide item" : "Reveal item", action: action)
    }
}

/// The provider owns authorization and decoding. Never keep a previous revision's image on screen.
struct ClipThumbnail: View {
    let row: HistoryRow
    let height: CGFloat
    let provider: (@MainActor (HistoryRow) async -> NSImage?)?
    var showFallbackIcon = true
    var strip = false
    @State private var image: NSImage?

    var body: some View {
        Group {
            if row.primaryType == .music && showFallbackIcon {
                // Audio without embedded artwork must still be legible in both appearances.
                ClipCategoryChip(type: .music, size: min(height, strip ? 42 : 28))
            } else if let image {
                GeometryReader { proxy in
                    Image(nsImage: image).resizable()
                        .aspectRatio(contentMode: row.primaryType == .file ? .fit : .fill)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .background(Color.secondary.opacity(0.09))
                        .clipped()
                        .overlay {
                            if row.primaryType == .video {
                                Image(systemName: "play.fill")
                                    .font(.system(size: strip ? 10 : 7, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(strip ? 7 : 4)
                                    .background(.black.opacity(0.55), in: Circle())
                            }
                        }
                        .overlay(alignment: .bottomLeading) {
                            if strip && row.primaryType == .file {
                                Text("PDF").font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white).padding(3)
                                    .background(.red, in: RoundedRectangle(cornerRadius: 3))
                                    .padding(3)
                            }
                        }
                }
            } else if showFallbackIcon {
                ClipCategoryChip(type: row.primaryType, size: min(height, 26))
            } else {
                Text(row.referenceName ?? row.fileName ?? CaptureAnimationCategoryList.settingsLabel(for: row.primaryType))
                    .font(.caption).lineLimit(1)
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .accessibilityHidden(true)
        .task(id: row.revision) {
            image = nil
            guard row.primaryType != .music else { return }
            let result = await provider?(row)
            guard !Task.isCancelled else { return }
            image = result
        }
        .onDisappear { image = nil }
    }
}

struct ClipCaption: View {
    let row: HistoryRow
    let masked: Bool
    let revealedText: String?
    let fragments: MaskFragments?
    var needle = ""
    var fontSize: CGFloat = 12
    var lines = 2

    var body: some View {
        Group {
            if !masked && !row.isProtected && row.requiresRecopy {
                Text("Copy the original again")
            } else if !masked && !row.isProtected, let name = row.referenceName {
                Text(highlightedPreview(name, needle: needle))
            } else if row.originalUnavailable, let label = row.proxyLabel(masked: masked) {
                Text("Original \(label.lowercased())")
            } else {
                caption
            }
        }
        .font(.system(size: fontSize))
        .lineLimit(lines)
        .truncationMode(.tail)
    }

    @ViewBuilder private var caption: some View {
        switch maskedDisplay(for: row, isMasked: masked, revealedText: revealedText, fragments: fragments) {
        case .masked(let spec):
            MaskedBlocks(count: spec.bulletCount, head: spec.head, tail: spec.tail, fontSize: fontSize, lineLimit: lines)
        case .text(let preview):
            if !row.isProtected && (row.isProxy || [.file, .video, .music].contains(row.primaryType)) {
                Text(row.fileName ?? CaptureAnimationCategoryList.settingsLabel(for: row.primaryType))
            } else if !row.isProtected && (row.primaryType == .code || row.primaryType == .data) {
                Text(PreviewText.styled(preview, syntax: PreviewText.language(preview), search: needle))
                    .font(.system(size: fontSize, design: .monospaced))
            } else {
                Text(highlightedPreview(preview, needle: needle))
            }
        case .image: Text(imageDisplayName(for: row))
        case .unreadable: Text("Can't read this item").foregroundStyle(.secondary)
        }
    }
}
#endif
