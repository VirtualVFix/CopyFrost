// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import CoreGraphics
import Foundation

@MainActor
public final class ScreenRecordingDetector: ObservableObject {
    @Published public private(set) var isRecording: Bool = false
    private var timer: Timer?
    private let preflight: () -> Bool
    private let request: () -> Bool
    private let windowListProvider: () -> [[String: Any]]

    public init(
        preflight: @escaping () -> Bool = { CGPreflightScreenCaptureAccess() },
        request: @escaping () -> Bool = { CGRequestScreenCaptureAccess() },
        windowListProvider: @escaping () -> [[String: Any]] = { ScreenRecordingDetector.fetchWindowList() }
    ) {
        self.preflight = preflight
        self.request = request
        self.windowListProvider = windowListProvider
    }

    /// Whether Screen Recording is granted, read with NO prompt (CGPreflight never prompts).
    public func isScreenRecordingGranted() -> Bool { preflight() }

    /// Trigger the in-process Screen Recording grant and report whether it's now granted. Unlike the
    /// preflight, `CGRequestScreenCaptureAccess()` SHOWS the system prompt the first time and
    /// registers the app in the Screen Recording TCC list, so a "Grant access" click does something
    /// real (and, after this, the System Settings deep-link actually lists the app). It only prompts
    /// once per app; later calls just return the current grant. Called in response to a user click.
    @discardableResult
    public func requestAccess() -> Bool { request() }

    /// Returns whether the detector is now running. Idempotent: a no-op `true` if already running.
    /// When the preflight is DENIED it returns `false` WITHOUT touching the window list (no probe, no
    /// prompt) so the caller can post `screenRecordingNeeded` instead. This is the ui-15 launch-probe
    /// removal: nothing reads CGWindowList until Screen Recording is granted.
    @discardableResult
    public func start(interval: TimeInterval = 2.0) -> Bool {
        if timer != nil { return true }
        guard preflight() else { return false }
        update()
        // An open menu runs the run loop in its own mode and can hold up main actor tasks, so the timer
        // covers the common modes and updates at once. A recording must be seen while a menu shows names.
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        return true
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        // fix-10 (F4): a stopped detector must mean "no live signal," not "whatever the last poll
        // said." Only reset when true so the removeDuplicates sink downstream (AppDelegate) never
        // logs a phantom "cleared" transition for a stop that changed nothing.
        if isRecording { isRecording = false }
    }

    /// fix-10 (Decision 3): a one-shot refresh for a surface that lives a few seconds (the
    /// popover) -- cheaper than lifecycle-managing a timer for it. Denied preflight returns the
    /// current value untouched (the same ui-15 no-probe guard `start()` uses: no window-list read,
    /// no prompt). Granted does exactly one `windowListProvider` fetch through `update()`.
    public func probeNow() {
        guard preflight() else { return }
        update()
    }

    private func update() {
        let recording = Self.detect(windows: windowListProvider())
        if recording != isRecording {
            isRecording = recording
        }
    }

    /// The single live OS-touching edge (mirrors SystemPasteboardSnapshot.pasteboardAccess).
    public static func fetchWindowList() -> [[String: Any]] {
        (CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]]) ?? []
    }

    /// Pure decision over an already-fetched window list, split out so the
    /// heuristic is unit-testable without the live CGWindowList call.
    static func detect(windows: [[String: Any]]) -> Bool {
        for window in windows {
            if let sharingState = window[kCGWindowSharingState as String] as? Int,
               sharingState != Int(CGWindowSharingType.none.rawValue) {
                if let ownerName = window[kCGWindowOwnerName as String] as? String,
                   recordingOwnerHints.contains(ownerName.lowercased()) {
                    return true
                }
            }
        }
        return false
    }

    private static let recordingOwnerHints: Set<String> = [
        "screencapture", "screencaptureui", "quicktime", "quicktime player",
        "loom", "loom desktop", "obs", "obs studio", "screencapturekit",
        "screenflow", "camtasia", "zoomshare", "webex screen", "webex screen sharing"
    ]
}
#endif
