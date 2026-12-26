// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class ColorTransformTests: XCTestCase {
    func testEquivalentFormatsKeepAlpha() throws {
        let cases = ["#f008", "#FF000088", "rgba(255, 0, 0, 0.53333)", "rgb(100% 0 0 / 0.53333)",
                     "hsl(-360deg 100% 50% / 0.53333)", "hsva(0, 100%, 100%, 0.53333)",
                     "device-cmyk(0% 100% 100% 0% / 0.53333)"]
        for input in cases {
            for format in TransformColorFormat.allCases {
                let converted = try format.convert(input)
                XCTAssertEqual(try TransformColorFormat.hex.convert(converted), "#FF000088")
            }
        }
    }

    func testUncalibratedBlackGrayTransparencyAndHueWrap() throws {
        XCTAssertEqual(try TransformColorFormat.cmyk.convert("#000"), "device-cmyk(0% 0% 0% 100%)")
        XCTAssertEqual(try TransformColorFormat.hsl.convert("#fff"), "hsl(0, 0%, 100%)")
        XCTAssertEqual(try TransformColorFormat.hsv.convert("rgb(50% 50% 50%)"), "hsv(0, 0%, 50%)")
        XCTAssertEqual(try TransformColorFormat.rgb.convert("hsl(480deg 100% 50% / 0)"), "rgba(0, 255, 0, 0)")
        XCTAssertEqual(try TransformColorFormat.hex.convert("cmyk(0 1 0 0 / 50%)"), "#FF00FF80")
        XCTAssertEqual(try BuiltinTransform.colorFormat.apply("#0A84FF"), "rgb(10, 132, 255)")
    }

    func testMalformedAndOutOfRangeChannelsFail() {
        for input in ["#ff", "#12345", "#ggg", "rgb(256 0 0)", "rgb(1 2 -1)", "rgba(0,0,0)",
                      "rgb(0 0 0 / NaN)", "rgb(0 0 0 / 1.1)", "rgb(0,,0)", "rgb(0 0 0 / 1 / 1)",
                      "hsl(0 1 1)", "hsv(0 0% 101%)", "cmyk(1 1 1)", "rgb(1 2 3) extra",
                      "rgb(0x10 0 0)", "hsv(1e300 0% 0%)", String(repeating: " ", count: 129) + "#fff"] {
            XCTAssertThrowsError(try BuiltinTransform.colorFormat.apply(input))
        }
    }
}
