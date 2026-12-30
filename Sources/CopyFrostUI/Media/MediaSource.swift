// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import Darwin
import Foundation
import UniformTypeIdentifiers

public enum MediaPreviewError: Error, Equatable, Sendable {
    case unavailable, unsupported, tooLarge, conflict, permissionDenied, savedNeedsRefresh
}

public struct MediaMetadata: Sendable {
    public let fileName: String?
    public let byteCount: Int
    public internal(set) var format: String
    public internal(set) var width: Int?
    public internal(set) var height: Int?
    public internal(set) var frames: Int?
    public internal(set) var pageCount: Int?
    public internal(set) var dpiX: Double?
    public internal(set) var dpiY: Double?
    public internal(set) var colorSpace: String?
    public internal(set) var hasAlpha: Bool?
    public internal(set) var duration: Double?
    public internal(set) var frameRate: Double?
    public internal(set) var sampleRate: Double?
    public internal(set) var channels: Int?
    public internal(set) var videoCodec: String?
    public internal(set) var audioCodec: String?
    public internal(set) var hasAudio: Bool?
}

/// Immutable source identity, with reads and revocation serialized on one lock.
final class MediaSource: @unchecked Sendable {
    static let maxText = 1_048_576
    static let maxDocument = 32 * 1_048_576
    static let maxImage = 50 * 1_048_576
    static let maxChunk = 256 * 1024

    let metadata: MediaMetadata
    let uti: String
    let ext: String
    let reference: FileReference?

    private let lock = NSLock()
    private let lease: FilePreviewAccess?
    private var file: FileHandle?
    private var bytes: Data?

    init(_ media: HistoryMedia) throws {
        try Task.checkCancellation()
        let resolver = FileResolver()
        let ref: FileReference
        switch media {
        case .inline(let uti, let data):
            guard uti != PasteboardUTI.originalFile, uti != PasteboardUTI.fileReference,
                  uti != PasteboardUTI.fileURL else { throw MediaPreviewError.unsupported }
            guard !data.isEmpty, data.count <= Self.maxImage else { throw MediaPreviewError.tooLarge }
            self.uti = uti
            ext = PasteboardUTI.fileExtension(forUTI: uti) ?? ""
            metadata = MediaMetadata(fileName: nil, byteCount: data.count,
                                     format: ext.isEmpty ? String(localized: "Media") : ext.uppercased())
            reference = nil
            lease = nil
            bytes = data
            return
        case .proxy(let reference), .original(let reference):
            ref = reference
        }

        guard let access = try? resolver.openPreview(ref), let url = try? access.verifiedURL()
        else { throw MediaPreviewError.unavailable }
        let fd = Darwin.open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw MediaPreviewError.permissionDenied }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        guard let count = Self.verifiedSize(handle, lease: access) else {
            try? handle.close()
            throw MediaPreviewError.unavailable
        }
        lease = access
        reference = ref
        file = handle
        ext = url.pathExtension.lowercased()
        uti = UTType(filenameExtension: ext)?.identifier ?? "public.data"
        metadata = MediaMetadata(fileName: url.lastPathComponent, byteCount: count,
                                 format: ext.isEmpty ? String(localized: "File") : ext.uppercased())
    }

    private static func verifiedSize(_ handle: FileHandle, lease: FilePreviewAccess) -> Int? {
        guard let url = try? lease.verifiedURL() else { return nil }
        var actual = stat(), named = stat()
        guard fstat(handle.fileDescriptor, &actual) == 0, lstat(url.path, &named) == 0,
              actual.st_mode & S_IFMT == S_IFREG, actual.st_nlink == 1, actual.st_size >= 0,
              named.st_dev == actual.st_dev, named.st_ino == actual.st_ino,
              named.st_size == actual.st_size, (try? lease.verifiedURL()) != nil else { return nil }
        return Int(actual.st_size)
    }

    private func valid() -> Bool {
        guard !Task.isCancelled else { return false }
        if let file, let lease { return Self.verifiedSize(file, lease: lease) == metadata.byteCount }
        return bytes != nil
    }

    func verify() throws {
        try Task.checkCancellation()
        guard lock.withLock({ valid() }) else { throw MediaPreviewError.unavailable }
    }

    func read(offset: Int, count: Int) throws -> Data {
        guard offset >= 0, count >= 0, count <= Self.maxChunk, offset <= metadata.byteCount,
              count <= metadata.byteCount - offset else { throw MediaPreviewError.tooLarge }
        return try lock.withLock {
            guard valid() else { throw MediaPreviewError.unavailable }
            if let bytes {
                let start = bytes.startIndex + offset
                return bytes.subdata(in: start..<(start + count))
            }
            guard let file else { throw MediaPreviewError.unavailable }
            if count == 0 { return Data() }
            var result = Data(count: count)
            let read = result.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) -> Int in
                guard let address = raw.baseAddress else { return 0 }
                return pread(file.fileDescriptor, address, count, off_t(offset))
            }
            guard read == count, valid() else { throw MediaPreviewError.unavailable }
            return result
        }
    }

    func data(limit: Int) throws -> Data {
        let size = metadata.byteCount
        guard size <= limit else { throw MediaPreviewError.tooLarge }
        try verify()
        if let inline = lock.withLock({ bytes }) { return inline }
        var result = Data()
        result.reserveCapacity(size)
        while result.count < size {
            try Task.checkCancellation()
            result.append(try read(offset: result.count, count: min(size - result.count, Self.maxChunk)))
        }
        try verify()
        return result
    }

    func close() {
        lock.withLock {
            try? file?.close()
            file = nil
            bytes = nil
            lease?.close()
        }
    }

    deinit { close() }
}
