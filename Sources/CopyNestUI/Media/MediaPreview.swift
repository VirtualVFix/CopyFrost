// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import AVFoundation
import CopyNestCore
import SwiftUI

@MainActor
final class MediaPreviewModel: ObservableObject {
    @Published private(set) var preview: PreparedMedia?
    @Published private(set) var error: MediaPreviewError?
    @Published private(set) var player: AVPlayer?
    @Published private(set) var playing = false
    @Published private(set) var position = 0.0
    @Published private(set) var page = 1
    @Published private(set) var pageImage: CGImage?
    private var generation = UUID()
    private var pageTask: Task<Void, Never>?
    #if DEBUG
    var playbackCounter: DebugPlaybackCounter?
    #endif

    func load(_ media: HistoryMedia, type: PrimaryType) async {
        reset()
        let current = generation
        do {
            let result = try await MediaPreviewSupport.prepare(media, type: type, pixels: MediaPreviewSupport.maxDimension)
            guard !Task.isCancelled, generation == current else { result.close(); return }
            preview = result
            while generation == current {
                try await Task.sleep(for: .milliseconds(350))
                guard generation == current else { return }
                if result.source.reference != nil { try await Self.check(result.source) }
                guard generation == current, !Task.isCancelled else { break }
                if let player {
                    guard player.currentItem?.status != .failed else { throw MediaPreviewError.unavailable }
                    let seconds = player.currentTime().seconds
                    if seconds.isFinite { position = max(0, seconds) }
                    playing = player.timeControlStatus != .paused
                }
            }
            if generation == current { reset() }
        } catch {
            guard generation == current else { return }
            reset()
            if !Task.isCancelled { self.error = error as? MediaPreviewError ?? .unavailable }
        }
    }

    private nonisolated static func check(_ source: MediaSource) async throws {
        try source.verify()
    }

    func reset() {
        generation = UUID()
        pageTask?.cancel()
        pageTask = nil
        #if DEBUG
        playbackCounter?.cancel()
        #endif
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        preview?.close()
        preview = nil
        error = nil
        playing = false
        position = 0
        page = 1
        pageImage = nil
    }

    func togglePlayback() {
        guard let preview, let reader = preview.asset else { return }
        if playing {
            #if DEBUG
            playbackCounter?.cancel()
            #endif
            player?.pause()
            playing = false
            return
        }
        do {
            try reader.permitPlayback()
            if player == nil {
                let item = AVPlayerItem(asset: reader.asset)
                item.preferredForwardBufferDuration = 2
                let newPlayer = AVPlayer(playerItem: item)
                newPlayer.allowsExternalPlayback = false
                player = newPlayer
            }
            if let duration = preview.metadata.duration, position >= duration - 0.05 { seek(0) }
            #if DEBUG
            playbackCounter?.begin(.shared, player: player)
            #endif
            player?.play()
            playing = true
        } catch {
            reset()
            self.error = .unavailable
        }
    }

    func seek(_ value: Double) {
        guard value.isFinite, let duration = preview?.metadata.duration, let player else { return }
        position = min(max(0, value), duration)
        player.seek(to: CMTime(seconds: position, preferredTimescale: 600))
    }

    func showPage(_ index: Int) {
        guard let preview, let count = preview.metadata.pageCount, (1...count).contains(index) else { return }
        let current = generation
        pageTask?.cancel()
        pageTask = Task { [weak self] in
            do {
                let thumbnail = try await MediaPreviewSupport.page(preview.source, index: index)
                guard !Task.isCancelled, let self, generation == current else { return }
                pageImage = thumbnail.image
                page = index
            } catch {
                guard !Task.isCancelled, let self, generation == current else { return }
                reset()
                self.error = .unavailable
            }
        }
    }
}

@MainActor
public struct MediaPreview: View {
    private let media: HistoryMedia
    private let type: PrimaryType
    @StateObject private var model = MediaPreviewModel()
    @State private var raw = false
    @State private var info = false
    @State private var zoomStep = 0
    private var inWorkspace = false
    #if DEBUG
    private var playbackCounter: DebugPlaybackCounter?
    #endif

