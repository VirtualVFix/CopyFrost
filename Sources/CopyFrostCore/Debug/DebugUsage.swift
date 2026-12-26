// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG && COPYFROST_TELEMETRY
import Combine
import Foundation

/// Debug-only opt-in counts. The API cannot receive text, paths, source apps or identifiers.
@MainActor
public final class DebugUsage: ObservableObject {
    public static let shared = DebugUsage(defaults: .standard)
    public static let kinds: [PrimaryType] = [.text, .link, .image, .code, .data, .file, .color, .video, .music]
    public enum Feature: String, Sendable, CaseIterable {
        case history, menu, strip, filter, search, paste, plain, copy, pin, move, peek, edit, markdown, transform, media
    }

    public struct Report: Encodable, Hashable, Sendable {
        public let days: Int
        public let copies: [String: Int]
        public let features: [String: Int]
        public var hasData: Bool { copies.values.contains { $0 > 0 } || features.values.contains { $0 > 0 } }
        enum CodingKeys: String, CodingKey {
            case days = "period_days", copies = "copies_by_type", features = "feature_uses"
        }
    }

    private struct Totals: Codable {
        var copies: [String: Int] = [:]
        var features: [String: Int] = [:]
    }

    private static let consent = "ai.copyfrost.debug.usage.enabled"
    private static let counters = "ai.copyfrost.debug.usage.totals"
    private let defaults: UserDefaults
    @Published public private(set) var enabled: Bool
    @Published public private(set) var locked = false
    @Published private var daily: [Int: Totals]?
    @Published public private(set) var permissionRevision: UInt64 = 0
    private var rollover: AnyCancellable?
    public var collecting: Bool { enabled && !locked }

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        enabled = defaults.bool(forKey: Self.consent)
        guard enabled else { return }
        daily = defaults.data(forKey: Self.counters).flatMap {
            try? JSONDecoder().decode([Int: Totals].self, from: $0)
        } ?? [:]
        watchCalendar()
        refresh()
    }

    private func watchCalendar() {
        rollover = nil
        guard enabled else { return }
        rollover = NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refresh() }
    }

    public func refresh(now: Date = Date(), calendar: Calendar = .current) {
        guard enabled else { return }
        prune(today: Self.day(now, calendar: calendar))
    }

    public func setEnabled(_ value: Bool) {
        guard value != enabled, !value || !locked else { return }
        enabled = value
        if value { defaults.set(true, forKey: Self.consent) }
        else { defaults.removeObject(forKey: Self.consent) }
        clear()
        watchCalendar()
    }

    public func clear() {
        permissionRevision &+= 1
        daily = enabled ? [:] : nil
        defaults.removeObject(forKey: Self.counters)
    }

    public func setLocked(_ value: Bool) {
        guard value != locked else { return }
        locked = value
        permissionRevision &+= 1
        if !locked { refresh() }
    }

    public func allowsSharing(_ review: Report, revision: UInt64) -> Bool {
        guard collecting, permissionRevision == revision, review.hasData else { return false }
        return report(days: review.days) == review
    }

    private static func day(_ date: Date, calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        var utc = Calendar(identifier: calendar.identifier)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return Int(floor((utc.date(from: parts) ?? date).timeIntervalSince1970 / 86_400))
    }

    public func countCopy(_ kind: PrimaryType, protected: Bool = false,
                          now: Date = Date(), calendar: Calendar = .current) {
        guard enabled, !locked, !protected, Self.kinds.contains(kind) else { return }
        increment(kind.rawValue, in: \.copies, today: Self.day(now, calendar: calendar))
    }

    public func count(_ feature: Feature, category: PrimaryType? = nil, protected: Bool = false) {
        guard enabled, !locked, !protected, category.map(Self.kinds.contains) ?? true else { return }
        increment(feature.rawValue, in: \.features, today: Self.day(Date(), calendar: .current))
    }

    private func increment(_ key: String, in field: WritableKeyPath<Totals, [String: Int]>, today: Int) {
        prune(today: today)
        var bucket = daily?[today] ?? Totals()
        let count = bucket[keyPath: field][key] ?? 0
        bucket[keyPath: field][key] = min(999_999_999, max(count, 0)) + 1
        daily?[today] = bucket
        persist()
    }

    private func persist() {
        guard enabled, let daily else { return }
        if daily.isEmpty { defaults.removeObject(forKey: Self.counters) }
        else if let bytes = try? JSONEncoder().encode(daily) { defaults.set(bytes, forKey: Self.counters) }
    }

    private func prune(today: Int) {
        guard let buckets = daily else { return }
        let valid = buckets.filter { (today - 89...today).contains($0.key) }
        if valid.count != buckets.count { daily = valid; persist() }
    }

    public func report(days: Int, now: Date = Date(), calendar: Calendar = .current) -> Report? {
        guard collecting, [1, 7, 30, 90].contains(days) else { return nil }
        refresh(now: now, calendar: calendar)
        guard let daily else { return nil }
        let today = Self.day(now, calendar: calendar)
        let window = (today - days + 1)...today
        func collect(_ keys: [String], field: KeyPath<Totals, [String: Int]>) -> [String: Int] {
            Dictionary(uniqueKeysWithValues: keys.map { key in
                let total = daily.reduce(0) { count, entry in
                    guard window.contains(entry.key) else { return count }
                    return count + min(1_000_000_000, max(0, entry.value[keyPath: field][key] ?? 0))
                }
                return (key, total)
            })
        }
        return Report(days: days, copies: collect(Self.kinds.map(\.rawValue), field: \.copies),
                      features: collect(Feature.allCases.map(\.rawValue), field: \.features))
    }
}
#endif
