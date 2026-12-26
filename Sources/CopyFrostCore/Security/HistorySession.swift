// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import os

/// The setup wait, pause and explicit lock have separate lifetimes. A settings reset must not clear a lock.
/// Only `CaptureTransitions` changes them, because both capture paths have to follow.
@MainActor
public final class HistorySession {
    /// What `resolveLaunch` found. Only `saving` lets the first copy in.
    public enum Launch: Equatable, Sendable { case saving, paused, awaitingSetup }

    static let lockKey = "ai.copyfrost.locked"
    nonisolated static let consentKey = "ai.copyfrost.captureConsent"
    nonisolated static let pauseKey = "ai.copyfrost.paused"
    static let setupKey = "ai.copyfrost.awaitingSetup"
    private let defaults: UserDefaults

    public private(set) var isLocked: Bool
    public private(set) var paused: Bool
    /// A new install saves nothing until setup is finished or skipped.
    public private(set) var awaitingSetup = false
    /// This launch is the first one on this Mac. Later launches that still wait for setup are not.
    public private(set) var isNewInstall = false
    private var resolved = false
    private let revision = OSAllocatedUnfairLock<UInt64>(initialState: 0)
    public var generation: UInt64 { revision.withLock { $0 } }

    public func commitPermission() -> @Sendable () -> Bool {
        let ticket = generation
        let allowed = !isLocked
        return { [revision] in allowed && revision.withLock { $0 == ticket } }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isLocked = Self.flag(defaults, Self.lockKey)
        paused = Self.flag(defaults, Self.pauseKey)
    }

    /// A stored value that is not a Bool reads as set, so a damaged lock or pause fails closed.
    private static func flag(_ defaults: UserDefaults, _ key: String) -> Bool {
        guard let saved = defaults.object(forKey: key) else { return false }
        return saved as? Bool ?? true
    }

    public var canCapture: Bool { resolved && !awaitingSetup && !paused && !isLocked }

    /// Call on every startup attempt, before the history file is created. Only an install with no
    /// settings, no history and no earlier answer waits for setup. An install that had saving off,
    /// never chose, or holds a value that cannot be read becomes paused, and Resume is the way back.
    /// The stored pair (on, paused) also keeps an older build from saving. The lock is never changed.
    @discardableResult
    public func resolveLaunch(hasSavedSettings: Bool, historyExists: Bool) -> Launch {
        let choice = defaults.object(forKey: Self.consentKey)
        let marker = defaults.object(forKey: Self.setupKey)
        paused = Self.flag(defaults, Self.pauseKey)
        isNewInstall = false
        if choice as? Bool == true {
            awaitingSetup = false
        } else if choice == nil, (marker as? Bool) == true || (marker == nil && !hasSavedSettings && !historyExists) {
            awaitingSetup = true
            isNewInstall = marker == nil
            defaults.set(true, forKey: Self.setupKey)
        } else {
            awaitingSetup = false
            paused = true
            // The pause goes first: a crash after "on" alone would start saving at the next launch.
            defaults.set(true, forKey: Self.pauseKey)
            defaults.set(true, forKey: Self.consentKey)
        }
        if !awaitingSetup { defaults.removeObject(forKey: Self.setupKey) }
        if paused { defaults.set(true, forKey: Self.pauseKey) }
        resolved = true
        invalidate()
        return awaitingSetup ? .awaitingSetup : paused ? .paused : .saving
    }

    /// Finish and Skip end the wait of a new install. A pause or a lock stays as it is.
    func completeSetup() {
        guard awaitingSetup else { return }
        awaitingSetup = false
        defaults.set(true, forKey: Self.consentKey)
        defaults.removeObject(forKey: Self.setupKey)
        invalidate()
    }

    func togglePause() {
        paused.toggle()
        defaults.set(paused, forKey: Self.pauseKey)
        invalidate()
    }

    func lock() {
        isLocked = true
        defaults.set(true, forKey: Self.lockKey)
        invalidate()
    }

    func didAuthenticate() {
        isLocked = false
        defaults.set(false, forKey: Self.lockKey)
        invalidate()
    }

    public func invalidate() {
        revision.withLock { $0 &+= 1 }
    }

    public func permitsDelivery(_ ticket: UInt64) -> Bool {
        !isLocked && ticket == generation && !Task.isCancelled
    }
}

public enum SetupReminder: Equatable, Sendable {
    /// Finish or Skip is still ahead. This one has no Dismiss, because dismissing finishes setup.
    case unfinished
    case skipped
}

public extension HistorySession {
    /// A waiting install always has a reminder, whatever the saved guide state says.
    func setupReminder(for state: CopyFrostSetupState) -> SetupReminder? {
        if awaitingSetup || state == .pending { return .unfinished }
        return state == .skipped ? .skipped : nil
    }
}

public extension AppSettings {
    func changesCapturePolicy(from old: AppSettings) -> Bool {
        captureMediaEnabled != old.captureMediaEnabled
            || deniedBundleIDs != old.deniedBundleIDs || watchedFolders != old.watchedFolders
            || screenshotAutoCaptureEnabled != old.screenshotAutoCaptureEnabled
            || watchFolderVideos != old.watchFolderVideos || watchedVideoFolders != old.watchedVideoFolders
            || captureClipboardImages != old.captureClipboardImages || ocrImageText != old.ocrImageText
            || captureVideo != old.captureVideo || captureFiles != old.captureFiles
            || captureAudio != old.captureAudio || proxyPolicy != old.proxyPolicy
            || maxImageBytes != old.maxImageBytes || maxInlineTextBytes != old.maxInlineTextBytes
            || maxItems != old.maxItems || categoryTTLs != old.categoryTTLs || secretMaskStyle != old.secretMaskStyle
    }

    func weakensProtection(from old: AppSettings) -> Bool {
        (old.requireTouchIDOnOpen && !requireTouchIDOnOpen)
            || (old.requireTouchIDForCredentials && !requireTouchIDForCredentials)
            || (old.maskWhileRecording && !maskWhileRecording)
            || (old.recordingMode.requestsExclusion && !recordingMode.requestsExclusion)
            || (old.lockOnScreenLock && !lockOnScreenLock)
            || (old.credentialRevealPolicy == .everyTime && credentialRevealPolicy == .onceUntilLock)
            || (old.idleLockSeconds > 0 && (idleLockSeconds == 0 || idleLockSeconds > old.idleLockSeconds))
            || (old.secretMaskStyle != secretMaskStyle && secretMaskStyle != .hideAll)
    }
}