    public init(media: HistoryMedia, type: PrimaryType) {
        self.media = media
        self.type = type
    }

    public init(media: HistoryMedia, row: HistoryRow) {
        self.init(media: media, type: row.primaryType)
        inWorkspace = true
        #if DEBUG
        if case .proxy = media { return }
        guard DebugUsage.shared.collecting else { return }
        playbackCounter = DebugPlaybackCounter(row: row, usage: .shared)
        #endif
    }

    public var body: some View {
        Group {
            if let preview = model.preview {
                VStack(alignment: .leading, spacing: 8) {
                    if !inWorkspace, let name = preview.metadata.fileName {
                        Text(verbatim: name).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                    }
                    content(preview)
                    if let pages = preview.metadata.pageCount { pagination(pages) }
                    if let duration = preview.metadata.duration { playback(duration) }
                    if inWorkspace {
                        Text(verbatim: preview.metadata.summary)
                            .font(.system(size: 11)).lineLimit(2).foregroundStyle(.secondary)
                            .accessibilityIdentifier("preview.media.summary")
                    } else {
                        DisclosureGroup("Info", isExpanded: $info) {
                            Text(verbatim: preview.metadata.details)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .foregroundStyle(.secondary)
                        }
                        .font(.caption)
                    }
                }
            } else if let error = model.error {
                Text(error == .tooLarge ? "Too large to preview" : "Preview unavailable")
                    .foregroundStyle(.secondary)
            } else {
                ProgressView().controlSize(.small).accessibilityLabel("Loading preview")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            #if DEBUG
            model.playbackCounter = playbackCounter
            #endif
            await model.load(media, type: type)
        }
        .onDisappear { model.reset() }
    }

    @ViewBuilder private func content(_ preview: PreparedMedia) -> some View {
        if let text = preview.text {
            if preview.markdown {
                Picker("Markdown", selection: $raw) {
                    Text("Raw").tag(true)
                    Text("Preview").tag(false)
                }
                .labelsHidden().pickerStyle(.segmented)
            }
            ScrollView {
                if preview.markdown && !raw {
                    MediaMarkdown(text: text)
                } else {
                    Text(verbatim: text)
                        .font(.system(.body, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .textSelection(.disabled)
            if preview.truncated {
                Text("Showing the first 65,536 characters").font(.caption).foregroundStyle(.secondary)
            }
        } else if type == .video, let player = model.player {
            MediaVideoSurface(player: player).frame(minHeight: 80)
        } else if let image = model.pageImage ?? preview.image {
            if preview.metadata.pageCount != nil {
                pdfPage(image)
            } else {
                Image(decorative: image, scale: 1)
                    .resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("Media preview")
            }
        } else {
            ClipCategoryChip(type: type, size: type == .music ? 88 : 54)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func pdfPage(_ image: CGImage) -> some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / CGFloat(image.width),
                            geometry.size.height / CGFloat(image.height)) * (1 + CGFloat(zoomStep) / 2)
            ScrollView([.horizontal, .vertical]) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .frame(width: max(1, CGFloat(image.width) * scale), height: max(1, CGFloat(image.height) * scale))
                    .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
                    .accessibilityLabel("PDF page")
            }
            .id(model.page)
        }
        .padding(9)
        .background(.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.secondary.opacity(0.15)).allowsHitTesting(false) }
    }

    private func pagination(_ pages: Int) -> some View {
        HStack(spacing: 5) {
            Button { model.showPage(model.page - 1) } label: { Image(systemName: "chevron.left") }
                .disabled(model.page <= 1).accessibilityLabel("Previous page")
            Text("\(model.page) of \(pages)").monospacedDigit()
                .accessibilityIdentifier("preview.pdf.position")
            Button { model.showPage(model.page + 1) } label: { Image(systemName: "chevron.right") }
                .disabled(model.page >= pages).accessibilityLabel("Next page")
            Spacer(minLength: 0)
            Button { zoomStep = max(0, zoomStep - 1) } label: { Image(systemName: "minus") }
                .disabled(zoomStep == 0).accessibilityLabel("Zoom out")
            Button { zoomStep = 0 } label: { Image(systemName: "viewfinder") }
                .disabled(zoomStep == 0).accessibilityLabel("Fit page")
                .accessibilityValue("\(100 + zoomStep * 50)%")
            Button { zoomStep = min(6, zoomStep + 1) } label: { Image(systemName: "plus") }
                .disabled(zoomStep == 6).accessibilityLabel("Zoom in")
        }
        .controlSize(.small)
        .font(.caption).frame(maxWidth: .infinity)
    }

    private func playback(_ duration: Double) -> some View {
        HStack(spacing: 8) {
            Button(action: model.togglePlayback) {
                Image(systemName: model.playing ? "pause.fill" : "play.fill")
            }
            .accessibilityLabel(model.playing ? "Pause" : "Play")
            Slider(value: Binding(get: { min(model.position, duration) }, set: { model.seek($0) }), in: 0...duration)
                .disabled(model.player == nil).accessibilityLabel("Playback position")
            Text(verbatim: "\(Self.clock(model.position)) / \(Self.clock(duration))")
                .monospacedDigit().font(.caption)
        }
    }

    private static func clock(_ seconds: Double) -> String {
        let whole = Int(max(0, min(seconds, 7 * 86400)))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }
}

private struct MediaVideoSurface: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        (view.layer as? AVPlayerLayer)?.player = player
    }

