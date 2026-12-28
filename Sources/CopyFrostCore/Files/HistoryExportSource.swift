// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import ImageIO

public enum HistoryExportContent: Sendable {
    case record
    case videoFrame(id: UUID, revision: UUID, png: Data)

    public func permits(_ row: HistoryRow) -> Bool {
        guard case let .videoFrame(id, revision, png) = self else { return true }
        return row.id == id && row.revision == revision && row.primaryType == .video &&
            !row.isProtected && row.isAvailable && row.isLive(at: Date()) &&
            !png.isEmpty && png.count <= AppSettings.maximumImageBytes
    }

    // ImageIO can decode the first image even when other data follows its end marker.
    private static func hasSinglePNGContainer(_ png: Data) -> Bool {
        var chunks = png.dropFirst(8)
        while chunks.count >= 12, !Task.isCancelled {
            let length = chunks.prefix(4).reduce(0) { ($0 << 8) | Int($1) }
            guard length <= chunks.count - 12 else { return false }
            let name = chunks.dropFirst(4).prefix(4)
            if name.elementsEqual("acTL".utf8) { return false }
            if name.elementsEqual("IEND".utf8) {
                return length == 0 && chunks.count == 12 && chunks.suffix(4).elementsEqual([174, 66, 96, 130])
            }
            chunks = chunks.dropFirst(length + 12)
        }
        return false
    }

    // Match ActivityMediaActions before allocating decoded pixels.
    static func fitsFrame(width: Int, height: Int) -> Bool {
        (1...4096).contains(width) && (1...4096).contains(height) && width <= 10_000_000 / height
    }

    static func validatePNG(_ png: Data) async throws {
        guard !Task.isCancelled else { throw HistoryExportError.cancelled }
        guard png.count <= AppSettings.maximumImageBytes,
              ImageBudget.matchesFileType(PasteboardUTI.png, data: png),
              hasSinglePNGContainer(png),
              let source = CGImageSourceCreateWithData(png as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetType(source) as String? == PasteboardUTI.png,
              CGImageSourceGetCount(source) == 1, CGImageSourceGetStatus(source) == .statusComplete,
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              fitsFrame(width: width, height: height), !Task.isCancelled,
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
              image.width == width, image.height == height,
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
        else { throw HistoryExportError.unsupported }
    }
}

/// All checks belong to the same selection. The ticket must stay revoked after a lock or selection change.
public struct HistoryExportAccess: Sendable {
    let ifCurrent: @Sendable () -> Bool
    let isCurrent: @MainActor @Sendable (UUID, UUID) -> Bool
    let authorizeReveal: @MainActor @Sendable (UUID, UUID) async -> Bool
    let isRevealed: @MainActor @Sendable (UUID, UUID) -> Bool
    let willCommit: @MainActor @Sendable (URL) -> Bool

    /// isCurrent checks the live, unmasked selection. Reveal callbacks must match both arguments.
    /// willCommit must exclude watched-folder recapture or return false to veto the destination.
    public init(
        ifCurrent: @escaping @Sendable () -> Bool,
        isCurrent: @escaping @MainActor @Sendable (UUID, UUID) -> Bool,
        authorizeReveal: @escaping @MainActor @Sendable (UUID, UUID) async -> Bool,
        isRevealed: @escaping @MainActor @Sendable (UUID, UUID) -> Bool,
        willCommit: @escaping @MainActor @Sendable (URL) -> Bool
    ) {
        self.ifCurrent = ifCurrent
        self.isCurrent = isCurrent
        self.authorizeReveal = authorizeReveal
        self.isRevealed = isRevealed
        self.willCommit = willCommit
    }
}

/// The only retained output bytes are a confirmed frame. Stored content is read under a fresh grant.
public struct HistoryExportSource: Sendable {
    public let id: UUID
    public let revision: UUID
    public let isProtected: Bool
    public let isPersonal: Bool
    public let isFile: Bool
    public private(set) var suggestedBase: String
    public private(set) var formats: [HistoryExportFormat]
    let access: HistoryExportAccess
    private let query: HistoryQuery
    private let type: PrimaryType
    private let deadline: Date?
    private let content: HistoryExportContent
    private(set) var preparedIdentity: HistoryExportWriter.Identity?

    public var isVideoFrame: Bool {
        if case .videoFrame = content { return true }
        return false
    }

