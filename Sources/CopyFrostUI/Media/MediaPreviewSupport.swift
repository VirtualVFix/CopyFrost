// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CopyFrostCore
import CoreGraphics
import CoreText
import Foundation
import ImageIO

public struct MediaThumbnail: Sendable {
    public let image: CGImage
    public let metadata: MediaMetadata
}

struct PreparedMedia: Sendable {
    let source: MediaSource
    let metadata: MediaMetadata
    var image: CGImage?
    var asset: MediaAsset?
    var audioPeaks: [Float]?
    var text: String?
    var markdown = false
    var truncated = false

    func close() {
        asset?.cancel()
        source.close()
    }
}

public enum MediaPreviewSupport {
    static let maxDimension = 1600

    public static func thumbnail(
        for media: HistoryMedia, type: PrimaryType, maxPixelSize: Int = 320
    ) async throws -> MediaThumbnail? {
        let preview = try await prepare(media, type: type, pixels: maxPixelSize)
        defer { preview.close() }
        let edge = min(max(1, maxPixelSize), maxDimension)
        let image: CGImage?
        if let bitmap = preview.image {
            image = bitmap
        } else if type == .video {
            image = nil
        } else if let text = preview.text {
            image = textThumbnail(text, edge: edge)
        } else {
            image = await symbol(type == .music ? "music.note" : "doc", edge: edge)
        }
        try preview.source.verify()
        return image.map { MediaThumbnail(image: $0, metadata: preview.metadata) }
    }

    public static func metadata(for media: HistoryMedia, type: PrimaryType) async throws -> MediaMetadata {
        let preview = try await prepare(media, type: type, pixels: nil)
        defer { preview.close() }
        try preview.source.verify()
        return preview.metadata
    }

    static func prepare(_ media: HistoryMedia, type: PrimaryType, pixels: Int?) async throws -> PreparedMedia {
        let limit = pixels.map { min(max(1, $0), maxDimension) }
        let source = try MediaSource(media)
        do {
            let preview = try await withTaskCancellationHandler {
                try await load(source, type: type, pixels: limit)
            } onCancel: {
                source.close()
            }
            try source.verify()
            return preview
        } catch {
            source.close()
            if Task.isCancelled { throw CancellationError() }
            throw error as? MediaPreviewError ?? .unavailable
        }
    }

    private static func load(_ source: MediaSource, type: PrimaryType, pixels: Int?) async throws -> PreparedMedia {
        let kind = PasteboardUTI.mediaType(for: source.uti)
        switch type {
        case .image where kind == .image:
            return try image(source, pixels: pixels)
        case .video where kind == .video, .music where kind == .music:
            let reader = try MediaAsset(source: source)
            do {
                let (metadata, poster, peaks) = try await withTaskCancellationHandler {
                    try await reader.details(video: type == .video, posterSize: pixels)
                } onCancel: {
                    reader.cancel()
                }
                return PreparedMedia(source: source, metadata: metadata, image: poster, asset: reader, audioPeaks: peaks)
            } catch {
                reader.cancel()
                throw error
            }
        case .file where source.uti == PasteboardUTI.pdf:
            return try pdf(source, page: 1, pixels: pixels)
        case .file where MediaTextDocument.extensions.contains(source.ext):
            var result = PreparedMedia(source: source, metadata: source.metadata)
            if pixels != nil {
                let bytes = try source.data(limit: MediaSource.maxText)
                let decoded = try MediaTextEncoding(bytes)
                result.text = String(decoded.text.prefix(64 * 1024))
                result.truncated = decoded.text.count > 64 * 1024
                result.markdown = source.ext != "txt"
            }
            return result
        case .file where source.reference != nil:
            return PreparedMedia(source: source, metadata: source.metadata)
        default:
            throw MediaPreviewError.unsupported
        }
    }

