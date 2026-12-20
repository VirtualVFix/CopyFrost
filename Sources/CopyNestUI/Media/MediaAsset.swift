// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

@preconcurrency import AVFoundation
import CopyNestCore
import Foundation
import os

/// AVFoundation gets a private range reader, never a provider URL or a temporary movie.
final class MediaAsset: NSObject, AVAssetResourceLoaderDelegate, @unchecked Sendable {
    private struct Access {
        var remaining = 16 * 1024 * 1024
        var playback = false
        var cancelled = false
    }

    private let access = OSAllocatedUnfairLock(initialState: Access())
    private let source: MediaSource
    private let queue = DispatchQueue(label: "ai.copynest.media.reader", qos: .userInitiated)
    let asset: AVURLAsset

    init(source: MediaSource) throws {
        let header = try source.read(offset: 0, count: min(source.metadata.byteCount, 16))
        guard Self.recognizes(header), var url = URL(string: "copynest-media://local/asset")
        else { throw MediaPreviewError.unsupported }
        if ["mp4", "mov", "m4v", "mp3", "m4a", "aac", "wav", "aiff", "flac"].contains(source.ext) {
            url.appendPathExtension(source.ext)
        }
        self.source = source
        asset = AVURLAsset(url: url, options: [
            AVURLAssetReferenceRestrictionsKey: NSNumber(value: AVAssetReferenceRestrictions.forbidAll.rawValue)
        ])
        super.init()
        asset.resourceLoader.setDelegate(self, queue: queue)
    }

    // Reject playlist, reference text and arbitrary URLs even under a convincing extension.
    static func recognizes(_ data: Data) -> Bool {
        guard data.count >= 4 else { return false }
        let atom = data.dropFirst(4).prefix(4)
        if ["ftyp", "moov", "mdat", "wide", "free"].contains(where: { atom.elementsEqual($0.utf8) }) { return true }
        if data.starts(with: "RIFF".utf8) { return data.dropFirst(8).starts(with: "WAVE".utf8) }
        if data.starts(with: "FORM".utf8) {
            return data.dropFirst(8).starts(with: "AIFF".utf8) || data.dropFirst(8).starts(with: "AIFC".utf8)
        }
        return data.starts(with: "fLaC".utf8) || data.starts(with: "ID3".utf8)
            || data.starts(with: [0, 0, 1, 0xba]) || (data.first == 0xff && data[data.startIndex + 1] & 0xe0 == 0xe0)
    }

    func permitPlayback() throws {
        try source.verify()
        try access.withLock {
            guard !$0.cancelled else { throw MediaPreviewError.unavailable }
            $0.playback = true
        }
    }

    func cancel() {
        let changed = access.withLock { state in
            guard !state.cancelled else { return false }
            state.cancelled = true
            return true
        }
        guard changed else { return }
        asset.cancelLoading()
        asset.resourceLoader.setDelegate(nil, queue: nil)
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader, shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest
    ) -> Bool {
        guard request.request.url == asset.url else { return false }
        do {
            try source.verify()
            guard !access.withLock({ $0.cancelled }) else { throw CancellationError() }
            if let info = request.contentInformationRequest {
                if let allowed = info.allowedContentTypes, !allowed.isEmpty, !allowed.contains(source.uti) {
                    throw MediaPreviewError.unsupported
                }
                info.contentType = source.uti
                info.contentLength = Int64(source.metadata.byteCount)
                info.isByteRangeAccessSupported = true
            }
            if let range = request.dataRequest { try respond(to: range, request: request) }
            if !request.isCancelled { request.finishLoading() }
        } catch {
            if !request.isCancelled { request.finishLoading(with: MediaPreviewError.unavailable) }
        }
        return true
    }

    private func respond(to range: AVAssetResourceLoadingDataRequest, request: AVAssetResourceLoadingRequest) throws {
        let size = source.metadata.byteCount
        guard let start = Int(exactly: range.requestedOffset), start >= 0, start <= size,
              let current = Int(exactly: range.currentOffset), current >= start, range.requestedLength >= 0
        else { throw MediaPreviewError.unavailable }
        let end = range.requestsAllDataToEndOfResource ? size : start + min(size - start, range.requestedLength)
        var offset = current
        while offset < end {
            guard !request.isCancelled else { throw CancellationError() }
            let count = min(MediaSource.maxChunk, end - offset)
            try access.withLock { state in
                guard !state.cancelled else { throw CancellationError() }
                if !state.playback {
                    guard count <= state.remaining else { throw MediaPreviewError.tooLarge }
                    state.remaining -= count
                }
            }
            let bytes = try source.read(offset: offset, count: count)
            guard !request.isCancelled, !access.withLock({ $0.cancelled }) else { throw CancellationError() }
            range.respond(with: bytes)
            offset += count
        }
    }

