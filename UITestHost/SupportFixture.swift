// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import CopyFrostCore
import CopyFrostUI
import SwiftUI

/// Opens the production Help windows with a synthetic activity log.
@MainActor
enum SupportFixture {
    private static let windows: SupportWindows = {
        let windows = SupportWindows { _ in }
        windows.loadLog = {
            let start = Date(timeIntervalSince1970: 1_766_570_400)
            return SupportLog(entries: [
                LogEntry(timestamp: start, level: .info, category: "settings", source: .app,
                         message: "Hidden fixture folder opened"),
                LogEntry(timestamp: start.addingTimeInterval(9), level: .info, category: "history", source: .app,
                         message: "Hidden fixture layout"),
                LogEntry(timestamp: start.addingTimeInterval(10), level: .warning, category: "capture", source: .app,
                         message: "Hidden fixture preview")
            ])
        }
        return windows
    }()

    static func window() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: List()))
        window.title = "Help fixture"
        window.setAccessibilityIdentifier("fixture.support")
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(NSPoint(x: 20, y: 40))
        return window
    }

    private struct List: View {
        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(HelpMenu.entries().filter { $0 != .separator }, id: \.self) { entry in
                    Button(entry.title) {
                        switch entry {
                        case .page(let page): windows.show(page)
                        case .form(let form): windows.show(form)
                        case .source, .about, .separator: break
                        }
                    }
                }
            }
            .padding(16)
        }
    }
}
#endif
