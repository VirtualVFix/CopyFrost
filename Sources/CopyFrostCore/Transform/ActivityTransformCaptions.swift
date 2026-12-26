// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

struct ActivityTime {
    let milliseconds: Int

    private init(milliseconds: Int) {
        self.milliseconds = milliseconds
    }

    private static func number(_ digits: Substring, length: ClosedRange<Int>) -> Int? {
        guard length.contains(digits.utf8.count),
              digits.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return Int(digits)
    }

    init?(_ value: String) {
        let parts = value.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "." || $0 == "," })
        guard (1...2).contains(parts.count) else { return nil }
        var fraction = 0
        if parts.count == 2 {
            guard let digits = Self.number(parts[1], length: 1...3) else { return nil }
            fraction = digits * [100, 10, 1][parts[1].utf8.count - 1]
        }
        let fields = parts[0].split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(fields.count),
              let seconds = Self.number(fields[fields.count - 1], length: 2...2), seconds < 60,
              let minutes = Self.number(fields[fields.count - 2], length: 1...2), minutes < 60 else { return nil }
        var hours = 0
        if fields.count == 3 {
            guard let h = Self.number(fields[0], length: 1...6) else { return nil }
            hours = h
        }
        milliseconds = ((hours * 60 + minutes) * 60 + seconds) * 1000 + fraction
    }

    private var fraction: String { String(String(1000 + milliseconds % 1000).dropFirst()) }

    func formatted(short: Bool = false, includeFraction: Bool = true) -> String {
        func padded(_ n: Int) -> String { n < 10 ? "0\(n)" : String(n) }
        let total = milliseconds / 1000
        let hours = total / 3600
        let prefix = short && hours == 0 ? "" : padded(hours) + ":"
        let suffix = includeFraction ? "." + fraction : ""
        return prefix + padded(total / 60 % 60) + ":" + padded(total % 60) + suffix
    }

    static func seconds(_ input: String) throws -> String {
        let pattern = #"(?<![0-9:])(?:[0-9]{1,6}:)?[0-9]{1,2}:[0-9]{2}(?:[.,][0-9]{1,3})?(?![0-9:]|[.,][0-9])"#
        guard let range = input.range(of: pattern, options: .regularExpression),
              let time = ActivityTime(String(input[range])) else {
            throw TransformFailure("Use a timecode such as 00:02.400 or 01:02:03.")
        }
        var result = String(time.milliseconds / 1000)
        if time.milliseconds % 1000 != 0 {
            result += "." + time.fraction
            while result.last == "0" { result.removeLast() }
        }
        return result + (time.milliseconds == 1000 ? " second" : " seconds")
    }

    static func duration(_ input: String) throws -> String {
        let value = input.components(separatedBy: " · ").last ?? input
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if let time = ActivityTime(text) {
            return time.formatted(includeFraction: time.milliseconds % 1000 != 0)
        }
        let fields = text.split(whereSeparator: \.isWhitespace)
        guard fields.count == 1 || (fields.count == 2 && ["s", "second", "seconds"].contains(fields[1].lowercased())),
              let seconds = number(fields[0], length: 1...9) else {
            throw TransformFailure("Use a duration in whole seconds or a timecode.")
        }
        return ActivityTime(milliseconds: seconds * 1000).formatted(includeFraction: false)
    }
}

enum ActivityCaptions {
    enum Output { case webVTT, transcript, cueList }

    private static let invalid = TransformFailure("Check the caption times and text.")

    static func convert(_ input: String, to output: Output) throws -> String {
        var lines = ActivityText.lines(input)
        if let first = lines.first, first.hasPrefix("\u{FEFF}") { lines[0].removeFirst() }
        if lines.first == "WEBVTT" {
            guard output != .webVTT else { throw TransformFailure("These captions are already WebVTT.") }
            lines.removeFirst()
        }
        if output != .webVTT && !input.contains("-->") {
            return try timedLines(lines, output: output)
        }

        var cues: [String] = []
        for var block in lines.split(whereSeparator: { $0.allSatisfy(\.isWhitespace) }) {
            var identifier = ""
            if let first = block.first, first.allSatisfy({ $0.isASCII && $0.isNumber }) {
                identifier = block.removeFirst() + "\n"
            }
            guard let timing = block.first else { throw invalid }
            block.removeFirst()
            let pair = timing.components(separatedBy: "-->")
            guard pair.count == 2,
                  let start = ActivityTime(pair[0].trimmingCharacters(in: .whitespaces)),
                  let end = ActivityTime(pair[1].trimmingCharacters(in: .whitespaces)),
                  start.milliseconds < end.milliseconds, !block.isEmpty,
                  !block.contains(where: { $0.contains("-->") }) else { throw invalid }
            switch output {
            case .webVTT:
                let header = identifier + start.formatted() + " --> " + end.formatted()
                cues.append(header + "\n" + block.joined(separator: "\n"))
            case .transcript:
                cues.append(block.joined(separator: "\n"))
            case .cueList:
                cues.append(start.formatted(short: true) + "  " + block.joined(separator: " "))
            }
        }
        guard !cues.isEmpty else { throw invalid }
        if output == .webVTT { return "WEBVTT\n\n" + cues.joined(separator: "\n\n") }
        return cues.joined(separator: "\n")
    }

    private static func timedLines(_ lines: [String], output: Output) throws -> String {
        var result: [String] = []
        for line in lines where !line.allSatisfy(\.isWhitespace) {
            let parts = line.split(maxSplits: 1, whereSeparator: \.isWhitespace)
            guard parts.count == 2 else { throw invalid }
            var stamp = parts[0]
            if stamp.first == "[", stamp.last == "]" { stamp = stamp.dropFirst().dropLast() }
            let body = parts[1].drop(while: \.isWhitespace)
            guard let time = ActivityTime(String(stamp)), !body.isEmpty else { throw invalid }
            let prefix = output == .cueList ? time.formatted(short: true) + "  " : ""
            result.append(prefix + String(body))
        }
        guard !result.isEmpty else { throw invalid }
        return result.joined(separator: "\n")
    }
}
