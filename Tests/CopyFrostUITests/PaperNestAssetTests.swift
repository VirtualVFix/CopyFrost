// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class PaperNestAssetTests: XCTestCase {
    func testFinderSlotsAndBothRuntimeIconsAreBundled() throws {
        let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let assets = project.appendingPathComponent("Sources/CopyFrostApp/Resources/Assets.xcassets")
        for size in [16, 32, 128, 256, 512] {
            for factor in [1, 2] {
                let name = "AppIcon.appiconset/icon-\(size)x\(size)@\(factor)x.png"
                let png = try NSBitmapImageRep(data: Data(contentsOf: assets.appendingPathComponent(name)))
                XCTAssertEqual(png?.pixelsWide, size * factor)
                XCTAssertEqual(png?.pixelsHigh, size * factor)
                let rep = try XCTUnwrap(png)
                XCTAssertLessThan(try XCTUnwrap(rep.colorAt(x: 0, y: 0)).alphaComponent, 0.1)
                let center = size * factor / 2
                XCTAssertGreaterThan(try XCTUnwrap(rep.colorAt(x: center, y: center)).alphaComponent, 0.95)
            }
        }
        let masters = try ["Light", "Dark"].map {
            try Data(contentsOf: assets.appendingPathComponent("IceFold\($0).imageset/IceFold\($0).png"))
        }
        XCTAssertNotEqual(masters[0], masters[1])
        for bytes in masters {
            let drawing = try XCTUnwrap(NSBitmapImageRep(data: bytes))
            XCTAssertEqual(drawing.pixelsWide, 1_254)
            XCTAssertEqual(drawing.pixelsHigh, 1_254)
            XCTAssertTrue(drawing.hasAlpha)
        }
        let backgrounds = try ["Light", "Dark"].map { mode in
            try Data(contentsOf: assets.appendingPathComponent("PaperFox\(mode).imageset/PaperFox\(mode).png"))
        }
        XCTAssertNotEqual(backgrounds[0], backgrounds[1])
        for (index, bytes) in backgrounds.enumerated() {
            let drawing = try XCTUnwrap(NSBitmapImageRep(data: bytes))
            XCTAssertEqual(drawing.pixelsWide, index == 0 ? 1_586 : 1_585)
            XCTAssertEqual(drawing.pixelsHigh, 992)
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
