// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

@preconcurrency import AVFoundation
import CopyFrostCore
import Foundation
import os

/// AVFoundation gets a private range reader, never a provider URL or a temporary movie.
final class MediaAsset: NSObject, AVAssetResourceLoaderDelegate, @unchecked Sendable {
    typealias PosterStream = AsyncThrowingStream<CGImage, Error>
    private enum Phase { case loading, audio, video, cancelled }
    private static let waveHeaderSize = 44
    private static let peakCount = 96

    private struct Access {
        var remaining = 16 * 1024 * 1024
        var playback = false
        var phase = Phase.loading
        var cancelled: Bool { phase == .cancelled }
        var poster: PosterStream.Continuation?
    }

    private let access = OSAllocatedUnfairLock(initialState: Access())
    private let source: MediaSource
    private let isWave: Bool
    private let queue = DispatchQueue(label: "ai.copyfrost.media.reader", qos: .userInitiated)
    let asset: AVURLAsset

    init(source: MediaSource) throws {
        let header = try source.read(offset: 0, count: min(source.metadata.byteCount, 16))
        guard Self.recognizes(header), var url = URL(string: "copyfrost-media://local/asset")
        else { throw MediaPreviewError.unsupported }
        if ["mp4", "mov", "m4v", "mp3", "m4a", "aac", "wav", "aiff", "flac"].contains(source.ext) {
            url.appendPathExtension(source.ext)
        }
        self.source = source
        isWave = header.starts(with: "RIFF".utf8)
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

    func cancel(ifLoadingMetadata: Bool = false) {
        let (changed, poster): (Bool, PosterStream.Continuation?) = access.withLock { state in
            guard !state.cancelled, !ifLoadingMetadata || state.phase == .loading else {
                return (false, nil)
            }
            state.phase = .cancelled
            return (true, state.poster)
        }
        guard changed else { return }
        poster?.finish()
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
            let bytes = try read(offset: offset, count: count, forWaveform: false)
            guard !request.isCancelled, !access.withLock({ $0.cancelled }) else { throw CancellationError() }
            range.respond(with: bytes)
            offset += count
        }
    }

    private func read(offset: Int, count: Int, forWaveform: Bool) throws -> Data {
        try access.withLock { state in
            guard !state.cancelled else { throw CancellationError() }
            if forWaveform || !state.playback {
                guard count <= state.remaining else { throw MediaPreviewError.tooLarge }
                state.remaining -= count
            }
        }
        return try source.read(offset: offset, count: count)
    }

