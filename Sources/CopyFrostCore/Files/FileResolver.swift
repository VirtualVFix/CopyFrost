// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation

public struct FileResolver: Sendable {
    public init() {}

    static func localURL(from data: Data) -> URL? {
        guard data.count <= 16_384, let string = String(data: data, encoding: .utf8),
              string.lowercased().hasPrefix("file:///"),
              let url = URL(string: string, encodingInvalidCharacters: false), isLocalPath(url)
        else { return nil }
        return url
    }

    private static func isLocalPath(_ url: URL) -> Bool {
        guard url.isFileURL, url.host?.isEmpty != false, url.user == nil, url.password == nil,
              url.port == nil, url.query == nil, url.fragment == nil, url.baseURL == nil,
              !url.path.contains("\0"), url.path.hasPrefix("/"), !url.path.hasPrefix("//"),
              !url.pathComponents.contains(".."), !url.pathComponents.contains(".") else { return false }
        let path = url.path(percentEncoded: true).lowercased()
        return !path.contains("%2f") && !path.contains("%00")
    }

    static func inspect(_ url: URL) throws -> (FileRevision, FileAvailability) {
        guard isLocalPath(url), !Task.isCancelled else { throw FileAccessError.unavailable }
        var info = stat()
        // SF_DATALESS files are provider placeholders. Do not open or hydrate them.
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_flags & 0x40000000 == 0, info.st_nlink == 1, info.st_size >= 0,
              info.st_ino != 0, info.st_birthtimespec.tv_sec > 0, access(url.path, R_OK) == 0
        else { throw FileAccessError.unavailable }
        let fresh = URL(fileURLWithPath: url.path, isDirectory: false)
        guard let values = try? fresh.resourceValues(forKeys: [
            .volumeIsLocalKey, .volumeUUIDStringKey, .isUbiquitousItemKey, .isAliasFileKey
        ]), values.volumeIsLocal == true, let volume = values.volumeUUIDString,
           !volume.isEmpty, values.isAliasFile != true, values.isUbiquitousItem != true
        else { throw FileAccessError.unavailable }
        let revision = FileRevision(info, volume: volume)
        let canonical = fresh.resolvingSymlinksInPath()
        var checked = stat()
        guard lstat(canonical.path, &checked) == 0, checked.st_dev == info.st_dev,
              checked.st_nlink == 1, revision.matches(checked)
        else { throw FileAccessError.unavailable }
        if canonical.pathComponents.contains(where: { [".trash", ".trashes"].contains($0.lowercased()) }) {
            guard let trash = try? FileManager.default.url(for: .trashDirectory, in: .userDomainMask,
                                                            appropriateFor: canonical, create: false),
                  canonical.pathComponents.starts(with: trash.resolvingSymlinksInPath().pathComponents)
            else { throw FileAccessError.unavailable }
            return (revision, .inBin)
        }
        return (revision, .available)
    }

    public func capture(_ url: URL) throws -> FileReference {
        guard Self.isLocalPath(url) else { throw FileAccessError.unavailable }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let (revision, state) = try Self.inspect(url)
        guard state == .available else { throw FileAccessError.unavailable }
        let bookmark = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                             includingResourceValuesForKeys: nil, relativeTo: nil)
        // A scoped grant must survive resolution. Never downgrade a failed grant to a raw path.
        guard !scoped || bookmark != nil else { throw FileAccessError.unavailable }
        let reference = FileReference(url: url, bookmark: bookmark, revision: revision)
        guard availability(of: reference) == .available else { throw FileAccessError.unavailable }
        return reference
    }

    public func relink(_ reference: FileReference, to url: URL) throws -> FileReference {
        let candidate = try capture(url)
        guard candidate.revision == reference.revision, candidate.primaryType == reference.primaryType
        else { throw FileAccessError.unavailable }
        return candidate
    }

    public func availability(of reference: FileReference) -> FileAvailability {
        guard let lease = try? FilePreviewAccess(reference) else { return .unavailable }
        defer { lease.close() }
        return lease.state()
    }

    public func withVerifiedURL<T>(_ reference: FileReference, _ body: (URL) throws -> T) throws -> T {
        let lease = try openPreview(reference)
        defer { lease.close() }
        return try lease.withVerifiedURL(body)
    }

    public func openPreview(_ reference: FileReference) throws -> FilePreviewAccess {
        let lease = try FilePreviewAccess(reference)
        guard lease.state() == .available else {
            lease.close()
            throw FileAccessError.unavailable
        }
        return lease
    }

    public func observe(_ reference: FileReference) throws -> FileObservation {
        try FileObservation(reference)
    }
}

