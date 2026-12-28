// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import GRDB

public struct HistoryRow: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let primaryType: PrimaryType
    public let sourceBundleID: String?
    public let sourceAppName: String?
    public let capturedAt: Date
    public let expiresAt: Date?
    public let pinned: Bool
    public let redacted: Bool
    public let byteSize: Int
    public let preview: String
    public let labels: Set<ClassifierLabel>
    public let hasPlainText: Bool
    public let hasFileURL: Bool
    public let requiresRecopy: Bool
    /// Authorized row text only. Never populated in metadata-only or protected reads.
    public let referenceName: String?
    public let quickNumber: Int?
    public let revision: UUID?
    public let fileAvailability: FileAvailability?
    public var isProxy: Bool { fileAvailability != nil }
    public let secretOrigin: SecretOrigin?
    /// The app that "Never capture from" can ignore. Ignoring the watcher's placeholder would stop
    /// watched folders without a word; they have their own switch.
    public var ignorableBundleID: String? { Self.ignorable(sourceBundleID) }
    /// A protected row doesn't carry its app. It only says that there is one to ignore.
    public let hidesIgnorableApp: Bool
    public var hasIgnorableApp: Bool { hidesIgnorableApp || ignorableBundleID != nil }

    static func ignorable(_ bundleID: String?) -> String? {
        bundleID == ScreenshotWatcher.placeholderBundleID ? nil : bundleID
    }

    public var isAvailable: Bool { !unreadable && !requiresRecopy && (!isProxy || fileAvailability == .available) }
    public var isProtected: Bool {
        HistoryQuery.shouldMaskPreview(primaryType: primaryType, redacted: redacted, labels: labels)
    }

    public func isLive(at now: Date) -> Bool {
        pinned || (expiresAt.map { $0 >= now } ?? true)
    }

    /// Display name for image/file clips (a screenshot's filename or a synthesized "Image.png");
    /// nil for text. Plaintext metadata, not clipboard content.
    public let fileName: String?
    /// fix-16 C: the recency sort key (`recent()` orders by this, not `capturedAt`), so a
    /// frequently re-copied row's displayed age agrees with its position in the list. nil default
    /// only spares existing test fixtures; production always populates it from the NOT NULL
    /// `last_seen_at` column.
    public let lastSeenAt: Date?
    /// feature-17: the plain-text character count written at capture, or nil for an image-only
    /// clip or an older row. Metadata read only (the `char_count` column); never a decrypt.
    public let charCount: Int?
    /// Optional identification fragments opened separately from the full protected payload.
    public let maskHead: String?
    public let maskTail: String?
    /// fix-21 E2: true when this row's preview-path plain-text decrypt failed this pass (any
    /// `DecryptFailureClass`). Listed, never masked, never silently absent: the panel renders the
    /// neutral "Can't read this item" caption via `RowDisplayText.unreadable`. A secret row never
    /// reaches a preview decrypt (the mask gate precedes it), so it can never be flagged from here.
    public let unreadable: Bool
    /// Its signature does not match, so only the id is real. Delete is the one action it offers.
    public let isDamaged: Bool

    // Explicit init so the feature-17 fields can default; otherwise the synthesized memberwise
    // init would force every existing call site (and test) to pass them.
    public init(
        id: UUID,
        primaryType: PrimaryType,
        sourceBundleID: String?,
        sourceAppName: String?,
        capturedAt: Date,
        expiresAt: Date?,
        pinned: Bool,
        redacted: Bool,
        byteSize: Int,
        preview: String,
        labels: Set<ClassifierLabel>,
        unreadable: Bool = false,
        fileName: String? = nil,
        charCount: Int? = nil,
        maskHead: String? = nil,
        maskTail: String? = nil,
        lastSeenAt: Date? = nil,
        hasPlainText: Bool = false,
        quickNumber: Int? = nil,
        revision: UUID? = nil,
        isProxy: Bool = false,
        fileAvailability: FileAvailability? = nil,
        secretOrigin: SecretOrigin? = nil,
        hasFileURL: Bool = false,
        requiresRecopy: Bool = false,
        referenceName: String? = nil,
        isDamaged: Bool = false,
        hidesIgnorableApp: Bool = false
    ) {
        self.id = id
        self.primaryType = primaryType
        self.sourceBundleID = sourceBundleID
        self.sourceAppName = sourceAppName
        self.capturedAt = capturedAt
        self.expiresAt = expiresAt
        self.pinned = pinned
        self.redacted = redacted
        self.byteSize = byteSize
        self.preview = preview
        self.labels = labels
        self.requiresRecopy = requiresRecopy
        self.referenceName = !unreadable && !requiresRecopy && !HistoryQuery.shouldMaskPreview(primaryType: primaryType, redacted: redacted, labels: labels)
            ? referenceName : nil
        self.hasPlainText = hasPlainText && !unreadable && !requiresRecopy
        self.hasFileURL = hasFileURL && !unreadable && !requiresRecopy
        self.unreadable = unreadable
        self.isDamaged = isDamaged
        self.revision = revision
        let availability = fileAvailability ?? (isProxy ? .unavailable : nil)
        self.fileAvailability = availability
        self.secretOrigin = secretOrigin
        self.quickNumber = quickNumber.flatMap {
            (1...9).contains($0) && !unreadable && !requiresRecopy && (availability == nil || availability == .available) ? $0 : nil
        }
        self.fileName = fileName
        self.charCount = charCount
        self.maskHead = maskHead
        self.maskTail = maskTail
        self.lastSeenAt = lastSeenAt
        self.hidesIgnorableApp = hidesIgnorableApp
    }

    public init(damaged id: UUID) {
        self.init(id: id, primaryType: .other, sourceBundleID: nil, sourceAppName: nil, capturedAt: .distantPast,
                  expiresAt: nil, pinned: false, redacted: false, byteSize: 0, preview: "", labels: [],
                  unreadable: true, isDamaged: true)
    }
}

/// One snapshot for the detail pane or inline peek. Reclassification invalidates it.
public struct ItemDetail: Equatable, Sendable {
    public enum Body: Equatable, Sendable {
        /// The mask gate fired before any decrypt; the detail carries no content.
        case masked
        /// The full decrypted plain text (newlines preserved, no length cap).
        /// In memory only; never persisted, never logged.
        case text(String)
        /// The full decrypted image bytes (PNG/TIFF/...), for the detail-pane preview.
        /// Same contract as `.text`: in memory only, never persisted, never logged. Only
        /// produced for a non-masked image row (the mask gate runs first).
        case image(Data)
        /// No stored format of this image opens.
        case unreadable
    }
    public struct Format: Equatable, Sendable {
        public let uti: String
        public let byteSize: Int
    }
    public let id: UUID
    public let body: Body
    public let formats: [Format]      // metadata read; no decrypt
    public let sourceAppName: String?
    public let sourceBundleID: String?
    public let capturedAt: Date
    public let expiresAt: Date?
    public let byteSize: Int
    /// Display name for image/file clips (a screenshot's filename or a synthesized "Image.png");
    /// nil for text. Plaintext metadata, not clipboard content.
    public let fileName: String?

    // Explicit init so `fileName` defaults to nil and existing call sites/tests need no change.
    public init(
        id: UUID,
        body: Body,
        formats: [Format],
        sourceAppName: String?,
        sourceBundleID: String?,
        capturedAt: Date,
        expiresAt: Date?,
        byteSize: Int,
        fileName: String? = nil
    ) {
        self.id = id
        self.body = body
        self.formats = formats
        self.sourceAppName = sourceAppName
        self.sourceBundleID = sourceBundleID
        self.capturedAt = capturedAt
        self.expiresAt = expiresAt
        self.byteSize = byteSize
        self.fileName = fileName
    }
}

