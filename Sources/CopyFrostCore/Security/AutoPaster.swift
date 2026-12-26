// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import Foundation

public enum AutoPasteResult: Sendable {
    case posted
    case copied
    case unsupportedFormat
    case writeFailed
    case cancelled
    case cancelledAfterWrite
    case targetUnavailable
    case clipboardChanged
    /// Auto-paste is switched off in settings. The clip was written to the
    /// pasteboard and the user will press ⌘V themselves. Not an error.
    case disabled
    /// Auto-paste is enabled but the Accessibility permission is missing.
    case notPermitted
    case eventCreationFailed

    /// Includes the successful copy fallback if the target or keystroke is unavailable.
    public var retainsDeliveredCopy: Bool {
        switch self {
        case .posted, .copied, .disabled, .notPermitted, .targetUnavailable, .eventCreationFailed: true
        case .unsupportedFormat, .writeFailed, .cancelled, .cancelledAfterWrite, .clipboardChanged: false
        }
    }
}

#if COPYFROST_AUTO_PASTE
public enum AutoPaster {
    /// Synthesizes a ⌘V keystroke into the active app. Requires the permission to send key presses.
    /// Steps mirror §4.5 of the design: clipboard write happens elsewhere; this only sends the keystroke.
    @MainActor
    public static func sendCommandV(validate: @MainActor () -> AutoPasteResult? = { nil }) -> AutoPasteResult {
        guard AccessibilityPermission.isGranted else { return .notPermitted }
        let source = CGEventSource(stateID: .combinedSessionState)
        let vKey: CGKeyCode = 0x09
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false)
        else { return .eventCreationFailed }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        if let failure = validate() { return failure }
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return .posted
    }
}
#endif
#endif