/// No path is exposed until the scoped identity and revision have both been verified.
public final class FilePreviewAccess: @unchecked Sendable {
    private let lock = NSLock()
    fileprivate let url: URL
    fileprivate let reference: FileReference
    private var closed = false

    fileprivate init(_ reference: FileReference) throws {
        self.reference = reference
        if let bookmark = reference.bookmark {
            var stale = false
            guard let resolved = try? URL(resolvingBookmarkData: bookmark,
                                          options: [.withSecurityScope, .withoutUI, .withoutMounting],
                                          relativeTo: nil, bookmarkDataIsStale: &stale),
                  !stale, resolved.isFileURL, resolved.startAccessingSecurityScopedResource()
            else { throw FileAccessError.unavailable }
            url = resolved
        } else if let location = reference.location {
            url = location
        } else {
            throw FileAccessError.invalidReference
        }
    }

    fileprivate func state() -> FileAvailability {
        lock.withLock {
            guard !closed, let (revision, state) = try? FileResolver.inspect(url),
                  revision == reference.revision, PasteboardUTI.fileType(for: url) == reference.primaryType
            else { return .unavailable }
            return state
        }
    }

    public func verifiedURL() throws -> URL {
        guard state() == .available else { throw FileAccessError.unavailable }
        return url
    }

    public func withVerifiedURL<T>(_ body: (URL) throws -> T) throws -> T {
        try body(verifiedURL())
    }

    public func close() {
        lock.withLock {
            guard !closed else { return }
            closed = true
            if reference.bookmark != nil { url.stopAccessingSecurityScopedResource() }
        }
    }

    deinit { close() }
}

/// Pin the original while authorized. A pathname disappearing does not prove a deletion.
public final class FileObservation: @unchecked Sendable {
    private let lease: FilePreviewAccess
    private let lock = NSLock()
    private var descriptor: Int32

    fileprivate init(_ reference: FileReference) throws {
        let lease = try FilePreviewAccess(reference)
        guard lease.state() != .unavailable else { throw FileAccessError.unavailable }
        let fd = open(lease.url.path, O_EVTONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw FileAccessError.unavailable }
        var info = stat()
        guard fstat(fd, &info) == 0, reference.revision.matches(info), info.st_nlink == 1,
              lease.state() != .unavailable else {
            Darwin.close(fd)
            throw FileAccessError.unavailable
        }
        self.lease = lease
        descriptor = fd
    }

    public func poll() -> FileAvailability {
        lock.withLock {
            var info = stat()
            guard descriptor >= 0, !Task.isCancelled, fstat(descriptor, &info) == 0,
                  lease.reference.revision.matches(info) else { return .unavailable }
            if info.st_nlink == 0 {
                // An atomic save can unlink the watched inode while replacing its pathname.
                // Do not turn that conflict or a denied lookup into a cleanup event.
                var replacement = stat()
                guard lstat(lease.url.path, &replacement) != 0, errno == ENOENT else { return .unavailable }
                return .deleted
            }
            guard info.st_nlink == 1 else { return .unavailable }
            var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
            guard fcntl(descriptor, F_GETPATH, &buffer) == 0 else { return .unavailable }
            let bytes = buffer.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }
            guard let path = String(bytes: bytes, encoding: .utf8) else { return .unavailable }
            let current = URL(fileURLWithPath: path, isDirectory: false)
            guard let (revision, status) = try? FileResolver.inspect(current),
                  revision == lease.reference.revision else { return .unavailable }
            if status == .inBin { return .inBin }
            return lease.state()
        }
    }

    public func close() {
        lock.withLock {
            guard descriptor >= 0 else { return }
            Darwin.close(descriptor)
            descriptor = -1
            lease.close()
        }
    }

    deinit { close() }
}
