// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

/// What the "File saved" panel says. A protected record's file is not named.
public struct FileSavedSummary: Equatable, Sendable {
    public let name: String
    public let note: String

    public init(destination: URL, protected: Bool) {
        name = protected ? String(localized: "Protected copy") : destination.lastPathComponent
        let folder = FileManager.default.displayName(atPath: destination.deletingLastPathComponent().path)
        note = String(localized: "Saved in \(folder). The History record stays in place.")
    }
}

private struct FileSavedView: View {
    let summary: FileSavedSummary
    let done: () -> Void
    let again: () -> Void
    @Environment(\.paperNestPalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("File saved")
                    .font(.system(size: 16, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                close
            }
            .frame(height: 21)
            .padding(.top, 13).padding(.bottom, 11)
            .padding(.leading, 20).padding(.trailing, 16)
            VStack(spacing: 13) {
                ReviewTile(symbol: "checkmark", tint: Color(red: 22/255, green: 159/255, blue: 103/255),
                           font: .system(size: 20, weight: .bold))
                Text(verbatim: summary.name)
                    .font(.system(size: 18, weight: .semibold))
                    .tracking(-0.35)
                    .accessibilityAddTraits(.isHeader)
                Text(summary.note)
                    .font(.system(size: 13))
                    .lineSpacing(3)
                    .padding(.vertical, 1.5)
                    .modifier(PaperNestForeground(role: \.dim))
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 37)
            .frame(maxWidth: .infinity, minHeight: 204)
            .padding(.top, 4).padding(.bottom, 18)
            ReviewFooter {
                Button(action: again) {
                    Text("Save another copy").font(.system(size: 12, weight: .medium))
                        .modifier(PaperNestForeground(role: \.link))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("export.saved.again")
                Spacer()
                Button("Done", action: done)
                    .buttonStyle(ReviewButtonStyle(primary: true, minWidth: 76))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("export.saved.done")
            }
        }
        .frame(width: 496)
        .fixedSize(horizontal: false, vertical: true)
        .background { PaperNestFill(role: \.plate) }
        .accessibilityElement(children: .contain)
        .background(ProtectedWindowAttachment())
        // The panel is its own window, so no root hands it the chosen appearance.
        .paperNestAppearance(CopyFrostAppearance.shared.selected ?? .system)
    }

    // Done takes Return, so Escape belongs to this button.
    private var close: some View {
        Button(action: done) {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .semibold))
                .modifier(PaperNestForeground(role: \.dim))
                .frame(width: 21, height: 21)
                .background { Circle().fill(palette.subtle) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel("Close")
        .accessibilityIdentifier("export.saved.close")
    }
}

/// A sheet on History, or a window of its own after a save from the status menu.
@MainActor
public final class FileSavedPanel {
    private var window: NSWindow?
    private var closed: (@MainActor (NSWindow) -> Void)?

    public init() {}

    public var isOpen: Bool { window != nil }

    /// `again` runs after the panel has closed, so the new export meets no open dialog.
    @discardableResult
    public func show(_ summary: FileSavedSummary, on parent: NSWindow?,
                     again: @escaping @MainActor () -> Void,
                     closed: @escaping @MainActor (NSWindow) -> Void = { _ in }) -> NSWindow {
        close()
        let view = FileSavedView(summary: summary, done: { [weak self] in self?.close() }, again: { [weak self] in
            // A lock may have closed the panel before a queued click arrives.
            guard let self, isOpen else { return }
            close()
            again()
        })
        let host = NSHostingController(rootView: view)
        host.safeAreaRegions = []
        let sheet = NSWindow(contentViewController: host)
        sheet.styleMask = [.titled, .fullSizeContentView]
        sheet.title = String(localized: "File saved")
        sheet.titleVisibility = .hidden
        sheet.titlebarAppearsTransparent = true
        sheet.isMovableByWindowBackground = true
        sheet.isReleasedWhenClosed = false
        // AppKit otherwise refuses Quit behind the sheet without asking the app.
        sheet.preventsApplicationTerminationWhenModal = false
        sheet.setAccessibilityIdentifier("export.saved")
        window = sheet
        self.closed = closed
        CopyFrostAppearance.prepare(sheet)
        if let parent, parent.isVisible {
            parent.beginSheet(sheet)
            sheet.makeKey()
        } else {
            sheet.center()
            NSApp.activate()
            sheet.makeKeyAndOrderFront(nil)
        }
        return sheet
    }

    /// Lock, masking and History closing end it through here too.
    public func close() {
        guard let window else { return }
        self.window = nil
        window.sheetParent?.endSheet(window)
        window.orderOut(nil)
        window.contentViewController = nil
        let notify = closed
        closed = nil
        notify?(window)
    }
}
#endif
