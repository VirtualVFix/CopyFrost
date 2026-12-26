// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI
import XCTest

/// A view laid out in an off-screen light window, after its size reports have settled.
@MainActor
struct LaidOutView {
    let host: NSView
    private let window: NSWindow

    init<V: View>(_ view: V, size: CGSize? = nil) {
        _ = NSApplication.shared
        let host = NSHostingView(rootView: view.environment(\.colorScheme, .light))
        host.appearance = NSAppearance(named: .aqua)
        window = NSWindow(contentRect: NSRect(origin: .zero, size: size ?? host.fittingSize),
                          styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.host = host
        for _ in 0..<6 {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            window.setContentSize(size ?? host.fittingSize)
        }
        host.layoutSubtreeIfNeeded()
    }

    /// The scroll view that holds the other ones.
    func outerScroll() throws -> NSScrollView {
        func scrolls(in view: NSView) -> [NSScrollView] {
            (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap { scrolls(in: $0) }
        }
        return try XCTUnwrap(scrolls(in: host).first)
    }

    func bitmap() throws -> NSBitmapImageRep {
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return bitmap
    }

    func close() { window.contentView = nil }
}

extension NSBitmapImageRep {
    /// Red, green and blue in sRGB, from 0 to 255, at a point measured from the top left.
    func rgb(_ x: CGFloat, _ y: CGFloat, width: CGFloat) throws -> [Int] {
        let scale = CGFloat(pixelsWide) / width
        let color = try XCTUnwrap(colorAt(x: Int(x * scale), y: Int(y * scale))?.usingColorSpace(.sRGB))
        return [color.redComponent, color.greenComponent, color.blueComponent].map { Int(($0 * 255).rounded()) }
    }
}
