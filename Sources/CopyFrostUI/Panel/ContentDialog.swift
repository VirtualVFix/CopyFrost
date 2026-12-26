// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit

/// Dialogs of the whole app that name a record, file or folder. The owner cancels them when it has to
/// hide content. A cancelled dialog answers `.cancel`, also when the user had just confirmed it.
@MainActor
public final class ContentDialog {
    private var open: [Dialog] = []

    public init() {}

    public func run(_ alert: NSAlert) async -> NSApplication.ModalResponse {
        await run(Dialog {
            // Only the dialog in front can be ended. A covered one is hidden until its turn comes.
            guard NSApp.modalWindow === alert.window else { alert.window.orderOut(nil); return }
            Self.endModal()
        }) { alert.runModal() }
    }

    public func run(_ panel: NSSavePanel) async -> NSApplication.ModalResponse {
        await run(Dialog { panel.cancel(nil) }) { panel.runModal() }
    }

    public func cancel() {
        for dialog in open { dialog.cancel() }
    }

    /// Runs a modal loop without holding up the main actor. A loop that starts inside a task keeps the main
    /// queue, so the expiry purge, the idle lock and the index wipe would all wait for the user's answer.
    public static func modal(
        _ body: @escaping @MainActor () -> NSApplication.ModalResponse
    ) async -> NSApplication.ModalResponse {
        await withCheckedContinuation { answer in
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated { answer.resume(returning: body()) }
            }
        }
    }

    func run(_ dialog: Dialog, body: @escaping @MainActor () -> NSApplication.ModalResponse) async
        -> NSApplication.ModalResponse {
        guard !Task.isCancelled else { return .cancel }
        open.append(dialog)
        defer { open.removeAll { $0 === dialog } }
        return await withTaskCancellationHandler {
            let answer = await Self.modal { dialog.run(body) }
            return dialog.cancelled ? .cancel : answer
        } onCancel: {
            Task { @MainActor in dialog.cancel() }
        }
    }

    /// `abortModal` is documented to raise, which would skip the rest of a lock.
    private static func endModal() {
        NSApp.stopModal(withCode: .cancel)
        // The loop looks at the code only after an event.
        guard let wake = NSEvent.otherEvent(with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0,
                                            windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0) else { return }
        NSApp.postEvent(wake, atStart: true)
    }

    @MainActor
    final class Dialog {
        private let close: @MainActor () -> Void
        private var running = false
        private(set) var cancelled = false

        init(close: @escaping @MainActor () -> Void) { self.close = close }

        func run(_ body: @MainActor () -> NSApplication.ModalResponse) -> NSApplication.ModalResponse {
            guard !cancelled else { return .cancel }
            running = true
            defer { running = false }
            return body()
        }

        func cancel() {
            guard !cancelled else { return }
            cancelled = true
            guard running else { return }
            close()
            Task { [self] in
                while running {
                    try? await Task.sleep(for: .milliseconds(50))
                    if running { close() }
                }
            }
        }
    }
}
#endif
