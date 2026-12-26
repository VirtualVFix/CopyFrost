// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import Foundation
import os

struct MediaTextEncoding: Sendable {
    let encoding: String.Encoding
    let bom: Data
    let lineEnding: String
    let text: String

    init(_ data: Data) throws {
        guard data.count <= MediaSource.maxText else { throw MediaPreviewError.tooLarge }
        if data.starts(with: [0xef, 0xbb, 0xbf]) {
            encoding = .utf8
            bom = Data(data.prefix(3))
        } else if data.starts(with: [0xff, 0xfe]) {
            encoding = .utf16LittleEndian
            bom = Data(data.prefix(2))
        } else if data.starts(with: [0xfe, 0xff]) {
            encoding = .utf16BigEndian
            bom = Data(data.prefix(2))
        } else {
            encoding = .utf8
            bom = Data()
        }
        let body = data.dropFirst(bom.count)
        guard let decoded = String(data: body, encoding: encoding),
              decoded.data(using: encoding) == body, !decoded.contains("\0") else {
            throw MediaPreviewError.unsupported
        }
        let ends = Set(decoded.filter { $0 == "\r\n" || $0 == "\r" || $0 == "\n" })
        // Avoid silently normalizing a mixed-ending file during an unrelated edit.
        guard ends.count <= 1 else { throw MediaPreviewError.unsupported }
        lineEnding = ends.first.map { String($0) } ?? "\n"
        text = Self.normalized(decoded)
    }

    private static func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    func encode(_ draft: String) throws -> Data {
        guard draft.utf8.count <= MediaSource.maxText else { throw MediaPreviewError.tooLarge }
        let restored = Self.normalized(draft).replacingOccurrences(of: "\n", with: lineEnding)
        guard !draft.contains("\0"), let data = restored.data(using: encoding, allowLossyConversion: false)
        else { throw MediaPreviewError.unsupported }
        guard data.count <= MediaSource.maxText - bom.count else { throw MediaPreviewError.tooLarge }
        return bom + data
    }
}

public struct MediaTextDocument: Sendable {
    public var text: String { representation.text }
    public let fileName: String
    public let isMarkdown: Bool
    fileprivate let original: Data
    fileprivate let representation: MediaTextEncoding
    private let reference: FileReference

    static let extensions: Set<String> = ["txt", "md", "markdown"]

    public static func open(_ media: HistoryMedia) async throws -> Self {
        let source = try MediaSource(media)
        defer { source.close() }
        return try read(source)
    }

    fileprivate static func read(_ source: MediaSource) throws -> Self {
        guard extensions.contains(source.ext), let fileName = source.metadata.fileName,
              let reference = source.reference else { throw MediaPreviewError.unsupported }
        let bytes = try source.data(limit: MediaSource.maxText)
        let representation = try MediaTextEncoding(bytes)
        try source.verify()
        return Self(fileName: fileName, isMarkdown: source.ext != "txt", original: bytes,
                    representation: representation, reference: reference)
    }

