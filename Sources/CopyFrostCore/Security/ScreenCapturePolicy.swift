// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Requests restrictive AppKit window sharing. Some recording APIs ignore that hint.
public enum ScreenCapturePolicy {

    public static var allowsCaptureOfProtectedWindows: Bool {
        return false
    }

}
