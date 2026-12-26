// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation
import CopyFrostCore

struct MenuIconArtwork {
    let dark: Bool

    private var ink: CGColor { color(dark ? 0xf2f7ff : 0x192537) }
    private var paper: CGColor { color(dark ? 0x0e1620 : 0xf4f7fb) }
    private var green: CGColor { color(0x20ba5b) }
    private var blue: CGColor { color(dark ? 0x8bceff : 0x105da7) }
    private var amber: CGColor { color(dark ? 0xffbc5f : 0xbc6400) }
    private var red: CGColor { color(dark ? 0xff6961 : 0xd52224) }

    private func color(_ rgb: UInt32) -> CGColor {
        CGColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    func draw(_ frame: MenuIconFrame, in c: CGContext) {
        c.setFillColor(ink)
        c.setStrokeColor(ink)
        c.setLineJoin(.round)
        c.setLineCap(.round)
        switch frame.preset {
        case .fox: fox(c, capturing: frame.capturing)
        case .paws: paws(c, capturing: frame.capturing)
        case .clipboard: clipboard(c)
        }
        guard let badge = frame.badge else { return }
        c.setAlpha(frame.opacity)
        c.beginTransparencyLayer(auxiliaryInfo: nil)
        c.setFillColor(paper)
        c.fillEllipse(in: badge)
        if frame.capturing {
            c.setFillColor(green)
            c.fillEllipse(in: badge.insetBy(dx: badge.width * 0.14, dy: badge.height * 0.14))
        } else {
            let unit = badge.width * 0.95 / 24
            c.translateBy(x: badge.midX, y: badge.midY)
            c.scaleBy(x: unit, y: unit)
            c.translateBy(x: -12, y: -12)
            if let activity = frame.activity {
                action(activity, in: c)
            } else {
                steady(frame.state, in: c)
            }
        }
        c.endTransparencyLayer()
    }

    private func fox(_ c: CGContext, capturing: Bool) {
        let eye = CGMutablePath()
        eye.move(to: CGPoint(x: 12.5, y: 10))
        eye.addCurve(to: CGPoint(x: 16.6, y: 12.1), control1: CGPoint(x: 13.6, y: 11.9),
                     control2: CGPoint(x: 14.8, y: 12.1))
        eye.addCurve(to: CGPoint(x: 12.5, y: 10), control1: CGPoint(x: 15.5, y: 10.4),
                     control2: CGPoint(x: 14.3, y: 10))
        eye.closeSubpath()
        c.addLines(between: [
            CGPoint(x: 1.5, y: 15.8), CGPoint(x: 5.2, y: 9), CGPoint(x: 7, y: 1.1),
            CGPoint(x: 12, y: 6), CGPoint(x: 15.2, y: 4), CGPoint(x: 15.1, y: 8.1),
            CGPoint(x: 17.9, y: 10.9), CGPoint(x: 22.8, y: 12.7)
        ])
        c.addCurve(to: CGPoint(x: 17.9, y: 15.8), control1: CGPoint(x: 22.6, y: 14.6),
                   control2: CGPoint(x: 20.7, y: 15.5))
        c.addLine(to: CGPoint(x: 12.1, y: 16.2))
        c.addLine(to: CGPoint(x: 3, y: 20.5))
        c.addLine(to: CGPoint(x: 5.7, y: 14.9))
        c.closePath()
        c.addLines(between: [CGPoint(x: 7.7, y: 4.1), CGPoint(x: 6.9, y: 9.9), CGPoint(x: 10.5, y: 7.1)])
        c.closePath()
        c.addPath(eye)
        c.fillPath(using: .evenOdd)
        c.addLines(between: [CGPoint(x: 3.3, y: 22.9), CGPoint(x: 11.9, y: 18.7), CGPoint(x: 10.6, y: 20.8)])
        c.fillPath()
        if capturing {
            c.setFillColor(green)
            c.setStrokeColor(green)
            c.setLineWidth(0.8)
            c.addPath(eye)
            c.drawPath(using: .fillStroke)
        }
    }

    private func paws(_ c: CGContext, capturing: Bool) {
        c.setFillColor(capturing ? green : ink)
        for sign: CGFloat in [-1, 1] {
            c.fillEllipse(in: CGRect(x: 12 + sign * 2.7 - 2.2, y: 2.7, width: 4.4, height: 6.6))
            c.saveGState()
            c.translateBy(x: 12 + sign * 7.7, y: 10)
            c.rotate(by: sign * 23 * .pi / 180)
            c.fillEllipse(in: CGRect(x: -2.1, y: -3, width: 4.2, height: 6))
            c.restoreGState()
        }
        c.setFillColor(ink)
        c.move(to: CGPoint(x: 12, y: 11))
        c.addCurve(to: CGPoint(x: 5, y: 18), control1: CGPoint(x: 9.5, y: 11), control2: CGPoint(x: 5, y: 15.7))
        c.addCurve(to: CGPoint(x: 12, y: 20), control1: CGPoint(x: 5, y: 22), control2: CGPoint(x: 9.3, y: 20.7))
        c.addCurve(to: CGPoint(x: 19, y: 18), control1: CGPoint(x: 14.7, y: 20.7), control2: CGPoint(x: 19, y: 22))
        c.addCurve(to: CGPoint(x: 12, y: 11), control1: CGPoint(x: 19, y: 15.7), control2: CGPoint(x: 14.5, y: 11))
        c.fillPath()
    }

    private func rounded(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: width, height: height),
               cornerWidth: r, cornerHeight: r, transform: nil)
    }

    private func clipboard(_ c: CGContext) {
        c.addPath(rounded(6, 4, 12, 17, 2.5))
        c.setLineWidth(1.7)
        c.strokePath()
        c.addPath(rounded(9, 2.5, 6, 3.2, 1.4))
        c.fillPath()
        c.setLineWidth(1.5)
        for y: CGFloat in [11, 14.5] {
            c.move(to: CGPoint(x: 9.5, y: y))
            c.addLine(to: CGPoint(x: 14.5, y: y))
        }
        c.strokePath()
    }

    private func action(_ action: MenuBarController.Activity, in c: CGContext) {
        let tint: CGColor = switch action {
        case .pin, .unpin: color(dark ? 0xa5ddff : 0x145581)
        case .warning: amber
        default: blue
        }
        c.setFillColor(tint)
        c.setStrokeColor(tint)
        // Keep fine strokes legible on a 1x status item.
        let minimum = min(3, 0.65 / hypot(c.ctm.a, c.ctm.b))
        c.setLineWidth(max(1.6, minimum))
        switch action {
        case .capture: break
        case .paste:
            c.move(to: CGPoint(x: 19, y: 6))
            c.addArc(tangent1End: CGPoint(x: 19, y: 14), tangent2End: CGPoint(x: 6, y: 14), radius: 3)
            c.addLine(to: CGPoint(x: 6, y: 14))
            c.addLines(between: [CGPoint(x: 9, y: 11), CGPoint(x: 6, y: 14), CGPoint(x: 9, y: 17)])
            c.setLineWidth(max(1.7, minimum))
            c.strokePath()
        case .copy:
            c.addPath(rounded(8, 8, 12, 12, 2))
            c.move(to: CGPoint(x: 16, y: 8))
            c.addArc(tangent1End: CGPoint(x: 16, y: 4), tangent2End: CGPoint(x: 4, y: 4), radius: 2)
            c.addArc(tangent1End: CGPoint(x: 4, y: 4), tangent2End: CGPoint(x: 4, y: 16), radius: 2)
            c.addArc(tangent1End: CGPoint(x: 4, y: 16), tangent2End: CGPoint(x: 8, y: 16), radius: 2)
            c.addLine(to: CGPoint(x: 8, y: 16))
            c.strokePath()
        case .pin, .unpin:
            c.addLines(between: [
                CGPoint(x: 14.5, y: 3.5), CGPoint(x: 20.5, y: 9.5), CGPoint(x: 17.5, y: 10.5),
                CGPoint(x: 14.3, y: 13.7), CGPoint(x: 14.9, y: 18), CGPoint(x: 12.9, y: 20),
                CGPoint(x: 9.6, y: 14.7), CGPoint(x: 5.3, y: 16.2), CGPoint(x: 13, y: 8.7),
                CGPoint(x: 12, y: 5.5)
            ])
            c.fillPath()
            if action == .unpin {
                c.setLineCap(.butt)
                c.setLineWidth(max(2.5, minimum))
                c.strokeLineSegments(between: [CGPoint(x: 3, y: 3), CGPoint(x: 21, y: 21)])
            }
        case .delete:
            c.move(to: CGPoint(x: 5, y: 7))
            c.addLine(to: CGPoint(x: 19, y: 7))
            c.move(to: CGPoint(x: 9, y: 7))
            c.addArc(tangent1End: CGPoint(x: 9, y: 4), tangent2End: CGPoint(x: 15, y: 4), radius: 1.5)
            c.addArc(tangent1End: CGPoint(x: 15, y: 4), tangent2End: CGPoint(x: 15, y: 7), radius: 1.5)
            c.addLine(to: CGPoint(x: 15, y: 7))
            c.move(to: CGPoint(x: 7, y: 7))
            c.addLine(to: CGPoint(x: 8, y: 19.5))
            c.addArc(tangent1End: CGPoint(x: 8, y: 21), tangent2End: CGPoint(x: 16, y: 21), radius: 1.5)
            c.addArc(tangent1End: CGPoint(x: 16, y: 21), tangent2End: CGPoint(x: 16, y: 19.5), radius: 1.5)
            c.addLine(to: CGPoint(x: 17, y: 7))
            c.strokePath()
        case .lock, .unlock: lock(c, open: action == .unlock, minimum: minimum)
        case .pause: pause(c)
        case .resume:
            c.addLines(between: [CGPoint(x: 6, y: 4), CGPoint(x: 20, y: 12), CGPoint(x: 6, y: 20)])
            c.fillPath()
        case .warning:
            triangle(c)
            c.setLineWidth(max(1.7, minimum))
            c.strokePath()
            c.setLineWidth(max(1.8, minimum))
            c.strokeLineSegments(between: [CGPoint(x: 12, y: 10), CGPoint(x: 12, y: 14.2)])
            c.fillEllipse(in: CGRect(x: 10.95, y: 15.75, width: 2.1, height: 2.1))
        }
    }

    private func triangle(_ c: CGContext) {
        c.addLines(between: [CGPoint(x: 12, y: 4), CGPoint(x: 21, y: 19), CGPoint(x: 3, y: 19)])
        c.closePath()
    }

    private func pause(_ c: CGContext) {
        c.setLineCap(.butt)
        c.setLineWidth(4)
        c.strokeLineSegments(between: [CGPoint(x: 8, y: 5), CGPoint(x: 8, y: 19),
                                       CGPoint(x: 16, y: 5), CGPoint(x: 16, y: 19)])
    }

    private func lock(_ c: CGContext, open: Bool, minimum: CGFloat) {
        c.setLineWidth(max(open ? 2 : 1.6, minimum))
        c.setLineCap(.butt)
        c.addPath(rounded(5.5, 10.5, 13, open ? 10 : 9.5, 2.4))
        c.move(to: CGPoint(x: 8, y: open ? 11 : 10.5))
        c.addArc(center: CGPoint(x: 12, y: open ? 7 : 8), radius: 4,
                 startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
        if open {
            c.move(to: CGPoint(x: 12, y: 14))
            c.addLine(to: CGPoint(x: 12, y: 17))
        } else {
            c.addLine(to: CGPoint(x: 16, y: 10.5))
        }
        c.strokePath()
        if !open { c.fillEllipse(in: CGRect(x: 10.7, y: 13.7, width: 2.6, height: 2.6)) }
    }

    private func steady(_ state: MenuBarIconState, in c: CGContext) {
        c.setFillColor(ink)
        c.setStrokeColor(ink)
        c.setLineWidth(2.5)
        switch state {
        case .idle, .capturing: break
        case .paused: pause(c)
        case .locked: lock(c, open: false, minimum: 2.5)
        case .recording:
            c.setFillColor(red)
            c.fillEllipse(in: CGRect(x: 4, y: 4, width: 16, height: 16))
        case .masked:
            c.move(to: CGPoint(x: 2, y: 12))
            c.addQuadCurve(to: CGPoint(x: 22, y: 12), control: CGPoint(x: 12, y: -1))
            c.addQuadCurve(to: CGPoint(x: 2, y: 12), control: CGPoint(x: 12, y: 25))
            c.strokePath()
            c.fillEllipse(in: CGRect(x: 9, y: 9, width: 6, height: 6))
            c.strokeLineSegments(between: [CGPoint(x: 4, y: 4), CGPoint(x: 20, y: 20)])
        case .noticeAdvisory, .noticePermission:
            if state == .noticePermission {
                c.setFillColor(red)
                triangle(c)
                c.fillPath()
            } else {
                c.setFillColor(amber)
                c.fillEllipse(in: CGRect(x: 3, y: 3, width: 18, height: 18))
            }
            c.setStrokeColor(paper)
            c.setFillColor(paper)
            c.strokeLineSegments(between: [CGPoint(x: 12, y: 10), CGPoint(x: 12, y: 13)])
            c.fillEllipse(in: CGRect(x: 10.7, y: 15.2, width: 2.6, height: 2.6))
        case .updateAvailable:
            c.setFillColor(color(dark ? 0x9996ff : 0x5856d6))
            c.addLines(between: [CGPoint(x: 12, y: 1), CGPoint(x: 15, y: 9), CGPoint(x: 23, y: 12),
                                 CGPoint(x: 15, y: 15), CGPoint(x: 12, y: 23), CGPoint(x: 9, y: 15),
                                 CGPoint(x: 1, y: 12), CGPoint(x: 9, y: 9)])
            c.fillPath()
        case .syncBusy:
            c.setStrokeColor(blue)
            for _ in 0..<2 {
                c.addArc(center: CGPoint(x: 12, y: 12), radius: 8, startAngle: .pi, endAngle: 1.85 * .pi,
                         clockwise: false)
                c.addLines(between: [CGPoint(x: 19, y: 4), CGPoint(x: 19, y: 9), CGPoint(x: 14, y: 9)])
                c.strokePath()
                c.translateBy(x: 24, y: 24)
                c.rotate(by: .pi)
            }
        }
    }
}
