// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The bundled release notes: a map of version string -> that version's entry. Features
/// render ABOVE fixes everywhere (the product goal). Plain Codable over a small JSON file
/// shipped read-only in the app bundle; no network, no clipboard content, nothing secret.
public struct ReleaseNotes: Codable, Equatable, Sendable {
    /// A bundled highlight may include a heading and an SF Symbol. Existing
    /// releases with plain strings remain readable without a second data file.
    public struct Item: Codable, Equatable, Sendable {
        public let text: String
        public let title: String?
        public let symbol: String?

        fileprivate init(_ text: String) {
            self.init(text, title: nil, symbol: nil)
        }

        private init(_ text: String, title: String?, symbol: String?) {
            self.text = text
            self.title = title
            self.symbol = symbol
        }

        /// The notes are data, so the catalog holds them under their English texts.
        fileprivate var translated: Item {
            func lookUp(_ text: String) -> String {
                Bundle.main.localizedString(forKey: text, value: text, table: nil)
            }
            return Item(lookUp(text), title: title.map(lookUp), symbol: symbol)
        }

        public init(from decoder: Decoder) throws {
            if let text = try? decoder.singleValueContainer().decode(String.self) {
                self.text = text
                title = nil
                symbol = nil
            } else {
                let record = try decoder.container(keyedBy: CodingKeys.self)
                text = try record.decode(String.self, forKey: .text)
                title = try record.decodeIfPresent(String.self, forKey: .title)
                symbol = try record.decodeIfPresent(String.self, forKey: .symbol)
            }
        }
    }

    public struct Entry: Codable, Equatable, Sendable {
        public let featureItems: [Item]
        public let fixItems: [Item]
        public var features: [String] { featureItems.map(\.text) }
        public var fixes: [String] { fixItems.map(\.text) }
        private enum CodingKeys: String, CodingKey {
            case featureItems = "features", fixItems = "fixes", date
        }
        /// Optional human label for the window header ("June 2026"); the version string is
        /// always available from the key, so this is cosmetic and may be absent.
        public let date: String?

        public init(features: [String], fixes: [String], date: String? = nil) {
            self.init(featureItems: features.map(Item.init), fixItems: fixes.map(Item.init), date: date)
        }

        fileprivate init(featureItems: [Item], fixItems: [Item], date: String?) {
            self.featureItems = featureItems
            self.fixItems = fixItems
            self.date = date
        }
    }

    /// Keyed by CFBundleShortVersionString value, e.g. "0.1.0".
    public let versions: [String: Entry]

    public init(versions: [String: Entry]) {
        self.versions = versions
    }

    /// Only readable, exact matches qualify for launch and the menu badge.
    public func entry(for version: String) -> Entry? {
        guard let entry = versions[version], Self.isReleaseVersion(version) else { return nil }

        func readable(_ item: Item) -> Bool { item.text.contains { !$0.isWhitespace } }
        let features = entry.featureItems.filter(readable).map(\.translated)
        let fixes = entry.fixItems.filter(readable).map(\.translated)
        guard !features.isEmpty || !fixes.isEmpty else { return nil }
        return Entry(featureItems: features, fixItems: fixes, date: entry.date)
    }

    // Exclude the unversioned build placeholder and keys that Version.compare would coerce to zero.
    private static func isReleaseVersion(_ version: String) -> Bool {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        return parts.allSatisfy { part in
            part.allSatisfy(\.isNumber) && Int(part) != nil
        } && Version.compare(version, "0.0.0") == .orderedDescending
    }

    public struct Presentation: Sendable {
        public let version: String
        public let entry: Entry
        public let isCurrent: Bool

        /// A fallback is informational. Even an exact match may be a rollback.
        public func markerToStore(after lastSeenVersion: String?) -> String? {
            guard isCurrent else { return nil }
            if let lastSeenVersion, Version.compare(version, lastSeenVersion) != .orderedDescending {
                return nil
            }
            return version
        }
    }

    /// Manual opens can still show the latest bundled notes in an unversioned build.
    public func presentation(for currentVersion: String?) -> Presentation? {
        if let currentVersion, let entry = entry(for: currentVersion) {
            return Presentation(version: currentVersion, entry: entry, isCurrent: true)
        }
        return versions.keys.compactMap { version in
            entry(for: version).map { Presentation(version: version, entry: $0, isCurrent: false) }
        }.max { lhs, rhs in
            let order = Version.compare(lhs.version, rhs.version)
            return order == .orderedSame ? lhs.version < rhs.version : order == .orderedAscending
        }
    }
}

/// Loads `ReleaseNotes` from injected bytes (tests) or the Core bundle (production). The
/// loader degrades a missing/corrupt file to EMPTY notes rather than throwing: a broken
/// notes file must never crash launch or trigger an automatic popup.
public struct ReleaseNotesLoader: Sendable {
    public let notes: ReleaseNotes

    /// Test/explicit seam: decode from bytes. Malformed JSON -> empty notes (no throw).
    public init(data: Data) {
        self.notes = (try? JSONDecoder().decode(ReleaseNotes.self, from: data))
            ?? ReleaseNotes(versions: [:])
    }

    /// Production: read `release-notes.json` from the given bundle (defaults to the
    /// CopyFrostCore resource bundle). A missing resource (should never happen once bundled)
    /// or unreadable bytes -> empty notes. `Bundle.module` is resolved in the body, not as a
    /// default argument: the SPM-generated `module` accessor is internal and cannot appear in
    /// a public default value, so the parameterless overload below is the real-bundle entry.
    public init(bundle: Bundle, resource: String = "release-notes", ext: String = "json") {
        let data = bundle.url(forResource: resource, withExtension: ext)
            .flatMap { try? Data(contentsOf: $0) }
        self.init(data: data ?? Data())
    }

    /// Production convenience: read the notes shipped in the CopyFrostCore resource bundle.
    public init() {
        self.init(bundle: .module)
    }
}