    private static func image(_ source: MediaSource, pixels: Int?) throws -> PreparedMedia {
        let bytes = try source.data(limit: MediaSource.maxImage)
        guard let input = CGImageSourceCreateWithData(bytes as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let identifier = CGImageSourceGetType(input) as String?,
              ["public.png", "public.jpeg", "public.heic", "public.heif", "public.tiff", "org.webmproject.webp",
               "com.compuserve.gif"].contains(identifier),
              let info = CGImageSourceCopyPropertiesAtIndex(input, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int else { throw MediaPreviewError.unsupported }
        let frames = CGImageSourceGetCount(input)
        guard width > 0, height > 0, frames > 0, frames <= 24_000_000 / width / height
        else { throw MediaPreviewError.tooLarge }
        var metadata = source.metadata
        metadata.format = PasteboardUTI.fileExtension(forUTI: identifier)?.uppercased() ?? String(localized: "Image")
        metadata.width = width
        metadata.height = height
        metadata.frames = frames
        metadata.dpiX = positive(info[kCGImagePropertyDPIWidth])
        metadata.dpiY = positive(info[kCGImagePropertyDPIHeight])
        metadata.hasAlpha = info[kCGImagePropertyHasAlpha] as? Bool
        metadata.colorSpace = info[kCGImagePropertyColorModel] as? String
        var result = PreparedMedia(source: source, metadata: metadata)
        if let pixels {
            try source.verify()
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: pixels,
                kCGImageSourceShouldCacheImmediately: true
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(input, 0, options as CFDictionary),
                  image.width <= pixels, image.height <= pixels else { throw MediaPreviewError.unsupported }
            result.image = image
        }
        return result
    }

    private static func positive(_ value: Any?) -> Double? {
        guard let number = (value as? NSNumber)?.doubleValue, number.isFinite, number > 0 else { return nil }
        return number
    }

    @MainActor private static func symbol(_ name: String, edge: Int) -> CGImage? {
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil),
              let image = symbol.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(data: nil, width: edge, height: edge, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let scale = CGFloat(edge) / CGFloat(max(image.width, image.height))
        let width = CGFloat(image.width) * scale
        let height = CGFloat(image.height) * scale
        context.draw(image, in: CGRect(x: (CGFloat(edge) - width) / 2, y: (CGFloat(edge) - height) / 2,
                                       width: width, height: height))
        return context.makeImage()
    }

    private static func textThumbnail(_ text: String, edge: Int) -> CGImage? {
        guard let context = CGContext(data: nil, width: edge, height: edge, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: edge, height: edge))
        let size = max(1, CGFloat(edge) / 13)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Menlo" as CFString, size, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.1, alpha: 1)
        ]
        let lines = text.prefix(2048).split(separator: "\n", omittingEmptySubsequences: false)
        for (index, line) in lines.prefix(8).enumerated() {
            context.textPosition = CGPoint(x: size * 0.5, y: CGFloat(edge) - CGFloat(index + 1) * size * 1.4)
            let string = NSAttributedString(string: String(line.prefix(64)), attributes: attributes)
            CTLineDraw(CTLineCreateWithAttributedString(string as CFAttributedString), context)
        }
        return context.makeImage()
    }

    static func page(_ source: MediaSource, index: Int) async throws -> MediaThumbnail {
        let result = try pdf(source, page: index, pixels: maxDimension)
        try source.verify()
        guard let image = result.image else { throw MediaPreviewError.unsupported }
        return MediaThumbnail(image: image, metadata: result.metadata)
    }

    // Render one page to a fixed-size bitmap. No interactive PDF annotations or actions.
    private static func pdf(_ source: MediaSource, page index: Int, pixels: Int?) throws -> PreparedMedia {
        let bytes = try source.data(limit: MediaSource.maxDocument)
        guard bytes.starts(with: "%PDF-".utf8), let provider = CGDataProvider(data: bytes as CFData),
              let document = CGPDFDocument(provider), !document.isEncrypted,
              document.numberOfPages > 0, document.numberOfPages <= 4096,
              (1...document.numberOfPages).contains(index), let page = document.page(at: index)
        else { throw MediaPreviewError.unsupported }
        var metadata = source.metadata
        metadata.pageCount = document.numberOfPages
        var result = PreparedMedia(source: source, metadata: metadata)
        guard let pixels else { return result }
        try source.verify()
        let box = page.getBoxRect(.cropBox)
        guard box.width.isFinite, box.height.isFinite, box.width > 0, box.height > 0,
              max(box.width, box.height) <= 100_000 else { throw MediaPreviewError.tooLarge }
        let scale = CGFloat(pixels) / max(box.width, box.height)
        guard scale.isFinite, box.minX.isFinite, box.minY.isFinite else { throw MediaPreviewError.unsupported }
        let rotated = page.rotationAngle % 180 != 0
        let natural = CGRect(x: 0, y: 0, width: rotated ? box.height : box.width,
                             height: rotated ? box.width : box.height)
        let width = max(1, Int((natural.width * scale).rounded()))
        let height = max(1, Int((natural.height * scale).rounded()))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw MediaPreviewError.unavailable }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(rect)
        // The page transform handles rotation and crop offsets but does not expand small pages.
        // Set the pixel density explicitly so the content fills the bounded raster at any zoom.
        context.scaleBy(x: scale, y: scale)
        context.concatenate(page.getDrawingTransform(.cropBox, rect: natural, rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(page)
        guard let image = context.makeImage() else { throw MediaPreviewError.unavailable }
        result.image = image
        return result
    }
}