    /// Summarize short clips for the selected preview only. The reader shares the private
    /// media loader and its byte budget. Nothing is written to disk or sent to an output.
    private func audioPeaks(track: AVAssetTrack, metadata: MediaMetadata) -> [Float]? {
        guard let duration = metadata.duration, duration > 0, duration <= 90,
              metadata.byteCount <= 4 * 1024 * 1024,
              let rate = metadata.sampleRate, (1...96_000).contains(rate),
              let channels = metadata.channels, (1...2).contains(channels),
              !Task.isCancelled, !access.withLock({ $0.cancelled }),
              let reader = try? AVAssetReader(asset: asset) else { return nil }
        let total = Int((duration * rate).rounded(.up)) * channels
        guard total > 0, total <= 5_000_000 else { return nil }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ])
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        guard reader.startReading() else { return nil }
        defer { reader.cancelReading() }
        var buckets = [Int](repeating: 0, count: 96)
        var consumed = 0
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while !Task.isCancelled && !access.withLock({ $0.cancelled }) && ContinuousClock.now < deadline {
            guard let packet = output.copyNextSampleBuffer() else { break }
            guard let block = CMSampleBufferGetDataBuffer(packet) else { return nil }
            let length = CMBlockBufferGetDataLength(block)
            guard length > 0, length <= 512 * 1024, length % 2 == 0,
                  consumed + length / 2 <= total + 8_192 else { return nil }
            var pcm = [Int16](repeating: 0, count: length / 2)
            let status = pcm.withUnsafeMutableBytes { bytes in
                guard let buffer = bytes.baseAddress else { return OSStatus(-1) }
                return CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: buffer)
            }
            guard status == kCMBlockBufferNoErr else { return nil }
            for value in pcm {
                let index = min(consumed * buckets.count / total, buckets.count - 1)
                buckets[index] = max(buckets[index], abs(Int(Int16(littleEndian: value))))
                consumed += 1
            }
        }
        guard !Task.isCancelled, reader.status == .completed, consumed > 0,
              !access.withLock({ $0.cancelled }) else { return nil }
        let peak = Float(max(1, buckets.max() ?? 1))
        return buckets.map { Float($0) / peak }
    }

    func details(video: Bool, posterSize: Int?) async throws -> (MediaMetadata, CGImage?, [Float]?) {
        let timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) }
            catch { return }
            self?.cancel()
        }
        defer { timeout.cancel() }
        var metadata = source.metadata
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0, duration <= 7 * 86400 else { throw MediaPreviewError.unsupported }
        metadata.duration = duration
        let audio = try await asset.loadTracks(withMediaType: .audio)
        metadata.hasAudio = !audio.isEmpty
        if let track = audio.first, let desc = try await track.load(.formatDescriptions).first {
            metadata.audioCodec = Self.codec(desc)
            if let format = CMAudioFormatDescriptionGetStreamBasicDescription(desc)?.pointee {
                if format.mSampleRate.isFinite && format.mSampleRate > 0 { metadata.sampleRate = format.mSampleRate }
                if format.mChannelsPerFrame > 0 { metadata.channels = Int(format.mChannelsPerFrame) }
            }
        }
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard video else {
            guard let first = audio.first, tracks.isEmpty else { throw MediaPreviewError.unsupported }
            let peaks = posterSize == MediaPreviewSupport.maxDimension
                ? audioPeaks(track: first, metadata: metadata) : nil
            try source.verify()
            return (metadata, nil, peaks)
        }
        guard let track = tracks.first, tracks.count == 1 else { throw MediaPreviewError.unsupported }
        let size = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let display = CGRect(origin: .zero, size: size).applying(transform)
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0,
              size.width * size.height <= 24_000_000, (1...32768).contains(display.width),
              (1...32768).contains(display.height) else { throw MediaPreviewError.tooLarge }
        metadata.width = Int(display.width.rounded())
        metadata.height = Int(display.height.rounded())
        if let desc = try await track.load(.formatDescriptions).first { metadata.videoCodec = Self.codec(desc) }
        let fps = try await track.load(.nominalFrameRate)
        if fps.isFinite && fps > 0 { metadata.frameRate = Double(fps) }
        guard let posterSize else { return (metadata, nil, nil) }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: posterSize, height: posterSize)
        let image = try await withTaskCancellationHandler {
            try await generator.image(at: .zero).image
        } onCancel: {
            generator.cancelAllCGImageGeneration()
        }
        return (metadata, image, nil)
    }

    private static func codec(_ description: CMFormatDescription) -> String? {
        let code = CMFormatDescriptionGetMediaSubType(description)
        let bytes = [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }
        guard bytes.allSatisfy({ (32...126).contains($0) }) else { return nil }
        return String(bytes: bytes, encoding: .ascii)?.trimmingCharacters(in: .whitespaces)
    }
}
