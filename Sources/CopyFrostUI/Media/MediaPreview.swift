// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import AVFoundation
import CopyFrostCore
import SwiftUI

@MainActor
final class MediaPreviewModel: ObservableObject {
    @Published private(set) var preview: PreparedMedia?
    @Published private(set) var error: MediaPreviewError?
    @Published private(set) var player: AVPlayer?
    @Published private(set) var playing = false
    @Published private(set) var muted = false
    @Published private(set) var position = 0.0
    private var scrubbing = false
    /// Where a seek is going. The player reports the old time until it gets there.
    private var target: Double?
    @Published private(set) var page = 1
    @Published private(set) var pageImage: CGImage?
    private(set) var posterTask: Task<Void, Never>?
    private var generation = UUID()
    private var pageTask: Task<Void, Never>?
    #if DEBUG && COPYFROST_TELEMETRY
    var playbackCounter: DebugPlaybackCounter?
    #endif

    func load(
        _ media: HistoryMedia, type: PrimaryType,
        prepare: @Sendable (HistoryMedia, PrimaryType, Int?) async throws -> PreparedMedia = MediaPreviewSupport.prepare,
        videoPoster: @escaping @MainActor (MediaAsset, Int) async throws -> CGImage = {
            try await $0.videoPoster(maxPixelSize: $1)
        }
    ) async {
        guard !Task.isCancelled else { return }
        reset()
        let current = generation
        do {
            let result = try await prepare(media, type, type == .video ? nil : MediaPreviewSupport.maxDimension)
            guard !Task.isCancelled, generation == current else { result.close(); return }
            // The original can change between preparation and publication on the main actor.
            if result.source.reference != nil {
                do { try await Self.check(result.source) }
                catch { result.close(); throw error }
                guard !Task.isCancelled, generation == current else { result.close(); return }
            }
            preview = result
            if type == .video, let reader = result.asset {
                loadPoster(reader, source: result.source, decode: videoPoster)
            }
            try await withTaskCancellationHandler {
                while generation == current {
                    try await Task.sleep(for: .milliseconds(350))
                    guard generation == current else { return }
                    if type == .video || result.source.reference != nil { try await Self.check(result.source) }
                    guard generation == current, !Task.isCancelled else { break }
                    if let player {
                        guard player.currentItem?.status != .failed else { throw MediaPreviewError.unavailable }
                        let seconds = player.currentTime().seconds
                        if let target, !scrubbing, abs(seconds - target) < (playing ? 1 : 0.1) { self.target = nil }
                        if seconds.isFinite, target == nil { position = max(0, seconds) }
                        playing = player.timeControlStatus != .paused
                    }
                }
            } onCancel: { [posterTask] in
                posterTask?.cancel()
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

    func verifyForTransform() -> Bool {
        guard let source = preview?.source, !Task.isCancelled else { return false }
        do {
            try source.verify()
            return true
        } catch {
            reset()
            self.error = .unavailable
            return false
        }
    }

    private func loadPoster(
        _ reader: MediaAsset, source: MediaSource,
        decode: @escaping @MainActor (MediaAsset, Int) async throws -> CGImage
    ) {
        let current = generation
        posterTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let image = try? await decode(reader, MediaPreviewSupport.maxDimension)
            guard !Task.isCancelled else { return }
            // A missing frame is optional. Losing access to the source revokes the whole preview.
            let valid = (try? await Self.check(source)) != nil
            guard !Task.isCancelled, let self, generation == current,
                  preview?.source === source, player == nil else { return }
            posterTask = nil
            guard valid else {
                reset()
                error = .unavailable
                return
            }
            preview?.image = image
        }
    }

    private func cancelPoster() {
        posterTask?.cancel()
        posterTask = nil
    }

    func reset() {
        generation = UUID()
        cancelPoster()
        pageTask?.cancel()
        pageTask = nil
        #if DEBUG && COPYFROST_TELEMETRY
        playbackCounter?.cancel()
        #endif
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        preview?.close()
        preview = nil
        error = nil
        playing = false
        muted = false
        scrubbing = false
        target = nil
        position = 0
        page = 1
        pageImage = nil
    }

    func togglePlayback() {
        guard let preview, preview.asset != nil else { return }
        if playing {
            #if DEBUG && COPYFROST_TELEMETRY
            playbackCounter?.cancel()
            #endif
            player?.pause()
            playing = false
            return
        }
        guard let player = openPlayer() else { return }
        if let duration = preview.metadata.duration, position >= duration - 0.05 { seek(0) }
        #if DEBUG && COPYFROST_TELEMETRY
        playbackCounter?.begin(.shared, player: player)
        #endif
        player.play()
        playing = true
    }

    private func openPlayer() -> AVPlayer? {
        guard let reader = preview?.asset else { return nil }
        cancelPoster()
        do {
            try reader.permitPlayback()
        } catch {
            reset()
            self.error = .unavailable
            return nil
        }
        if preview?.image != nil { preview?.image = nil }
        if let player { return player }
        let item = AVPlayerItem(asset: reader.asset)
        item.preferredForwardBufferDuration = 2
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.allowsExternalPlayback = false
        newPlayer.isMuted = muted
        player = newPlayer
        return newPlayer
    }

    func toggleMute() {
        muted.toggle()
        player?.isMuted = muted
    }

    func seek(_ value: Double) {
        // The slider works before the first Play. It opens the file and stays paused.
        guard value.isFinite, let duration = preview?.metadata.duration,
              let player = player ?? openPlayer() else { return }
        position = min(max(0, value), duration)
        target = position
        // A loose seek is quick but lands on the nearest full frame, and a short video may have only the first.
        let tolerance: CMTime = scrubbing ? .positiveInfinity : .zero
        player.seek(to: CMTime(seconds: position, preferredTimescale: 600),
                    toleranceBefore: tolerance, toleranceAfter: tolerance)
    }

    /// The picture follows a held slider loosely and lands on the exact time when it's let go.
    func scrub(_ held: Bool) {
        guard scrubbing != held else { return }
        scrubbing = held
        if !held, target != nil { seek(position) }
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
    @State private var renderMarkdown = true
    @State private var info = false
    @State private var zoomStep = 0
    private var inWorkspace = false
    /// The Quick strip Peek makes room for the whole audio player before it scrolls.
    private var growing = false
    private var peek = false
    private var displayName: String?
    private var metadataLine: ((MediaMetadata?) -> PreviewMetadata)?
    private var caption: PictureCaption?
    #if DEBUG && COPYFROST_TELEMETRY
    private var playbackCounter: DebugPlaybackCounter?
    #endif
    @Environment(\.paperNestPalette) private var palette

    public init(media: HistoryMedia, type: PrimaryType) {
        self.media = media
        self.type = type
    }

    public init(media: HistoryMedia, row: HistoryRow) {
        self.init(media: media, type: row.primaryType)
        inWorkspace = true
        if !row.isProtected && row.isAvailable { displayName = row.referenceName ?? row.fileName }
        #if DEBUG && COPYFROST_TELEMETRY
        if case .proxy = media { return }
        guard DebugUsage.shared.collecting else { return }
        playbackCounter = DebugPlaybackCounter(row: row, usage: .shared)
        #endif
    }

    init(media: HistoryMedia, row: HistoryRow, model: MediaPreviewModel, growing: Bool = false,
         peek: Bool = false, caption: PictureCaption? = nil,
         metadataLine: @escaping (MediaMetadata?) -> PreviewMetadata) {
        self.init(media: media, row: row)
        _model = StateObject(wrappedValue: model)
        self.growing = growing
        self.peek = peek
        self.caption = caption
        self.metadataLine = metadataLine
    }

    public var body: some View {
        Group {
            if let preview = model.preview {
                VStack(alignment: .leading, spacing: preview.metadata.pageCount == nil ? 12 : 15) {
                    if !inWorkspace, let name = preview.metadata.fileName {
                        Text(verbatim: name).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                    }
                    // A picture starts under the header, and its format line stays at the bottom as for text.
                    content(preview).frame(maxHeight: showsPicture ? .infinity : nil, alignment: .top)
                    if !showsPicture { caption }
                    if let metadataLine {
                        metadataLine(preview.metadata)
                    } else if inWorkspace {
                        Text(verbatim: preview.metadata.summary)
                            .font(.system(size: 11)).lineLimit(2).foregroundStyle(.secondary)
                            .accessibilityIdentifier("preview.media.summary")
                    } else {
                        DisclosureGroup("Info", isExpanded: $info) {
                            Text(verbatim: preview.metadata.details)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .foregroundStyle(.secondary)
                        }
                        .modifier(PreviewControlFocus(activate: { info.toggle() }, usesNativeFocus: true))
                        .font(.caption)
                    }
                }
            } else if let error = model.error {
                VStack {
                    Text(error == .tooLarge ? String(localized: "Too large to preview")
                         : String(localized: "Preview unavailable"))
                        .foregroundStyle(DimInk()).frame(maxWidth: .infinity, maxHeight: .infinity)
                    caption
                    if let metadataLine { metadataLine(nil) }
                }
            } else {
                VStack {
                    ProgressView().controlSize(.small).accessibilityLabel("Loading preview")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    caption
                    if let metadataLine { metadataLine(nil) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: showsPicture ? .top : .center)
        .task {
            #if DEBUG && COPYFROST_TELEMETRY
            model.playbackCounter = playbackCounter
            #endif
            await model.load(media, type: type)
        }
        .onDisappear { model.reset() }
    }

    /// The History preview lays a picture out from the top, at the width of the pane.
    private var showsPicture: Bool {
        type == .image && metadataLine != nil && model.preview?.image != nil && model.preview?.metadata.pageCount == nil
    }

    @ViewBuilder private func content(_ preview: PreparedMedia) -> some View {
        if let text = preview.text {
            if preview.markdown {
                MarkdownModeBar(preview: $renderMarkdown)
            }
            PreviewTextView(source: text, syntax: nil, markdown: preview.markdown && renderMarkdown,
                            block: true, selectable: false)
            if preview.truncated {
                Text("Showing the first 65,536 characters").font(.caption).foregroundStyle(DimInk())
            }
        } else if type == .video, let duration = preview.metadata.duration {
            video(preview, duration: duration)
        } else if type == .music, let duration = preview.metadata.duration {
            audio(preview.metadata, duration: duration, peaks: preview.audioPeaks)
        } else if showsPicture, let image = preview.image {
            VStack(alignment: .leading, spacing: 12) {
                Image(decorative: image, scale: 1)
                    .resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Media preview")
                caption
                if let width = preview.metadata.width, let height = preview.metadata.height {
                    Text(verbatim: "\(width) × \(height) px")
                        .font(.system(size: 11.5)).foregroundStyle(palette.dim)
                        .accessibilityIdentifier("preview.media.dimensions")
                }
            }
        } else if let image = model.pageImage ?? preview.image {
            if let pages = preview.metadata.pageCount {
                VStack(spacing: 0) {
                    pdfPage(image)
                    HistoryRule()
                    pagination(pages)
                }
                .background(palette.subtle)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(palette.edge).allowsHitTesting(false) }
            } else {
                Image(decorative: image, scale: 1)
                    .resizable().scaledToFit()
                    .frame(maxHeight: 188)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("Media preview")
            }
        } else {
            VStack(spacing: 10) {
                ClipCategoryChip(type: type, size: 54)
                if let name = preview.metadata.fileName {
                    Text(verbatim: name).font(.headline).lineLimit(2).truncationMode(.middle)
                    Text("File reference").foregroundStyle(DimInk())
                }
            }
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
                    .shadow(color: .black.opacity(0.18), radius: 3, y: 2)
                    .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
                    .accessibilityLabel("PDF page")
            }
            .id(model.page)
        }
        .padding(12)
    }

    private func pagination(_ pages: Int) -> some View {
        HStack(spacing: 4) {
            previewButton { model.showPage(model.page - 1) } label: { Image(systemName: "chevron.left") }
                .disabled(model.page <= 1).accessibilityLabel("Previous page")
                .help("Previous page").accessibilityIdentifier("preview.pdf.previous")
            Text("\(model.page) of \(pages)").monospacedDigit()
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(DimInk())
                .lineLimit(1).fixedSize()
                .accessibilityIdentifier("preview.pdf.position")
            previewButton { model.showPage(model.page + 1) } label: { Image(systemName: "chevron.right") }
                .disabled(model.page >= pages).accessibilityLabel("Next page")
                .help("Next page").accessibilityIdentifier("preview.pdf.next")
            Spacer(minLength: 0)
            previewButton { zoomStep = max(0, zoomStep - 1) } label: { Image(systemName: "minus") }
                .disabled(zoomStep == 0).accessibilityLabel("Zoom out")
                .help("Zoom out").accessibilityIdentifier("preview.pdf.zoomOut")
            previewButton { zoomStep = 0 } label: { Image(systemName: "viewfinder") }
                .disabled(zoomStep == 0).accessibilityLabel("Fit page")
                .accessibilityValue((1 + Double(zoomStep) / 2).formatted(.percent))
                .help("Fit page").accessibilityIdentifier("preview.pdf.fit")
            previewButton { zoomStep = min(6, zoomStep + 1) } label: { Image(systemName: "plus") }
                .disabled(zoomStep == 6).accessibilityLabel("Zoom in")
                .help("Zoom in").accessibilityIdentifier("preview.pdf.zoomIn")
        }
        .buttonStyle(ReviewIconStyle(size: 23, height: 22))
        .padding(.horizontal, 6).padding(.vertical, 4)
        .background(.secondary.opacity(0.1))
    }

    private func video(_ preview: PreparedMedia, duration: Double) -> some View {
        let aspect = CGFloat(preview.metadata.width ?? 16) / CGFloat(max(1, preview.metadata.height ?? 9))
        return VStack(spacing: 0) {
            Color.black.aspectRatio(aspect, contentMode: .fit)
                .overlay {
                    if let player = model.player {
                        MediaVideoSurface(player: player)
                    } else if let poster = preview.image {
                        Image(decorative: poster, scale: 1).resizable().scaledToFit()
                    }
                }
                .overlay {
                    if !model.playing {
                        previewButton(action: model.togglePlayback) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 16)).foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(.black.opacity(0.6), in: Circle())
                                .overlay(Circle().strokeBorder(.white.opacity(0.6)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Play video").accessibilityIdentifier("preview.video.poster")
                    }
                }
            HStack(spacing: 8) {
                playButton
                    .buttonStyle(ReviewIconStyle(size: 22))
                scrubber(duration)
                Text(verbatim: "\(mediaClock(model.position)) / \(mediaClock(duration))")
                    .monospacedDigit().font(.system(size: 11)).fixedSize()
            }
            .foregroundStyle(.white).environment(\.colorScheme, .dark)
            .padding(.horizontal, 10).padding(.vertical, 6)
        }
        .background(Color(red: 0.1, green: 0.1, blue: 0.13))
        .clipShape(RoundedRectangle(cornerRadius: 9))
        // The History preview starts it under the header. A Peek keeps it at the foot.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: metadataLine != nil && !peek ? .top : .bottom)
    }

    private func audio(_ metadata: MediaMetadata, duration: Double, peaks: [Float]?) -> some View {
        Group {
            if growing {
                PeekReading { audioPlayer(metadata, duration: duration, peaks: peaks) }
            } else {
                ScrollView { audioPlayer(metadata, duration: duration, peaks: peaks) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func audioPlayer(_ metadata: MediaMetadata, duration: Double, peaks: [Float]?) -> some View {
        let title = metadata.fileName ?? displayName ?? metadata.format
        return VStack(spacing: 0) {
            HStack(spacing: 15) {
                ClipCategoryChip(type: .music, size: growing || peek ? 88 : 105)
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: title).font(.system(size: 17, weight: .semibold))
                        .lineLimit(2).truncationMode(.middle)
                    Text(verbatim: metadata.audioSummary)
                        .font(.system(size: 11.5)).foregroundStyle(DimInk())
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 12)
            VStack(spacing: 2) {
                if let peaks, !peaks.isEmpty {
                    let progress = model.position / duration
                    Canvas { context, size in
                        let width = size.width / CGFloat(peaks.count)
                        for (i, peak) in peaks.enumerated() {
                            let height = max(2, CGFloat(peak) * size.height)
                            let rect = CGRect(x: CGFloat(i) * width, y: (size.height - height) / 2,
                                              width: max(1, width * 0.63), height: height)
                            let played = Double(i) / Double(peaks.count) < progress
                            let tint = played ? Color.accentColor : Color.secondary.opacity(0.65)
                            context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(tint))
                        }
                    }
                    .frame(height: 32)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Audio waveform")
                    .accessibilityIdentifier("preview.audio.waveform")
                }
                scrubber(duration)
                HStack {
                    Text(verbatim: mediaClock(model.position))
                    Spacer()
                    Text(verbatim: mediaClock(duration))
                }
                .font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
            }
            HStack(spacing: 19) {
                previewButton { model.seek(0) } label: { Image(systemName: "backward.end.fill") }
                    .buttonStyle(ReviewIconStyle())
                    .disabled(model.player == nil || model.position <= 0)
                    .accessibilityLabel("Restart track").accessibilityIdentifier("preview.audio.restart")
                previewButton(action: model.togglePlayback) {
                    Image(systemName: model.playing ? "pause.fill" : "play.fill")
                        .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                        .frame(width: 35, height: 35).background(Color.primary, in: Circle())
                }
                .buttonStyle(.plain).accessibilityLabel(playbackLabel)
                .accessibilityIdentifier("preview.playback")
                previewButton(action: model.toggleMute) {
                    Image(systemName: model.muted ? "speaker.slash" : "speaker.wave.2")
                }
                .buttonStyle(ReviewIconStyle())
                .accessibilityLabel(model.muted ? String(localized: "Unmute track") : String(localized: "Mute track"))
                .accessibilityIdentifier("preview.audio.mute")
            }
        }
        .padding(.horizontal, 15).padding(.vertical, 14)
        .background(LinearGradient(colors: [.teal.opacity(0.15), .clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .previewField(radius: 10)
    }

    private var playButton: some View {
        previewButton(action: model.togglePlayback) {
            // White on the player's own dark bar in both themes. The style's gray is made for the panel.
            Image(systemName: model.playing ? "pause.fill" : "play.fill").foregroundStyle(.white)
        }
        .accessibilityLabel(playbackLabel)
        .accessibilityIdentifier("preview.playback")
    }

    private var playbackLabel: String {
        model.playing
            ? String(localized: "media.pause", defaultValue: "Pause", comment: "Button that pauses a video or audio")
            : String(localized: "media.play", defaultValue: "Play", comment: "Button that plays a video or audio")
    }

    private func scrubber(_ duration: Double) -> some View {
        Slider(value: Binding(get: { min(model.position, duration) }, set: { if $0 != model.position { model.seek($0) } }),
               in: 0...duration, onEditingChanged: model.scrub)
            // A slider has no press action. Reserve activation without seeking or starting playback.
            .modifier(PreviewControlFocus(activate: {}, usesNativeFocus: true))
            .controlSize(.small)
            .accessibilityLabel("Playback position")
            .accessibilityIdentifier("preview.scrubber")
    }
}

private func mediaClock(_ seconds: Double) -> String {
    let whole = Int(max(0, min(seconds, 7 * 86400)))
    return String(format: "%d:%02d", whole / 60, whole % 60)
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

extension MediaMetadata {
    var audioSummary: String {
        var parts = [format]
        if let channels { parts.append(Self.channelLayout(channels)) }
        if let sampleRate { parts.append(String(format: "%.0f Hz", sampleRate)) }
        return parts.joined(separator: " · ")
    }

    var summary: String { line(dimensions: true) }

    /// The preview's bottom line. A picture already shows its pixel size above it.
    /// Item details lists a recording's pixel size and rates.
    func line(dimensions: Bool, also formats: [String] = []) -> String {
        var parts = [([format] + formats).asList, PreviewMetadata.size(byteCount)]
        if let duration, duration.isFinite, duration > 0 { parts.append(mediaClock(duration)) }
        if dimensions, duration == nil, let width, let height { parts.append("\(width) × \(height) px") }
        if let pageCount { parts.append(Self.pages(pageCount)) }
        return parts.joined(separator: " · ")
    }

    var details: String { detailFields.map { $0.value }.joined(separator: " · ") }

    private static func pages(_ count: Int) -> String {
        count == 1 ? String(localized: "1 page") : String(localized: "\(count) pages")
    }

    private static func channelLayout(_ count: Int) -> String {
        switch count {
        case 1: String(localized: "Mono")
        case 2: String(localized: "Stereo")
        default: String(localized: "\(count) channels")
        }
    }

    var detailFields: [(label: String, value: String)] {
        let sizeLabel = fileName == nil ? String(localized: "Size") : String(localized: "Original size")
        let size = PreviewMetadata.size(byteCount)
        let exactSize = byteCount < 1000 ? size : "\(size) (\(ByteSizeFormat.bytes(byteCount)))"
        var fields = [(String(localized: "Format"), format), (sizeLabel, exactSize)]
        if let width, let height, width > 0, height > 0 {
            fields.append((duration == nil ? String(localized: "Dimensions") : String(localized: "Resolution"),
                           "\(width) × \(height) px"))
        }
        if let dpiX, let dpiY, dpiX.isFinite, dpiY.isFinite, dpiX > 0, dpiY > 0 {
            fields.append((String(localized: "Print resolution"), String(format: "%.0f × %.0f dpi", dpiX, dpiY)))
        }
        if let colorSpace { fields.append((String(localized: "Color space"), colorSpace)) }
        if let hasAlpha {
            fields.append((String(localized: "Alpha"),
                           hasAlpha ? String(localized: "Alpha channel") : String(localized: "Opaque")))
        }
        if let frames, frames > 1 {
            fields.append((String(localized: "Frames"), String(localized: "\(frames) frames")))
        }
        if let pageCount { fields.append((String(localized: "Pages"), Self.pages(pageCount))) }
        if let duration { fields.append((String(localized: "Duration"), String(format: "%.1f s", duration))) }
        if let frameRate { fields.append((String(localized: "Frame rate"), String(format: "%.2f FPS", frameRate))) }
        if let videoCodec { fields.append((String(localized: "Video"), videoCodec)) }
        if let audioCodec { fields.append((String(localized: "Audio"), audioCodec)) }
        if let sampleRate { fields.append((String(localized: "Sample rate"), String(format: "%.0f Hz", sampleRate))) }
        if let channels { fields.append((String(localized: "Channels"), Self.channelLayout(channels))) }
        if hasAudio == false { fields.append((String(localized: "Audio"), String(localized: "No audio"))) }
        return fields
    }
}