    /// The caller confirms this exact file and supplies a fresh, writable panel selection.
    public func save(
        _ draft: String, selectedURL: URL, ifCurrent: @escaping @Sendable () -> Bool
    ) async throws -> FileReference {
        try Task.checkCancellation()
        guard ifCurrent(), selectedURL.isFileURL, selectedURL.lastPathComponent == fileName
        else { throw MediaPreviewError.conflict }
        let output = try representation.encode(draft)
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        return try await withTaskCancellationHandler {
            let scoped = selectedURL.startAccessingSecurityScopedResource()
            defer { if scoped { selectedURL.stopAccessingSecurityScopedResource() } }
            let resolver = FileResolver()
            guard (try? resolver.relink(reference, to: selectedURL)) != nil else { throw MediaPreviewError.conflict }
            guard FileManager.default.isWritableFile(atPath: selectedURL.path)
            else { throw MediaPreviewError.permissionDenied }

            let result = OSAllocatedUnfairLock<Result<FileReference, MediaPreviewError>?>(initialState: nil)
            var error: NSError?
            let coordinator = NSFileCoordinator(filePresenter: nil)
            coordinator.coordinate(writingItemAt: selectedURL, options: .forReplacing, error: &error) { url in
                let current = { !cancelled.withLock { $0 } && ifCurrent() }
                let outcome = self.saveCoordinated(output, at: url, current: current)
                result.withLock { $0 = outcome }
            }
            guard let receipt = result.withLock({ $0 }) else { throw MediaPreviewError.permissionDenied }
            return try receipt.get()
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    private func saveCoordinated(
        _ output: Data, at url: URL, current: () -> Bool
    ) -> Result<FileReference, MediaPreviewError> {
        let resolver = FileResolver()
        guard current(), url.lastPathComponent == fileName,
              let verified = try? resolver.relink(reference, to: url),
              let source = try? MediaSource(.original(verified)) else { return .failure(.conflict) }
        defer { source.close() }
        guard let bytes = try? source.data(limit: MediaSource.maxText), bytes == original,
              (try? source.verify()) != nil, current() else { return .failure(.conflict) }
        if output == original { return .success(verified) }
        do { try output.write(to: url, options: .atomic) }
        catch { return .failure(.permissionDenied) }
        guard let replacement = try? resolver.capture(url),
              let saved = try? MediaSource(.original(replacement)) else { return .failure(.savedNeedsRefresh) }
        defer { saved.close() }
        guard (try? saved.data(limit: MediaSource.maxText)) == output else { return .failure(.savedNeedsRefresh) }
        return .success(replacement)
    }
}

/// Holds a read-only lease for the exact document shown in a file transform review.
public final class FileTransformSource: Sendable {
    private let source: MediaSource
    private let bytes: Data
    private let id: UUID
    private let revision: UUID
    private let proxy: Bool
    public let text: String

    private init(source: MediaSource, bytes: Data, text: String, row: HistoryRow, revision: UUID) {
        self.source = source
        self.bytes = bytes
        self.text = text
        id = row.id
        self.revision = revision
        proxy = row.isProxy
    }

    private static func eligible(_ row: HistoryRow) -> Bool {
        row.primaryType == .file && row.hasFileURL != row.isProxy && row.revision != nil &&
            row.isAvailable && !row.isProtected && row.isLive(at: Date())
    }

    @MainActor public static func isSelected(_ row: HistoryRow, in vm: HistoryPanelViewModel) -> Bool {
        eligible(row) && !vm.isMaskedForRecording && vm.hasCurrentResults && row.isSelectedInPreview(vm)
    }

    private static func reference(_ media: HistoryMedia, proxy: Bool) -> FileReference? {
        switch media {
        case .original(let ref) where !proxy: ref
        case .proxy(let ref) where proxy: ref
        default: nil
        }
    }

    public static func open(_ media: HistoryMedia, row: HistoryRow) async throws -> FileTransformSource {
        guard eligible(row), let revision = row.revision,
              reference(media, proxy: row.isProxy)?.primaryType == .file else { throw MediaPreviewError.unavailable }
        let source = try MediaSource(media)
        do {
            let document = try MediaTextDocument.read(source)
            // The editor normalizes line endings for editing. A transform must see the original ones.
            let text = document.text.replacingOccurrences(of: "\n", with: document.representation.lineEnding)
            guard !text.isEmpty else { throw MediaPreviewError.unsupported }
            try TransformLimits.check(text)
            let classification = Classifier().classify(text: text, types: [PasteboardUTI.utf8PlainText])
            guard classification.rule == .tag, !classification.labels.contains(where: \.isCredentialShape),
                  eligible(row) else { throw MediaPreviewError.unsupported }
            guard try source.data(limit: document.original.count) == document.original else {
                throw MediaPreviewError.conflict
            }
            return FileTransformSource(source: source, bytes: document.original, text: text, row: row, revision: revision)
        } catch {
            source.close()
            throw error
        }
    }

    public func matches(_ media: HistoryMedia, row: HistoryRow) -> Bool {
        Self.eligible(row) && row.id == id && row.revision == revision && row.isProxy == proxy &&
            Self.reference(media, proxy: proxy) == source.reference && isUnchanged()
    }

    public func transformInput(for request: PasteRequest, row: HistoryRow) -> PasteRequest? {
        guard !request.concealed, request.formats.isEmpty, request.plainText == nil,
              let reference = request.fileReference,
              matches(proxy ? .proxy(reference) : .original(reference), row: row) else { return nil }
        return PasteRequest(formats: [], plainText: text, concealed: false, sourceBundleID: request.sourceBundleID)
    }

    public func isUnchanged() -> Bool {
        // A same-size edit can restore the recorded modification date. Compare the entire bounded file.
        (try? source.read(offset: 0, count: bytes.count)) == bytes
    }

    public func close() { source.close() }
    deinit { close() }
}
