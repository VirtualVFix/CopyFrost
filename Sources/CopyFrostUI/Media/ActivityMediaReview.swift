// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CopyFrostCore
import SwiftUI

public enum TextReviewDecision: Equatable, Sendable {
    case noRule
    case review(Transform)
    case incompatibleRule(String)
    case cancel
}

public extension TransformConfig {
    /// Only an absent or paused rule permits ordinary delivery without review.
    func resolve(explicit id: TransformID?, bundleID: String?, for row: HistoryRow,
                 autoPasteEnabled: Bool) -> TextReviewDecision {
        let access = PreviewActionAccess(row: row, recording: false, revealed: false)
        guard access.transformTarget(file: false, editable: false) == .text else { return .cancel }
        if let id {
            guard access.allowsTextTransform(id), let choice = transform(withID: id) else { return .cancel }
            return .review(choice)
        }
        guard let rule = autoTransform(forBundleID: bundleID) else { return .noRule }
        if access.allowsTextTransform(rule.id) { return .review(rule) }

        let command = RowDeliveryLabels(autoPasteEnabled: autoPasteEnabled).explicitCopy(alongsidePrimary: true).title
        return .incompatibleRule(String(
            localized: "history.transform.incompatibleCaptionRule",
            defaultValue: "This source app rule can’t transform a caption. To copy the original, right-click the item in History and choose “\(command)”.",
            comment: "An automatic transform was blocked. The argument is the History command that copies without applying rules or pasting."
        ))
    }

    /// Delivery rows omit media names. Reserve media actions by type even when no preview is available.
    func textReviewChoices(for row: HistoryRow, verifiedFile: Bool = false) -> [Transform] {
        let access = PreviewActionAccess(row: row, recording: false, revealed: false)
        guard access.transformTarget(file: verifiedFile, editable: verifiedFile) != nil else { return [] }
        return availableTransforms().filter { access.allowsTextTransform($0.id) }
    }
}

public enum ActivityMediaAction: String, Sendable, CaseIterable {
    case dimensions, mediaInfo, frame, fileName, imageMd, duration

    public var title: String {
        switch self {
        case .dimensions: String(localized: "Image dimensions")
        case .mediaInfo: String(localized: "Media summary")
        case .frame: String(localized: "Save frame as PNG…")
        case .fileName: BuiltinTransform.fileName.title
        case .imageMd: BuiltinTransform.imageMd.title
        case .duration: BuiltinTransform.duration.title
        }
    }

    public static func available(for row: HistoryRow) -> [Self] {
        guard eligible(row) else { return [] }
        let named = name(for: row) != nil
        switch row.primaryType {
        case .image: return named ? [.dimensions, .imageMd, .fileName] : [.dimensions]
        case .video: return [.frame, .mediaInfo, .duration] + (named ? [.fileName] : [])
        case .music: return [.duration, .mediaInfo] + (named ? [.fileName] : [])
        case .file: return named ? [.fileName] : []
        default: return []
        }
    }

    @MainActor public func isSelected(_ row: HistoryRow, in vm: HistoryPanelViewModel) -> Bool {
        guard !vm.isLocked, !vm.isPanelHidden, !vm.isMaskedForRecording, !vm.isAuthenticating,
              vm.hasCurrentResults, vm.loadState == .loaded, vm.selectedID == row.id,
              !vm.allowsPeek || vm.peekedID == row.id,
              vm.rows.first(where: { $0.id == row.id }) == row, vm.permits(vm.actionTarget(for: row)),
              Self.available(for: row).contains(self) else { return false }
        if let builtin = BuiltinTransform(rawValue: rawValue) {
            return vm.availableTransforms.contains(.builtin(builtin))
        }
        return true
    }

    @MainActor func request(for row: HistoryRow, in vm: HistoryPanelViewModel, preview: MediaPreviewModel) {
        guard let review = vm.onActivityMedia, isSelected(row, in: vm),
              preview.verifyForTransform() else { return }
        review(row, self)
    }

    static func eligible(_ row: HistoryRow) -> Bool {
        row.revision != nil && row.isAvailable && row.isLive(at: Date()) &&
            !row.isProtected && !row.redacted && !(row.isProxy && row.hasFileURL)
    }