    static func dismantleNSView(_ view: NSView, coordinator: ()) {
        (view.layer as? AVPlayerLayer)?.player = nil
    }
}

private struct MediaMarkdown: View {
    let text: String

    // Only local text styling. Links, media, embedded tags and code remain inert.
    var body: some View {
        let lines = text.components(separatedBy: "\n")
        LazyVStack(alignment: .leading, spacing: 4) {
            ForEach(lines.indices, id: \.self) { index in
                let line = lines[index]
                if line.hasPrefix("# ") {
                    Text(verbatim: String(line.dropFirst(2))).font(.title2.bold())
                } else if line.hasPrefix("## ") {
                    Text(verbatim: String(line.dropFirst(3))).font(.headline)
                } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                    Text(verbatim: "• " + String(line.dropFirst(2)))
                } else {
                    Text(verbatim: line.isEmpty ? " " : line)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension MediaMetadata {
    var summary: String {
        var parts = [format, ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)]
        if let width, let height { parts.append("\(width) × \(height) px") }
        if let pageCount { parts.append(pageCount == 1 ? "1 page" : "\(pageCount) pages") }
        if let frameRate { parts.append(String(format: "%.2f FPS", frameRate)) }
        if let sampleRate { parts.append(String(format: "%.0f Hz", sampleRate)) }
        return parts.joined(separator: " · ")
    }

    var details: String {
        var lines = [format, ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)]
        if let width, let height { lines.append("\(width) × \(height) px") }
        if let dpiX, let dpiY { lines.append(String(format: "%.0f × %.0f DPI", dpiX, dpiY)) }
        if let colorSpace { lines.append(colorSpace) }
        if let hasAlpha { lines.append(hasAlpha ? "Alpha channel" : "Opaque") }
        if let frames, frames > 1 { lines.append("\(frames) frames") }
        if let pageCount { lines.append(pageCount == 1 ? "1 page" : "\(pageCount) pages") }
        if let duration { lines.append(String(format: "%.1f s", duration)) }
        if let frameRate { lines.append(String(format: "%.2f FPS", frameRate)) }
        if let videoCodec { lines.append(videoCodec) }
        if let audioCodec { lines.append(audioCodec) }
        if let sampleRate { lines.append(String(format: "%.0f Hz", sampleRate)) }
        if let channels { lines.append(channels == 1 ? "Mono" : channels == 2 ? "Stereo" : "\(channels) channels") }
        if hasAudio == false { lines.append("No audio") }
        return lines.joined(separator: " · ")
    }
}
