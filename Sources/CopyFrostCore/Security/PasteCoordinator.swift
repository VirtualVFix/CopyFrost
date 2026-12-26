// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The decrypted payload to place on the pasteboard for a paste. Built by
/// `HistoryQuery.pasteRequest(for:)` from a row's sealed content. Carries the
/// secrecy flag so the coordinator can mark a re-placed credential concealed.
/// Ungated (no AppKit) so `HistoryQuery` in CopyFrostCore can return it.
public struct PasteRequest: Sendable {
    public struct Format: Sendable {
        public let uti: String
        public let data: Data
        public init(uti: String, data: Data) {
            self.uti = uti
            self.data = data
        }
    }

    public let formats: [Format]
    public let plainText: String?
    /// True for credential / redacted / secret-shaped items. When set, the write
    /// stamps `org.nspasteboard.ConcealedType` so other clipboard managers and our
    /// own poller skip the re-placed plaintext (CLAUDE.md §6).
    public let concealed: Bool
    public let sourceBundleID: String?
    public let fileReference: FileReference?

    public init(formats: [Format], plainText: String?, concealed: Bool, sourceBundleID: String?,
                fileReference: FileReference? = nil) {
        self.formats = formats
        self.plainText = plainText
        self.concealed = concealed
        self.sourceBundleID = sourceBundleID
        self.fileReference = fileReference
    }
}

#if canImport(AppKit)
import AppKit

@MainActor
public final class PasteCoordinator {
    public enum Mode: Sendable {
        case fullFormats
        case plainTextOnly
    }

    public struct Intent: Sendable {
        fileprivate let token: UUID
        fileprivate let targetID: UUID?
        fileprivate let changeCount: Int
    }

    private var currentIntent = UUID()

    public func beginIntent() -> Intent {
        invalidateIntents()
        return Intent(token: currentIntent, targetID: target?.id, changeCount: pasteboard.changeCount)
    }

    public func invalidateIntents() {
        currentIntent = UUID()
    }

    struct Target {
        let id = UUID()
        let isFrontmost: @MainActor () -> Bool
        let activate: @MainActor () -> Bool
    }

    private let pasteboard: NSPasteboard
    private let frontmost: () -> NSRunningApplication?
    private let onBeforePasteboardWrite: () async -> Void
    private let onPasteboardWrite: (Int) async -> Void
    private let onPasteboardWriteAborted: () async -> Void
    private let accessibilityGranted: () -> Bool
    private let sendKeystroke: (@MainActor () -> AutoPasteResult)?
    private(set) var capturedActiveApp: NSRunningApplication?
    var target: Target?
    var publish: @MainActor (NSPasteboardItem, NSPasteboard.ContentsOptions) -> Int?

    public var onBeforeKeystroke: (() -> Void)?
    public var targetAppDisplayName: String? { capturedActiveApp?.localizedName }

    public init(
        pasteboard: NSPasteboard = .general,
        frontmost: @escaping () -> NSRunningApplication? = { NSWorkspace.shared.frontmostApplication },
        onBeforePasteboardWrite: @escaping () async -> Void = {},
        onPasteboardWrite: @escaping (Int) async -> Void = { _ in },
        onPasteboardWriteAborted: @escaping () async -> Void = {},
        accessibilityGranted: @escaping () -> Bool = { AccessibilityPermission.isGranted },
        sendKeystroke: (@MainActor () -> AutoPasteResult)? = nil
    ) {
        self.pasteboard = pasteboard
        self.frontmost = frontmost
        self.onBeforePasteboardWrite = onBeforePasteboardWrite
        self.onPasteboardWrite = onPasteboardWrite
        self.onPasteboardWriteAborted = onPasteboardWriteAborted
        self.accessibilityGranted = accessibilityGranted
        self.sendKeystroke = sendKeystroke
        self.publish = { item, options in
            let count = pasteboard.prepareForNewContents(with: options)
            guard pasteboard.changeCount == count, pasteboard.writeObjects([item]) else { return nil }
            return pasteboard.changeCount
        }
    }

    public func rememberActiveApp() {
        invalidateIntents()
        // Retaining the last display name never authorizes reuse of a stale target.
        target = nil
        guard let app = frontmost(), app.processIdentifier > 0,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        capturedActiveApp = app
        target = Target(
            isFrontmost: { [frontmost] in !app.isTerminated && frontmost() == app },
            activate: { !app.isTerminated && app.activate(options: []) }
        )
    }

    public func paste(
        _ request: PasteRequest, mode: Mode, autoPasteEnabled: Bool,
        intent: Intent? = nil, isCurrent: @MainActor () -> Bool = { true }
    ) async -> AutoPasteResult {
        let expected = target
        let selection = intent ?? beginIntent()
        var access: FilePreviewAccess?
        defer { access?.close() }
        let result = await place(request, mode: mode, intent: selection, isCurrent: isCurrent, access: &access)
        guard let count = result.count else { return result.status }

        @MainActor func invalidation() -> AutoPasteResult? {
            guard !Task.isCancelled, isCurrent(), selection.token == currentIntent else { return .cancelledAfterWrite }
            guard pasteboard.changeCount == count else { return .clipboardChanged }
            if let access, (try? access.verifiedURL()) == nil { return .cancelledAfterWrite }
            return nil
        }
        if let failure = invalidation() { return failure }
        guard autoPasteEnabled else { return .disabled }
        #if COPYFROST_AUTO_PASTE
        guard accessibilityGranted() else { return .notPermitted }
        guard let expected, target?.id == expected.id, expected.isFrontmost() else { return .targetUnavailable }

        @MainActor func dispatchFailure() -> AutoPasteResult? {
            if let failure = invalidation() { return failure }
            guard target?.id == expected.id, expected.isFrontmost() else { return .targetUnavailable }
            guard accessibilityGranted() else { return .notPermitted }
            return nil
        }

        onBeforeKeystroke?()
        if let failure = dispatchFailure() { return failure }
        guard expected.activate() else { return .targetUnavailable }
        do {
            try await Task.sleep(for: .milliseconds(60))
        } catch {
            return .cancelledAfterWrite
        }
        if let failure = dispatchFailure() { return failure }
        return sendKeystroke?() ?? AutoPaster.sendCommandV(validate: dispatchFailure)
        #else
        return .disabled
        #endif
    }