    static func name(for row: HistoryRow) -> String? {
        let candidate = row.isProxy || row.hasFileURL ? row.referenceName : row.fileName
        guard let candidate, (1...255).contains(candidate.utf8.count),
              candidate != ".", candidate != "..", !candidate.allSatisfy(\.isWhitespace),
              candidate.rangeOfCharacter(from: .controlCharacters.union(.newlines)
                .union(CharacterSet(charactersIn: "/\\:"))) == nil else { return nil }
        return candidate
    }
}

/// Keeps one verified source open through review and the final delivery check.
public final class ActivityMediaReview: Sendable {
    public static let unavailableMessage = String(
        localized: "preview.media.transform.unavailable",
        defaultValue: "This item is unavailable. Check the original and try again.",
        comment: "Shown when a media transform can no longer verify the selected source."
    )

    public enum Decision: Sendable {
        case copy(PasteRequest)
        case frame(Data)
    }

    let action: ActivityMediaAction
    let row: HistoryRow
    private let media: HistoryMedia
    private let source: MediaSource

    private init(_ media: HistoryMedia, row: HistoryRow, action: ActivityMediaAction, source: MediaSource) {
        self.media = media
        self.row = row
        self.action = action
        self.source = source
    }

    public static func open(_ media: HistoryMedia, row: HistoryRow, action: ActivityMediaAction) async throws -> ActivityMediaReview {
        try Task.checkCancellation()
        guard ActivityMediaAction.available(for: row).contains(action),
              PreviewIdentity.matchesMedia(media, row: row) else { throw MediaPreviewError.unavailable }
        switch media {
        case .inline(let uti, _):
            guard PasteboardUTI.mediaType(for: uti) == row.primaryType ||
                    (row.primaryType == .file && uti == PasteboardUTI.pdf)
            else { throw MediaPreviewError.unsupported }
        case .original(let reference), .proxy(let reference):
            guard reference.primaryType == row.primaryType else { throw MediaPreviewError.unavailable }
        }
        let source = try MediaSource(media)
        let review = ActivityMediaReview(media, row: row, action: action, source: source)
        guard review.isCurrent() else {
            review.close()
            throw MediaPreviewError.unavailable
        }
        return review
    }

    public func isCurrent() -> Bool {
        guard !Task.isCancelled, ActivityMediaAction.eligible(row), (try? source.verify()) != nil else { return false }
        if source.reference != nil, action == .fileName || action == .imageMd {
            guard let name = ActivityMediaAction.name(for: row), let current = source.metadata.fileName,
                  name.utf8.elementsEqual(current.utf8) else { return false }
        }
        return true
    }

    public func matches(_ fresh: HistoryMedia, row live: HistoryRow) -> Bool {
        guard live.id == row.id, live.revision == row.revision, live.primaryType == row.primaryType,
              live.pinned == row.pinned, live.expiresAt == row.expiresAt,
              live.isProxy == row.isProxy, live.hasFileURL == row.hasFileURL,
              ActivityMediaAction.eligible(live), isCurrent() else { return false }
        if action == .fileName || action == .imageMd {
            guard let expected = ActivityMediaAction.name(for: row), let current = ActivityMediaAction.name(for: live),
                  expected.utf8.elementsEqual(current.utf8) else { return false }
        }
        switch (media, fresh) {
        case (.inline(let uti, let bytes), .inline(let otherUTI, let other)):
            return uti == otherUTI && bytes == other
        case (.original(let prior), .original(let next)), (.proxy(let prior), .proxy(let next)):
            return prior == next
        default:
            return false
        }
    }

    public func close() { source.close() }
    deinit { close() }

    private static func checkText(_ text: String) throws {
        let value = try TransformLimits.result(text)
        let result = Classifier().classify(text: value, types: [PasteboardUTI.utf8PlainText])
        guard result.rule == .tag, !result.labels.contains(where: \.isCredentialShape) else {
            throw MediaPreviewError.unsupported
        }
    }

