// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import XCTest
@testable import CopyNestCore
@testable import CopyNestUI

@MainActor
final class PaperNestAssetTests: XCTestCase {
    func testFinderSlotsAndBothRuntimeIconsAreBundled() throws {
        let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let assets = project.appendingPathComponent("Sources/CopyNestApp/Resources/Assets.xcassets")
        for size in [16, 32, 128, 256, 512] {
            for factor in [1, 2] {
                let name = "AppIcon.appiconset/icon-\(size)x\(size)@\(factor)x.png"
                let png = try NSBitmapImageRep(data: Data(contentsOf: assets.appendingPathComponent(name)))
                XCTAssertEqual(png?.pixelsWide, size * factor)
                XCTAssertEqual(png?.pixelsHigh, size * factor)
            }
        }
        let masters = try ["Light", "Dark"].map {
            try Data(contentsOf: assets.appendingPathComponent("PaperNest\($0).imageset/PaperNest\($0).png"))
        }
        XCTAssertNotEqual(masters[0], masters[1])
        for bytes in masters {
            let drawing = try XCTUnwrap(NSBitmapImageRep(data: bytes))
            XCTAssertEqual(drawing.pixelsWide, 1_254)
            XCTAssertEqual(drawing.pixelsHigh, 1_254)
            XCTAssertTrue(drawing.hasAlpha)
        }
    }

    func testIconOverrideIsSeparateFromWindowAppearance() throws {
        let data = Data(#"{"iconAppearance":"dark","appAppearance":"light"}"#.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(settings.appAppearance, .light)
        let values = try XCTUnwrap(try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings)) as? [String: Any])
        XCTAssertEqual(values["iconAppearance"] as? String, "dark")
    }
}
#endif
