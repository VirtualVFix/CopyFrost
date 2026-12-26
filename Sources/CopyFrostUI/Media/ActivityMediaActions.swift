// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

@preconcurrency import AVFoundation
import CopyFrostCore
import CoreGraphics
import Foundation
import ImageIO

/// The caller supplies authorized History media and rechecks the selection before delivery.
public enum ActivityMediaActions {
    private static let maximumDuration: Double = 7 * 86_400
    private static let maximumFrameEdge = 4096
    private static let maximumFramePixels = 10_000_000

    public static func dimensions(for media: HistoryMedia) async throws -> String {
        try await withPrepared(media, type: .image) { prepared in
            let (width, height) = try pixelSize(prepared.metadata)
            return "\(width) × \(height)"
        }
    }

    public static func mediaInfo(for media: HistoryMedia, type: PrimaryType) async throws -> String {
        try Task.checkCancellation()
        guard type == .video || type == .music else { throw MediaPreviewError.unsupported }
        return try await withPrepared(media, type: type) { prepared in
            try summary(prepared.metadata, type: type)
        }
    }

    public static func framePNG(for media: HistoryMedia, at seconds: Double) async throws -> Data {
        try Task.checkCancellation()
        guard seconds.isFinite, seconds >= 0, seconds < maximumDuration else {
            throw MediaPreviewError.unsupported
        }
        return try await withPrepared(media, type: .video) { prepared in
            guard let reader = prepared.asset else { throw MediaPreviewError.unavailable }
            let time = try frameTime(seconds, metadata: prepared.metadata)
            let (width, height) = try pixelSize(prepared.metadata)
            let generator = AVAssetImageGenerator(asset: reader.asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: width, height: height)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            let (image, actualTime) = try await withTaskCancellationHandler {
                try prepared.source.verify()
                return try await generator.image(at: time)
            } onCancel: {
                generator.cancelAllCGImageGeneration()
                prepared.close()
            }
            try prepared.source.verify()
            guard let duration = prepared.metadata.duration, actualTime.seconds.isFinite,
                  actualTime.seconds >= 0, actualTime.seconds < duration,
                  image.width <= width, image.height <= height else {
                throw MediaPreviewError.unavailable
            }
            return try encodePNG(image)
        }
    }

