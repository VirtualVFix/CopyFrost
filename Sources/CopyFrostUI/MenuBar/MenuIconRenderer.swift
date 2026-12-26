// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CopyFrostCore

@MainActor
public enum MenuIconRenderer {
    public static func duration(for activity: MenuBarController.Activity, preset: MenuIconPreset) -> TimeInterval {
        if MenuIconFrame.isBow(preset, activity) { return 0.56 }
        return activity == .capture || activity == .copy ? 0.35 : 0.52
    }

    /// The caller resolves priority and ends a pulse by passing nil. Phase 1 holds the example.
    public static func image(
        preset: MenuIconPreset, state: MenuBarIconState, activity: MenuBarController.Activity?,
        phase: Double, reduceMotion: Bool, dark: Bool, size: CGFloat
    ) -> NSImage {
        let frame = MenuIconFrame(preset: preset, state: state, activity: activity,
                                  phase: phase, reduceMotion: reduceMotion)
        let image = NSImage(size: NSSize(width: size, height: size))
        image.isTemplate = false
        let artwork = MenuIconArtwork(dark: dark)
        for scale in [1, 2] {
            let pixels = Int((size * CGFloat(scale)).rounded(.up))
            guard let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                          bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
            let unit = CGFloat(pixels) / frame.canvas.width
            context.translateBy(x: 0, y: CGFloat(pixels))
            context.scaleBy(x: unit, y: -unit)
            context.translateBy(x: -frame.canvas.minX, y: -frame.canvas.minY)
            context.concatenate(frame.transform)
            artwork.draw(frame, in: context)
            guard let bitmap = context.makeImage() else { continue }
            let rep = NSBitmapImageRep(cgImage: bitmap)
            rep.size = image.size
            image.addRepresentation(rep)
        }
        return image
    }
}

/// Coordinates follow the 24-unit, top-left SVG viewBox in copyfrost.html.
struct MenuIconFrame {
    let preset: MenuIconPreset
    let state: MenuBarIconState
    let activity: MenuBarController.Activity?
    let canvas: CGRect
    let transform: CGAffineTransform
    let badge: CGRect?
    let opacity: CGFloat
    let capturing: Bool

    static func isBow(_ preset: MenuIconPreset, _ activity: MenuBarController.Activity) -> Bool {
        preset == .fox && activity == .capture
    }

    init(preset: MenuIconPreset, state: MenuBarIconState, activity: MenuBarController.Activity?,
         phase: Double, reduceMotion: Bool) {
        self.preset = preset
        self.state = state
        self.activity = activity
        // Reserve the entire motion envelope. Fitting each frame separately cancels the scale pop.
        canvas = switch preset {
        case .fox: CGRect(x: -1.6, y: -2.85, width: 32.5, height: 32.5)
        case .paws: CGRect(x: -1.6, y: -1.6, width: 27.2, height: 27.2)
        case .clipboard: CGRect(x: -3, y: -4.5, width: 34, height: 34)
        }
        let t = reduceMotion || activity == nil ? 1 : CGFloat(min(1, max(0, phase)))
        transform = Self.motion(preset, activity, t)
        let capturing = activity == .capture || (activity == nil && state == .capturing)
        self.capturing = capturing
        let appear = Self.ease(t / 0.45)
        // Keep feedback visible even when the first frame is held.
        opacity = 0.75 + 0.25 * appear
        if (activity == nil && state == .idle) || (capturing && preset != .clipboard) {
            badge = nil
            return
        }
        let placement: (x: CGFloat, y: CGFloat, diameter: CGFloat)
        switch preset {
        case .fox: placement = (0.82, 0.83, 0.52)
        // The resting mark keeps its earlier size. The smaller action badge leaves a rim of the pad.
        case .paws: placement = activity == nil ? (0.50, 0.67, 0.28) : (0.50, 0.675, 0.25)
        case .clipboard where capturing: placement = (0.80, 0.18, 0.42)
        case .clipboard:
            let top = activity == nil && state.symbol.badge?.corner == .topTrailing
            placement = (0.81, top ? 0.25 : 0.75, 0.58)
        }
        let growth = t < 0.45 ? 0.5 + 0.6 * appear : 1.1 - 0.1 * Self.ease((t - 0.45) / 0.55)
        let side = 24 * placement.diameter * growth
        badge = CGRect(x: 24 * placement.x - side / 2, y: 24 * placement.y - side / 2,
                       width: side, height: side)
    }

