// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import CopyFrostCore

/// Made-up texts that show in one look what a transform does. The web site uses their pictures.
enum ReviewSample: String {
    case color, table, markdown, duplicates

    var transform: BuiltinTransform {
        switch self {
        case .color: .colorFormat
        case .table: .csv
        case .markdown: .cleanmd
        case .duplicates: .dedupe
        }
    }

    var input: String {
        switch self {
        case .color: "#0A84FF"
        case .table: "Place\tClips\tShare\nHarbor\t14\t42 %\nMeadow\t9\t27 %\nNorth Pier\t10\t31 %"
        case .markdown: "## Studio notes\nA **new edition** of *Coastlines* is ready.\nPlease check the **cover** by Friday."
        case .duplicates: "harbor.jpg\nmeadow.jpg\nharbor.jpg\npier.jpg\nmeadow.jpg\nsail.jpg"
        }
    }
}
#endif
