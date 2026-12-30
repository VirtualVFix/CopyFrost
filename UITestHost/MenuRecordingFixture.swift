// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import Combine
import CopyFrostCore
import CopyFrostUI

/// Lets the app's own detector find a recorder six seconds after a menu opens. The recorder stays until the test
/// presses F13, however long the test needs to see the mask, so one launch can try several menus. Nothing is recorded.
@MainActor
final class MenuRecordingFixture: NSObject {
    private var opened: Date?
    private var staying = false
    private var keyMonitor: Any?
    private var detector: ScreenRecordingDetector?
    private var mask: AnyCancellable?

    init(model: HistoryPanelViewModel) {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(began), name: NSMenu.didBeginTrackingNotification, object: nil)
        center.addObserver(self, selector: #selector(ended), name: NSMenu.didEndTrackingNotification, object: nil)
        let detector = ScreenRecordingDetector(preflight: { true }, request: { true }, windowListProvider: { [weak self] in
            guard self?.recording == true else { return [] }
            return [[kCGWindowSharingState as String: 1, kCGWindowOwnerName as String: "OBS Studio"]]
        })
        self.detector = detector
        mask = detector.$isRecording.removeDuplicates().dropFirst().sink { [weak model] detected in
            model?.isRecordingDetected = detected
            model?.isMaskedForRecording = detected
        }
        detector.start(interval: 0.25)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.specialKey == .f13 else { return event }
            MainActor.assumeIsolated { self?.staying = false }
            return nil
        }
    }

    private var recording: Bool {
        staying || opened.map { -$0.timeIntervalSinceNow > 6 } ?? false
    }

    @objc private func began() { opened = Date() }

    @objc private func ended() {
        staying = recording
        opened = nil
    }
}
#endif
