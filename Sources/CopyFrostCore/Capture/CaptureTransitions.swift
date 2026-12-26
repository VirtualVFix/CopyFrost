// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import Foundation

/// The parts a transition stops and starts, as the tests replace them.
public protocol CaptureAdmitting: Sendable {
    @discardableResult nonisolated func invalidatePendingCaptures() -> UUID
    @discardableResult func setSuspended(_ suspended: Bool, transition: UUID?) async -> Bool
    func updateTransformConfig(_ config: TransformConfig) async
}

public protocol ClipboardWatching: Sendable {
    func setPaused(_ paused: Bool) async
    func updateSettings(_ settings: AppSettings) async
    func start(tick: @escaping PasteboardPoller.Tick) async
}

public protocol FolderWatching: Sendable {
    func setPaused(_ paused: Bool) async
    func updateSettings(_ settings: AppSettings) async
    func start() async
}

extension CaptureCoordinator: CaptureAdmitting {}
extension PasteboardPoller: ClipboardWatching {}
extension ScreenshotWatcher: FolderWatching {}

/// Changes who may capture and carries the change to both capture paths. A lock, a pause and the end of
/// setup exist only here outside this module, so the app cannot change the session and leave a path running.
@MainActor
public final class CaptureTransitions {
    public struct Policy: Sendable {
        let settings: AppSettings
        let transforms: TransformConfig
        let historyFull: Bool

        public init(settings: AppSettings, transforms: TransformConfig, historyFull: Bool) {
            self.settings = settings
            self.transforms = transforms
            self.historyFull = historyFull
        }
    }

    public struct Parts {
        let coordinator: any CaptureAdmitting
        let clipboard: any ClipboardWatching
        let folders: any FolderWatching
        let tick: PasteboardPoller.Tick

        public init(coordinator: any CaptureAdmitting, clipboard: any ClipboardWatching,
                    folders: any FolderWatching, tick: @escaping PasteboardPoller.Tick) {
            self.coordinator = coordinator
            self.clipboard = clipboard
            self.folders = folders
            self.tick = tick
        }
    }

    private let session: HistorySession
    private let policy: @MainActor () -> Policy
    private let parts: @MainActor () -> Parts?
    private(set) var current: Task<Void, Never>?

    /// `parts` is nil until the history is open. A transition asked for before that changes nothing.
    public init(session: HistorySession, policy: @escaping @MainActor () -> Policy,
                parts: @escaping @MainActor () -> Parts?) {
        self.session = session
        self.policy = policy
        self.parts = parts
    }

    public func lock() {
        session.lock()
        schedule(rebaseline: true)
    }

    public func unlock() {
        session.didAuthenticate()
        schedule(rebaseline: true)
    }

    public func togglePause() {
        session.togglePause()
        schedule(rebaseline: true)
    }

    /// The session is written before `save`, so a crash in between reopens the guide instead of hiding the
    /// wait. Capture starts after it, with the saved settings.
    public func completeSetup(saving save: () -> Void) {
        let starting = session.awaitingSetup
        session.completeSetup()
        save()
        guard starting else { return }
        schedule(rebaseline: true)
    }

    // Serialize the two producers so a fast resume cannot overtake the preceding pause.
    public func schedule(rebaseline: Bool, beforeUpdate: @escaping @MainActor () async -> Void = {}) {
        let prior = current
        let asked = policy()
        let suspended = asked.historyFull || !session.canCapture
        let transition = suspended || rebaseline ? parts()?.coordinator.invalidatePendingCaptures() : nil
        current = Task { [weak self] in
            await prior?.value
            guard let self, let live = self.parts() else { return }
            if let transition {
                await live.coordinator.setSuspended(true, transition: transition)
                await live.clipboard.setPaused(true)
                await live.folders.setPaused(true)
            }
            await beforeUpdate()
            await live.coordinator.updateTransformConfig(asked.transforms)
            await live.clipboard.updateSettings(asked.settings)
            await live.folders.updateSettings(asked.settings.forFolderWatcher(
                canCapture: session.canCapture, historyFull: policy().historyFull, suspended: suspended
            ))
            guard !suspended, mayCapture else { return }
            await live.folders.start()
            if rebaseline {
                guard let transition, mayCapture,
                      await live.coordinator.setSuspended(false, transition: transition) else { return }
                await live.folders.setPaused(false)
                await live.clipboard.setPaused(false)
                await live.clipboard.start(tick: live.tick)
            }
        }
    }

    private var mayCapture: Bool { !policy().historyFull && session.canCapture }
}
#endif
