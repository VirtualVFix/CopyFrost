// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public enum TransformColorFormat: String, Codable, CaseIterable, Sendable {
    case hex = "HEX", rgb = "RGB", hsl = "HSL", hsv = "HSV", cmyk = "CMYK"

    public func convert(_ text: String) throws -> String {
        guard text.utf8.count <= 128,
              let color = RGBA(text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) else {
            throw TransformFailure("Use a HEX, RGB, HSL, HSV or CMYK color with valid channels.")
        }
        return color.render(self)
    }
}

private struct RGBA {
    let r: Double, g: Double, b: Double, a: Double

    init?(_ raw: String) {
        if raw.first == "#" {
            let digits = raw.dropFirst()
            guard [3, 4, 6, 8].contains(digits.count),
                  digits.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
            let hex = digits.count < 5 ? digits.map { String(repeating: String($0), count: 2) }.joined() : String(digits)
            guard let bits = UInt32(hex.count == 6 ? hex + "ff" : hex, radix: 16) else { return nil }
            r = Double(bits >> 24) / 255
            g = Double((bits >> 16) & 255) / 255
            b = Double((bits >> 8) & 255) / 255
            a = Double(bits & 255) / 255
            return
        }

        guard let open = raw.firstIndex(of: "("), raw.last == ")" else { return nil }
        let name = String(raw[..<open])
        guard ["rgb", "rgba", "hsl", "hsla", "hsv", "hsva", "cmyk", "device-cmyk"].contains(name) else {
            return nil
        }
        let inks = name.hasSuffix("cmyk")
        let count = inks ? 4 : 3
        let parts = raw[open...].dropFirst().dropLast().components(separatedBy: "/")
        guard parts.count <= 2 else { return nil }
        var values = parts[0].contains(",")
            ? parts[0].components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            : parts[0].split(whereSeparator: \.isWhitespace).map(String.init)
        var alpha: String?
        if parts.count == 2 { alpha = parts[1].trimmingCharacters(in: .whitespacesAndNewlines) }
        else if values.count == count + 1 { alpha = values.removeLast() }
        guard values.count == count, !name.hasSuffix("a") || alpha != nil,
              let opacity = Self.component(alpha ?? "1") else { return nil }
        a = opacity
        if inks || name.hasPrefix("rgb") {
            let channels = values.compactMap { Self.component($0, maximum: inks ? 1 : 255) }
            guard channels.count == count else { return nil }
            let white = inks ? 1 - channels[3] : 1
            r = (inks ? 1 - channels[0] : channels[0]) * white
            g = (inks ? 1 - channels[1] : channels[1]) * white
            b = (inks ? 1 - channels[2] : channels[2]) * white
        } else {
            let degrees = values[0].hasSuffix("deg") ? String(values[0].dropLast(3)) : values[0]
            guard let hue = Self.number(degrees, signed: true),
                  values[1].hasSuffix("%"), values[2].hasSuffix("%"),
                  let saturation = Self.component(values[1]), let value = Self.component(values[2]) else {
                return nil
            }
            let h = (hue.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 60
            let hsl = name.hasPrefix("hsl")
            let c = (hsl ? 1 - abs(2 * value - 1) : value) * saturation
            let x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1))
            let base = value - (hsl ? c / 2 : c)
            let sectors: [[Double]] = [[c,x,0], [x,c,0], [0,c,x], [0,x,c], [x,0,c], [c,0,x]]
            let channels = sectors[Int(h) % 6].map { min(1, max(0, $0 + base)) }
            r = channels[0]
            g = channels[1]
            b = channels[2]
        }
    }

    private static func number(_ string: String, signed: Bool = false) -> Double? {
        let digits = string.dropFirst(signed && (string.first == "-" || string.first == "+") ? 1 : 0)
        guard !digits.isEmpty, digits.last != ".",
              digits.allSatisfy({ $0 == "." || ($0.isASCII && $0.isNumber) }),
              let value = Double(string), value.isFinite else { return nil }
        return value
    }

    private static func component(_ token: String, maximum: Double = 1) -> Double? {
        let percent = token.hasSuffix("%")
        guard let value = number(percent ? String(token.dropLast()) : token) else { return nil }
        let channel = value / (percent ? 100 : maximum)
        return (0...1).contains(channel) ? channel : nil
    }

    func render(_ format: TransformColorFormat) -> String {
        let high = max(r, g, b), low = min(r, g, b), delta = high - low
        func decimal(_ x: Double, scale: Double) -> String {
            let rounded = (x * scale).rounded() / scale
            if rounded == rounded.rounded() { return String(Int(rounded)) }
            var value = String(format: "%.5f", locale: Locale(identifier: "en_US_POSIX"), rounded)
            while value.last == "0" { value.removeLast() }
            return value
        }
        func percent(_ value: Double) -> String { decimal(value * 100, scale: 100) + "%" }
        let alpha = decimal(a, scale: 100_000)
        func function(_ name: String, _ channels: [String]) -> String {
            let args = channels.joined(separator: ", ")
            return a == 1 ? "\(name)(\(args))" : "\(name)a(\(args), \(alpha))"
        }
        switch format {
        case .hex:
            return "#" + (a == 1 ? [r,g,b] : [r,g,b,a]).map {
                String(format: "%02X", Int(($0 * 255).rounded()))
            }.joined()
        case .rgb:
            return function("rgb", [r,g,b].map { String(Int(($0 * 255).rounded())) })
        case .cmyk:
            let inks = [r,g,b].map { high == 0 ? 0 : (high - $0) / high }
            let channels = (inks + [1 - high]).map(percent).joined(separator: " ")
            return "device-cmyk(" + channels + (a == 1 ? ")" : " / \(alpha))")
        case .hsl, .hsv:
            var sector = 0.0
            if delta > 0 {
                if high == r { sector = (g - b) / delta }
                else if high == g { sector = 2 + (b - r) / delta }
                else { sector = 4 + (r - g) / delta }
            }
            let hue = ((sector * 60 + 360) * 100).rounded().truncatingRemainder(dividingBy: 36_000) / 100
            let light = (high + low) / 2
            let divisor = format == .hsv ? high : 1 - abs(2 * light - 1)
            let saturation = divisor > 0 ? min(1, delta / divisor) : 0
            return function(format.rawValue.lowercased(), [
                decimal(hue, scale: 100), percent(saturation), percent(format == .hsv ? high : light)
            ])
        }
    }
}
