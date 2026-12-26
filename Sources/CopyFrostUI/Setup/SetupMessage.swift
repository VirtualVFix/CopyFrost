// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI

/// One line that says what closing the guide did. It takes no clicks or focus and leaves by itself.
@MainActor
public final class SetupMessage {
    static let duration: Duration = .seconds(4)
    private(set) var window: NSPanel?
    private var expiry: Task<Void, Never>?

    public init() {}

    public func show(_ outcome: SetupOutcome, paused: Bool, historyFull: Bool) {
        dismiss()
        let text = outcome.message(paused: paused, historyFull: historyFull)
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        let host = NSHostingView(rootView: SetupMessageView(text: text))
        panel.contentView = host
        panel.setContentSize(host.fittingSize)
        CopyFrostAppearance.prepare(panel)
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: (screen.midX - panel.frame.width / 2).rounded(),
                                         y: (screen.maxY - panel.frame.height - 14).rounded()))
        }
        panel.orderFrontRegardless()
        window = panel
        NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested, userInfo: [
            .announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue
        ])
        expiry = Task { [weak self] in
            try? await Task.sleep(for: Self.duration)
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    public func dismiss() {
        expiry?.cancel()
        expiry = nil
        window?.close()
        window = nil
    }
}

private struct SetupMessageView: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(SetupStepMark.doneFill)
                .accessibilityHidden(true)
            Text(text).font(.system(size: 13, weight: .medium)).fixedSize()
        }
        .padding(.horizontal, 15).padding(.vertical, 10)
        .background { PaperNestFill(role: \.chrome) }
        .clipShape(RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color(nsColor: .separatorColor)))
    }
}
#endif