    @MainActor
    public static func prepare(
        row: HistoryRow, query: HistoryQuery, access: HistoryExportAccess,
        content: HistoryExportContent = .record
    ) async throws -> Self {
        guard content.permits(row), let revision = row.revision, row.isLive(at: Date()),
              !row.unreadable, !row.requiresRecopy
        else { throw HistoryExportError.unavailable }
        guard !Task.isCancelled, access.ifCurrent(), access.isCurrent(row.id, revision),
              let live = try await query.deliveryRow(for: row.id),
              live.revision == revision, live.isProtected == row.isProtected, content.permits(live),
              live.primaryType == row.primaryType, live.isLive(at: Date()),
              !Task.isCancelled, access.ifCurrent(), access.isCurrent(row.id, revision)
        else { throw HistoryExportError.cancelled }
        guard row.isAvailable, live.isAvailable else { throw HistoryExportError.originalUnavailable }
        if live.isProtected {
            guard await access.authorizeReveal(row.id, revision) else { throw HistoryExportError.cancelled }
        }
        var source = Self(
            id: row.id, revision: revision, isProtected: live.isProtected,
            isPersonal: live.primaryType == .personalInfo, isFile: live.isProxy || live.hasFileURL,
            suggestedBase: "", formats: [], access: access, query: query, type: live.primaryType,
            deadline: live.pinned ? nil : live.expiresAt, content: content
        )
        if case .videoFrame(_, _, let png) = content {
            try await HistoryExportContent.validatePNG(png)
            let original = try await source.checkedVideoReference()
            source.preparedIdentity = try await HistoryExportWriter.prepareIdentity(for: original)
            try source.checkAccess()
            source.formats = [.videoFrame]
            source.suggestedBase = String(localized: "Video frame", comment: "Suggested file name, no slash or colon")
            return source
        }
        let request = try await source.request()
        try source.checkAccess()
        source.preparedIdentity = try await HistoryExportWriter.prepareIdentity(for: request.fileReference)
        try source.checkAccess()
        source.formats = HistoryExportFormat.choices(for: request, row: row)
        guard let first = source.formats.first else { throw HistoryExportError.unsupported }
        if source.isProtected {
            source.suggestedBase = String(localized: "Protected item", comment: "Suggested file name, no slash or colon")
        } else if source.isPersonal {
            source.suggestedBase = String(localized: "Personal item", comment: "Suggested file name, no slash or colon")
        } else if let file = request.fileReference?.capturedName ?? row.fileName,
                  let name = try? first.filename(base: (file as NSString).deletingPathExtension) {
            source.suggestedBase = (name as NSString).deletingPathExtension
        } else {
            source.suggestedBase = String(localized: "CopyFrost item", comment: "Suggested file name, no slash or colon")
        }
        return source
    }

    public func preferredFormat(_ preference: HistoryExportTextFormat) -> HistoryExportFormat {
        if type == .text, !isProtected, preference != .matchContent,
           let chosen = formats.first(where: { $0.kind == (preference == .markdown ? .markdown : .plainText) }) {
            return chosen
        }
        return formats[0]
    }

    @MainActor
    public func checkAccess() throws {
        if let deadline, deadline < Date() { throw HistoryExportError.unavailable }
        guard !Task.isCancelled, access.ifCurrent(), access.isCurrent(id, revision),
              !isProtected || access.isRevealed(id, revision) else { throw HistoryExportError.cancelled }
    }

    @MainActor
    func checkedRow() async throws -> HistoryRow {
        try checkAccess()
        guard let row = try await query.deliveryRow(for: id), row.revision == revision,
              row.primaryType == type, row.isProtected == isProtected, row.isAvailable, row.isLive(at: Date()),
              content.permits(row)
        else { throw HistoryExportError.unavailable }
        try checkAccess()
        return row
    }

    private func checkedVideoReference() async throws -> FileReference? {
        let row = try await checkedRow()
        guard isVideoFrame, type == .video, !isProtected,
              let media = try await query.mediaPreview(for: id, revision: revision)
        else { throw isFile ? HistoryExportError.originalUnavailable : HistoryExportError.unavailable }
        _ = try await checkedRow()
        switch media {
        case .inline(let uti, let bytes) where !isFile && !bytes.isEmpty && PasteboardUTI.mediaType(for: uti) == .video:
            return nil
        case .original(let reference) where row.hasFileURL && reference.primaryType == .video:
            return reference
        case .proxy(let reference) where row.isProxy && reference.primaryType == .video:
            return reference
        default:
            throw HistoryExportError.unsupported
        }
    }

    enum Payload: Sendable {
        case record(PasteRequest)
        case videoFrame(png: Data, original: FileReference?)

        var reference: FileReference? {
            switch self {
            case .record(let request): request.fileReference
            case .videoFrame(_, let original): original
            }
        }
    }

    func payload() async throws -> Payload {
        switch content {
        case .record: return .record(try await request())
        case .videoFrame(_, _, let png): return .videoFrame(png: png, original: try await checkedVideoReference())
        }
    }

    private func request() async throws -> PasteRequest {
        _ = try await checkedRow()
        // This is the authenticated, public-format database read. No paste coordinator or pasteboard is involved.
        guard let request = try await query.pasteRequest(for: id, revision: revision),
              request.concealed == isProtected, (request.fileReference != nil) == isFile
        else { throw isFile ? HistoryExportError.originalUnavailable : HistoryExportError.unavailable }
        _ = try await checkedRow()
        return request
    }
}
