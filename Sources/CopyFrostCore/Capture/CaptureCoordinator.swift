// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import Foundation
import CryptoKit
import os

extension AppSettings {
    var allowsWatchedVideos: Bool { captureMediaEnabled && watchFolderVideos }
}

public enum InsertOutcome: Equatable, Sendable {
    /// A live twin (unexpired or pinned) with the same fingerprint was bumped in place.
    case bumped
    case protectionChanged(UUID)
    /// A bump that also replaced a payload that no longer opened. Only for a record that may be searched.
    case repaired(UUID)
    /// A fresh row was inserted. `purgedExpiredTwin` is the id of the expired-unpinned
    /// same-fingerprint row deleted in the same transaction (forward to
    /// SearchIndexing.remove), or nil when there was no twin.
    case inserted(purgedExpiredTwin: UUID?)
}

public protocol ClipStoring: Sendable {
    /// fix-16: the capture seam's one commit entry point. SELECT-then-branch on the incoming
    /// item's `content_hash` twin, all inside one transaction: a live twin (unexpired or pinned)
    /// bumps in place (identity, pin, payload ciphertext untouched); an expired-unpinned twin is
    /// purged and replaced; no twin inserts fresh. Replaces the former `insert`/`recentHash`/
    /// `touchLastSeen` trio so no path can destroy a row as an insert side effect.
    func insertOrBump(_ item: ClipItem, now: Date) async throws -> InsertOutcome
    func insertOrBump(_ item: ClipItem, now: Date, ifCurrent: @escaping @Sendable () -> Bool) async throws -> InsertOutcome
    /// Returns the evicted ids so the caller can prune the search index.
    @discardableResult
    func enforceCapacity(maxItems: Int) async throws -> [UUID]
    /// Never evicts `keeping`, the record a capture just inserted.
    func enforceCapacity(maxItems: Int, keeping: UUID) async throws -> [UUID]
    /// Returns the purged ids so the caller can prune the search index.
    @discardableResult
    func purgeExpired(now: Date) async throws -> [UUID]
    /// Seals and stores the recognized text of an image clip as a second payload row.
    /// Returns false (storing nothing) when the row is gone or expired-unpinned, so
    /// the caller skips the index add. Never called for masked rows (the capture-side
    /// gate runs before OCR); the read-side gates are the disclosure boundary.
    func attachOCRText(itemID: UUID, text: String, now: Date) async throws -> Bool
    func attachOCRText(itemID: UUID, text: String, now: Date, ifCurrent: @escaping @Sendable () -> Bool) async throws -> Bool
}

// Simple fakes only. A transactional store must recheck inside its write transaction.
public extension ClipStoring {
    func insertOrBump(_ item: ClipItem, now: Date, ifCurrent: @escaping @Sendable () -> Bool) async throws -> InsertOutcome {
        guard !Task.isCancelled, ifCurrent() else { throw CancellationError() }
        return try await insertOrBump(item, now: now)
    }

    func enforceCapacity(maxItems: Int, keeping: UUID) async throws -> [UUID] {
        try await enforceCapacity(maxItems: maxItems)
    }

    func attachOCRText(itemID: UUID, text: String, now: Date, ifCurrent: @escaping @Sendable () -> Bool) async throws -> Bool {
        guard !Task.isCancelled, ifCurrent() else { throw CancellationError() }
        return try await attachOCRText(itemID: itemID, text: text, now: now)
    }
}

public protocol ClassifierProtocol: Sendable {
    func classify(text: String?, types: [String]) -> ClassificationOutcome
}

public protocol CryptoBoxing: Sendable {
    var keyID: UUID { get }
    func seal(_ plaintext: Data, aad: Data) throws -> SealedPayload
    /// Keyed dedupe fingerprint (HMAC). Must be deterministic for identical input
    /// under the same key, and not reproducible without the key.
    func mac(_ data: Data) -> Data
}

/// fix-22: what an os_log line is allowed to say about an advertised UTI list. Third-party
/// apps control their own custom reverse-DNS UTI strings, which can embed identifying values,
/// so the unified log (unlike the app log, which already omits types entirely) gets the COUNT
/// plus only the well-known UTIs by name; anything else is counted but never named.
struct LoggableTypes: Equatable, Sendable {
    let count: Int
    let known: [String]
}

public struct SealedPayload: Hashable, Sendable {
    public let ciphertext: Data
    public let nonce: Data
    public let tag: Data
    public let keyID: UUID

    public init(ciphertext: Data, nonce: Data, tag: Data, keyID: UUID) {
        self.ciphertext = ciphertext
        self.nonce = nonce
        self.tag = tag
        self.keyID = keyID
    }
}

