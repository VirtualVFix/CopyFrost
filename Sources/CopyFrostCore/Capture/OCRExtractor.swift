// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The seam between the capture pipeline and Vision. Unit tests inject a fake
/// (Vision is not reliably runnable headless and its output is nondeterministic);
/// production wires VisionOCRExtractor. nil = the image contains no recognizable
/// text (distinct from a throw, which is a recognition failure).
public protocol OCRExtracting: Sendable {
    func recognizeText(in imageData: Data) async throws -> String?
}

#if canImport(Vision)
import Vision
import ImageIO

enum ImageBudget {
    static func matchesFileType(_ uti: String, data: Data) -> Bool {
        switch uti {
        case PasteboardUTI.png: return data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10])
        case "public.jpeg": return data.starts(with: [255, 216, 255])
        case "com.compuserve.gif": return data.starts(with: "GIF8".utf8)
        case PasteboardUTI.tiff: return data.starts(with: [73, 73, 42, 0]) || data.starts(with: [77, 77, 0, 42])
        case "public.heic": return data.dropFirst(4).starts(with: "ftyp".utf8)
        default: return false
        }
    }

    static func fits(width: Int, height: Int) -> Bool {
        width > 0 && height > 0 && width <= 24_000_000 / height
    }

    // An opaque representation may be retained, but Vision must have known dimensions.
    static func fitsIfKnown(_ data: Data, requireDimensions: Bool = false) -> Bool {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return !requireDimensions }
        let frames = CGImageSourceGetCount(source)
        return frames > 0 && fits(width: width, height: height) && frames <= 24_000_000 / width / height
    }
}

/// Vision-backed extractor over the macOS 15 Swift API. RecognizeTextRequest is a
/// Sendable struct with an async perform(on: Data): no request-handler class, no
/// continuation shim under strict concurrency, and the bytes stay in memory (no
/// temp file). On-device; no permission or entitlement involved.
public struct VisionOCRExtractor: OCRExtracting {
    public init() {}

    public func recognizeText(in imageData: Data) async throws -> String? {
        guard !Task.isCancelled, ImageBudget.fitsIfKnown(imageData, requireDimensions: true) else { return nil }
        var request = RecognizeTextRequest()
        // Pinned explicitly so an OS default change can't silently alter behavior.
        request.recognitionLevel = .accurate        // background task: quality over speed
        request.automaticallyDetectsLanguage = true  // screenshots carry arbitrary languages
        request.usesLanguageCorrection = true
        let observations = try await request.perform(on: imageData)
        let lines = observations.compactMap { $0.topCandidates(1).first?.string }
        let joined = lines.joined(separator: "\n")
        return joined.isEmpty ? nil : joined
    }
}
#endif
