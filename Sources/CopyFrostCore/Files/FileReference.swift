// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation

public enum FileAvailability: String, Codable, Hashable, Sendable {
    case available, inBin, deleted, unavailable

    /// Only call for a new observation, never while restoring persisted state.
    public func shouldRemoveReference(after previous: Self, policy: ProxyPolicy, pinned: Bool) -> Bool {
        guard !pinned, previous != self else { return false }
        switch self {
        case .inBin: return policy.removeOnBin && previous == .available
        case .deleted: return policy.removeOnDelete && (previous == .available || previous == .inBin)
        case .available, .unavailable: return false
        }
    }
}

public enum FileAccessError: Error, Sendable {
    case unavailable, invalidReference
}

struct FileRevision: Codable, Hashable, Sendable {
    let volume: String
    let inode: UInt64
    let created: Int
    let createdNanos: Int
    let modified: Int
    let modifiedNanos: Int
    let size: Int

    init(_ info: stat, volume: String) {
        self.volume = volume
        inode = info.st_ino
        created = info.st_birthtimespec.tv_sec
        createdNanos = info.st_birthtimespec.tv_nsec
        modified = info.st_mtimespec.tv_sec
        modifiedNanos = info.st_mtimespec.tv_nsec
        size = Int(info.st_size)
    }

    func matches(_ info: stat) -> Bool {
        self == FileRevision(info, volume: volume)
    }
}

/// Private payload for the encrypted store. It is never a clipboard format or display name.
public struct FileReference: Codable, Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    private static let encodedSize = 16 * 1024
    private let version: Int
    let revision: FileRevision
    let bookmark: Data?
    let location: URL?
    /// A basename travels inside the same sealed reference. It is not a plaintext database column.
    let capturedName: String?
    public let primaryType: PrimaryType

    public var description: String { "FileReference" }
    public var debugDescription: String { description }

    init(url: URL, bookmark: Data?, revision: FileRevision) {
        self.version = 1
        capturedName = url.lastPathComponent
        self.revision = revision
        self.bookmark = bookmark
        location = bookmark == nil ? url : nil
        primaryType = PasteboardUTI.fileType(for: url)
    }

    public func encoded() throws -> Data {
        guard let body = try? JSONEncoder().encode(self), body.count <= Self.encodedSize - 2 else {
            throw FileAccessError.invalidReference
        }
        var result = Data([UInt8(body.count >> 8), UInt8(truncatingIfNeeded: body.count)])
        result.append(body)
        result.append(Data(count: Self.encodedSize - result.count))
        return result
    }

    public static func decode(_ data: Data) throws -> Self {
        guard data.count == encodedSize else { throw FileAccessError.invalidReference }
        let length = data.prefix(2).reduce(0) { ($0 << 8) | Int($1) }
        guard length > 0, length <= encodedSize - 2,
              data.dropFirst(2 + length).allSatisfy({ $0 == 0 }),
              let value = try? JSONDecoder().decode(Self.self, from: data.dropFirst(2).prefix(length)),
              value.version == 1, (value.bookmark == nil) != (value.location == nil),
              [.file, .image, .video, .music].contains(value.primaryType)
        else { throw FileAccessError.invalidReference }
        return value
    }

    /// Bookmark bytes can change on each grant. Bind the fingerprint to the file and revision.
    public func fingerprint(using crypto: CryptoBoxing) -> Data {
        fingerprint(domain: "copyfrost.proxy.v1", using: crypto)
    }

    public func originalFingerprint(using crypto: CryptoBoxing) -> Data {
        fingerprint(domain: "copyfrost.original-file.v1", using: crypto)
    }

    private func fingerprint(domain: String, using crypto: CryptoBoxing) -> Data {
        let r = revision
        let fields = [domain, r.volume, String(r.inode), String(r.created),
                      String(r.createdNanos), String(r.modified), String(r.modifiedNanos), String(r.size)]
        return crypto.mac(Data(fields.joined(separator: "\u{0}").utf8))
    }
}