public actor CaptureCoordinator {
    private static let log = Logger(subsystem: "ai.copyfrost.CopyFrost", category: "capture")

    public enum SkipReason: String, Sendable {
        case concealedMarker
        case transientMarker
        case autoGeneratedMarker
        case deniedSource
        case accessDenied        // the user set accessBehavior = .alwaysDeny for CopyFrost
        case accessUndecided     // ui-15: accessBehavior == .ask; defer rather than read+prompt
        case clipboardImageDisabled  // the user turned off clipboard image/screenshot capture
        case captureTypeDisabled
        case originalFileNeeded
        case oversizedMedia
        case oversizedImage
        case oversizedText
        case empty
        case duplicate
        case classifierDrop
        /// fix-13: the pasteboard's changeCount moved between the first `types()` read and the
        /// last payload read, so the capture window was not atomic. Discard everything -- the
        /// next tick sees the new content on its own, clean changeCount generation.
        case staleRead
    }

    /// A capture that was accepted by policy but could not be completed: not a user/policy
    /// "skip" but an infrastructure or data failure. Surfaced to the user (req-4 notice),
    /// unlike a routine skip. Metadata only, never content.
    public enum CaptureFailure: String, Error, Sendable {
        case storeWriteFailed   // the encrypted insert threw (disk full, crypto/key trouble)
        case unreadableImage    // an image type was advertised but produced no usable bytes
    }

    public typealias SkipHandler = @Sendable (SkipReason, [String]) -> Void
    public typealias FailureHandler = @Sendable (CaptureFailure, [String]) -> Void
    /// Fired when a copy is committed to history: a fresh insert OR a dedup-bump of an existing
    /// row (re-copying the same thing). The single signal the UI uses to refresh the open panel
    /// and pulse the menu-bar icon, so every capture path (poll, image, folder-watch) is covered.
    /// Carries ONLY the committed category (the PrimaryType enum, metadata) so ui-14 can gate the
    /// pulse per category; never any content, preview, or bytes. Runs off the main actor; the
    /// handler hops as needed.
    public typealias CaptureHandler = @Sendable (PrimaryType) -> Void
    /// Fired when per-app clipboard access leaves the .ask-blocked state: the user explicitly denied
    /// -> .deny, or the behavior flips to any proceed value (.allow, .systemDefault, .unknown).
    /// Edge-triggered; the app maps it to resolvePermission(id:) for the clipboardAccessNeeded notice.
    /// Carries nothing, runs off the main actor; the app hops.
    public typealias AccessResolvedHandler = @Sendable () -> Void

    private var settings: AppSettings
    private var transformConfig = TransformConfig.empty
    #if DEBUG && COPYFROST_TELEMETRY
    private var debugUsage: DebugUsage?

    func setDebugUsage(_ usage: DebugUsage) {
        debugUsage = usage
    }
    #endif
    private let store: ClipStoring
    private let classifier: ClassifierProtocol
    private let crypto: CryptoBoxing
    private let indexer: SearchIndexing?
    private let ocr: OCRExtracting?
    private let appLog: AppLogging?
    private let onSkip: SkipHandler?
    private let onFailure: FailureHandler?
    private let onStorageFull: (@Sendable () -> Void)?
    private let ownBundleIdentifier: String?
    private let onHistoryCommit: (@Sendable () -> Void)?
    private let onCapture: CaptureHandler?
    private let onClipboardAccessResolved: AccessResolvedHandler?

    /// True once we've posted clipboardAccessNeeded for the current .ask period; cleared on the flip
    /// out. Keeps the defer edge-triggered: one notice per blocked period, one resolve per grant.
    private var clipboardAccessBlocked = false

    private struct Authorization: Sendable {
        var transition = UUID()
        var epoch: UUID? = UUID()
    }

    private nonisolated let authorization = OSAllocatedUnfairLock(initialState: Authorization())
    private var pendingOCR: [UUID: Task<Void, Never>] = [:]
    private(set) var ocrTask: Task<Void, Never>?

    /// Close admission immediately, even while the actor or database queue is busy.
    @discardableResult
    public nonisolated func invalidatePendingCaptures() -> UUID {
        authorization.withLock {
            $0.epoch = nil
            $0.transition = UUID()
            return $0.transition
        }
    }

    @discardableResult
    public func setSuspended(_ suspended: Bool, transition: UUID? = nil) -> Bool {
        let applied = authorization.withLock { state in
            if let transition, transition != state.transition { return false }
            if transition == nil { state.transition = UUID() }
            if suspended { state.epoch = nil }
            else if state.epoch == nil { state.epoch = UUID() }
            return true
        }
        if applied && suspended { cancelOCR() }
        return applied
    }

    private func cancelOCR() {
        for task in pendingOCR.values { task.cancel() }
        pendingOCR.removeAll()
        ocrTask = nil
    }

    nonisolated var activeEpoch: UUID? { authorization.withLock { $0.epoch } }

    nonisolated func isCurrent(_ epoch: UUID) -> Bool {
        !Task.isCancelled && authorization.withLock { $0.epoch == epoch }
    }

    // GRDB can run the predicate on another task. Carry caller cancellation across that hop.
    private nonisolated func guardedWrite<T: Sendable>(
        epoch: UUID, operation: @Sendable (@escaping @Sendable () -> Bool) async throws -> T
    ) async throws -> T {
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        let valid: @Sendable () -> Bool = { [self] in
            !cancelled.withLock { $0 } && isCurrent(epoch)
        }
        return try await withTaskCancellationHandler {
            guard valid() else { throw CancellationError() }
            return try await operation(valid)
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    public init(
        settings: AppSettings,
        store: ClipStoring,
        classifier: ClassifierProtocol,
        crypto: CryptoBoxing,
        indexer: SearchIndexing? = nil,
        ocr: OCRExtracting? = nil,
        appLog: AppLogging? = nil,
        onSkip: SkipHandler? = nil,
        onFailure: FailureHandler? = nil,
        onStorageFull: (@Sendable () -> Void)? = nil,
        ownBundleIdentifier: String? = Bundle.main.bundleIdentifier,
        onHistoryCommit: (@Sendable () -> Void)? = nil,
        onCapture: CaptureHandler? = nil,
        onClipboardAccessResolved: AccessResolvedHandler? = nil
    ) {
        self.settings = settings
        self.store = store
        self.classifier = classifier
        self.crypto = crypto
        self.indexer = indexer
        self.ocr = ocr
        self.appLog = appLog
        self.onSkip = onSkip
        self.onFailure = onFailure
        self.onStorageFull = onStorageFull
        self.ownBundleIdentifier = ownBundleIdentifier
        self.onHistoryCommit = onHistoryCommit
        self.onCapture = onCapture
        self.onClipboardAccessResolved = onClipboardAccessResolved
    }

    public func updateSettings(_ settings: AppSettings) {
        if settings.changesCapturePolicy(from: self.settings) {
            authorization.withLock { if $0.epoch != nil { $0.epoch = UUID() } }
            cancelOCR()
        }
        self.settings = settings
    }

    public func updateTransformConfig(_ config: TransformConfig) {
        guard transformConfig != config else { return }
        authorization.withLock { if $0.epoch != nil { $0.epoch = UUID() } }
        transformConfig = config
    }

    /// `gateClipboardImages` is the clipboard `captureClipboardImages` opt-out: true for the
    /// pasteboard path (a clipboard image obeys that toggle), false for the folder-watch path,
    /// where the watcher takes only the kinds each folder's own switch and list allow, and which
    /// must not be re-gated by the clipboard toggle (independent settings, CLAUDE.md §6 ui-12).
    public func handle(snapshot: PasteboardSnapshotting, sourceBundleID: String?, sourceAppName: String?, suggestedName: String? = nil, gateClipboardImages: Bool = true) async {
        _ = await process(
            snapshot: snapshot, sourceBundleID: sourceBundleID, sourceAppName: sourceAppName,
            suggestedName: suggestedName, gateClipboardImages: gateClipboardImages
        )
    }

    enum CaptureOutcome: Sendable { case committed, skipped, retry }

    enum WatchedMediaAdmission: Sendable { case skip, retry, reference, inline(limit: Int) }

    func watchedMediaAdmission(source: String?, size: Int, isVideo: Bool, epoch: UUID) -> WatchedMediaAdmission {
        guard isCurrent(epoch) else { return .retry }
        guard settings.captureMediaEnabled else { return .skip }
        guard !isDenied(Self.trimmedSource(source)) else {
            noteSkip(.deniedSource, [], app: nil)
            return .skip
        }
        // Keep videos on the verified file path. admitFile decides ordinary vs proxy.
        if isVideo { return settings.allowsWatchedVideos ? .reference : .skip }
        return settings.proxyPolicy.usesProxy(for: .image, size: size)
            ? .reference : .inline(limit: settings.imageBudget)
    }

    func process(
        snapshot: PasteboardSnapshotting, sourceBundleID: String?, sourceAppName: String?,
        suggestedName: String?, gateClipboardImages: Bool, expectedEpoch: UUID? = nil,
        watchedRevision: FileRevision? = nil
    ) async -> CaptureOutcome {
        guard !Task.isCancelled, let epoch = activeEpoch,
              expectedEpoch == nil || expectedEpoch == epoch else { return .retry }
        // fix-13: the changeCount this whole capture is pinned to. Every gate below reads only
        // the ONE `types` list captured next; every payload read happens at most once; the D3
        // recheck at the end of the read phase compares the live snapshot back against this
        // value, so any pasteboard mutation anywhere in the window discards the whole capture.
        let changeCount0 = snapshot.changeCount
        if let observed = snapshot.observedChangeCount, observed != changeCount0 {
            noteSkip(.staleRead, [], app: nil)
            return .skipped
        }
        let types = snapshot.types()

        // accessBehavior == .alwaysDeny: the user told the OS not to let us read. Stop BEFORE any
        // content read, including the classifier's text read below. This is the hardest stop; we
        // reflect the choice and never write it (the OS owns it). `types` is metadata only (no
        // byte read, no alert), so logging the skip with the UTI list still reads no content.
        let access = snapshot.pasteboardAccess
        if access == .deny {
            // A flip to .deny also clears a pending clipboardAccessNeeded: the undecided ask is over
            // (the user chose deny), so resolve the notice before the hard stop.
            if gateClipboardImages { clearClipboardBlockIfNeeded() }
            noteSkip(.accessDenied, types, app: sourceAppName)
            return .skipped
        }

        if let skip = markerSkipReason(in: types) {
            noteSkip(skip, types, app: sourceAppName)
            return .skipped
        }

        let sourceBundleID = Self.trimmedSource(sourceBundleID)
        if isDenied(sourceBundleID) {
            noteSkip(.deniedSource, types, app: sourceAppName)
            return .skipped
        }

        // ui-15: .ask means the per-app clipboard choice is still undecided (15.4+). Reading contents
        // now would trip the OS prompt, so DEFER: read nothing, surface the in-app notice via
        // onSkip(.accessUndecided). Edge-triggered (one notice per blocked period). This sits AFTER
        // the type-only marker/denied checks (a concealed copy under .ask still skips as its precise
        // marker, no spurious nag) and BEFORE the first content read below. .allow / .systemDefault /
        // .unknown fall through and read exactly as before, clearing any pending block first.
        if access == .ask {
            if gateClipboardImages && !clipboardAccessBlocked {
                clipboardAccessBlocked = true
                noteSkip(.accessUndecided, types, app: sourceAppName)
            }
            return .skipped
        }
        // A folder event uses a synthetic snapshot. It carries no evidence of a
        // change to the user's macOS clipboard permission.
        if gateClipboardImages { clearClipboardBlockIfNeeded() }

        // A provider can expose a narrower type list on the board than on its item.
        let advertised = Set(types)
        var offered = advertised
        if let items = snapshot.itemTypes {
            for item in items {
                if let skip = markerSkipReason(in: item) {
                    noteSkip(skip, types, app: nil)
                    return .skipped
                }
            }
            guard items.count == 1, let item = items.first else {
                noteSkip(.empty, types, app: nil)
                return .skipped
            }
            offered.formUnion(item)
        }

        let media = Set(offered.compactMap(PasteboardUTI.mediaType(for:)))
        if !settings.captureMediaEnabled && !media.isEmpty {
            noteSkip(.captureTypeDisabled, types, app: nil)
            return .skipped
        }
        let hasImageType = media.contains(.image)

        // The user turned off clipboard image/screenshot capture. Type-only, so it belongs with
        // the no-read gates above (moved up from after the text read/classifier, fix-13 D2): a
        // disabled feature now costs zero content reads instead of one, and a clip that is both
        // classifier-droppable and image-disabled skips as .clipboardImageDisabled, not
        // .classifierDrop. Skipped for the folder-watch path (gateClipboardImages == false),
        // which obeys the folder switches instead.
        if gateClipboardImages, !settings.captureClipboardImages, hasImageType {
            noteSkip(.clipboardImageDisabled, types, app: sourceAppName)
            return .skipped
        }

        let hasFileURL = advertised.contains(PasteboardUTI.fileURL)
        if (!hasFileURL && offered.contains(PasteboardUTI.fileURL))
            || (gateClipboardImages && !settings.captureFiles && (hasFileURL || offered.contains(PasteboardUTI.pdf)))
            || (!settings.captureVideo && media.contains(.video))
            || (!settings.captureAudio && media.contains(.music)) {
            noteSkip(.captureTypeDisabled, types, app: nil)
            return .skipped
        }
        // A file offer owns the entire item. Its preview and text siblings can include paths.
        let supported = hasFileURL ? [PasteboardUTI.fileURL] : PasteboardUTI.payloadTypes.filter { advertised.contains($0) }
        guard !supported.isEmpty else {
            noteSkip(.empty, types, app: nil)
            return .skipped
        }
        guard isCurrent(epoch) else { return .retry }
        guard snapshot.changeCount == changeCount0, snapshot.pasteboardAccess == access else {
            noteSkip(.staleRead, types, app: nil)
            return .skipped
        }
        let declaredSource = Self.trimmedSource(snapshot.declaredSource())
        guard !isDenied(declaredSource) else {
            noteSkip(.deniedSource, types, app: nil)
            return .skipped
        }
        guard isCurrent(epoch) else { return .retry }
        guard snapshot.changeCount == changeCount0, snapshot.pasteboardAccess == access else {
            noteSkip(.staleRead, types, app: nil)
            return .skipped
        }
        // A media UTI alone provides no file identity. Keep eligible clipboard bytes inline.
        let binaryTypes = supported.filter(PasteboardUTI.isBinaryPayload)
        var knownSizes: [String: Int] = [:]
        for type in binaryTypes {
            knownSizes[type] = snapshot.byteCount(forType: type)
        }
        let needsPath = knownSizes.values.contains(where: settings.proxyPolicy.matchesSize)
        if !hasFileURL && needsPath {
            noteSkip(.originalFileNeeded, types, app: nil)
            return .skipped
        }

        var refs: [ContentRef] = []
        var totalBytes = 0
        var primary: PrimaryType = .other
        var oversizedImageTypes: [String] = []
        var oversizedNonImageTypes: [String] = []
        var oversizedMediaTypes: [String] = []
        var fileReference: FileReference?
        var missingOriginal = false
        var remainingText = settings.textBudget
        var remainingImages = settings.imageBudget
        var text: String?
        var outcome: ClassificationOutcome = binaryTypes.count == supported.count
            ? classifier.classify(text: nil, types: types) : .none
        guard outcome.rule != .drop else {
            noteSkip(.classifierDrop, types, app: nil)
            return .skipped
        }
        var analysisBudget = Classifier.analysisByteLimit

        // AppKit supplies whole representations. Bound retained bytes before decoding or analysis.
        for type in supported {
            guard isCurrent(epoch) else { return .retry }
            guard snapshot.changeCount == changeCount0,
                  snapshot.pasteboardAccess == access else {
                noteSkip(.staleRead, types, app: nil)
                return .skipped
            }
            let binary = PasteboardUTI.isBinaryPayload(type)
            if let size = knownSizes[type], size > remainingImages {
                if Self.isImageUTI(type) { oversizedImageTypes.append(type) }
                else { oversizedMediaTypes.append(type) }
                continue
            }
            guard let payload = snapshot.data(forType: type), !payload.isEmpty else {
                if hasFileURL { missingOriginal = true }
                continue
            }
            if hasFileURL {
                guard snapshot.changeCount == changeCount0, snapshot.pasteboardAccess == access,
                      isCurrent(epoch) else {
                    noteSkip(.staleRead, types, app: nil)
                    return .skipped
                }
                let decision = admitFile(payload, types: types,
                                         gateClipboardImages: gateClipboardImages, watchedRevision: watchedRevision,
                                         epoch: epoch)
                switch decision {
                case .retry: return .retry
                case .skip(let reason):
                    noteSkip(reason, types, app: nil)
                    return .skipped
                case .accepted(let content, let category, let classification, let reference):
                    refs = [content]
                    totalBytes = content.byteSize
                    primary = category
                    outcome = classification
                    fileReference = reference
                }
                break
            } else if binary {
                let image = Self.isImageUTI(type)
                if settings.proxyPolicy.matchesSize(payload.count) {
                    missingOriginal = true
                    break
                }
                guard payload.count <= remainingImages else {
                    if image { oversizedImageTypes.append(type) }
                    else { oversizedMediaTypes.append(type) }
                    continue
                }
                if image && !ImageBudget.fitsIfKnown(payload) {
                    oversizedImageTypes.append(type)
                    continue
                }
                remainingImages -= payload.count
            } else {
                guard payload.count <= remainingText else {
                    oversizedNonImageTypes.append(type)
                    continue
                }
                let candidate: ClassificationOutcome
                if payload.count > analysisBudget {
                    candidate = Classifier.uncertain
                } else {
                    analysisBudget -= payload.count
                    guard let decoded = String(data: payload, encoding: .utf8) else { continue }
                    if type == PasteboardUTI.utf8PlainText { text = decoded }
                    candidate = Self.classifyRepresentation(decoded, type: type, types: types, using: classifier)
                }
                outcome = Self.combine(outcome, candidate)
                if outcome.rule == .drop {
                    noteSkip(.classifierDrop, types, app: nil)
                    return .skipped
                }
                remainingText -= payload.count
            }

            refs.append(ContentRef(uti: type, storage: .inline(payload), byteSize: payload.count))
            totalBytes += payload.count
            primary = Self.derivePrimaryType(current: primary, uti: type, hasText: text != nil)
        }
        if primary == .text, let text, Classifier.isWebLink(text) { primary = .link }
        if primary == .other, !refs.isEmpty { primary = .text }

        // fix-13 D3: the read phase is over. If ANY writer replaced the pasteboard anywhere in
        // this window (a marker-bearing secret included -- the types gate above can't see a
        // marker that appears mid-read, since types was read exactly once, before any content
        // read), the count differs and the WHOLE capture is discarded here: no notice, no index,
        // no insert, no onCapture. Compared on the LIVE injected snapshot against the pinned
        // `changeCount0`, never the pinned value against itself (which would always match).
        guard isCurrent(epoch) else { return .retry }
        guard snapshot.changeCount == changeCount0, snapshot.pasteboardAccess == access else {
            noteSkip(.staleRead, types, app: sourceAppName)
            return .skipped
        }

        if missingOriginal {
            noteSkip(.originalFileNeeded, types, app: nil)
            return .skipped
        }

        if refs.isEmpty {
            // An image was present but every representation was too big: the user-facing
            // oversize advisory (req-3), distinct from a true empty or an unreadable image. Wins
            // over the non-image oversize case below (fix-19) -- an image on the board means the
            // "Screenshot not saved" wording is the right one, never the text advisory.
            if !oversizedImageTypes.isEmpty {
                noteSkip(.oversizedImage, oversizedImageTypes, app: sourceAppName)
                return .skipped
            }
            if !oversizedMediaTypes.isEmpty {
                noteSkip(.oversizedMedia, oversizedMediaTypes, app: nil)
                return .skipped
            }
            // An image type was advertised but produced no usable bytes (promised/lazy data we
            // couldn't read): a non-size capture failure (req-4), not a silent empty.
            if hasImageType {
                noteFailure(.unreadableImage, types)
                return .skipped
            }
            // fix-19: no image was ever in play, but every non-image representation was too big --
            // a text-only nothing-fits copy. One advisory, covering every oversized UTI, not just
            // the first one read.
            if !oversizedNonImageTypes.isEmpty {
                noteSkip(.oversizedText, oversizedNonImageTypes, app: sourceAppName)
                return .skipped
            }
            noteSkip(.empty, types, app: sourceAppName)
            return .skipped
        }

        if primary == .text, outcome.rule == .tag, outcome.labels.isEmpty, let original = text {
            if let syntax = TextSyntax.detect(original) {
                primary = syntax.primaryType
            } else if advertised.subtracting([PasteboardMarker.source.rawValue]) == [PasteboardUTI.utf8PlainText],
                      let restored = transformConfig.restoredTerminalText(original, sourceBundleID: declaredSource ?? sourceBundleID),
                      !restored.isEmpty, restored.utf8.count <= min(settings.textBudget, Classifier.analysisByteLimit) {
                let checked = classifier.classify(text: restored, types: types)
                if checked.rule == .tag, checked.labels.isEmpty {
                    let data = Data(restored.utf8)
                    text = restored
                    totalBytes = data.count
                    refs = [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(data), byteSize: data.count)]
                }
            }
        }

        // Computed from the stored refs (not the snapshot string) so it matches exactly
        // what indexableEntries will later find decryptable for this row.
        let hasPlainText = refs.contains { $0.uti == PasteboardUTI.utf8PlainText }
        // feature-17: the character count (not byte count) of the plain-text representation,
        // for the masked-row hidden-length render. nil for a clip with no plain-text rep
        // (image-only); `text` is already the decoded string read above.
        let charCount = text?.count

        // The committed category, escalated exactly as the stored row's primaryType is (below): a
        // credential/PII label wins over the raw type. Computed ONCE here, before the dedup check, so
        // the dedup-bump path and the insert path report the SAME category to onCapture (ui-14). The
        // raw `primary` would let a re-copied password report as .text and pulse even when the user
        // muted .credential, a leak; this keeps the per-category mute honest on both paths. Metadata
        // only: the enum, never the clip's content.
        let committedType: PrimaryType =
            outcome.labels.contains(where: { $0.isCredentialShape }) ? .credential
          : outcome.labels.contains(where: { $0.isPII }) ? .personalInfo
          : primary

        let hashDigest: Data
        if let fileReference {
            hashDigest = refs.first?.uti == PasteboardUTI.originalFile
                ? fileReference.originalFingerprint(using: crypto) : fileReference.fingerprint(using: crypto)
        } else {
            // Keep v2 framing for ordinary clipboard representations in stable preference order.
            let pairs: [(uti: String, payload: Data)] = refs.compactMap { ref in
                guard case .inline(let payload) = ref.storage else { return nil }
                return (ref.uti, payload)
            }
            hashDigest = crypto.mac(Self.fingerprintInput(pairs))
        }

        // Uncertain content stays fully masked even under a partial credential mask.
        let maskFragments: MaskFragments? = (committedType == .credential && outcome.rule == .shortTTL ? text : nil)
            .flatMap { SecretMaskPolicy.storedFragments(text: $0, style: settings.secretMaskStyle) }

        let retention: TTLOption?
        switch outcome.rule {
        case .shortTTL:
            // fix-17: honor the user's credential TTL (same categoryTTLs[.credential] value the
            // Settings UI shows), so capture and the rest of the app agree on one retention. The
            // 60s constant survives only as the genuinely-absent-entry fallback: decode-time
            // backfill (Settings.swift) makes that unreachable in practice, but a directly-built
            // AppSettings value (tests, or a future caller) can still omit the key.
            retention = settings.categoryTTLs[.credential] ?? .seconds(60)
        case .drop:
            return .skipped
        case .storeMasked, .tag:
            // Key the TTL on the COMMITTED category, not the raw `primary`: a PII clip escalates to
            // .personalInfo while `primary` stays .text, so keying on `primary` would retain it under
            // the .text TTL instead of its own category's. (Credentials take the .shortTTL branch.)
            retention = settings.categoryTTLs[committedType]
        }

        // A foreground manager is an unreliable source for a background copy. Keep both
        // earlier exclusion checks, and prefer an explicit origin over the sampled app.
        let attributedBundleID: String?
        let attributedAppName: String?
        if let declaredSource, declaredSource.lowercased() != sourceBundleID?.lowercased() {
            attributedBundleID = declaredSource
            attributedAppName = nil
        } else if declaredSource == nil, let ownBundleIdentifier,
                  sourceBundleID?.caseInsensitiveCompare(ownBundleIdentifier) == .orderedSame {
            attributedBundleID = nil
            attributedAppName = nil
        } else {
            attributedBundleID = sourceBundleID
            attributedAppName = sourceAppName
        }

        let capturedAt = Date()
        let item = ClipItem(
            contentRefs: refs,
            primaryType: committedType,
            sourceBundleID: attributedBundleID,
            sourceAppName: attributedAppName,
            sourceDevice: .thisMac,
            capturedAt: capturedAt,
            expiresAt: retention?.expiration(from: capturedAt),
            redacted: outcome.rule == .storeMasked,
            byteSize: totalBytes,
            contentHash: hashDigest,
            classifierLabels: outcome.labels,
            encryption: EncryptionMetadata(keyID: crypto.keyID),
            fileName: hasFileURL ? nil : Self.displayName(suggestedName: suggestedName, primary: primary, refs: refs),
            charCount: charCount,
            maskHead: maskFragments?.head,
            maskTail: maskFragments?.tail,
            retention: retention
        )

        #if DEBUG && COPYFROST_TELEMETRY
        let ticket: DebugUsageTicket?
        if store is ClipStore, outcome.rule == .tag, item.classifierLabels.isEmpty,
           !item.redacted, committedType != .credential, committedType != .personalInfo {
            let usage = debugUsage
            ticket = await MainActor.run { DebugUsageTicket(usage ?? .shared) }
        } else {
            ticket = nil
        }
        #endif
        guard isCurrent(epoch) else { return .retry }
        guard snapshot.changeCount == changeCount0, snapshot.pasteboardAccess == access else {
            noteSkip(.staleRead, types, app: nil)
            return .skipped
        }
        let commitOutcome: InsertOutcome
        do {
            let lease = try fileReference.map { try FileResolver().openPreview($0) }
            defer { lease?.close() }
            commitOutcome = try await guardedWrite(epoch: epoch) { [store] valid in
                let canCommit: @Sendable () -> Bool = {
                    guard valid() else { return false }
                    guard let lease else { return true }
                    return (try? lease.verifiedURL()) != nil && valid()
                }
                #if DEBUG && COPYFROST_TELEMETRY
                if let ticket, let history = store as? ClipStore {
                    let committed = try await history.insertOrBumpReporting(item, now: Date(), ifCurrent: canCommit)
                    if let type = committed.eligibleType {
                        await MainActor.run {
                            if valid() { ticket.countCopy(type) }
                        }
                    }
                    return committed.outcome
                }
                #endif
                return try await store.insertOrBump(item, now: Date(), ifCurrent: canCommit)
            }
        } catch is FileAccessError {
            noteSkip(.originalFileNeeded, types, app: nil)
            return .skipped
        } catch is CancellationError {
            return .retry
        } catch {
            guard isCurrent(epoch) else { return .retry }
            // A store write failed (disk full, read-only, crypto/key trouble), or (fix-16 B step
            // 6) a UNIQUE content_hash conflict the SELECT-then-INSERT inside insertOrBump cannot
            // itself resolve -- both destroy nothing and must not be swallowed. Log the error TYPE
            // only, never `localizedDescription` (a GRDB message can embed the SQL and bound
            // arguments, i.e. payload). For the SQLite result code, ClipStore (which owns GRDB) is
            // the place to add it.
            Self.log.error("store write failed: \(String(describing: type(of: error)), privacy: .public)")
            // A copy was accepted then lost to an infrastructure failure: surface it (req-4)
            // so the user isn't left thinking it was captured. Types only, never content -- and
            // the pinned `types` list, not a fresh `snapshot.types()` re-read (fix-13: no content
            // read may precede a gate, and no metadata read should re-touch the live pasteboard
            // once the read phase is over).
            if HistoryStorageFailure.isFull(error) { onStorageFull?() }
            noteFailure(.storeWriteFailed, types)
            return .retry
        }

        // A protected twin retains its original ID. Remove any older plaintext even after a pause.
        // A later pause may cancel UI refresh, but a committed TTL still needs a timer.
        onHistoryCommit?()
        if case .protectionChanged(let id) = commitOutcome {
            await indexer?.remove(ids: [id])
        }
        // The broken record had no text to index.
        if case .repaired(let id) = commitOutcome, hasPlainText, let indexer, let text,
           let normalized = SearchIndex.normalizedEntryText(text) {
            await addToIndex(indexer, id: id, text: normalized, epoch: epoch)
        }
        guard isCurrent(epoch) else { return .committed }
        switch commitOutcome {
        case .bumped, .protectionChanged, .repaired:
            onCapture?(committedType)
            noteSkip(.duplicate, types, app: attributedAppName)
            return .committed
        case .inserted(let purgedExpiredTwin):
            if let twinID = purgedExpiredTwin {
                // The twin's row (and ciphertext) is already gone -- insertOrBump deleted it in
                // the same transaction as this insert. Forward its id to the index BEFORE the
                // fresh row's add below (fix-16 D): a ghost is decrypted text lingering for a
                // dead id, and ordering this first closes that window immediately rather than
                // waiting for the next purge cadence. SearchIndexing.remove never throws, so this
                // cannot fail the capture.
                await indexer?.remove(ids: [twinID])
            }
        }

        // Past this point the row IS stored. Everything below is best-effort housekeeping on a
        // committed row: a throw must NOT post a (non-suppressible) capture-failed notice and must
        // NOT skip the onCapture refresh, or a capture the user really made would look failed/lost.

        // Index AFTER the insert succeeds (a failed insert must not leave a ghost entry) and BEFORE
        // the eviction forwarding, which never names this row. The gate is the SAME predicate the
        // preview/paste/detail reads use; a secret never reaches the index, and the raw `text`
        // captured above is reused, so indexing adds no decrypt.
        guard isCurrent(epoch) else { return .committed }
        if hasPlainText, let indexer, let text,
           !HistoryQuery.shouldMaskPreview(
               primaryType: item.primaryType,
               redacted: item.redacted,
               labels: item.classifierLabels
           ),
           let normalized = SearchIndex.normalizedEntryText(text) {
            await addToIndex(indexer, id: item.id, text: normalized, epoch: epoch)
        }
        guard isCurrent(epoch) else { return .committed }
        // Purge before capacity: an expired row must not occupy a slot and evict a live row.
        // Capture is the high-frequency purge cadence; panel-open is the other. Best-effort: a
        // maintenance throw leaves expired ciphertext for the next purge, never a false failure.
        do {
            let purged = try await store.purgeExpired(now: Date())
            // Before the capacity step, which can still refuse.
            await indexer?.remove(ids: purged)
            guard isCurrent(epoch) else { return .committed }
            let evicted = try await store.enforceCapacity(maxItems: settings.maxItems, keeping: item.id)
            await indexer?.remove(ids: evicted)
        } catch {
            Self.log.error("post-insert maintenance failed: \(String(describing: type(of: error)), privacy: .public)")
        }
        guard isCurrent(epoch) else { return .committed }
        // Post-insert, after the same-tick purge/eviction so the attach's liveness check sees the
        // truth: an opt-in background OCR of an image-only clip. The capture above already succeeded
        // and is never affected by what follows.
        if let ocr, let imageData = Self.ocrCandidate(item: item, hasPlainText: hasPlainText, ocrEnabled: settings.ocrImageText) {
            scheduleOCR(ocr: ocr, item: item, imageData: imageData, epoch: epoch)
        }
        appLog?.info("capture", LogMessage.stored(item: item, sourceAppName: attributedAppName))
        // Row is inserted and the store is consistent (purge/evict done): signal the UI to refresh
        // the open panel and pulse the icon. Last so a refresh sees the final state.
        onCapture?(committedType)
        return .committed
    }

    /// Log a skip (reason + UTI types only, never content, per CLAUDE.md §6 telemetry) and
    /// forward to the optional external hook. Logging lives here, where the skip decision is
    /// made, so callers don't each have to wire a logger. `app` is the source display name for the
    /// metadata-only activity line (feature-16): the skip line names the app + reason, never content.
    private func noteSkip(_ reason: SkipReason, _ types: [String], app: String?) {
        let loggable = Self.loggableTypes(types)
        Self.log.info("skip \(reason.rawValue, privacy: .public): count=\(loggable.count, privacy: .public) known=\(loggable.known.joined(separator: ","), privacy: .public)")
        if let appLog {
            let line = LogMessage.skip(reason: reason, sourceAppName: app,
                                       maxImageBytes: settings.maxImageBytes,
                                       maxInlineTextBytes: settings.maxInlineTextBytes)
            appLog.log(line.level, category: "capture", line.message)
        }
        onSkip?(reason, types)
    }

    /// Log a capture failure (reason + UTI types only, never content) and forward to the
    /// optional hook. Unlike a skip, a failure means a copy the user expected to keep was
    /// lost; the UI surfaces it as the req-4 notice.
    private func noteFailure(_ failure: CaptureFailure, _ types: [String]) {
        let loggable = Self.loggableTypes(types)
        Self.log.error("capture failed \(failure.rawValue, privacy: .public): count=\(loggable.count, privacy: .public) known=\(loggable.known.joined(separator: ","), privacy: .public)")
        onFailure?(failure, types)
    }

    /// Edge-trigger out of the .ask-blocked state: if we'd posted clipboardAccessNeeded, clear the
    /// flag and fire onClipboardAccessResolved once (the state moved off .ask to a proceed value
    /// -> .allow/.unknown/.systemDefault, or denied -> .deny). A no-op when nothing was blocked, so
    /// below 15.4 this never fires.
    private func clearClipboardBlockIfNeeded() {
        guard clipboardAccessBlocked else { return }
        clipboardAccessBlocked = false
        onClipboardAccessResolved?()
    }

    private static func trimmedSource(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { return nil }
        return value
    }

    private func isDenied(_ bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        let normalized = bundleID.lowercased()
        return settings.deniedBundleIDs.contains { Self.trimmedSource($0)?.lowercased() == normalized }
    }

    private enum FileAdmission {
        case accepted(ContentRef, PrimaryType, ClassificationOutcome, FileReference)
        case skip(SkipReason)
        case retry
    }

    private func admitFile(
        _ payload: Data, types: [String], gateClipboardImages: Bool,
        watchedRevision: FileRevision?, epoch: UUID
    ) -> FileAdmission {
        guard let url = FileResolver.localURL(from: payload) else { return .skip(.originalFileNeeded) }
        let primary = PasteboardUTI.fileType(for: url)
        if !settings.captureMediaEnabled && ProxyPolicy.supportedMedia.contains(primary) {
            return .skip(.captureTypeDisabled)
        }
        if primary == .video {
            let watched = !gateClipboardImages && watchedRevision != nil
            let enabled = watched ? settings.allowsWatchedVideos : settings.captureVideo
            guard enabled else { return .skip(.captureTypeDisabled) }
        }
        if (primary == .image && gateClipboardImages && !settings.captureClipboardImages)
            || (primary == .music && !settings.captureAudio) {
            return .skip(.captureTypeDisabled)
        }
        var outcome = classifier.classify(text: url.absoluteString, types: types)
        if let decoded = url.absoluteString.removingPercentEncoding, decoded != url.absoluteString {
            outcome = Self.combine(outcome, classifier.classify(text: decoded, types: types))
        }
        guard outcome.rule != .drop else { return .skip(.classifierDrop) }
        guard isCurrent(epoch) else { return .retry }
        guard let (revision, state) = try? FileResolver.inspect(url), state == .available
        else { return .skip(.originalFileNeeded) }
        if let watchedRevision, watchedRevision != revision { return .retry }

        let proxy = settings.proxyPolicy.usesProxy(for: primary, size: revision.size)
        if !proxy {
            if primary == .image && revision.size > settings.imageBudget { return .skip(.oversizedImage) }
            guard payload.count <= settings.textBudget else { return .skip(.oversizedText) }
        }
        guard isCurrent(epoch) else { return .retry }
        guard let reference = try? FileResolver().capture(url), reference.revision == revision,
              reference.primaryType == primary, let data = try? reference.encoded()
        else { return .skip(.originalFileNeeded) }
        let uti = proxy ? PasteboardUTI.fileReference : PasteboardUTI.originalFile
        let content = ContentRef(uti: uti, storage: .inline(data), byteSize: data.count)
        return .accepted(content, primary, outcome, reference)
    }

    static func classifyRepresentation(
        _ value: String, type: String, types: [String], using classifier: ClassifierProtocol
    ) -> ClassificationOutcome {
        let raw = classifier.classify(text: value, types: types)
        guard raw.rule == .tag else { return raw }
        // Don't load rich content into a renderer. Markup or escapes can split a secret across tokens.
        if (type == PasteboardUTI.html && (value.contains("<") || value.contains("&"))) ||
           (type == PasteboardUTI.rtf && value.contains("\\")) {
            return Self.combine(raw, Classifier.uncertain)
        }
        return raw
    }

    private static func combine(_ first: ClassificationOutcome, _ second: ClassificationOutcome) -> ClassificationOutcome {
        let rules: [RedactionRule] = [.drop, .shortTTL, .storeMasked, .tag]
        let rule = rules.first { $0 == first.rule || $0 == second.rule } ?? .drop
        return ClassificationOutcome(labels: first.labels.union(second.labels), rule: rule, reason: "representations")
    }

    private func markerSkipReason(in types: [String]) -> SkipReason? {
        for type in types {
            guard let marker = PasteboardMarker.recognized(type), marker.isSkipMarker else { continue }
            switch marker {
            case .concealed: return .concealedMarker
            case .transient: return .transientMarker
            case .autoGenerated: return .autoGeneratedMarker
            case .source: return nil
            }
        }
        return nil
    }

    static func isImageUTI(_ uti: String) -> Bool {
        PasteboardUTI.isImage(uti)
    }

    /// fix-22: well-known UTIs an os_log line may name. Every other UTI (any custom/third-party
    /// reverse-DNS type) is counted but never appears in a log string. jpeg/heic/gif/generic-image
    /// are literals, not PasteboardUTI constants, matching how ScreenshotWatcher.uti(forExtension:)
    /// spells them -- CopyFrost synthesizes these itself, and real pasteboards commonly advertise them.
    private static let knownLoggableUTIs: Set<String> = {
        var known: Set<String> = [
            PasteboardUTI.utf8PlainText, PasteboardUTI.rtf, PasteboardUTI.html,
            PasteboardUTI.png, PasteboardUTI.tiff, PasteboardUTI.fileURL, PasteboardUTI.url,
            PasteboardUTI.ocrText,
            "public.jpeg", "public.heic", "com.compuserve.gif", "public.image"
        ]
        known.formUnion(PasteboardMarker.allCases.map(\.rawValue))
        return known
    }()

    /// Pure formatter: reduces an advertised UTI list to what os_log is allowed to say about it
    /// (see `LoggableTypes`). `known` preserves `types`' order and may contain duplicates, since
    /// `count` must always equal `types.count`.
    static func loggableTypes(_ types: [String]) -> LoggableTypes {
        LoggableTypes(count: types.count, known: types.filter { knownLoggableUTIs.contains($0) })
    }

    static func derivePrimaryType(current: PrimaryType, uti: String, hasText: Bool) -> PrimaryType {
        if uti == PasteboardUTI.pdf { return .file }
        if let media = PasteboardUTI.mediaType(for: uti) { return media }
        if uti == PasteboardUTI.fileURL { return .file }
        if uti == PasteboardUTI.url { return .link }
        if hasText, current == .other { return .text }
        return current
    }

    /// fix-16 A: the v2 dedupe-fingerprint input, framed so no byte can be read as belonging to
    /// two different field boundaries: a fixed 14-byte ASCII domain tag, then each advertised
    /// uti/payload pair as `be64(len(uti)) || utf8(uti) || be64(len(payload)) || payload`, in
    /// the stable type order chosen by `handle()`. The
    /// tag also domain-separates every v2 digest from the earlier unframed-concatenation scheme
    /// (the one-time amnesty; see `handle()`'s fingerprint comment). Pure and static: no crypto
    /// key, no I/O, unit-testable with fixed byte literals.
    static func fingerprintInput(_ pairs: [(uti: String, payload: Data)]) -> Data {
        var input = Data("copyfrost.fp.v2".utf8)
        for pair in pairs {
            let utiBytes = Data(pair.uti.utf8)
            input.append(be64(UInt64(utiBytes.count)))
            input.append(utiBytes)
            input.append(be64(UInt64(pair.payload.count)))
            input.append(pair.payload)
        }
        return input
    }

    /// Fixed-width 8-byte big-endian length prefix: no continuation-bit state, constant cost at
    /// clip sizes, and paired with the length-prefixing above makes the encoding injective. Wire
    /// order is explicit (both shipping architectures are little-endian) so the digest is a
    /// property of the format, never of host memory order.
    private static func be64(_ value: UInt64) -> Data {
        var be = value.bigEndian
        return Data(bytes: &be, count: MemoryLayout<UInt64>.size)
    }

    /// The clip's display name with extension. A watched-folder screenshot keeps its real
    /// filename (`suggestedName`); a clipboard image with no name gets a synthesized
    /// "Image.<ext>" from its best image payload (PNG preferred). nil for non-image clips with
    /// no suggested name. Plaintext metadata only, never content.
    static func displayName(suggestedName: String?, primary: PrimaryType, refs: [ContentRef]) -> String? {
        if let suggestedName, !suggestedName.isEmpty { return suggestedName }
        guard primary == .image else { return nil }
        let imageUTI = refs.first(where: { $0.uti == PasteboardUTI.png })?.uti
            ?? refs.first(where: { isImageUTI($0.uti) })?.uti
        let ext = imageUTI.flatMap(PasteboardUTI.fileExtension(forUTI:)) ?? "png"
        return "Image.\(ext)"
    }

    /// The OCR gate, decided on capture-time facts only. Returns the image bytes to
    /// recognize, or nil when OCR must not run: opt-in off, not an image clip, the
    /// clip carries its own plain text (the text half is already indexed; OCRing the
    /// image half would collide with it in the per-id index upsert), or the row is
    /// masked (never extract text from a secret-shaped capture). The mask inputs are
    /// the item's final fields, so this matches the DB row byte-for-byte.
    static func ocrCandidate(item: ClipItem, hasPlainText: Bool, ocrEnabled: Bool) -> Data? {
        guard ocrEnabled, item.primaryType == .image, !hasPlainText,
              !HistoryQuery.shouldMaskPreview(
                  primaryType: item.primaryType,
                  redacted: item.redacted,
                  labels: item.classifierLabels
              )
        else { return nil }
        for ref in item.contentRefs {
            if Self.isImageUTI(ref.uti), case .inline(let data) = ref.storage { return data }
        }
        return nil
    }

    private func addToIndex(_ indexer: SearchIndexing, id: UUID, text: String, epoch: UUID) async {
        guard isCurrent(epoch) else { return }
        await indexer.add(id: id, text: text)
        if !isCurrent(epoch) { await indexer.remove(ids: [id]) }
    }

    private func scheduleOCR(ocr: OCRExtracting, item: ClipItem, imageData: Data, epoch: UUID) {
        guard pendingOCR.count < 4 else { return }
        let itemID = item.id
        let task = Task {
            defer { pendingOCR[itemID] = nil }
            guard isCurrent(epoch) else { return }
            do {
                guard let recognized = try await ocr.recognizeText(in: imageData),
                      isCurrent(epoch), settings.ocrImageText,
                      recognized.utf8.count <= min(settings.maxInlineTextBytes, Classifier.analysisByteLimit)
                else { return }
                let outcome = classifier.classify(text: recognized, types: [])
                guard outcome.rule == .tag, !outcome.labels.contains(where: { $0.isCredentialShape }) else { return }
                let attached = try await guardedWrite(epoch: epoch) { [store] valid in
                    try await store.attachOCRText(itemID: itemID, text: recognized, now: Date(), ifCurrent: valid)
                }
                guard attached, isCurrent(epoch), settings.ocrImageText else { return }
                if let indexer, let normalized = SearchIndex.normalizedEntryText(recognized) {
                    await addToIndex(indexer, id: itemID, text: normalized, epoch: epoch)
                }
            } catch is CancellationError {
                return
            } catch {
                if isCurrent(epoch) { Self.log.error("ocr failed") }
            }
        }
        pendingOCR[itemID] = task
        ocrTask = task
    }
}
#endif