/// fix-11 review finding 2: the one seam `HistoryPanelViewModel.toggleReveal`'s decrypt goes
/// through, mirroring `SearchIndexing` above -- production always resolves to the real
/// `HistoryQuery` (an actor, already a structural match), tests inject a fake that PARKS the
/// call so the post-decrypt re-check (state can flip while the read is in flight) can be pinned
/// deterministically, with no sleep. Not a general HistoryQuery abstraction: every other query
/// call stays on the concrete actor.
public protocol RevealBypassing: Sendable {
    func revealContentBypassingMask(for id: UUID, revision: UUID?, now: Date) async throws -> String?
}

public struct HistoryPage: Sendable {
    public var rows: [HistoryRow]
    /// Matching numbered rows beyond this page. No content or display metadata is loaded for a shortcut.
    public let laterShortcuts: [HistoryRow]
    public let counts: [PrimaryType: Int]
    public let nextExpiry: Date?
    public let proxyCount: Int
    public let snapshot: Data?
    /// Counts after search, before selecting a chip or paging. Omitted keys count as zero.
    /// Metadata-only reads return no activity details. Pass a context for the full catalog.
    public let activityCounts: [String: Int]

    public var total: Int { counts.values.reduce(0, +) }

    public init(rows: [HistoryRow], counts: [PrimaryType: Int], nextExpiry: Date?, proxyCount: Int = 0,
                snapshot: Data? = nil, laterShortcuts: [HistoryRow] = [], activityCounts: [String: Int] = [:]) {
        self.rows = rows
        self.laterShortcuts = laterShortcuts
        self.counts = counts
        self.nextExpiry = nextExpiry
        self.proxyCount = proxyCount
        self.snapshot = snapshot
        self.activityCounts = activityCounts
    }
}