    /// Summarize short clips for the selected preview only. The reader shares the private
    /// media loader and its byte budget. Nothing is written to disk or sent to an output.
    private func audioPeaks(track: AVAssetTrack, metadata: MediaMetadata) -> [Float]? {
        guard let duration = metadata.duration, duration > 0, duration <= 90,
              metadata.byteCount <= 4 * 1024 * 1024,
              let rate = metadata.sampleRate, (1...96_000).contains(rate),
              let channels = metadata.channels, (1...2).contains(channels),
              !Task.isCancelled, !access.withLock({ $0.cancelled }) else { return nil }
        let frames = Int((duration * rate).rounded(.up))
        let total = frames * channels
        guard total > 0, total <= 5_000_000 else { return nil }
        var waveDeadline: ContinuousClock.Instant?
        if isWave, metadata.audioCodec == "lpcm", metadata.byteCount > Self.waveHeaderSize {
            let deadline = ContinuousClock.now.advanced(by: .seconds(2))
            guard let header = try? read(offset: 0, count: Self.waveHeaderSize, forWaveform: true),
                  !Task.isCancelled, !access.withLock({ $0.cancelled }), ContinuousClock.now < deadline else { return nil }
            if let frames = Self.pcm16FrameCount(header, metadata: metadata) {
                return try? wavePeaks(frames: frames, channels: channels, deadline: deadline)
            }
            waveDeadline = deadline
        }
        guard let reader = try? AVAssetReader(asset: asset) else { return nil }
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
        var buckets = [Int](repeating: 0, count: Self.peakCount)
        var consumed = 0
        let deadline = waveDeadline ?? ContinuousClock.now.advanced(by: .seconds(2))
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
                // The fallback decoder also emits interleaved audio. A stereo frame has one time.
                let index = min((consumed / channels) * buckets.count / frames, buckets.count - 1)
                buckets[index] = max(buckets[index], abs(Int(Int16(littleEndian: value))))
                consumed += 1
            }
        }
        guard !Task.isCancelled, reader.status == .completed, consumed > 0,
              !access.withLock({ $0.cancelled }) else { return nil }
        return Self.normalized(buckets)
    }

    // Only the canonical fmt + data layout can skip a second decoder. Leave other layouts to AVFoundation.
    static func pcm16FrameCount(_ header: Data, metadata: MediaMetadata) -> Int? {
        guard header.count == waveHeaderSize, metadata.byteCount > waveHeaderSize,
              header.starts(with: "RIFF".utf8),
              header.dropFirst(8).starts(with: "WAVEfmt ".utf8),
              header.dropFirst(36).starts(with: "data".utf8),
              let duration = metadata.duration else { return nil }
        return header.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> Int? in
            func uint16(_ offset: Int) -> Int {
                Int(UInt16(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self)))
            }
            func uint32(_ offset: Int) -> Int {
                Int(UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
            }
            let channels = uint16(22)
            let rate = uint32(24)
            let frameBytes = channels * 2
            let length = metadata.byteCount - waveHeaderSize
            guard uint32(4) == metadata.byteCount - 8, uint32(16) == 16, uint16(20) == 1,
                  (1...2).contains(channels), channels == metadata.channels,
                  (1...96_000).contains(rate), Double(rate) == metadata.sampleRate,
                  uint32(28) == rate * frameBytes, uint16(32) == frameBytes, uint16(34) == 16,
                  uint32(40) == length, length.isMultiple(of: frameBytes) else { return nil }
            let frames = length / frameBytes
            guard abs(duration * Double(rate) - Double(frames)) < 0.5 else { return nil }
            return frames
        }
    }

    private func wavePeaks(frames: Int, channels: Int, deadline: ContinuousClock.Instant) throws -> [Float]? {
        var buckets = [Int](repeating: 0, count: Self.peakCount)
        let frameBytes = channels * 2
        var first = 0
        while first < frames {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { return nil }
            let count = min(frames - first, MediaSource.maxChunk / frameBytes)
            let offset = Self.waveHeaderSize + first * frameBytes
            let chunk = try read(offset: offset, count: count * frameBytes, forWaveform: true)
            guard ContinuousClock.now < deadline, !Task.isCancelled, !access.withLock({ $0.cancelled }) else { return nil }
            chunk.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                for frame in 0..<count {
                    let index = (first + frame) * buckets.count / frames
                    for channel in 0..<channels {
                        let offset = frame * frameBytes + channel * 2
                        let value = bytes.loadUnaligned(fromByteOffset: offset, as: Int16.self)
                        buckets[index] = max(buckets[index], abs(Int(Int16(littleEndian: value))))
                    }
                }
            }
            first += count
        }
        guard ContinuousClock.now < deadline, !Task.isCancelled, !access.withLock({ $0.cancelled }) else { return nil }
        return Self.normalized(buckets)
    }

    private static func normalized(_ buckets: [Int]) -> [Float] {
        let peak = Float(max(1, buckets.max() ?? 1))
        return buckets.map { Float($0) / peak }
    }

    func details(video: Bool, posterSize: Int?) async throws -> (MediaMetadata, CGImage?, [Float]?) {
        try source.verify()
        guard access.withLock({ $0.phase == .loading }) else { throw MediaPreviewError.unavailable }
        let (metadata, peaks) = try await loadMetadata(
            video: video, includePeaks: posterSize == MediaPreviewSupport.maxDimension
        )
        try source.verify()
        // A timer that already woke up must lose atomically to completed metadata.
        try access.withLock { state in
            guard state.phase == .loading else { throw MediaPreviewError.unavailable }
            state.phase = video ? .video : .audio
        }
        guard video, let posterSize else { return (metadata, nil, peaks) }
        return (metadata, try await optionalVideoPoster(maxPixelSize: posterSize), nil)
    }

    private func loadMetadata(video: Bool, includePeaks: Bool) async throws -> (MediaMetadata, [Float]?) {
        let timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(12)) }
            catch { return }
            self?.cancel(ifLoadingMetadata: true)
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
            return (metadata, includePeaks ? audioPeaks(track: first, metadata: metadata) : nil)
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
        return (metadata, nil)
    }

    func videoPoster(maxPixelSize: Int) async throws -> CGImage {
        guard let image = try await optionalVideoPoster(maxPixelSize: maxPixelSize) else {
            throw MediaPreviewError.unavailable
        }
        return image
    }

    private func optionalVideoPoster(maxPixelSize: Int) async throws -> CGImage? {
        let edge = min(max(1, maxPixelSize), MediaPreviewSupport.maxDimension)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: edge, height: edge)
        return try await requestPoster { result in
            generator.generateCGImageAsynchronously(for: .zero) { image, _, _ in
                guard let image, image.width <= edge, image.height <= edge else {
                    result.finish(throwing: MediaPreviewError.unavailable)
                    return
                }
                result.yield(image)
            }
        } cancel: {
            generator.cancelAllCGImageGeneration()
        }
    }

    // Finishing the stream releases the waiter even if the decoder never calls back.
    func requestPoster(
        timeout: Duration = .seconds(60),
        start: (PosterStream.Continuation) -> Void,
        cancel: () -> Void
    ) async throws -> CGImage? {
        try source.verify()
        let (images, result) = PosterStream.makeStream(bufferingPolicy: .bufferingOldest(1))
        try access.withLock { state in
            guard state.phase == .video, state.poster == nil else { throw MediaPreviewError.unavailable }
            state.poster = result
        }
        let timer = Task {
            do { try await Task.sleep(for: timeout) }
            catch { return }
            result.finish()
        }
        var image: CGImage?
        defer {
            timer.cancel()
            result.finish()
            if image == nil { cancel() }
            access.withLock { $0.poster = nil }
        }
        start(result)
        var iterator = images.makeAsyncIterator()
        image = try await iterator.next()
        try source.verify()
        guard !access.withLock({ $0.cancelled }) else { throw MediaPreviewError.unavailable }
        return image
    }

    private static func codec(_ description: CMFormatDescription) -> String? {
        let code = CMFormatDescriptionGetMediaSubType(description)
        let bytes = [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }
        guard bytes.allSatisfy({ (32...126).contains($0) }) else { return nil }
        return String(bytes: bytes, encoding: .ascii)?.trimmingCharacters(in: .whitespaces)
    }
}
