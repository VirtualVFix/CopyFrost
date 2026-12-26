// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public struct WatchedFolder: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public var displayName: String
    /// Legacy entries without a bookmark need a grant before any directory access.
    public var bookmarkData: Data?
    /// Retained for decoding old Desktop entries and suggesting a folder in the picker.
    public var isDefault: Bool

    public init(id: UUID = UUID(), displayName: String, bookmarkData: Data?, isDefault: Bool = false) {
        self.id = id
        self.displayName = displayName
        self.bookmarkData = bookmarkData
        self.isDefault = isDefault
    }

    // Custom decode so older persisted blobs (non-optional bookmarkData, no isDefault) still
    // load: a missing `isDefault` defaults to false, and a present `bookmarkData` decodes as
    // the optional it now is.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.displayName = try c.decode(String.self, forKey: .displayName)
        self.bookmarkData = try c.decodeIfPresent(Data.self, forKey: .bookmarkData)
        self.isDefault = try c.decodeIfPresent(Bool.self, forKey: .isDefault) ?? false
    }
}

public extension WatchedFolder {
    /// Stable identity of the former default. New installations start with no folders.
    static var defaultDesktop: WatchedFolder {
        WatchedFolder(
            id: UUID(uuidString: "00000000-0000-0000-0000-0000000DE5C0")!,
            displayName: "Desktop",
            bookmarkData: nil,
            isDefault: true
        )
    }
}