    @discardableResult
    public func copyToClipboard(
        _ request: PasteRequest, intent: Intent? = nil, isCurrent: @MainActor () -> Bool = { true }
    ) async -> AutoPasteResult {
        let selection = intent ?? beginIntent()
        var access: FilePreviewAccess?
        defer { access?.close() }
        let result = await place(request, mode: .fullFormats, intent: selection, isCurrent: isCurrent, access: &access)
        guard let count = result.count else { return result.status }
        guard !Task.isCancelled, isCurrent(), selection.token == currentIntent else { return .cancelledAfterWrite }
        if let access, (try? access.verifiedURL()) == nil { return .cancelledAfterWrite }
        return pasteboard.changeCount == count ? .copied : .clipboardChanged
    }

    private func place(
        _ request: PasteRequest, mode: Mode, intent: Intent, isCurrent: @MainActor () -> Bool,
        access: inout FilePreviewAccess?
    ) async -> (status: AutoPasteResult, count: Int?) {
        guard !Task.isCancelled, isCurrent(), intent.token == currentIntent,
              intent.targetID == target?.id else { return (.cancelled, nil) }
        guard pasteboard.changeCount == intent.changeCount else { return (.clipboardChanged, nil) }
        switch mode {
        case .plainTextOnly:
            guard request.plainText?.isEmpty == false else { return (.unsupportedFormat, nil) }
        case .fullFormats:
            guard request.fileReference != nil || request.formats.contains(where: {
                PasteboardUTI.isSupportedPayload($0.uti) && !$0.data.isEmpty
            }) else { return (.unsupportedFormat, nil) }
        }
        do { access = try fileAccess(for: request, mode: mode) }
        catch { return (.unsupportedFormat, nil) }
        guard let item = preparedItem(request, mode: mode, access: access) else { return (.writeFailed, nil) }
        await onBeforePasteboardWrite()
        guard !Task.isCancelled, isCurrent(), intent.token == currentIntent,
              intent.targetID == target?.id else {
            await onPasteboardWriteAborted()
            return (.cancelled, nil)
        }
        if let access, (try? access.verifiedURL()) == nil {
            await onPasteboardWriteAborted()
            return (.unsupportedFormat, nil)
        }
        guard intent.changeCount == pasteboard.changeCount else {
            await onPasteboardWriteAborted()
            return (.clipboardChanged, nil)
        }
        guard let count = publish(item, request.concealed ? .currentHostOnly : []) else {
            await onPasteboardWriteAborted()
            return (.writeFailed, nil)
        }
        await onPasteboardWrite(count)
        return (.copied, count)
    }

    @discardableResult
    func writeToPasteboard(_ request: PasteRequest, mode: Mode) -> Int? {
        let access: FilePreviewAccess?
        do { access = try fileAccess(for: request, mode: mode) } catch { return nil }
        defer { access?.close() }
        guard let item = preparedItem(request, mode: mode, access: access) else { return nil }
        return publish(item, request.concealed ? .currentHostOnly : [])
    }

    private func fileAccess(for request: PasteRequest, mode: Mode) throws -> FilePreviewAccess? {
        // Never reconstruct identity from a legacy path or forward an internal format.
        guard !request.formats.contains(where: {
            $0.uti == PasteboardUTI.fileURL || $0.uti == PasteboardUTI.fileReference || $0.uti == PasteboardUTI.originalFile
        })
        else { throw FileAccessError.invalidReference }
        guard let reference = request.fileReference else { return nil }
        guard case .fullFormats = mode, request.formats.isEmpty, request.plainText == nil
        else { throw FileAccessError.invalidReference }
        return try FileResolver().openPreview(reference)
    }

    private func preparedItem(_ request: PasteRequest, mode: Mode, access: FilePreviewAccess?) -> NSPasteboardItem? {
        let item = NSPasteboardItem()
        switch mode {
        case .plainTextOnly:
            guard let text = request.plainText, !text.isEmpty,
                  item.setString(text, forType: .string) else { return nil }
        case .fullFormats:
            if let access {
                guard let url = try? access.verifiedURL(),
                      item.setString(url.absoluteString, forType: .fileURL) else { return nil }
            } else {
                for format in request.formats where PasteboardUTI.isSupportedPayload(format.uti) {
                    guard !format.data.isEmpty else { continue }
                    guard item.setData(format.data, forType: .init(format.uti)) else { return nil }
                }
            }
            guard !item.types.isEmpty else { return nil }
        }

        // Assemble metadata before any representation becomes visible to another process.
        if request.concealed,
           !item.setData(Data([0]), forType: .init(PasteboardMarker.concealed.rawValue)) { return nil }
        if let source = request.sourceBundleID,
           !item.setString(source, forType: .init(PasteboardMarker.source.rawValue)) { return nil }
        return item
    }
}
#endif
