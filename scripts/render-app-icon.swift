// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Run from the repository root. Finder uses the standard light icon. About
// and the Dock can switch between both full-size Ice Fold images at runtime.
struct Inventory: Decodable {
    struct Entry: Decodable { let size: String; let scale: String; let filename: String }
    let images: [Entry]
}

enum ArtworkError: Error { case unreadable, invalidSize, invalidPath, failedWrite }

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let approved = root.appendingPathComponent("docs/ui/copyfrost")
let catalog = root.appendingPathComponent("Sources/CopyFrostApp/Resources/Assets.xcassets")
let slots = catalog.appendingPathComponent("AppIcon.appiconset")
let inventory = try JSONDecoder().decode(Inventory.self,
    from: Data(contentsOf: slots.appendingPathComponent("Contents.json")))

func render(_ image: CGImage, at pixels: Int, to url: URL) throws {
    guard pixels > 0, pixels <= image.width,
          let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
          let bitmap = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                 bytesPerRow: 0, space: colorSpace,
                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw ArtworkError.invalidSize }
    let rect = CGRect(x: 0, y: 0, width: pixels, height: pixels)
    let radius = rect.width * 0.225
    bitmap.clear(rect)
    bitmap.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    bitmap.clip()
    bitmap.interpolationQuality = .high
    bitmap.draw(image, in: rect)
    guard let result = bitmap.makeImage(),
          let target = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw ArtworkError.failedWrite }
    CGImageDestinationAddImage(target, result, nil)
    guard CGImageDestinationFinalize(target) else { throw ArtworkError.failedWrite }
}

guard inventory.images.count == 10, Set(inventory.images.map(\.filename)).count == 10 else {
    throw ArtworkError.invalidPath
}
for tone in ["Light", "Dark"] {
    let source = approved.appendingPathComponent("ice-fold-\(tone.lowercased()).png")
    guard let file = CGImageSourceCreateWithURL(source as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(file, 0, nil),
          image.width == image.height, image.width == 1_254 else { throw ArtworkError.unreadable }
    let name = "IceFold" + tone
    let set = catalog.appendingPathComponent(name + ".imageset")
    try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
    try render(image, at: image.width, to: set.appendingPathComponent(name + ".png"))
    guard tone == "Light" else { continue }
    for entry in inventory.images {
        guard let edge = Int(entry.size.split(separator: "x").first ?? ""),
              [16, 32, 128, 256, 512].contains(edge), entry.size == "\(edge)x\(edge)",
              let scale = Int(entry.scale.dropLast()), (1...2).contains(scale),
              entry.filename == "icon-\(edge)x\(edge)@\(scale)x.png" else { throw ArtworkError.invalidPath }
        try render(image, at: edge * scale, to: slots.appendingPathComponent(entry.filename))
        print(entry.filename, edge * scale)
    }
}
