// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import AppKit
import SwiftUI

struct HistoryDivider: NSViewRepresentable {
    struct Drag {
        let startX: CGFloat
        let startWidth: CGFloat
        var currentX: CGFloat

        // The surface moves during layout, so both positions must stay in window coordinates.
        var width: CGFloat { startWidth + (currentX - startX) }
    }

    let width: CGFloat
    @Binding var drag: Drag?
    let commit: (CGFloat) -> Void

    func makeNSView(context: Context) -> Surface { Surface(frame: .zero) }

    func updateNSView(_ view: Surface, context: Context) {
        view.divider = self
    }

    final class Surface: NSView {
        var divider: HistoryDivider?

        // The rest of the panel remains movable by its background.
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .resizeLeftRight)
        }

        override func mouseDown(with event: NSEvent) {
            guard let divider else { return }
            let x = event.locationInWindow.x
            divider.drag = Drag(startX: x, startWidth: divider.width, currentX: x)
        }

        override func mouseDragged(with event: NSEvent) {
            divider?.drag?.currentX = event.locationInWindow.x
        }

        override func mouseUp(with event: NSEvent) {
            guard let divider, var drag = divider.drag else { return }
            drag.currentX = event.locationInWindow.x
            divider.drag = nil
            divider.commit(drag.width)
        }

        override func cancelOperation(_ sender: Any?) {
            divider?.drag = nil
        }
    }
}
#endif
