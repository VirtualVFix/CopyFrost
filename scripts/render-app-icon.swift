// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Render the existing clipboard glyph and gradient from docs/ui/ux-design.html, section 14.
func icon(pixels: Int) -> CGImage {
    let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                        bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / 1024
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: scale, y: -scale)
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                      cornerWidth: 206, cornerHeight: 206, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 20,
                  color: CGColor(gray: 0, alpha: 0.22))
    ctx.setFillColor(CGColor(red: 10/255, green: 132/255, blue: 1, alpha: 1))
    ctx.addPath(tile)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(tile)
    ctx.clip()
    let colors = [CGColor(red: 58/255, green: 155/255, blue: 1, alpha: 1),
                  CGColor(red: 10/255, green: 132/255, blue: 1, alpha: 1)]
    let gradient = CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 359, y: 90), end: CGPoint(x: 665, y: 934),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.translateBy(x: 512, y: 512)
    let unit: CGFloat = 824 * 44 / 84 / 24
    ctx.scaleBy(x: unit, y: unit)
    ctx.translateBy(x: -12, y: -12)
    let white = CGColor(gray: 1, alpha: 1)
    ctx.setStrokeColor(white)
    ctx.setFillColor(white)
    ctx.setLineWidth(1.7)
    ctx.addPath(CGPath(roundedRect: CGRect(x: 6, y: 4, width: 12, height: 17),
                       cornerWidth: 2.5, cornerHeight: 2.5, transform: nil))
    ctx.strokePath()
    ctx.addPath(CGPath(roundedRect: CGRect(x: 9, y: 2.5, width: 6, height: 3.2),
                       cornerWidth: 1.4, cornerHeight: 1.4, transform: nil))
    ctx.fillPath()
    ctx.setLineWidth(1.5)
    ctx.setLineCap(.round)
    for y in [CGFloat(11), 14.5] {
        ctx.move(to: CGPoint(x: 9.5, y: y))
        ctx.addLine(to: CGPoint(x: 14.5, y: y))
    }
    ctx.strokePath()
    return ctx.makeImage()!
}

guard CommandLine.arguments.count == 2 else { exit(64) }
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
for size in [16, 32, 128, 256, 512] {
    for multiplier in 1...2 {
        let url = directory.appendingPathComponent("icon-\(size)x\(size)@\(multiplier)x.png")
        guard let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { exit(1) }
        CGImageDestinationAddImage(out, icon(pixels: size * multiplier), nil)
        guard CGImageDestinationFinalize(out) else { exit(1) }
    }
}