    // The operation and deadline share one lifetime, including source preparation and PNG encoding.
    static func withPrepared<Value: Sendable>(
        _ media: HistoryMedia, type: PrimaryType,
        _ operation: @escaping @Sendable (PreparedMedia) async throws -> Value
    ) async throws -> Value {
        try Task.checkCancellation()
        guard type == .image || type == .video || type == .music else { throw MediaPreviewError.unsupported }
        switch media {
        case .inline(let uti, _):
            guard PasteboardUTI.mediaType(for: uti) == type else { throw MediaPreviewError.unsupported }
        case .original(let reference), .proxy(let reference):
            guard reference.primaryType == type else { throw MediaPreviewError.unsupported }
        }
        let deadline = ContinuousClock.now.advanced(by: .seconds(12))
        do {
            let result = try await withThrowingTaskGroup(of: Value.self) { group in
                defer { group.cancelAll() }
                group.addTask {
                    let prepared = try await MediaPreviewSupport.prepare(media, type: type, pixels: nil)
                    defer { prepared.close() }
                    try prepared.source.verify()
                    let value = try await operation(prepared)
                    try prepared.source.verify()
                    return value
                }
                group.addTask {
                    try await Task.sleep(until: deadline, clock: .continuous)
                    throw MediaPreviewError.unavailable
                }
                guard let value = try await group.next() else { throw MediaPreviewError.unavailable }
                return value
            }
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw MediaPreviewError.unavailable }
            return result
        } catch {
            try Task.checkCancellation()
            throw error as? MediaPreviewError ?? .unavailable
        }
    }

    private static func pixelSize(_ metadata: MediaMetadata) throws -> (Int, Int) {
        guard let width = metadata.width, let height = metadata.height,
              width > 0, height > 0 else { throw MediaPreviewError.unsupported }
        guard width <= 24_000_000 / height else { throw MediaPreviewError.tooLarge }
        return (width, height)
    }

    private static func duration(_ metadata: MediaMetadata) throws -> Double {
        guard let value = metadata.duration, value.isFinite, value > 0, value <= maximumDuration else {
            throw MediaPreviewError.unsupported
        }
        return value
    }

    static func frameTime(_ seconds: Double, metadata: MediaMetadata) throws -> CMTime {
        let duration = try duration(metadata)
        guard seconds.isFinite, seconds >= 0, seconds < duration else { throw MediaPreviewError.unsupported }
        let (width, height) = try pixelSize(metadata)
        guard width <= maximumFrameEdge, height <= maximumFrameEdge,
              width <= maximumFramePixels / height else { throw MediaPreviewError.tooLarge }
        let time = CMTime(seconds: seconds, preferredTimescale: 1_000_000_000)
        guard time.isNumeric, time.seconds < duration else { throw MediaPreviewError.unsupported }
        return time
    }

    static func summary(_ metadata: MediaMetadata, type: PrimaryType) throws -> String {
        let seconds = try duration(metadata)
        var parts: [String] = []
        // Format may come from an extension. Never pass through arbitrary names, tags or codec strings.
        switch type {
        case .video:
            let formats = ["MP4", "MOV", "M4V", "MPEG", "MPG"]
            parts.append(formats.first { $0 == metadata.format } ?? "Video")
            let (width, height) = try pixelSize(metadata)
            parts.append("\(width) × \(height)")
            if let rate = metadata.frameRate, rate.isFinite, (0.01...1000).contains(rate) {
                var fps = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), rate)
                while fps.last == "0" { fps.removeLast() }
                if fps.last == "." { fps.removeLast() }
                parts.append(fps + " fps")
            }
        case .music:
            let formats = ["WAV", "WAVE", "MP3", "M4A", "AAC", "AIF", "AIFF", "FLAC"]
            parts.append(formats.first { $0 == metadata.format } ?? "Audio")
            if let channels = metadata.channels, (1...64).contains(channels) {
                parts.append(channels == 1 ? "Mono" : channels == 2 ? "Stereo" : "\(channels) channels")
            }
            if let rate = metadata.sampleRate, rate.isFinite, (1...768_000).contains(rate) {
                parts.append("\(Int(rate.rounded())) Hz")
            }
        default:
            throw MediaPreviewError.unsupported
        }
        let millis = max(1, Int((seconds * 1000).rounded()))
        let whole = millis / 1000
        var clock = String(format: "%02d:%02d", whole / 60 % 60, whole % 60)
        if whole >= 3600 { clock = String(format: "%02d:", whole / 3600) + clock }
        if millis % 1000 != 0 { clock += String(format: ".%03d", millis % 1000) }
        parts.append(clock)
        return parts.joined(separator: " · ")
    }

    private static func encodePNG(_ frame: CGImage) throws -> Data {
        let width = frame.width, height = frame.height
        guard width > 0, height > 0, width <= maximumFrameEdge, height <= maximumFrameEdge,
              width <= maximumFramePixels / height else { throw MediaPreviewError.tooLarge }
        // A fresh sRGB bitmap keeps source profiles and ancillary metadata out of the result.
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw MediaPreviewError.unavailable
        }
        context.setBlendMode(.copy)
        context.draw(frame, in: CGRect(x: 0, y: 0, width: width, height: height))
        try Task.checkCancellation()
        let bytes = NSMutableData()
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(bytes as CFMutableData,
                                                                 PasteboardUTI.png as CFString, 1, nil) else {
            throw MediaPreviewError.unavailable
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination), bytes.length > 0 else { throw MediaPreviewError.unavailable }
        guard bytes.length <= MediaSource.maxImage else { throw MediaPreviewError.tooLarge }
        return bytes as Data
    }
}
