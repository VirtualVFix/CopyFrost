// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyNestCore

struct ClipTimeLabel: Equatable {
    let text: String
    let color: Color

    /// `compact` is the visible age. Deadlines and accessibility labels keep whole words.
    static func duration(_ seconds: TimeInterval, compact: Bool = false) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0 sec" }
        let whole = max(1, Int(min(seconds, Date.distantFuture.timeIntervalSince1970)))
        if whole < 60 { return "\(whole) sec" }
        if whole < 3600 { return "\(whole / 60) min" }
        if whole < 86400 {
            if compact { return "\(whole / 3600) hr" }
            return whole < 7200 ? "1 hour" : "\(whole / 3600) hours"
        }
        return whole < 172800 ? "1 day" : "\(whole / 86400) days"
    }

    static func remaining(_ seconds: TimeInterval) -> Self {
        let color: Color = seconds < 60 ? .red : seconds < 300 ? .orange : seconds < 3600 ? .yellow : .gray
        return Self(text: seconds > 0 ? "left \(duration(seconds))" : "Expired", color: color)
    }
}

/// Schedule only the next visible change. The VM independently enforces expiry.
struct AgeTimelineSchedule: TimelineSchedule {
    let capturedAt: Date
    var countdown = false

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        AnySequence { () -> AnyIterator<Date> in
            var next: Date? = startDate
            return AnyIterator {
                guard let now = next else { return nil }
                let seconds = countdown ? capturedAt.timeIntervalSince(now) : now.timeIntervalSince(capturedAt)
                let step: Double = seconds < 60 ? 1 : seconds < 3600 ? 60 : seconds < 86400 ? 3600 : 86400
                if countdown {
                    let remainder = seconds.truncatingRemainder(dividingBy: step)
                    next = seconds > 0 ? now.addingTimeInterval(min(seconds, remainder + 0.01)) : nil
                } else {
                    next = capturedAt.addingTimeInterval((floor(max(0, seconds) / step) + 1) * step)
                }
                return now
            }
        }
    }
}

struct RelativeAgeText: View {
    let capturedAt: Date
    var short = false

    var body: some View {
        TimelineView(AgeTimelineSchedule(capturedAt: capturedAt)) { context in
            let age = context.date.timeIntervalSince(capturedAt)
            let suffix = short ? "" : " ago"
            Text(age < 1 ? "now" : ClipTimeLabel.duration(age, compact: true) + suffix)
                .accessibilityLabel(age < 1 ? "now" : ClipTimeLabel.duration(age) + suffix)
        }
    }
}

struct DeadlineText: View {
    @Environment(\.colorScheme) private var scheme
    let expiresAt: Date
    /// The ink while the deadline is not urgent.
    var neutral = Color.secondary

    private func ink(for color: Color) -> Color {
        guard scheme == .light else {
            // The system yellow is too pure on the dark window.
            if color == .yellow { return ClipActionButton.amber(scheme) }
            return color == .gray ? neutral : color
        }
        // Light-mode urgency colors need darker shades on a pale selection background.
        if color == .yellow { return Color(red: 0.51, green: 0.36, blue: 0.0) }
        if color == .orange { return Color(red: 0.67, green: 0.26, blue: 0.02) }
        if color == .red { return Color(red: 0.75, green: 0.09, blue: 0.12) }
        return neutral
    }

    var body: some View {
        TimelineView(AgeTimelineSchedule(capturedAt: expiresAt, countdown: true)) { context in
            let label = ClipTimeLabel.remaining(expiresAt.timeIntervalSince(context.date))
            Text(label.text).foregroundStyle(ink(for: label.color)).monospacedDigit()
        }
    }
}
#endif