public actor HistoryQuery: RevealBypassing {
    let dbQueue: DatabaseQueue
    let crypto: CryptoBox
    private let unreadableImages: UnreadableImages
    private let store: ClipStore?
    /// fix-21 B1: per-session, in-memory debounce over every decrypt-failure event this instance
    /// observes. Not persisted -- a fresh actor instance (a restart) gets a fresh ledger.
    private var failureLedger = DecryptFailureLedger()
    /// fix-21 B3: the data-out sink, set once by the app layer (mirrors `CaptureCoordinator.onSkip`).
    /// `HistoryQuery` imports neither the log store nor the notice center.
    private var failureSink: (@Sendable (DecryptFailureSummary) -> Void)?

    // Preview is built from the plain-text payload only; never from rtf/html/image/file UTIs.
    private static let previewUTI = PasteboardUTI.utf8PlainText
    /// The preview truncation budget every text preview is capped at. fix-25 demoted this back to
    /// private: the render layer's real-size glyph-run cap (its only external consumer) is gone.
    private static let previewCharBudget = 140

    /// Decode the stored `labels_json` blob into the typed set, tolerating malformed JSON.
    /// Internal (not private) so ClipStore.attachOCRText can reconstruct a row's labels to run the
    /// SAME `shouldMaskPreview` gate when it re-checks the row's current mask state.
    static func decodeLabels(_ json: String) -> Set<ClassifierLabel> {
        let raw = (try? JSONDecoder().decode([String].self, from: Data(json.utf8))) ?? []
        return Set(raw.compactMap(ClassifierLabel.init(rawValue:)))
    }

    public init(dbQueue: DatabaseQueue, crypto: CryptoBox) {
        self.dbQueue = dbQueue
        self.crypto = crypto
        self.unreadableImages = UnreadableImages()
        self.store = nil
    }

    /// Reads with the store's queue and key, and shares what it learns about unreadable images.
    public init(store: ClipStore) {
        self.dbQueue = store.dbQueue
        self.crypto = store.crypto
        self.unreadableImages = store.unreadableImages
        self.store = store
    }

    /// fix-21 B3: register the decrypt-failure sink. Set once by the app layer; while the sink is
    /// nil (the default) nothing is delivered AND nothing enters the ledger, so failures observed
    /// before wiring re-collect and surface on the first post-sink pass (review fold B).
    public func setFailureSink(_ sink: @escaping @Sendable (DecryptFailureSummary) -> Void) {
        failureSink = sink
    }

    /// fix-21 B2: filters `events`/`staleKeyIDs` through the per-session ledger and, when anything
    /// new survives, delivers exactly ONE summary for this pass. Called at the end of every public
    /// content-reading method, after its `dbQueue.read` block returns.
    ///
    /// Review FIX B: a pass with no sink wired yet (e.g. the bootstrap search-index rebuild Task
    /// can win the race over `AppDelegate.setFailureSink`) must NOT record into the ledger. Recording
    /// unconditionally would mark this pass's pairs "seen" while there is nowhere to deliver the
    /// summary, silencing them forever this session -- the ledger would filter them out as
    /// already-reported on every later pass, even after a sink is finally attached.
    private func reportFailures(_ events: [DecryptFailureEvent], staleKeyIDs: Set<UUID>) {
        guard let failureSink else { return }
        let newEvents = failureLedger.record(events)
        let newStale = failureLedger.recordStaleKeyIDs(staleKeyIDs)
        guard let summary = DecryptFailureSummary.build(
            newEvents: newEvents, newStaleKeyIDs: newStale, activeKeyID: crypto.keyID
        ) else { return }
        failureSink(summary)
    }

    /// The store finds damaged records too. Its ledger keeps each one to a single report per session.
    private func reportDamaged(_ events: [DecryptFailureEvent]) {
        if let store { store.report(events) } else { reportFailures(events, staleKeyIDs: []) }
    }

    /// Expiry visibility gate, shared by every content query and by
    /// ClipStore.attachOCRText (the post-capture OCR attach must not write to a row
    /// that died while recognition ran). Internal so ClipStore reuses the ONE
    /// predicate; forking it is how filter and purge drift. Pinned rows are exempt
    /// (pinning means "keep past TTL", ui-03). `>= now` mirrors purgeExpired's `< now`.
    /// Binds one argument: `now.timeIntervalSince1970`.
    static let notExpiredCondition = "(pinned = 1 OR expires_at IS NULL OR expires_at >= ?)"

    /// Excludes CopyFrost-internal payload UTIs (e.g. the feature-09 OCR derivative) from a
    /// payloads read. The OCR text is an extra encrypted row, never a pasteboard format the
    /// user copied, so every public read of a row's payloads (paste, detail formats) hides
    /// it through this ONE predicate; forking the literal across reads is how one path leaks
    /// it. OCR, both reference representations and legacy URLs are private.
    private static let publicPayloadCondition = "uti NOT IN (?, ?, ?, ?)"

    /// fix-22: escapes a search needle for a `LIKE ... ESCAPE '\'` clause so `%`/`_` match
    /// literally instead of acting as SQL wildcards. Backslash MUST be escaped first -- escaping
    /// it after `%`/`_` would double-escape the backslashes those two just introduced.
    static func escapeLikeNeedle(_ needle: String) -> String {
        needle
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
    }

    public func recent(
        limit: Int = 200,
        filter: PrimaryType? = nil,
        search: String? = nil,
        includePreviews: Bool = true,
        now: Date = Date()
    ) async throws -> [HistoryRow] {
        guard limit > 0 else { return [] }
        return try await readPage(limit: limit, filter: filter, metadataSearch: search, includePreviews: includePreviews, now: now).rows
    }

    /// Slot order remains available to storage clients. Visible surfaces group before paging.
    public enum PanelOrder: Sendable { case slots, display }

    public func panelPage(
        limit: Int = 500, offset: Int = 0, filter: PrimaryType? = nil,
        proxiesOnly: Bool = false, needle: String = "", contentIDs: Set<UUID>? = nil,
        order: PanelOrder = .slots, includePreviews: Bool = true, now: Date = Date(),
        activity: ActivityFilterContext? = nil
    ) async throws -> HistoryPage {
        try await readPage(limit: limit, offset: offset, filter: filter, proxiesOnly: proxiesOnly, panelNeedle: needle,
                           contentIDs: contentIDs, panelOrder: order, includePreviews: includePreviews, now: now,
                           activity: activity)
    }

    public func deliveryRow(for id: UUID, now: Date = Date()) async throws -> HistoryRow? {
        try await readPage(limit: 1, deliveryID: id, includePreviews: false, now: now).rows.first
    }

    public func proxyRows(now: Date = Date()) async throws -> [HistoryRow] {
        let page = try await panelPage(limit: .max, proxiesOnly: true, includePreviews: false, now: now)
        return page.rows.filter { !$0.isProtected }
    }

    /// Legacy storage flag only. Display order always groups pins.
    public func manualMenuOrder() async throws -> Bool {
        try await dbQueue.read { try HistoryOrder.manual($0) }
    }

    public func previewRow(for id: UUID, revision: UUID, now: Date = Date()) async throws -> HistoryRow? {
        try await readPage(limit: 1, deliveryID: id, expectedRevision: revision, now: now).rows.first
    }

    private func readPage(
        limit: Int, offset: Int = 0, filter: PrimaryType? = nil,
        proxiesOnly: Bool = false, metadataSearch: String? = nil, panelNeedle: String? = nil, contentIDs: Set<UUID>? = nil,
        panelOrder: PanelOrder = .display, deliveryID: UUID? = nil, expectedRevision: UUID? = nil,
        includePreviews: Bool = true, now: Date, activity: ActivityFilterContext? = nil
    ) async throws -> HistoryPage {
        let damagedImages = unreadableImages.ids
        let result = try await dbQueue.read { db -> (HistoryPage, [DecryptFailureEvent], Set<UUID>, [DecryptFailureEvent]) in
            var events: [DecryptFailureEvent] = []
            var stale: Set<UUID> = []
            let bounded = deliveryID == nil && panelNeedle == nil && filter == nil && metadataSearch == nil
            let order = try HistoryOrder(db, now: now, crypto: crypto,
                                         deliveryID: expectedRevision == nil ? deliveryID : nil,
                                         recentLimit: bounded ? limit : nil)
            let entries = panelOrder == .display ? order.display : order.entries
            var metadataIDs: Set<String>?
            if let search = metadataSearch?.trimmingCharacters(in: .whitespacesAndNewlines), !search.isEmpty {
                guard includePreviews else { return (HistoryPage(rows: [], counts: [:], nextExpiry: nil), [], [], []) }
                let like = "%\(Self.escapeLikeNeedle(search))%"
                metadataIDs = try Set(String.fetchAll(db, sql: """
                    SELECT id FROM items WHERE source_app_name LIKE ? ESCAPE '\\' OR source_bundle_id LIKE ? ESCAPE '\\'
                    """, arguments: [like, like]))
            }
            let needle = panelNeedle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let pattern = HistoryTextMatch.isPattern(needle)
            guard let matcher = HistoryTextMatch(needle) else {
                return (HistoryPage(rows: [], counts: [:], nextExpiry: nil), [], [], [])
            }
            var proxyCount = 0
            var membership = Data("CopyFrost.page.v1".utf8)
            var rows: [HistoryRow] = []
            var laterShortcuts: [HistoryRow] = []
            var counts: [PrimaryType: Int] = [:]
            let countActivities = panelNeedle != nil && includePreviews
            let plan = ActivityFilterPlan(countActivities ? activity : nil)
            var activityCounts: [String: Int] = countActivities ? ["all": 0] : [:]
            var skip = max(0, offset)
            var nextExpiry: Date?
            for entry in entries {
                let row = entry.row
                if panelNeedle != nil { membership.append(row["policy_mac"] as Data) }
                if let deliveryID, entry.id != deliveryID.uuidString { continue }
                if let metadataIDs, !metadataIDs.contains(entry.id) { continue }
                if panelNeedle == nil && rows.count >= limit { break }
                try Task.checkCancellation()
                guard let id = UUID(uuidString: row["id"]) else { continue }
                let revision = UUID(uuidString: row["revision"])
                if let expectedRevision, revision != expectedRevision { continue }
                let availability = (row["file_availability"] as String?).map { FileAvailability(rawValue: $0) ?? .unavailable }
                let original: Bool = row["has_file_url"]
                let legacy: Bool = row["legacy_url"]
                let fileBacked = original || legacy || availability != nil
                let type = PrimaryType(rawValue: row["primary_type"]) ?? .other
                let redacted: Bool = row["redacted"]
                let labels = Self.decodeLabels(row["labels_json"])
                let protected = Self.shouldMaskPreview(primaryType: type, redacted: redacted, labels: labels)
                let category: PrimaryType = protected ? .credential : type
                let pinned: Bool = row["pinned"]
                let expiry = (row["expires_at"] as Double?).map { Date(timeIntervalSince1970: $0) }
                if !pinned, let expiry { nextExpiry = min(nextExpiry ?? expiry, expiry) }
                if !needle.isEmpty && (!includePreviews || (protected && pattern)) { continue }
                let source: String? = includePreviews && (!protected || !needle.isEmpty) && (!pattern || !fileBacked)
                    ? row["source_app_name"] : nil
                let keyID = UUID(uuidString: row["key_id"]) ?? crypto.keyID
                let damagedImage = type == .image && !protected && !fileBacked && damagedImages.contains(id)
                let sourceNames = needle.isEmpty ? [] : WatcherSource.searchNames(source)
                // Its file name is hidden, so a search must not find it by that name.
                if damagedImage, !needle.isEmpty, pattern || !sourceNames.contains(where: matcher.matches) { continue }
                var preview: (preview: String, unreadable: Bool)? = damagedImage ? ("", true) : nil
                var matchedText: String?
                let visibleReference = includePreviews && !protected && !legacy && fileBacked
                var reference: FileReference?
                var fileLabel: String?
                if visibleReference, !needle.isEmpty || activity != nil {
                    reference = try Self.reference(db, row: row, crypto: crypto,
                                                  kind: original ? .original : .proxy)
                    fileLabel = reference?.capturedName
                }
                if !needle.isEmpty, protected {
                    // Keep the existing literal source lookup separate from content and pattern matching.
                    guard sourceNames.contains(where: { $0.lowercased().contains(needle.lowercased()) }) else { continue }
                } else if !needle.isEmpty {
                    let name: String? = fileBacked ? fileLabel : row["file_name"]
                    let sourceHit = sourceNames.contains(where: matcher.matches)
                    if sourceHit || name.map(matcher.matches) == true {
                        // Unreadable rows hide their metadata. Verify new metadata hits before counting.
                        if !fileBacked, pattern || !sourceHit, row["has_text"] as Bool {
                            matchedText = Self.decryptPreviewTextTracked(
                                db: db, itemID: id, rowKeyID: keyID, crypto: crypto,
                                events: &events, staleKeyIDs: &stale
                            )
                            guard matchedText != nil else { continue }
                        }
                    } else {
                        guard !fileBacked, contentIDs?.contains(id) != false else { continue }
                        if pattern {
                            guard let field = Self.searchableText(
                                db: db, itemID: id, rowKeyID: keyID, crypto: crypto,
                                events: &events, staleKeyIDs: &stale
                            ), matcher.matches(field.value) else { continue }
                            if field.isPlainText { matchedText = field.value }
                            else { preview = ("", false) }
                        } else if contentIDs == nil {
                            preview = Self.previewText(db: db, itemID: id, primaryType: type, redacted: redacted,
                                                       labels: labels, rowKeyID: keyID, crypto: crypto,
                                                       events: &events, staleKeyIDs: &stale)
                            guard let preview, matcher.matches(preview.preview) else { continue }
                        }
                    }
                }
                counts[category, default: 0] += 1
                let visibleProxy = availability != nil && !protected
                if visibleProxy { proxyCount += 1 }
                if countActivities {
                    let captured = Date(timeIntervalSince1970: row["captured_at"])
                    let recentUntil = captured.addingTimeInterval(3600)
                    let recent = !protected && captured <= now && now < recentUntil
                    if activity != nil, recent { nextExpiry = min(nextExpiry ?? recentUntil, recentUntil) }
                    var sample = ActivityFilterSample()
                    sample.typeID = ActivityFilterCatalog.typeID(category) ?? "other"
                    sample.pinned = pinned
                    sample.proxy = visibleProxy
                    var pdf = false
                    let personal = type == .personalInfo || labels.contains { $0.isPII || $0 == .iban || $0 == .ssn }
                    var readable = !protected && !personal && !legacy && preview?.unreadable != true
                    if activity != nil, readable {
                        if !fileBacked, row["has_text"] as Bool, matchedText == nil {
                            // Never truncate a field into a false wildcard or structured-format match.
                            let size = try Int.fetchOne(db, sql: """
                                SELECT length(ciphertext) FROM payloads WHERE item_id = ? AND uti = ?
                                """, arguments: [entry.id, Self.previewUTI])
                            if let size, size <= Classifier.analysisByteLimit {
                                matchedText = Self.decryptPreviewTextTracked(
                                    db: db, itemID: id, rowKeyID: keyID, crypto: crypto,
                                    events: &events, staleKeyIDs: &stale
                                )
                                readable = matchedText != nil
                            }
                        }
                        if !fileBacked && (type == .file || type == .image) {
                            pdf = try Bool.fetchOne(db, sql: """
                                SELECT EXISTS(SELECT 1 FROM payloads WHERE item_id = ? AND uti = ?)
                                """, arguments: [entry.id, PasteboardUTI.pdf]) == true
                        }
                        if readable {
                            sample.app = fileBacked ? "" : source ?? ""
                            sample.fileName = fileBacked ? fileLabel ?? "" : (row["file_name"] as String?) ?? ""
                            sample.fileExtension = (sample.fileName as NSString).pathExtension
                            if let matchedText, matchedText.utf8.count <= Classifier.analysisByteLimit {
                                sample.text = matchedText
                            }
                        }
                    }
                    let hits = plan.assignments(for: sample, recent: recent,
                                                missing: legacy || (visibleProxy && availability != .available),
                                                pdf: pdf, readable: readable)
                    activityCounts["all", default: 0] += 1
                    for hit in hits { activityCounts[hit, default: 0] += 1 }
                    if let selected = activity?.selectedID, !hits.contains(selected) { continue }
                } else if activity?.selectedID != nil {
                    continue
                }
                guard !proxiesOnly || visibleProxy, filter == nil || filter == category else { continue }
                if panelNeedle != nil { membership.append(1) }
                guard rows.count < limit else {
                    // Pin grouping can push a single-digit slot past the page boundary.
                    // Keep the exact filtered identity without fetching another preview.
                    if panelNeedle != nil, panelOrder == .display, entry.slot < 9,
                       let revision, !legacy, preview?.unreadable != true,
                       availability == nil || availability == .available {
                        laterShortcuts.append(HistoryRow(
                            id: id, primaryType: type, sourceBundleID: nil, sourceAppName: nil,
                            capturedAt: Date(timeIntervalSince1970: row["captured_at"]), expiresAt: expiry,
                            pinned: pinned, redacted: redacted, byteSize: 0, preview: "", labels: labels,
                            hasPlainText: !fileBacked && (row["has_text"] as Bool), quickNumber: entry.slot + 1,
                            revision: revision, fileAvailability: availability, hasFileURL: original
                        ))
                    }
                    continue
                }
                if skip > 0 {
                    skip -= 1
                    continue
                }
                if visibleReference, needle.isEmpty, activity == nil {
                    reference = try Self.reference(db, row: row, crypto: crypto,
                                                  kind: original ? .original : .proxy)
                    fileLabel = reference?.capturedName
                }
                if let matchedText {
                    preview = (Self.snippet(matchedText), false)
                } else if includePreviews, preview == nil, !fileBacked {
                    preview = Self.previewText(db: db, itemID: id, primaryType: type, redacted: redacted,
                                               labels: labels, rowKeyID: keyID, crypto: crypto,
                                               events: &events, staleKeyIDs: &stale)
                }
                let readable = includePreviews && !fileBacked && preview?.unreadable != true
                let head = readable ? StoredPolicy.open(row["mask_head"], id: id.uuidString, side: "head", crypto: crypto) : nil
                let tail = readable ? StoredPolicy.open(row["mask_tail"], id: id.uuidString, side: "tail", crypto: crypto) : nil
                let visible = readable && !protected
                let number = (deliveryID == nil || expectedRevision != nil) && entry.slot < 9 ? entry.slot + 1 : nil
                // A file row stores its reference. Its app and the original's size need that reference to open.
                let app: String? = reference != nil ? row["source_app_name"] : (visible ? source : nil)
                let bundleID: String? = reference != nil || visible ? row["source_bundle_id"] : nil
                let hidesApp = includePreviews && protected && HistoryRow.ignorable(row["source_bundle_id"]) != nil
                let bytes: Int = reference?.revision.size ?? (visible ? row["byte_size"] : 0)
                rows.append(HistoryRow(
                    id: id, primaryType: type, sourceBundleID: bundleID, sourceAppName: app,
                    capturedAt: Date(timeIntervalSince1970: row["captured_at"]), expiresAt: expiry, pinned: pinned,
                    redacted: redacted, byteSize: bytes, preview: preview?.preview ?? "", labels: labels,
                    unreadable: preview?.unreadable ?? false, fileName: visible ? row["file_name"] : nil, charCount: readable ? row["char_count"] : nil,
                    maskHead: head, maskTail: tail, lastSeenAt: Date(timeIntervalSince1970: row["last_seen_at"]),
                    hasPlainText: !fileBacked && (row["has_text"] as Bool), quickNumber: number, revision: revision,
                    fileAvailability: availability,
                    secretOrigin: (row["secret_origin"] as String?).flatMap(SecretOrigin.init(rawValue:)),
                    hasFileURL: original, requiresRecopy: legacy, referenceName: fileLabel,
                    hidesIgnorableApp: hidesApp
                ))
            }
            // With no field to trust they match no search or filter, so only the whole History lists them.
            if panelNeedle != nil, needle.isEmpty, filter == nil, !proxiesOnly, activity?.selectedID == nil {
                for id in order.damaged.map(\.itemID).sorted(by: { $0.uuidString < $1.uuidString }) {
                    membership.append(Data("damaged".utf8) + Data(id.uuidString.utf8))
                    counts[.other, default: 0] += 1
                    if countActivities { activityCounts["all", default: 0] += 1 }
                    if skip > 0 { skip -= 1 } else if rows.count < limit { rows.append(HistoryRow(damaged: id)) }
                }
            }
            let snapshot = panelNeedle == nil ? nil : crypto.mac(membership)
            return (HistoryPage(rows: rows, counts: counts, nextExpiry: nextExpiry, proxyCount: proxyCount,
                                snapshot: snapshot, laterShortcuts: laterShortcuts,
                                activityCounts: activityCounts), events, stale, order.damaged)
        }
        reportFailures(result.1, staleKeyIDs: result.2)
        reportDamaged(result.3)
        return result.0
    }

    /// The app of a confirmed "Never capture from this app". Nil when the record has changed or expired since.
    public func ignorableBundleID(for id: UUID, revision: UUID, now: Date = Date()) async throws -> String? {
        try await dbQueue.read { db in
            guard let row = try Row.fetchOne(
                db, sql: "SELECT * FROM items WHERE id = ? AND revision = ? AND \(Self.notExpiredCondition)",
                arguments: [id.uuidString, revision.uuidString, now.timeIntervalSince1970]
            ) else { return nil }
            try StoredPolicy.verify(row, crypto: crypto)
            return HistoryRow.ignorable(row["source_bundle_id"])
        }
    }

    /// Decrypts a row's full content for pasting. Unlike the preview, this returns the
    /// actual bytes of every inline payload so the caller can place them on the
    /// pasteboard. `concealed` uses the same secret predicate as the preview gate, so a
    /// re-placed credential is marked ConcealedType downstream. Returns nil if the row
    /// is gone or one of its public inline formats failed authentication.
    public func pasteRequest(for id: UUID, revision: UUID? = nil, now: Date = Date()) async throws -> PasteRequest? {
        let result = try await dbQueue.read { db -> (request: PasteRequest?, events: [DecryptFailureEvent], staleKeyIDs: Set<UUID>) in
            var passEvents: [DecryptFailureEvent] = []
            var passStaleKeyIDs: Set<UUID> = []
            // Same expiry gate as recent(): a row that expired while the panel sat open
            // must not be decryptable for paste.
            guard let itemRow = try Row.fetchOne(
                db,
                sql: """
                    SELECT * FROM items
                     WHERE id = ? AND \(Self.notExpiredCondition)
                    """,
                arguments: [id.uuidString, now.timeIntervalSince1970]
            ) else { return (nil, [], []) }
            if let revision, (itemRow["revision"] as DatabaseValue) != revision.uuidString.databaseValue { return (nil, [], []) }
            try StoredPolicy.verify(itemRow, crypto: crypto)

            let primaryType = PrimaryType(rawValue: itemRow["primary_type"]) ?? .other
            let redacted: Bool = itemRow["redacted"]
            let labels = Self.decodeLabels(itemRow["labels_json"] ?? "[]")
            let rowKeyID = UUID(uuidString: itemRow["key_id"]) ?? crypto.keyID
            let concealed = Self.shouldMaskPreview(primaryType: primaryType, redacted: redacted, labels: labels)

            if let kind = try StoredFile.kind(db, row: itemRow) {
                guard ClipStore.available(itemRow),
                      let ref = try Self.reference(db, row: itemRow, crypto: crypto, kind: kind),
                      FileResolver().availability(of: ref) == .available else { return (nil, [], []) }
                return (PasteRequest(formats: [], plainText: nil, concealed: concealed,
                                     sourceBundleID: itemRow["source_bundle_id"], fileReference: ref), [], [])
            }

            // Pasting reproduces the original clip; the OCR derivative (feature-09) never
            // reaches the pasteboard, so exclude internal UTIs from the payload read.
            let payloadRows = try Row.fetchAll(
                db,
                sql: "SELECT uti, ciphertext, nonce, tag FROM payloads WHERE item_id = ? AND \(Self.publicPayloadCondition)",
                arguments: [id.uuidString, PasteboardUTI.ocrText, PasteboardUTI.fileReference, PasteboardUTI.originalFile, PasteboardUTI.fileURL]
            )
            var formats: [PasteRequest.Format] = []
            var plainText: String?
            let idBytes = Data(id.uuidString.utf8) // constant across this item's payloads
            for prow in payloadRows {
                guard let uti = String.fromDatabaseValue(prow["uti"]), PasteboardUTI.isSupportedPayload(uti),
                      let sealed = SealedPayload(stored: prow, keyID: rowKeyID)
                else { return (nil, passEvents, passStaleKeyIDs) }
                let aad = idBytes + Data(uti.utf8)
                switch Self.attemptOpen(sealed, aad: aad, itemID: id, uti: uti, rowKeyID: rowKeyID, crypto: crypto) {
                case .success(let data):
                    guard !data.isEmpty else { return (nil, passEvents, passStaleKeyIDs) }
                    if rowKeyID != crypto.keyID { passStaleKeyIDs.insert(id) }
                    formats.append(PasteRequest.Format(uti: uti, data: data))
                    if uti == Self.previewUTI { plainText = String(data: data, encoding: .utf8) }
                case .failure(let event):
                    passEvents.append(event)
                }
            }
            guard !formats.isEmpty, passEvents.isEmpty else { return (nil, passEvents, passStaleKeyIDs) }
            let request = PasteRequest(
                formats: formats,
                plainText: plainText,
                concealed: concealed,
                sourceBundleID: itemRow["source_bundle_id"]
            )
            return (request, passEvents, passStaleKeyIDs)
        }
        reportFailures(result.events, staleKeyIDs: result.staleKeyIDs)
        return result.request
    }

    /// The pane/peek read model: full decrypted text for a non-secret row, or a masked
    /// body for a secret-shaped one, plus metadata. The ordering IS the security: (1) the
    /// `items` fetch carries `notExpiredCondition` bound to `now`, so an expired unpinned
    /// row returns nil before any metadata read or decrypt (the fix-02 gate, same as
    /// `pasteRequest`); (2) the format list is a metadata-only SELECT (no ciphertext
    /// column); (3) `shouldMaskPreview` runs before any ciphertext SELECT / `crypto.open`,
    /// so a masked row returns `body == .masked` and `fullText` is never called. Full text
    /// is in memory only, never persisted, never logged.
    public func fullPreview(for id: UUID, revision: UUID? = nil, now: Date = Date()) async throws -> ItemDetail? {
        let result = try await dbQueue.read { db -> (detail: ItemDetail?, events: [DecryptFailureEvent], staleKeyIDs: Set<UUID>) in
            var passEvents: [DecryptFailureEvent] = []
            var passStaleKeyIDs: Set<UUID> = []
            guard let itemRow = try Row.fetchOne(
                db,
                sql: """
                    SELECT * FROM items
                     WHERE id = ? AND \(Self.notExpiredCondition)
                    """,
                arguments: [id.uuidString, now.timeIntervalSince1970]
            ) else { return (nil, [], []) }
            if let revision, (itemRow["revision"] as DatabaseValue) != revision.uuidString.databaseValue { return (nil, [], []) }
            try StoredPolicy.verify(itemRow, crypto: crypto)

            let file = try StoredFile.kind(db, row: itemRow)
            guard file != .legacy else { return (nil, [], []) }
            // The detail's format list shows pasteboard formats the user copied; the OCR
            // derivative (feature-09) is an internal payload, not one of them.
            let formats = try Row.fetchAll(
                db,
                sql: "SELECT uti, byte_size FROM payloads WHERE item_id = ? AND \(Self.publicPayloadCondition)",
                arguments: [id.uuidString, PasteboardUTI.ocrText, PasteboardUTI.fileReference, PasteboardUTI.originalFile, PasteboardUTI.fileURL]
            ).compactMap { row in
                String.fromDatabaseValue(row["uti"]).map {
                    ItemDetail.Format(uti: $0, byteSize: Int.fromDatabaseValue(row["byte_size"]) ?? 0)
                }
            }

            let primaryType = PrimaryType(rawValue: itemRow["primary_type"]) ?? .other
            let redacted: Bool = itemRow["redacted"]
            let labels = Self.decodeLabels(itemRow["labels_json"] ?? "[]")
            let rowKeyID = UUID(uuidString: itemRow["key_id"]) ?? crypto.keyID

            // Mask gate BEFORE any ciphertext SELECT / decrypt: a secret never reaches
            // fullText/decryptBestImagePayload, so body == .masked carries no content. An
            // image clip previews its bytes; everything else previews its plain text.
            let body: ItemDetail.Body
            if Self.shouldMaskPreview(primaryType: primaryType, redacted: redacted, labels: labels) {
                body = .masked
            } else if file != nil {
                body = .text("")
            } else if primaryType == .image, let imageData = Self.decryptBestImagePayload(
                db: db, itemID: id, rowKeyID: rowKeyID, crypto: crypto, events: &passEvents, staleKeyIDs: &passStaleKeyIDs
            ) {
                body = .image(imageData)
            } else if !passEvents.isEmpty {
                body = .unreadable
                unreadableImages.insert(id)
            } else {
                body = .text(Self.fullText(
                    db: db, itemID: id, rowKeyID: rowKeyID, crypto: crypto, events: &passEvents, staleKeyIDs: &passStaleKeyIDs
                ))
            }

            let visible = passEvents.isEmpty && !HistoryOrder.protected(itemRow) && file == nil
            let detail = ItemDetail(
                id: id,
                body: body,
                formats: formats,
                sourceAppName: visible ? itemRow["source_app_name"] : nil,
                sourceBundleID: visible ? itemRow["source_bundle_id"] : nil,
                capturedAt: Date(timeIntervalSince1970: itemRow["captured_at"]),
                expiresAt: (itemRow["expires_at"] as Double?).map { Date(timeIntervalSince1970: $0) },
                byteSize: visible ? itemRow["byte_size"] : 0,
                fileName: visible ? itemRow["file_name"] : nil
            )
            return (detail, passEvents, passStaleKeyIDs)
        }
        reportFailures(result.events, staleKeyIDs: result.staleKeyIDs)
        return result.detail
    }

    /// THE ONE SANCTIONED MASK BYPASS (feature-05 inline reveal). Decrypts a row's
    /// plain-text payload WITHOUT running shouldMaskPreview, so it can return a
    /// credential's content. The compiler cannot enforce the call rules (any Core API
    /// is callable by future code); this contract, the single call site, and the
    /// feature-05 tests are the protection:
    ///   1. The caller MUST have passed the AuthGating gate on this same invocation
    ///      path. The only sanctioned caller is HistoryPanelViewModel.toggleReveal,
    ///      after authenticate() returned true.
    ///   2. The result is in-memory only, renders only through the display shims'
    ///      revealedText slot, is never logged, never indexed, never persisted, and
    ///      is cleared on panel hide and lock.
    ///   3. The expiry gate still applies (sixth notExpiredCondition carrier): an
    ///      expired unpinned secret stays unrevealable; reveal must not resurrect it.
    /// Returns nil for a missing/expired row or one with no decryptable plain text.
    public func revealContentBypassingMask(for id: UUID, revision: UUID? = nil, now: Date = Date()) async throws -> String? {
        let result = try await dbQueue.read { db -> (text: String?, events: [DecryptFailureEvent], staleKeyIDs: Set<UUID>) in
            var passEvents: [DecryptFailureEvent] = []
            var passStaleKeyIDs: Set<UUID> = []
            guard let itemRow = try Row.fetchOne(
                db,
                sql: "SELECT * FROM items WHERE id = ? AND \(Self.notExpiredCondition)",
                arguments: [id.uuidString, now.timeIntervalSince1970]
            ) else { return (nil, [], []) }
            if let revision, (itemRow["revision"] as DatabaseValue) != revision.uuidString.databaseValue { return (nil, [], []) }
            try StoredPolicy.verify(itemRow, crypto: crypto)
            let rowKeyID = UUID(uuidString: itemRow["key_id"]) ?? crypto.keyID
            guard try StoredFile.kind(db, row: itemRow) == nil else { return (nil, [], []) }
            let text = Self.decryptPreviewTextTracked(
                db: db, itemID: id, rowKeyID: rowKeyID, crypto: crypto, events: &passEvents, staleKeyIDs: &passStaleKeyIDs
            )
            return (text, passEvents, passStaleKeyIDs)
        }
        reportFailures(result.events, staleKeyIDs: result.staleKeyIDs)
        return result.text
    }

    /// Text accompanying a stored image. This never falls back to OCR, a file URL
    /// or the credential reveal path.
    public func attachedText(for id: UUID, revision: UUID, now: Date = Date()) async throws -> String? {
        let result = try await dbQueue.read { db -> (String?, [DecryptFailureEvent], Set<UUID>) in
            guard let row = try StoredContent.current(db, id: id, revision: revision, now: now, crypto: crypto),
                  !HistoryOrder.protected(row), (row["primary_type"] as String) == PrimaryType.image.rawValue,
                  try StoredFile.kind(db, row: row) == nil else { return (nil, [], []) }
            var events: [DecryptFailureEvent] = []
            var stale: Set<UUID> = []
            let text = Self.decryptPreviewTextTracked(
                db: db, itemID: id, rowKeyID: UUID(uuidString: row["key_id"]) ?? crypto.keyID,
                crypto: crypto, events: &events, staleKeyIDs: &stale
            )
            return (text, events, stale)
        }
        reportFailures(result.1, staleKeyIDs: result.2)
        return result.0
    }

    /// Decrypts a row's best image payload for the preview (detail pane + row thumbnail),
    /// in memory only. Gated exactly like the text preview: the expiry gate
    /// (`notExpiredCondition`) AND `shouldMaskPreview` run BEFORE any ciphertext SELECT, so an
    /// expired or secret-shaped row yields nil and is never decrypted. This is NOT a mask
    /// bypass (unlike `revealContentBypassingMask`); a masked row returns nil. nil for a
    /// missing/expired/masked row or one with no decodable image payload. The bytes are in
    /// memory only, never persisted, never logged.
    public func imagePayload(for id: UUID, revision: UUID? = nil, now: Date = Date()) async throws -> Data? {
        let result = try await dbQueue.read { db -> (data: Data?, events: [DecryptFailureEvent], staleKeyIDs: Set<UUID>) in
            var passEvents: [DecryptFailureEvent] = []
            var passStaleKeyIDs: Set<UUID> = []
            guard let itemRow = try Row.fetchOne(
                db,
                sql: """
                    SELECT * FROM items
                     WHERE id = ? AND \(Self.notExpiredCondition)
                    """,
                arguments: [id.uuidString, now.timeIntervalSince1970]
            ) else { return (nil, [], []) }
            if let revision, (itemRow["revision"] as DatabaseValue) != revision.uuidString.databaseValue { return (nil, [], []) }
            try StoredPolicy.verify(itemRow, crypto: crypto)

            let primaryType = PrimaryType(rawValue: itemRow["primary_type"]) ?? .other
            let redacted: Bool = itemRow["redacted"]
            let labels = Self.decodeLabels(itemRow["labels_json"] ?? "[]")
            let rowKeyID = UUID(uuidString: itemRow["key_id"]) ?? crypto.keyID
            // Mask gate before any ciphertext SELECT: a secret-shaped image is never decrypted.
            if try StoredFile.kind(db, row: itemRow) != nil || Self.shouldMaskPreview(primaryType: primaryType, redacted: redacted, labels: labels) {
                return (nil, [], [])
            }
            let data = Self.decryptBestImagePayload(
                db: db, itemID: id, rowKeyID: rowKeyID, crypto: crypto, events: &passEvents, staleKeyIDs: &passStaleKeyIDs
            )
            if primaryType == .image, data == nil, !passEvents.isEmpty { unreadableImages.insert(id) }
            return (data, passEvents, passStaleKeyIDs)
        }
        reportFailures(result.events, staleKeyIDs: result.staleKeyIDs)
        return result.data
    }

    /// Everything the in-memory search index may hold: one normalized text entry
    /// per visible, non-secret row. The ordering IS the security, same as
    /// fullPreview: (1) the SELECT carries notExpiredCondition bound to `now`, so an
    /// expired unpinned row is never read or decrypted, even for indexing; (2)
    /// shouldMaskPreview runs on metadata BEFORE any ciphertext read, so a
    /// secret-shaped row contributes nothing, not even its id; (3) only the
    /// plain-text payload is opened (decryptPreviewText, same AAD as the preview).
    /// Rows with no decryptable text (images, empty, tampered) are skipped.
    public func indexableEntries(now: Date = Date()) async throws -> [SearchIndexEntry] {
        try await indexableEntries(id: nil, now: now)
    }

    public func indexableEntry(for id: UUID, now: Date = Date()) async throws -> SearchIndexEntry? {
        try await indexableEntries(id: id, now: now).first
    }

    private static let indexableFileCondition = """
        NOT EXISTS (SELECT 1 FROM payloads WHERE item_id = items.id AND uti IN (?, ?, ?))
        """

    private func indexableEntries(id: UUID?, now: Date) async throws -> [SearchIndexEntry] {
        let result = try await dbQueue.read { db -> (entries: [SearchIndexEntry], events: [DecryptFailureEvent],
                                                     staleKeyIDs: Set<UUID>, damaged: [DecryptFailureEvent]) in
            var damaged: [DecryptFailureEvent] = []
            var passEvents: [DecryptFailureEvent] = []
            var passStaleKeyIDs: Set<UUID> = []
            var sql = "SELECT * FROM items WHERE \(Self.notExpiredCondition) AND \(Self.indexableFileCondition)"
            var arguments: [DatabaseValueConvertible] = [
                now.timeIntervalSince1970, PasteboardUTI.fileURL, PasteboardUTI.fileReference, PasteboardUTI.originalFile
            ]
            if let id {
                sql += " AND id = ?"
                arguments.append(id.uuidString)
            }
            let rows = try Row.fetchAll(db, sql: sql, arguments: StatementArguments(arguments))
            let entries = try rows.compactMap { row -> SearchIndexEntry? in
                try Task.checkCancellation()
                guard try StoredPolicy.verified(row, crypto: crypto, damaged: &damaged),
                      let id = UUID(uuidString: row["id"]) else { return nil }
                let primaryType = PrimaryType(rawValue: row["primary_type"]) ?? .other
                let redacted: Bool = row["redacted"]
                let labels = Self.decodeLabels(row["labels_json"] ?? "[]")
                guard (row["file_availability"] as String?) == nil, !Self.shouldMaskPreview(primaryType: primaryType, redacted: redacted, labels: labels)
                else { return nil }
                let rowKeyID = UUID(uuidString: row["key_id"]) ?? crypto.keyID
                guard let text = Self.searchableText(
                    db: db, itemID: id, rowKeyID: rowKeyID, crypto: crypto, events: &passEvents, staleKeyIDs: &passStaleKeyIDs
                ) else { return nil }
                return SearchIndex.normalizedEntryText(text.value).map { SearchIndexEntry(id: id, text: $0) }
            }
            return (entries, passEvents, passStaleKeyIDs, damaged)
        }
        reportFailures(result.events, staleKeyIDs: result.staleKeyIDs)
        reportDamaged(result.damaged)
        return result.entries
    }

    /// Call only after the expiry, file and protection gates. OCR is a fallback,
    /// never a second field to combine with the plain-text payload.
    private static func searchableText(
        db: Database, itemID: UUID, rowKeyID: UUID, crypto: CryptoBox,
        events: inout [DecryptFailureEvent], staleKeyIDs: inout Set<UUID>
    ) -> (value: String, isPlainText: Bool)? {
        let before = events.count
        if let text = decryptPreviewTextTracked(
            db: db, itemID: itemID, rowKeyID: rowKeyID, crypto: crypto,
            events: &events, staleKeyIDs: &staleKeyIDs
        ) { return (text, true) }
        guard events.count == before else { return nil }
        return decryptPayloadTextTracked(
            db: db, itemID: itemID, uti: PasteboardUTI.ocrText, rowKeyID: rowKeyID, crypto: crypto,
            events: &events, staleKeyIDs: &staleKeyIDs
        ).map { ($0, false) }
    }

    func eligibleIndexIDs(_ candidates: Set<UUID>, now: Date = Date()) async throws -> Set<UUID> {
        try await dbQueue.read { db in
            let rows = try Row.fetchCursor(db, sql: """
                SELECT * FROM items WHERE \(Self.notExpiredCondition) AND \(Self.indexableFileCondition)
                """, arguments: [now.timeIntervalSince1970, PasteboardUTI.fileURL,
                                  PasteboardUTI.fileReference, PasteboardUTI.originalFile])
            var result: Set<UUID> = []
            var damaged: [DecryptFailureEvent] = []
            while let row = try rows.next() {
                guard let id = row.recordID, candidates.contains(id),
                      try StoredPolicy.verified(row, crypto: crypto, damaged: &damaged) else { continue }
                let type = PrimaryType(rawValue: row["primary_type"]) ?? .other
                if (row["file_availability"] as String?) == nil, !Self.shouldMaskPreview(primaryType: type, redacted: row["redacted"], labels: Self.decodeLabels(row["labels_json"])) {
                    result.insert(id)
                }
            }
            return result
        }
    }

    /// Includes overdue rows so startup and wake can trigger an immediate purge. The purge leaves a
    /// damaged record alone, so its deadline must not hide the next valid one.
    public func nextExpiry() async throws -> Date? {
        try await dbQueue.read { db in
            let rows = try Row.fetchCursor(db, sql: """
                SELECT * FROM items WHERE pinned = 0 AND expires_at IS NOT NULL ORDER BY expires_at
                """)
            var damaged: [DecryptFailureEvent] = []
            while let row = try rows.next() {
                guard try StoredPolicy.verified(row, crypto: crypto, damaged: &damaged) else { continue }
                return Date(timeIntervalSince1970: row["expires_at"])
            }
            return nil
        }
    }

    /// The count of VISIBLE rows for the menu-bar header. Carries notExpiredCondition (the
    /// SAME visibility gate recent() uses), so the header counts exactly what the panel would
    /// show: expired unpinned rows are excluded, pinned rows past TTL still count. Metadata
    /// only -- COUNT over the items table, no payload read, no decrypt.
    public func count(now: Date = Date()) async throws -> Int {
        try await dbQueue.read { db in
            try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM items WHERE \(Self.notExpiredCondition)",
                arguments: [now.timeIntervalSince1970]
            ) ?? 0
        }
    }

    /// Mask-by-default gate. Runs before any decrypt so a secret-shaped row is never
    /// opened for preview; the masked row keeps `preview == ""` and renders as masked bullets.
    /// Internal (not private) so the capture path can reuse the SAME predicate when it
    /// decides whether a freshly captured row may enter the search index; static members
    /// of an actor are nonisolated, so callers invoke it synchronously.
    static func shouldMaskPreview(
        primaryType: PrimaryType,
        redacted: Bool,
        labels: Set<ClassifierLabel>
    ) -> Bool {
        if primaryType == .credential { return true }       // authoritative live secret signal
        if redacted { return true }                         // storeMasked / future-policy / synced row
        if labels.contains(where: { $0.isCredentialShape }) { return true } // catch a mis-promoted secret
        return false
    }

    /// Decrypts a short, single-line text snippet for the row, in memory only. Returns
    /// `("", false)` (no SELECT, no decrypt) for secret rows; degrades a decrypt failure to
    /// `("", true)` (unreadable, never a crash/throw out of `recent`); a genuinely empty
    /// plaintext stays `("", false)` (not unreadable -- E2's "an empty copy is not broken").
    private static func previewText(
        db: Database,
        itemID: UUID,
        primaryType: PrimaryType,
        redacted: Bool,
        labels: Set<ClassifierLabel>,
        rowKeyID: UUID,
        crypto: CryptoBox,
        events: inout [DecryptFailureEvent],
        staleKeyIDs: inout Set<UUID>
    ) -> (preview: String, unreadable: Bool) {
        if shouldMaskPreview(primaryType: primaryType, redacted: redacted, labels: labels) {
            return ("", false)
        }

        let eventsBefore = events.count
        guard let text = decryptPreviewTextTracked(
            db: db, itemID: itemID, rowKeyID: rowKeyID, crypto: crypto, events: &events, staleKeyIDs: &staleKeyIDs
        ) else {
            return ("", events.count > eventsBefore)
        }

        return (snippet(text), false)
    }

    private static func snippet(_ text: String) -> String {
        String(collapseToSingleLine(text).prefix(previewCharBudget))
    }

    /// Single-line whitespace collapse shared by the row preview and the search
    /// index entry text, so a preview substring is always a substring of the
    /// indexed text (the fallback path can never out-match the index path).
    static func collapseToSingleLine(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// The full-content counterpart of `previewText` for the pane/peek: the same
    /// plain-text payload, but with NO mask gate (the caller ran `shouldMaskPreview`
    /// first), NO whitespace collapse, and NO length cap. In memory only. Any
    /// fetch/decrypt/decode failure degrades to "" so it never throws out of `fullPreview`.
    private static func fullText(
        db: Database, itemID: UUID, rowKeyID: UUID, crypto: CryptoBox,
        events: inout [DecryptFailureEvent], staleKeyIDs: inout Set<UUID>
    ) -> String {
        decryptPreviewTextTracked(
            db: db, itemID: itemID, rowKeyID: rowKeyID, crypto: crypto, events: &events, staleKeyIDs: &staleKeyIDs
        ) ?? ""
    }

    /// One `CryptoBox.open` attempt, classified on failure. The single choke point every decrypt
    /// call site funnels through, so a mismatch/tamper/corruption can never be classified two
    /// different ways at two call sites.
    private static func attemptOpen(
        _ sealed: SealedPayload, aad: Data, itemID: UUID, uti: String, rowKeyID: UUID, crypto: CryptoBox
    ) -> Result<Data, DecryptFailureEvent> {
        do {
            return .success(try crypto.open(sealed, aad: aad))
        } catch {
            let failureClass = DecryptFailureClass.classify(error: error, rowKeyID: rowKeyID, activeKeyID: crypto.keyID)
            return .failure(DecryptFailureEvent(itemID: itemID, failureClass: failureClass, uti: uti, rowKeyID: rowKeyID))
        }
    }

    private enum PayloadReadOutcome {
        case success(Data)
        /// No payload row at this (itemID, uti): legitimately absent (e.g. an image-only row has
        /// no plain-text payload), never a decrypt failure.
        case notFound
        case failed(DecryptFailureEvent)
    }

    /// Fetch and decrypt one payload row's raw bytes, in memory only. `rowKeyID` (the row's
    /// stored `key_id`, truthful per fix-21 A4) is what `SealedPayload.keyID` carries; `open()`
    /// itself still ignores the field. Caller MUST run `shouldMaskPreview` first: this does NO
    /// mask gate of its own. The byte-level primitive under both the text preview
    /// (`decryptPayloadTextTracked`) and the image preview (`decryptBestImagePayload`).
    private static func decryptPayloadData(
        db: Database, itemID: UUID, uti: String, rowKeyID: UUID, crypto: CryptoBox
    ) -> PayloadReadOutcome {
        // O(rows) point lookup on the (item_id, uti) primary-key index, run per row at the
        // panel's 500 limit: cheap (indexed hit + one GCM open). Fold into a LEFT JOIN
        // payloads ... AND uti = ? if profiling ever shows this hot.
        let payloadRow = try? Row.fetchOne(
            db,
            sql: "SELECT ciphertext, nonce, tag FROM payloads WHERE item_id = ? AND uti = ? LIMIT 1",
            arguments: [itemID.uuidString, uti]
        )
        guard
            let payloadRow, let sealed = SealedPayload(stored: payloadRow, keyID: rowKeyID)
        else { return .notFound } // external blob refs carry no inline ciphertext, same as "no row"

        // AAD must byte-match what was sealed (id + UTI), or AES.GCM.open throws.
        let aad = Data(itemID.uuidString.utf8) + Data(uti.utf8)
        switch attemptOpen(sealed, aad: aad, itemID: itemID, uti: uti, rowKeyID: rowKeyID, crypto: crypto) {
        case .success(let data): return .success(data)
        case .failure(let event): return .failed(event)
        }
    }

    /// Fetch and decrypt one payload row's bytes to a String, in memory only, collecting any
    /// decrypt-failure event (and the staleKeyIDMetadata anomaly on a lying-but-decryptable row)
    /// into the caller's per-pass collectors. nil on a missing payload OR a decrypt/decode
    /// failure; callers degrade either way. Caller MUST run `shouldMaskPreview` first.
    private static func decryptPayloadTextTracked(
        db: Database, itemID: UUID, uti: String, rowKeyID: UUID, crypto: CryptoBox,
        events: inout [DecryptFailureEvent], staleKeyIDs: inout Set<UUID>
    ) -> String? {
        switch decryptPayloadData(db: db, itemID: itemID, uti: uti, rowKeyID: rowKeyID, crypto: crypto) {
        case .success(let data):
            if rowKeyID != crypto.keyID { staleKeyIDs.insert(itemID) }
            return String(data: data, encoding: .utf8)
        case .notFound:
            return nil
        case .failed(let event):
            events.append(event)
            return nil
        }
    }

    /// The plain-text (`previewUTI`) specialization of `decryptPayloadTextTracked`, shared by
    /// `previewText` (collapses + caps) and `fullText` (verbatim). Same mask-gate contract.
    private static func decryptPreviewTextTracked(
        db: Database, itemID: UUID, rowKeyID: UUID, crypto: CryptoBox,
        events: inout [DecryptFailureEvent], staleKeyIDs: inout Set<UUID>
    ) -> String? {
        decryptPayloadTextTracked(
            db: db, itemID: itemID, uti: previewUTI, rowKeyID: rowKeyID, crypto: crypto,
            events: &events, staleKeyIDs: &staleKeyIDs
        )
    }

    /// Compat wrapper over `decryptPreviewTextTracked`, discarding the failure signal: the ONE
    /// canonical decrypt (never a second implementation that could drift), used by
    /// `ClipStore.reclassifyAsCredential`/`attachOCRText` (accepted residual, fix-21 F -- a
    /// write-side backfill failure degrades to a nil, benign and out of the read-path story, so
    /// it stays un-instrumented). `rowKeyID` defaults to `crypto.keyID`: these write-side callers
    /// only ever touch a row this SAME install just wrote, so the row's key_id is always the
    /// active key in practice.
    static func decryptPreviewText(db: Database, itemID: UUID, crypto: CryptoBox) -> String? {
        var discardedEvents: [DecryptFailureEvent] = []
        var discardedStaleKeyIDs: Set<UUID> = []
        return decryptPreviewTextTracked(
            db: db, itemID: itemID, rowKeyID: crypto.keyID, crypto: crypto,
            events: &discardedEvents, staleKeyIDs: &discardedStaleKeyIDs
        )
    }

    /// Image pasteboard UTIs in decode-preference order: PNG first (small, lossless, fast),
    /// then TIFF (always present for a screenshot but large), then common others. An image
    /// type not listed sorts last.
    private static let imageUTIPreference: [String] = [
        PasteboardUTI.png, PasteboardUTI.tiff, "public.jpeg", "public.heic", "com.compuserve.gif",
    ]

    /// Decrypt the best available image payload for a row (preview only), in memory only.
    /// Reads the row's payload UTIs (metadata, excluding the internal OCR derivative), picks
    /// the most decode-friendly image type, and decrypts it. Caller MUST run the expiry +
    /// mask gates first. nil when the row has no decodable image payload. Every attempted UTI's
    /// failure is collected (a broken PNG tried before a working TIFF still counts once, deduped
    /// by the ledger's per-(item, class) key).
    private static func decryptBestImagePayload(
        db: Database, itemID: UUID, rowKeyID: UUID, crypto: CryptoBox,
        events: inout [DecryptFailureEvent], staleKeyIDs: inout Set<UUID>
    ) -> Data? {
        let utis = ((try? Row.fetchAll(
            db,
            sql: "SELECT uti FROM payloads WHERE item_id = ? AND \(publicPayloadCondition)",
            arguments: [itemID.uuidString, PasteboardUTI.ocrText, PasteboardUTI.fileReference, PasteboardUTI.originalFile, PasteboardUTI.fileURL]
        )) ?? []).compactMap { String.fromDatabaseValue($0["uti"]) }

        let ordered = utis.filter(PasteboardUTI.isImage).sorted { imageRank($0) < imageRank($1) }
        for uti in ordered {
            switch decryptPayloadData(db: db, itemID: itemID, uti: uti, rowKeyID: rowKeyID, crypto: crypto) {
            case .success(let data):
                if rowKeyID != crypto.keyID { staleKeyIDs.insert(itemID) }
                return data
            case .notFound:
                continue
            case .failed(let event):
                events.append(event)
                continue
            }
        }
        return nil
    }

    /// Sort key for `imageUTIPreference`: listed types by index, everything else after.
    private static func imageRank(_ uti: String) -> Int {
        imageUTIPreference.firstIndex(of: uti) ?? imageUTIPreference.count
    }
}
