// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation

public enum HistoryExportCollision: Sendable { case keepBoth, replace, cancel }

public enum HistoryExportWriter {
    public static func write(
        _ source: HistoryExportSource, format: HistoryExportFormat, to destination: URL,
        collision: @MainActor @Sendable () async -> HistoryExportCollision,
        confirmUnprotected: @MainActor @Sendable () async -> Bool,
        progress: @MainActor @Sendable (Double) -> Void = { _ in }
    ) async throws {
        do {
            try await perform(source, format: format, to: destination, collision: collision,
                              confirmUnprotected: confirmUnprotected, progress: progress)
        } catch let failure as HistoryExportError {
            throw failure
        } catch is FileAccessError {
            throw HistoryExportError.originalUnavailable
        } catch {
            if Task.isCancelled { throw HistoryExportError.cancelled }
            let failure = error as NSError
            if (failure.domain == NSCocoaErrorDomain && failure.code == CocoaError.fileWriteOutOfSpace.rawValue) ||
                (failure.domain == NSPOSIXErrorDomain && failure.code == Int(ENOSPC)) {
                throw HistoryExportError.insufficientSpace
            }
            throw HistoryExportError.destinationUnavailable
        }
    }

    private static func perform(
        _ source: HistoryExportSource, format: HistoryExportFormat, to destination: URL,
        collision: @MainActor @Sendable () async -> HistoryExportCollision,
        confirmUnprotected: @MainActor @Sendable () async -> Bool,
        progress: @MainActor @Sendable (Double) -> Void
    ) async throws {
        guard source.formats.contains(format) else { throw HistoryExportError.unsupported }
        guard destination.isFileURL, destination.host?.isEmpty != false, destination.baseURL == nil,
              destination.query == nil, destination.fragment == nil, !destination.hasDirectoryPath,
              !destination.path.contains("\0"), !destination.pathComponents.contains(".."),
              destination.lastPathComponent == (try format.filename(base: destination.deletingPathExtension().lastPathComponent))
        else { throw HistoryExportError.invalidName }
        _ = try await source.checkedRow()
        let scoped = destination.startAccessingSecurityScopedResource()
        defer { if scoped { destination.stopAccessingSecurityScopedResource() } }
        let existing = try Identity.destination(destination)
        if existing != nil {
            switch await collision() {
            case .cancel: throw HistoryExportError.cancelled
            case .keepBoth: throw HistoryExportError.collision
            case .replace: break
            }
        }
        if source.isProtected {
            _ = try await source.checkedRow()
            guard await confirmUnprotected() else { throw HistoryExportError.cancelled }
        }

        let payload = try await source.payload()
        let original = try payload.reference.map { try Original($0) }
        defer { original?.close() }
        guard original?.identity == source.preparedIdentity else { throw HistoryExportError.originalUnavailable }
        try original?.validate(against: existing)
        let fm = FileManager.default
        let staging = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                 appropriateFor: destination, create: true)
        defer { try? fm.removeItem(at: staging) }
        let temporary = staging.appendingPathComponent(UUID().uuidString)
        let fd = open(temporary.path, O_RDWR | O_CLOEXEC | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw writeFailure(errno) }
        let output = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? output.close() }
        switch payload {
        case .videoFrame(let png, _):
            // Keep the original open for commit validation. Only the approved pixels leave History.
            guard format == .videoFrame else { throw HistoryExportError.unsupported }
            try await source.checkAccess()
            try output.write(contentsOf: png)
        case .record(let request):
            if let original {
                try await copy(original, to: output, source: source, progress: progress)
            } else {
                let bytes = try format.output(request)
                try await source.checkAccess()
                try output.write(contentsOf: bytes)
            }
        }
        try output.synchronize()
        let checkedCopy: Identity?
        if case .record = payload, let original {
            checkedCopy = try await verifyCopy(of: original, staged: output, source: source)
        } else {
            checkedCopy = nil
        }
        try output.close()
        try await commit(source, original: original, staged: temporary, checkedCopy: checkedCopy,
                         destination: destination, expected: existing)
    }

    private static func copy(
        _ original: Original, to output: FileHandle, source: HistoryExportSource,
        progress: @MainActor @Sendable (Double) -> Void
    ) async throws {
        let total = original.identity.revision.size
        var written = 0
        while written < total {
            try await source.checkAccess()
            guard let block = try original.handle.read(upToCount: min(total - written, 1_048_576)),
                  !block.isEmpty else { throw HistoryExportError.originalUnavailable }
            try output.write(contentsOf: block)
            written += block.count
            await progress(Double(written) / Double(total))
        }
    }

    private static func verifyCopy(
        of original: Original, staged: FileHandle, source: HistoryExportSource
    ) async throws -> Identity {
        try await source.checkAccess()
        var remaining = original.identity.revision.size
        var info = stat()
        guard fstat(staged.fileDescriptor, &info) == 0, info.st_size == Int64(remaining) else {
            throw HistoryExportError.destinationUnavailable
        }
        try staged.seek(toOffset: 0)
        do { try original.handle.seek(toOffset: 0) }
        catch { throw HistoryExportError.originalUnavailable }
        while remaining > 0 {
            try await source.checkAccess()
            // Both buffers together fit the copy loop's one MiB budget.
            let count = min(remaining, 524_288)
            guard let input = try? original.handle.read(upToCount: count), input.count == count,
                  let output = try staged.read(upToCount: count), output == input else {
                throw HistoryExportError.originalUnavailable
            }
            remaining -= count
        }
        return Identity(info)
    }

    // No suspension between the last selection/revision check and the filesystem commit.
    @MainActor
    private static func commit(
        _ source: HistoryExportSource, original: Original?, staged: URL, checkedCopy: Identity?,
        destination: URL, expected: Identity?
    ) async throws {
        let row = try await source.checkedRow()
        guard source.access.willCommit(destination) else { throw HistoryExportError.cancelled }
        try source.checkAccess()
        try original?.validate(against: expected)
        if let checkedCopy, try Identity.destination(staged) != checkedCopy {
            throw HistoryExportError.destinationChanged
        }
        let actual = try Identity.destination(destination)
        guard actual == expected else { throw HistoryExportError.destinationChanged }
        guard !Task.isCancelled, source.access.ifCurrent(), row.isLive(at: Date()) else {
            throw HistoryExportError.cancelled
        }
        let flags = expected == nil ? UInt32(RENAME_EXCL) : 0
        guard renamex_np(staged.path, destination.path, flags) == 0 else {
            throw errno == EEXIST ? HistoryExportError.destinationChanged : writeFailure(errno)
        }
    }

    private static func writeFailure(_ code: Int32) -> HistoryExportError {
        code == ENOSPC || code == EDQUOT ? .insufficientSpace : .destinationUnavailable
    }

    /// Keep a metadata snapshot while the user is choosing a destination. Do not retain
    /// the file, its bytes or a security-scoped lease across the save panel.
    static func prepareIdentity(for reference: FileReference?) async throws -> Identity? {
        guard let reference else { return nil }
        guard !Task.isCancelled else { throw HistoryExportError.cancelled }
        do {
            let original = try Original(reference)
            defer { original.close() }
            return original.identity
        } catch { throw HistoryExportError.originalUnavailable }
    }

    struct Identity: Equatable, Sendable {
        let device: dev_t
        let revision: FileRevision
        // A writer can restore mtime, including after the last block was compared.
        let changed: Int
        let changedNanos: Int

        init(_ info: stat) {
            device = info.st_dev
            revision = FileRevision(info, volume: String(info.st_dev))
            changed = info.st_ctimespec.tv_sec
            changedNanos = info.st_ctimespec.tv_nsec
        }

        static func destination(_ url: URL) throws -> Self? {
            var info = stat()
            guard lstat(url.path, &info) == 0 else {
                if errno == ENOENT { return nil }
                throw HistoryExportError.destinationUnavailable
            }
            guard info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1
            else { throw HistoryExportError.sourceDestination }
            return Self(info)
        }
    }

    private struct Original: Sendable {
        let lease: FilePreviewAccess
        let handle: FileHandle
        let identity: Identity

        init(_ reference: FileReference) throws {
            let access = try FileResolver().openPreview(reference)
            let url = try access.verifiedURL()
            let fd = open(url.path, O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOFOLLOW)
            guard fd >= 0 else { throw HistoryExportError.originalUnavailable }
            let input = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            var info = stat()
            guard fstat(fd, &info) == 0, reference.revision.matches(info),
                  info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1
            else { throw HistoryExportError.originalUnavailable }
            lease = access
            handle = input
            identity = Identity(info)
            try validate(against: nil)
        }

        func validate(against destination: Identity?) throws {
            let url = try lease.verifiedURL()
            var info = stat()
            guard fstat(handle.fileDescriptor, &info) == 0, info.st_nlink == 1,
                  Identity(info) == identity, try Identity.destination(url) == identity
            else { throw HistoryExportError.originalUnavailable }
            if destination?.device == identity.device && destination?.revision.inode == identity.revision.inode {
                throw HistoryExportError.sourceDestination
            }
        }

        func close() {
            try? handle.close()
            lease.close()
        }
    }
}
