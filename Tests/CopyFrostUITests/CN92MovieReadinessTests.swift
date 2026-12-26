// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import Foundation
import XCTest
@testable import CopyFrostUI

final class CN92MovieReadinessTests: XCTestCase {
    /// The same local clip reproduced a 30-second system decode in a long-lived guest.
    /// Returning a poster is insufficient if the reader was revoked by then.
    func testRealPosterLeavesPlaybackAvailableOnlyUntilClose() async throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("UITestHost/Samples/EveningSail.mp4")
        let media = HistoryMedia.inline(uti: "public.mpeg-4", data: try Data(contentsOf: url))
        let preview = try await MediaPreviewSupport.prepare(media, type: .video, pixels: 720)
        defer { preview.close() }
        let poster = try XCTUnwrap(preview.image)
        XCTAssertEqual(poster.width, 720)
        XCTAssertEqual(poster.height, 405)
        let reader = try XCTUnwrap(preview.asset)
        try preview.source.verify()
        // Check the authorization transition without creating a player or producing sound.
        XCTAssertNoThrow(try reader.permitPlayback())
        preview.close()
        XCTAssertThrowsError(try reader.permitPlayback())
        XCTAssertThrowsError(try preview.source.verify())
    }
}