    static func plainText(_ text: String) throws -> PasteRequest {
        try checkText(text)
        return PasteRequest(formats: [.init(uti: PasteboardUTI.utf8PlainText, data: Data(text.utf8))], plainText: text,
                            concealed: false, sourceBundleID: nil)
    }

    func mediaDuration() async throws -> Double {
        guard isCurrent(), row.primaryType == .video || row.primaryType == .music else {
            throw MediaPreviewError.unavailable
        }
        let value = try await ActivityMediaActions.withPrepared(media, type: row.primaryType) { $0.metadata.duration }
        guard isCurrent(), let duration = value,
              duration.isFinite, duration > 0, duration <= 7 * 86400 else { throw MediaPreviewError.unavailable }
        return duration
    }

    func derive(at seconds: Double) async throws -> Decision {
        try Task.checkCancellation()
        guard isCurrent() else { throw MediaPreviewError.unavailable }
        let text: String
        switch action {
        case .dimensions:
            text = try await ActivityMediaActions.dimensions(for: media)
        case .mediaInfo:
            text = try await ActivityMediaActions.mediaInfo(for: media, type: row.primaryType)
        case .frame:
            let png = try await ActivityMediaActions.framePNG(for: media, at: seconds)
            guard isCurrent() else { throw MediaPreviewError.unavailable }
            return .frame(png)
        case .fileName, .imageMd:
            guard let name = ActivityMediaAction.name(for: row) else { throw MediaPreviewError.unsupported }
            try Self.checkText(name)
            let stem = (name as NSString).deletingPathExtension
            if !stem.isEmpty && stem != name { try Self.checkText(stem) }
            text = try (action == .fileName ? BuiltinTransform.fileName : .imageMd).apply(name)
        case .duration:
            let duration = try await mediaDuration()
            let milliseconds = max(1, Int((duration * 1000).rounded()))
            let clock = try BuiltinTransform.duration.apply(String(milliseconds / 1000))
            text = milliseconds % 1000 == 0 ? clock : clock + String(format: ".%03d", milliseconds % 1000)
        }
        let request = try Self.plainText(text)
        guard isCurrent() else { throw MediaPreviewError.unavailable }
        return .copy(request)
    }

    @MainActor public func present(in window: NSPanel, parent: NSWindow,
                                   isCurrent: @escaping @MainActor () -> Bool) async -> Decision? {
        let sheet = ActivityMediaSheet(window: window)
        let valid = { @MainActor in isCurrent() && self.isCurrent() }
        let monitor = Task { @MainActor in
            while !Task.isCancelled {
                guard valid() else { sheet.finish(nil); return }
                let remaining = self.row.pinned ? 1 : self.row.expiresAt?.timeIntervalSinceNow ?? 1
                do { try await Task.sleep(for: .seconds(max(0.001, min(remaining, 0.1)))) }
                catch { return }
            }
        }
        defer { monitor.cancel() }
        return await withTaskCancellationHandler {
            await sheet.present(self, parent: parent, valid: valid)
        } onCancel: {
            Task { @MainActor in sheet.finish(nil) }
        }
    }
}

@MainActor private final class ActivityMediaSheet {
    let window: NSPanel
    private var completion: CheckedContinuation<ActivityMediaReview.Decision?, Never>?

    init(window: NSPanel) { self.window = window }

    func present(_ review: ActivityMediaReview, parent: NSWindow,
                 valid: @escaping @MainActor () -> Bool) async -> ActivityMediaReview.Decision? {
        await withCheckedContinuation { continuation in
            completion = continuation
            guard valid(), parent.isVisible, parent.attachedSheet == nil else { finish(nil); return }
            let view = ActivityMediaReviewView(review: review, valid: valid) { [weak self] result in
                self?.finish(valid() ? result : nil)
            }
            window.title = review.action.title
            window.styleMask.insert(.fullSizeContentView)
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.setAccessibilityIdentifier("activity.media.window")
            let controller = NSHostingController(rootView: view)
            controller.safeAreaRegions = []
            window.contentViewController = controller
            window.setContentSize(controller.view.fittingSize)
            CopyFrostAppearance.prepare(window)
            guard valid() else { finish(nil); return }
            parent.beginSheet(window) { [weak self] _ in
                Task { @MainActor in self?.finish(nil) }
            }
        }
    }

