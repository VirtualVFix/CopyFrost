// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import os

/// Consent, pause and explicit lock have separate lifetimes. A settings reset must not clear a lock.
@MainActor
public final class HistorySession {
    static let lockKey = "ai.copynest.locked"
    static let consentKey = "ai.copynest.captureConsent"
    private static let pauseKey = "ai.copynest.paused"
    private let defaults: UserDefaults

    public private(set) var isLocked: Bool
    public private(set) var captureEnabled: Bool
    public private(set) var paused: Bool
    private let revision = OSAllocatedUnfairLock<UInt64>(initialState: 0)
    public var generation: UInt64 { revision.withLock { $0 } }

    public func commitPermission() -> @Sendable () -> Bool {
        let ticket = generation
        let allowed = !isLocked
        return { [revision] in allowed && revision.withLock { $0 == ticket } }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.object(forKey: Self.lockKey)
        isLocked = saved == nil ? false : (saved as? Bool ?? true)
        captureEnabled = defaults.object(forKey: Self.consentKey) as? Bool ?? false
        paused = defaults.object(forKey: Self.pauseKey) as? Bool ?? false
    }

    public var canCapture: Bool { captureEnabled && !paused && !isLocked }

    public func enableCapture() {
        setCaptureEnabled(true)
    }

    public func setCaptureEnabled(_ enabled: Bool) {
        guard !isLocked, captureEnabled != enabled else { return }
        captureEnabled = enabled
        defaults.set(enabled, forKey: Self.consentKey)
        invalidate()
    }

    public func togglePause() {
        guard captureEnabled else { return }
        paused.toggle()
        defaults.set(paused, forKey: Self.pauseKey)
        invalidate()
    }

    public func lock() {
        isLocked = true
        defaults.set(true, forKey: Self.lockKey)
        invalidate()
    }

    public func didAuthenticate() {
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

public extension AppSettings {
    func changesCapturePolicy(from old: AppSettings) -> Bool {
        captureMediaEnabled != old.captureMediaEnabled
            || deniedBundleIDs != old.deniedBundleIDs || watchedFolders != old.watchedFolders
            || screenshotAutoCaptureEnabled != old.screenshotAutoCaptureEnabled
            || watchFolderVideos != old.watchFolderVideos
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
