// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later


#if DEBUG
import AppKit
import CopyFrostCore
import CopyFrostUI
import CoreText

/// Only synthetic, bundled examples. No picker, system clipboard, document access or automatic playback.
@MainActor
struct FixtureMedia {
    let type: PrimaryType
    let name: String
    let uti: String
    let bytes: Data
    var reference: FileReference?

    private static func sample(_ ext: String) throws -> URL {
        guard let url = Bundle.main.url(forResource: "EveningSail", withExtension: ext) else {
            throw FixtureConfiguration.Failure.inconsistentSeed
        }
        return url
    }

    static func examples(for scene: FixtureConfiguration.Scene) throws -> [FixtureMedia] {
        guard scene.includesMedia else { return [] }
        if scene == .proxyHistory {
            return try ["jpg", "mp4"].map { ext in
                let url = try sample(ext)
                let ref = try FileResolver().capture(url)
                return Self(type: ref.primaryType, name: url.lastPathComponent, uti: PasteboardUTI.fileReference,
                            bytes: try ref.encoded(), reference: ref)
            }
        }
        let photo = Self(type: .image, name: "Evening sail.jpg", uti: "public.jpeg",
                         bytes: try Data(contentsOf: sample("jpg")))
        let movie = Self(type: .video, name: "On the lake.mp4", uti: "public.mpeg-4",
                         bytes: try Data(contentsOf: sample("mp4")))
        let music = Self(type: .music, name: "Quiet interval.wav", uti: "com.microsoft.waveform-audio",
                         bytes: track())
        let document = Self(type: .file, name: "Lake guide.pdf", uti: PasteboardUTI.pdf, bytes: try guide())
        switch scene {
        case .videoPreview: return [movie, photo, document, music]
        case .audioPreview: return [music, photo, movie, document]
        case .pdfPreview: return [document, photo, movie, music]
        default: return [photo, movie, document, music]
        }
    }

    /// 300 by 1,200 pixels of one color, so any part drawn outside its frame is easy to find.
    static func tall() throws -> FixtureMedia {
        guard let context = CGContext(data: nil, width: 300, height: 1_200, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw FixtureConfiguration.Failure.inconsistentSeed }
        context.setFillColor(red: 0.9, green: 0.1, blue: 0.7, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 300, height: 1_200))
        guard let image = context.makeImage(),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw FixtureConfiguration.Failure.inconsistentSeed }
        return Self(type: .image, name: "Tall note.png", uti: PasteboardUTI.png, bytes: png)
    }

    /// A quiet eight-second synthetic tone. Nothing starts playback automatically.
    private static func track() -> Data {
        var wav = Data("RIFF".utf8)
        func word(_ value: UInt32) {
            var value = value.littleEndian
            withUnsafeBytes(of: &value) { wav.append(contentsOf: $0) }
        }
        let length: UInt32 = 8_000 * 2 * 8
        word(length + 36)
        wav.append(contentsOf: "WAVEfmt ".utf8)
        word(16)
        word(0x0001_0001)
        word(8_000)
        word(16_000)
        word(0x0010_0002)
        wav.append(contentsOf: "data".utf8)
        word(length)
        for index in 0..<(Int(length) / 2) {
            let time = Double(index) / 8_000
            let tone = sin(time * 220 * 2 * .pi)
            let envelope = 0.42 + 0.26 * cos(time * 7) + 0.22 * sin(time * 29)
            var sample = Int16(tone * envelope * 850).littleEndian
            withUnsafeBytes(of: &sample) { wav.append(contentsOf: $0) }
        }
        return wav
    }

    private static func guide() throws -> Data {
        let data = NSMutableData()
        var page = CGRect(x: 0, y: 0, width: 360, height: 456)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let pdf = CGContext(consumer: consumer, mediaBox: &page, nil),
              let photo = CGImage(jpegDataProviderSource: try photoProvider(), decode: nil,
                                  shouldInterpolate: true, intent: .defaultIntent)
        else { throw FixtureConfiguration.Failure.inconsistentSeed }
        func line(_ value: String, _ size: CGFloat, _ y: CGFloat, bold: Bool = false) {
            let text = NSAttributedString(string: value, attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular),
                .foregroundColor: NSColor(srgbRed: 0.08, green: 0.16, blue: 0.24, alpha: 1)
            ])
            pdf.textPosition = CGPoint(x: 25, y: y)
            CTLineDraw(CTLineCreateWithAttributedString(text), pdf)
        }
        for (index, title) in ["Evening sail", "The return walk"].enumerated() {
            pdf.beginPDFPage(nil)
            pdf.setFillColor(red: 0.98, green: 0.975, blue: 0.95, alpha: 1)
            pdf.fill(page)
            line("FIELD NOTES     /     LAKE GUIDE", 10, 418, bold: true)
            line(title, 30, 368, bold: true)
            pdf.draw(photo, in: CGRect(x: 25, y: 168, width: 310, height: 174))
            line(index == 0 ? "Meet at the western jetty." : "Follow the path along the shore.", 16, 130, bold: true)
            line(index == 0 ? "The crossing takes twenty minutes." : "The last stop is the boathouse.", 13, 105)
            line("TRAIL JOURNAL     /     0\(index + 1)", 10, 30)
            pdf.endPDFPage()
        }
        pdf.closePDF()
        return data as Data
    }

    private static func photoProvider() throws -> CGDataProvider {
        guard let provider = CGDataProvider(url: try sample("jpg") as CFURL) else {
            throw FixtureConfiguration.Failure.inconsistentSeed
        }
        return provider
    }
}

extension FixtureHistory {
    func media(for row: HistoryRow) async -> HistoryMedia? {
        guard options.loadsMedia, !row.isProtected, row.isAvailable, let revision = row.revision else {
            return nil
        }
        return try? await query.mediaPreview(for: row.id, revision: revision)
    }

    func thumbnail(for row: HistoryRow) async -> NSImage? {
        guard let value = await media(for: row), !Task.isCancelled,
              let thumbnail = try? await MediaPreviewSupport.thumbnail(for: value, type: row.primaryType,
                                                                      maxPixelSize: 224),
              !Task.isCancelled else { return nil }
        return NSImage(cgImage: thumbnail.image, size: .zero)
    }
}
#endif
