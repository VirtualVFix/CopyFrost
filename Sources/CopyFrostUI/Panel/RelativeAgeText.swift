// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import CopyFrostCore

struct ClipTimeLabel: Equatable {
    /// How close a deadline is. Each step has its own ink and weight.
    enum Urgency: Equatable {
        case normal, soon, near, urgent

        var weight: Font.Weight {
            switch self {
            case .normal: .regular
            case .soon: .medium
            case .near: .semibold
            case .urgent: .bold
            }
        }

        /// nil leaves the ink of the text around it. Light mode needs darker shades on a pale selection.
        func ink(_ scheme: ColorScheme) -> Color? {
            let dark = scheme == .dark
            let rgb: (Double, Double, Double)
            switch self {
            case .normal: return nil
            case .soon: rgb = dark ? (235, 209, 99) : (121, 96, 0)
            case .near: rgb = dark ? (255, 163, 92) : (163, 72, 0)
            case .urgent: rgb = dark ? (255, 127, 121) : (181, 33, 40)
            }
            return Color(.sRGB, red: rgb.0 / 255, green: rgb.1 / 255, blue: rgb.2 / 255)
        }
    }

    let text: String
    let urgency: Urgency

    private enum Amount {
        case seconds(Int), minutes(Int), hours(Int), days(Int)

        init(_ value: TimeInterval) {
            guard value.isFinite, value > 0 else { self = .seconds(0); return }
            let whole = max(1, Int(min(value, Date.distantFuture.timeIntervalSince1970)))
            if whole < 60 { self = .seconds(whole) }
            else if whole < 3600 { self = .minutes(whole / 60) }
            else if whole < 86400 { self = .hours(whole / 3600) }
            else { self = .days(whole / 86400) }
        }
    }

    // A duration, an age and the time left are separate whole messages: languages word them differently.

    /// `compact` is the visible form. Accessibility labels keep whole words.
    static func duration(_ seconds: TimeInterval, compact: Bool = false) -> String {
        switch Amount(seconds) {
        case .seconds(let count): String(localized: "\(count) sec")
        case .minutes(let count): String(localized: "\(count) min")
        case .hours(let count) where compact: String(localized: "\(count) hr")
        case .hours(1): String(localized: "1 hour")
        case .hours(let count): String(localized: "\(count) hours")
        case .days(1): String(localized: "1 day")
        case .days(let count): String(localized: "\(count) days")
        }
    }

    static func age(_ seconds: TimeInterval, compact: Bool = false) -> String {
        guard seconds >= 1 else { return String(localized: "now") }
        return switch Amount(seconds) {
        case .seconds(let count): String(localized: "\(count) sec ago")
        case .minutes(let count): String(localized: "\(count) min ago")
        case .hours(let count) where compact: String(localized: "\(count) hr ago")
        case .hours(1): String(localized: "1 hour ago")
        case .hours(let count): String(localized: "\(count) hours ago")
        case .days(1): String(localized: "1 day ago")
        case .days(let count): String(localized: "\(count) days ago")
        }
    }

    static func remaining(_ seconds: TimeInterval) -> Self {
        let urgency: Urgency = seconds < 60 ? .urgent : seconds < 300 ? .near : seconds < 3600 ? .soon : .normal
        return Self(text: seconds > 0 ? timeLeft(seconds) : String(localized: "Expired"), urgency: urgency)
    }

    private static func timeLeft(_ seconds: TimeInterval) -> String {
        switch Amount(seconds) {
        case .seconds(let count): String(localized: "left \(count) sec", comment: "Time left before a record expires")
        case .minutes(let count): String(localized: "left \(count) min", comment: "Time left before a record expires")
        case .hours(1): String(localized: "left 1 hour", comment: "Time left before a record expires")
        case .hours(let count): String(localized: "left \(count) hours", comment: "Time left before a record expires")
        case .days(1): String(localized: "left 1 day", comment: "Time left before a record expires")
        case .days(let count): String(localized: "left \(count) days", comment: "Time left before a record expires")
        }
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
            let bare = short && age >= 1
            Text(bare ? ClipTimeLabel.duration(age, compact: true) : ClipTimeLabel.age(age, compact: true))
                .accessibilityLabel(bare ? ClipTimeLabel.duration(age) : ClipTimeLabel.age(age))
        }
    }
}

struct DeadlineText: View {
    @Environment(\.colorScheme) private var scheme
    let expiresAt: Date
    /// The ink while the deadline is not urgent.
    var neutral = Color.secondary
    var icon = true
    /// A word before the time. It goes when the line has no room for both.
    var state: String?

    var body: some View {
        TimelineView(AgeTimelineSchedule(capturedAt: expiresAt, countdown: true)) { context in
            let label = ClipTimeLabel.remaining(expiresAt.timeIntervalSince(context.date))
            if let state {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        Text(state)
                        Text("·").accessibilityHidden(true)
                        // At its exact width the stack offers equal shares, and the time can need more than its own.
                        time(label).layoutPriority(1)
                    }
                    time(label)
                }
            } else {
                time(label)
            }
        }
    }

    private func time(_ label: ClipTimeLabel) -> some View {
        HStack(spacing: 4) {
            if icon {
                TimerGlyph()
                    .stroke(style: StrokeStyle(lineWidth: 0.8, lineCap: .round, lineJoin: .round))
                    .frame(width: 12, height: 12)
                    .accessibilityHidden(true)
            }
            Text(label.text).fontWeight(label.urgency.weight).monospacedDigit()
        }
        .foregroundStyle(label.urgency.ink(scheme) ?? neutral)
    }
}

/// The studio's timer, drawn on its 24 point grid. No SF Symbol has this crown and single hand.
private struct TimerGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addEllipse(in: CGRect(x: 4.5, y: 5.5, width: 15, height: 15))
        path.move(to: CGPoint(x: 12, y: 9))
        path.addLine(to: CGPoint(x: 12, y: 13))
        path.addLine(to: CGPoint(x: 14.5, y: 14.6))
        path.move(to: CGPoint(x: 9, y: 3))
        path.addLine(to: CGPoint(x: 15, y: 3))
        return path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
    }
}
#endif