    func finish(_ result: ActivityMediaReview.Decision?) {
        guard let pending = completion else { return }
        completion = nil
        window.sheetParent?.endSheet(window)
        window.orderOut(nil)
        window.contentViewController = nil
        pending.resume(returning: result)
    }
}

private struct ActivityMediaReviewView: View {
    let review: ActivityMediaReview
    let valid: @MainActor () -> Bool
    let finish: @MainActor (ActivityMediaReview.Decision?) -> Void
    @State private var duration: Double?
    @State private var seconds = 0.0
    @State private var token = UUID()
    @State private var result: ActivityMediaReview.Decision?
    @State private var preview: NSImage?
    @State private var failed = false

    private var frame: Bool { review.action == .frame }

    var body: some View {
        let generation = token
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TransformTile(symbol: frame ? "film" : "doc.text")
                Text(review.action.title).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { finish(nil) } label: { Image(systemName: "xmark") }
                    .buttonStyle(ReviewIconStyle()).accessibilityLabel("Close review")
            }
            if frame {
                HStack {
                    Text("Frame time")
                    Slider(value: Binding(get: { seconds }, set: {
                        seconds = $0
                        result = nil
                        preview = nil
                        failed = false
                        token = UUID()
                    }), in: 0...lastTime)
                    .disabled(duration == nil)
                    .accessibilityLabel("Frame time in seconds")
                    .accessibilityIdentifier("activity.media.time")
                    Text(String(format: "%.3f s", seconds)).monospacedDigit()
                }
            }
            Text("Result").foregroundStyle(.secondary)
            Group {
                if case .copy(let request) = result, let text = request.plainText {
                    ScrollView {
                        Text(verbatim: text).textSelection(.disabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    }
                } else if case .frame = result, let image = preview {
                    Image(nsImage: image).resizable().scaledToFit().allowsHitTesting(false)
                        .accessibilityLabel("Selected movie frame")
                } else if failed {
                    Text("This result is unavailable. Check the original or try another selection.")
                        .foregroundStyle(.secondary).padding(12)
                } else {
                    ProgressView().controlSize(.small).accessibilityLabel("Preparing result")
                }
            }
            .frame(maxWidth: .infinity).frame(height: frame ? 224 : 90)
            .transformSurface(.field, radius: 7)
            .accessibilityIdentifier("activity.media.result")
            Text(frame ? String(localized: "Choose where to save a separate PNG. The movie stays unchanged.")
                       : String(localized: "Only this text will be copied. The original stays unchanged."))
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { finish(nil) }
                    .buttonStyle(ReviewButtonStyle()).keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("activity.media.cancel")
                Button(frame ? String(localized: "Save PNG…") : String(localized: "Copy result")) {
                    guard token == generation, let result, valid() else { return }
                    finish(result)
                }
                .buttonStyle(ReviewButtonStyle(primary: true)).disabled(result == nil)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("activity.media.use")
            }
        }
        .padding(18).frame(width: 500)
        .transformSurface(.plate)
        .task(id: generation) {
            guard valid(), generation == token else { return }
            do {
                if frame, duration == nil {
                    let length = try await review.mediaDuration()
                    guard valid(), generation == token, !Task.isCancelled else { return }
                    duration = length
                } else if frame {
                    try await Task.sleep(for: .milliseconds(200))
                }
                guard valid(), generation == token, !Task.isCancelled else { return }
                let value = try await review.derive(at: seconds)
                guard valid(), generation == token, !Task.isCancelled else { return }
                if case .frame(let data) = value {
                    guard let image = NSImage(data: data) else { throw MediaPreviewError.unsupported }
                    preview = image
                }
                result = value
            } catch {
                guard valid(), generation == token, !Task.isCancelled else { return }
                failed = true
            }
        }
        .onDisappear {
            token = UUID()
            result = nil
            preview = nil
        }
    }

    private var lastTime: Double {
        guard let duration else { return 1 }
        return max(duration / 2, duration - 0.001)
    }
}
