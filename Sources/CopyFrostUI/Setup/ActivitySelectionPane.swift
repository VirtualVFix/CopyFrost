// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

/// Names the three library pages in Settings.
public enum ActivitySelectionPane {
    public enum Mode: Hashable, Sendable {
        case activities, filters, transforms
    }
}
