// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Package the approved Paper Nest master at the exact sizes required by AppIcon.
struct Inventory: Decodable {
    struct Entry: Decodable { let size: String; let scale: String; let filename: String }
    let images: [Entry]
}

enum ArtworkError: Error { case unreadable, invalidSize, invalidPath, failedWrite }

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let source = root.appendingPathComponent("docs/ui/paper-nest/paper-nest-light.png")
let appIcon = root.appendingPathComponent("Sources/CopyNestApp/Resources/Assets.xcassets/AppIcon.appiconset")
let inventory = try JSONDecoder().decode(Inventory.self,
    from: Data(contentsOf: appIcon.appendingPathComponent("Contents.json")))
guard let master = CGImageSourceCreateWithURL(source as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(master, 0, nil), image.width == image.height, image.width >= 1024
else { throw ArtworkError.unreadable }
for entry in inventory.images {
    guard let edge = Int(entry.size.split(separator: "x").first ?? ""),
          [16, 32, 128, 256, 512].contains(edge),
          let scale = Int(entry.scale.dropLast()), (1...2).contains(scale),
          entry.filename == "icon-\(edge)x\(edge)@\(scale)x.png" else { throw ArtworkError.invalidPath }
    let pixels = edge * scale
    let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                   kCGImageSourceThumbnailMaxPixelSize: pixels] as [CFString: Any]
    guard let thumb = CGImageSourceCreateThumbnailAtIndex(master, 0, options as CFDictionary),
          thumb.width == pixels, thumb.height == pixels else { throw ArtworkError.invalidSize }
    let target = appIcon.appendingPathComponent(entry.filename)
    guard let output = CGImageDestinationCreateWithURL(target as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw ArtworkError.failedWrite }
    CGImageDestinationAddImage(output, thumb, nil)
    guard CGImageDestinationFinalize(output) else { throw ArtworkError.failedWrite }
    print(entry.filename, pixels)
}