    private static func motion(_ preset: MenuIconPreset, _ activity: MenuBarController.Activity?,
                               _ t: CGFloat) -> CGAffineTransform {
        guard let activity, t < 1 else { return .identity }
        if isBow(preset, activity) {
            // Turn about the nape so the muzzle reaches down while the neck stays planted.
            return CGAffineTransform(translationX: 7.92, y: 16.8)
                .rotated(by: bowAngle(t) * .pi / 180)
                .translatedBy(x: -7.92, y: -16.8)
        }
        let x: CGFloat = preset == .fox ? 9.6 : 12
        let y: CGFloat = preset == .fox ? 17.28 : 12
        let peak = t < 0.4 ? ease(t / 0.4) : 1 - ease((t - 0.4) / 0.6)
        var scale: CGFloat = 1
        var degrees: CGFloat = 0
        var shift: CGFloat = 0
        switch (preset, activity) {
        case (.fox, .copy), (.fox, .resume):
            let down = t < 0.28 ? ease(t / 0.28) : 1 - ease((t - 0.28) / 0.36)
            let up = t < 0.64 ? ease((t - 0.28) / 0.36) : 1 - ease((t - 0.64) / 0.36)
            degrees = 9 * down - 5 * up
            shift = 0.04 * down - 0.06 * up
        case (.paws, .capture), (.paws, .paste), (.paws, .pin):
            let start = 1 - ease(t / 0.45)
            let press = t < 0.45 ? ease(t / 0.45) : 1 - ease((t - 0.45) / 0.27)
            let rebound = t < 0.72 ? ease((t - 0.45) / 0.27) : 1 - ease((t - 0.72) / 0.28)
            scale = 1 + 0.12 * start - 0.10 * press + 0.04 * rebound
            shift = -0.12 * start + 0.05 * press - 0.02 * rebound
        case (_, .unlock), (_, .unpin): shift = -0.14 * peak
        default: scale = 1 + 0.22 * peak
        }
        return CGAffineTransform(translationX: x, y: y + 24 * shift)
            .rotated(by: degrees * .pi / 180).scaledBy(x: scale, y: scale)
            .translatedBy(x: -x, y: -y)
    }

    private static func bowAngle(_ t: CGFloat) -> CGFloat {
        let poses: [(time: CGFloat, degrees: CGFloat)] = [
            (0, 0), (0.13, -4), (0.44, 31), (0.54, 29), (0.86, -2), (1, 0)
        ]
        let next = poses.firstIndex { $0.time > 0 && $0.time >= t } ?? poses.count - 1
        let from = poses[next - 1], to = poses[next]
        return from.degrees + (to.degrees - from.degrees) * ease((t - from.time) / (to.time - from.time))
    }

    // CSS ease, cubic-bezier(.25, .1, .25, 1), applied between successive keyframes.
    private static func ease(_ progress: CGFloat) -> CGFloat {
        if progress <= 0 { return 0 }
        if progress >= 1 { return 1 }
        var low: CGFloat = 0
        var high: CGFloat = 1
        for _ in 0..<16 {
            let u = (low + high) / 2
            let x = 0.75 * u * (1 - u) + u * u * u
            if x < progress { low = u } else { high = u }
        }
        let u = (low + high) / 2
        return 0.3 * u * (1 - u) * (1 - u) + u * u * (3 - 2 * u)
    }
}
