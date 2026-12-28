// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import AppKit
import ImageIO
import Combine
import CopyFrostCore
import os

extension HistoryRow {
    // Outside preview there is no verified media source. Only offer the text route.
    func allowsRowTextTransform(_ id: TransformID) -> Bool {
        PreviewActionAccess(row: self, recording: false, revealed: false).allowsTextTransform(id)
    }

    fileprivate var withoutContent: HistoryRow {
        HistoryRow(id: id, primaryType: primaryType, sourceBundleID: sourceBundleID, sourceAppName: sourceAppName,
                   capturedAt: capturedAt, expiresAt: expiresAt, pinned: pinned, redacted: redacted,
                   byteSize: byteSize, preview: "", labels: labels, unreadable: unreadable, fileName: fileName,
                   lastSeenAt: lastSeenAt, hasPlainText: hasPlainText, quickNumber: quickNumber, revision: revision,
                   fileAvailability: fileAvailability, secretOrigin: secretOrigin, hasFileURL: hasFileURL,
                   requiresRecopy: requiresRecopy, referenceName: referenceName, isDamaged: isDamaged,
                   hidesIgnorableApp: hidesIgnorableApp)
    }
}

@MainActor
public final class HistoryPanelViewModel: ObservableObject {
    /// Schedules one MainActor action at a wall-clock date and returns a cancellation
    /// handle. Production wraps a sleeping Task (`systemExpiryScheduler`); tests inject
    /// a spy that records the date and fires on command, so no test ever sleeps.
    public typealias ExpiryReloadScheduler = @MainActor (
        _ fireAt: Date,
        _ action: @escaping @MainActor () async -> Void
    ) -> AnyCancellable

    public enum LoadState: Equatable, Sendable { case loading, loaded, failed }
    @Published public private(set) var loadState: LoadState = .loading
    private var generation = UUID()

    // A pending query temporarily makes a row ineligible for a thumbnail.
    // Publish a fresh task identity with the results even if the ID and revision
    // survived the search. Keep this independent of authentication and delivery.
    private(set) var thumbnailGeneration = UUID()
    private var reloadID = UUID()
    private let deliveryEpoch = OSAllocatedUnfairLock(initialState: UUID())
    private var deliveryRowID: UUID?
    private var deliveryID: UUID {
        get { deliveryEpoch.withLock { $0 } }
        set {
            deliveryEpoch.withLock { $0 = newValue }
            deliveryRowID = nil
            invalidateOpenDestination()
        }
    }

    // ClipStore checks the same permission on its writer queue immediately before commit.
    public func deliveryContextTicket() -> @Sendable () -> Bool {
        let token = deliveryID
        return { [deliveryEpoch] in !Task.isCancelled && deliveryEpoch.withLock { $0 == token } }
    }

    // Closing and reopening the same preview must not revive an earlier review.
    private let previewLifetime = ContentLifetime()

    public func mediaReviewTicket() -> @Sendable () -> Bool {
        let context = deliveryContextTicket()
        let preview = previewLifetime.ticket()
        return { context() && preview() }
    }

    public func menuSelectionDidChange() {
        deliveryID = UUID()
    }

    private func startDelivery(for id: UUID) -> @Sendable () -> Bool {
        deliveryID = UUID()
        deliveryRowID = id
        pasteGateTask?.cancel()
        return deliveryContextTicket()
    }

    public var beginDelivery: (@MainActor () -> PasteCoordinator.Intent?)?
    public private(set) var deliveryApproval: (
        id: UUID, isProtected: Bool, pastes: Bool, intent: PasteCoordinator.Intent?, revision: UUID?,
        colorFormat: TransformColorFormat?, isCurrent: @Sendable () -> Bool
    )?

    // The delegate must validate this decision again after awaiting storage. `pastes` is what the prompt
    // named: a permission that arrives while it is open must not turn an approved copy into a paste.
    private func authorize(_ row: HistoryRow, pastes: Bool, intent: PasteCoordinator.Intent?,
                           isCurrent: @escaping @Sendable () -> Bool,
                           colorFormat: TransformColorFormat? = nil, action: () -> Void) {
        guard isCurrent(), !isLocked, !isMaskedForRecording else { return }
        deliveryApproval = (row.id, row.isProtected, pastes, intent, row.revision, colorFormat, isCurrent)
        defer { deliveryApproval = nil }
        action()
    }

    private struct PageKey: Equatable {
        let needle: String
        let filter: CategoryFilter

        init(_ text: String, _ filter: CategoryFilter) {
            needle = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            self.filter = filter
        }
    }

    private var displayedPage: PageKey? = PageKey("", .all)
    private var firstPage: HistoryPage?
    private var displayedSnapshot: Data?
    private var laterShortcuts: [HistoryRow] = []
    private var matchedProxyCount = 0
    private var matchedCounts: [PrimaryType: Int] = [:]
    private var activityCounts: [String: Int] = [:]
    /// Internal, so the lock tests can check that nothing is left.
    var allRows: [HistoryRow] { firstPage?.rows ?? [] }

    @Published public var isRecordingDetected = false {
        didSet { if isRecordingDetected != oldValue { conceal() } }
    }
    @Published public private(set) var menuRevealedRow: HistoryRow?
    @Published private var revealedID: UUID?
    private var coveredRow: HistoryRow?
    private var revealGrant = false
    private var revealedRevision: UUID?
    private var menuTarget: UUID?
    private var revealExpiry: Task<Void, Never>?
    var correctionTask: Task<Void, Never>?
    var ignoreTask: Task<Void, Never>?
    public var onMoveRow: (@MainActor (UUID, UUID, [UUID]) -> Void)?
    public var onShowInFinder: (@MainActor (UUID, UUID) -> Void)?
    public var onRelinkProxy: (@MainActor (UUID, UUID) -> Void)?
    public var onProtectRow: (@MainActor (UUID, UUID) -> Void)?
    public var onRequestSecretCorrection: (@MainActor (UUID, UUID) -> Void)?
    private var mediaGeneration = UUID()
    public var mediaThumbnail: (@MainActor (HistoryRow) async -> NSImage?)? {
        didSet { mediaGeneration = UUID() }
    }
    public var onMoveOutOfSecrets: (@MainActor (UUID, UUID) -> Void)?
    public var onEditItem: (@MainActor (UUID, UUID) -> Void)?
    public var onRequestExport: (@MainActor (HistoryRow) -> Void)?
    public var onFileTransform: (@MainActor (HistoryRow, TransformID) -> Void)?
    public var onActivityMedia: (@MainActor (HistoryRow, ActivityMediaAction) -> Void)?
    public var onOpenSetup: (@MainActor () -> Void)?
    public var onDeferSetup: (@MainActor () -> Void)?
    public var onOpenCleanup: (@MainActor () -> Void)?
    public var onManageFilters: (@MainActor () -> Void)?
    public var onStripSettings: (@MainActor () -> Void)?
    public var onManageTransforms: (@MainActor () -> Void)?
    @Published public var historyFull = false
    @Published public var showSetupReminder = false
    @Published public var capturePaused = false
    /// A new install before Finish or Skip. Nothing is saved yet.
    @Published public var awaitingSetup = false

    private var applyingLibraryFilter = false
    private var thumbnailQueryChanged = false
    @Published public var searchText: String = "" {
        didSet {
            if oldValue != searchText { deliveryID = UUID() }
            // A thumbnail can complete during the debounce interval while the
            // displayed results are ineligible, even if the user clears the
            // query before the next search starts.
            if displayedPage != PageKey(searchText, activeFilter) { thumbnailQueryChanged = true }
        }
    }
    @Published public var activeFilter: CategoryFilter = .all {
        didSet { if oldValue != activeFilter { deliveryID = UUID() } }
    }
    /// The locked state: the app sets it on every open and on lockNow. While set, the
    /// panel renders only `LockView`, `onAppear` does not reload, and every VM action
    /// (reveal, paste, etc.) is a no-op. `setLocked(true)` always runs the full
    /// plaintext wipe, so "locked implies no plaintext in the VM" is one invariant.
    @Published public private(set) var isLocked: Bool = false
    // Authentication on open can block this view while the capture session remains active.
    @Published private(set) var sessionIsLocked = false
    /// True while a system auth prompt (reveal, gated paste/copy, or unlock) is in flight
    /// (fix-09 #3). `PanelWindow.suppressAutoHide` reads this so the auth sheet taking
    /// `NSApp.keyWindow` doesn't read as a click-away and close the panel out from under the
    /// prompt. Set and cleared ONLY by `authenticate(reason:)`, never elsewhere.
    @Published public private(set) var isAuthenticating: Bool = false
    /// Post-auth revealed plaintext, keyed by row id: THE only UI-layer home of a
    /// masked row's content. Populated exclusively by toggleReveal after the auth
    /// gate passes; cleared on every panel hide and lock; pruned on reload.
    @Published public private(set) var revealedContent: [UUID: String] = [:]
    @Published public var rows: [HistoryRow] = [] {
        didSet {
            // File and media reviews can start without a deliveryRowID.
            if let selectedID, let prior = oldValue.first(where: { $0.id == selectedID }),
               rows.first(where: { $0.id == selectedID }) != prior {
                previewLifetime.invalidate()
                cancelTransformMenuRequest()
            }
            guard let id = deliveryRowID, let prior = oldValue.first(where: { $0.id == id }) else { return }
            let current = rows.first { $0.id == id }
            if current?.revision != prior.revision || current?.isAvailable != true || current?.isProtected != prior.isProtected {
                deliveryID = UUID()
            }
        }
    }
    @Published public var selectedID: UUID? {
        didSet {
            // Skip no-op re-assignments (refilter re-affirming the same selection, a
            // click on the already-selected row) so they don't close an open peek or
            // restart an in-flight detail load.
            guard oldValue != selectedID else { return }
            deliveryID = UUID()
            detailsRequest = nil
            savedEdit = nil
            pendingConfirmation = nil
            conceal()
            correctionTask?.cancel()
            openURLTask?.cancel()
            pasteGateTask?.cancel()
            // Arrowing or clicking away closes a peek: Space is an explicit reveal each
            // time (the decided UX). One seam covers every selection writer.
            peekedID = nil
            refreshDetailForSelection()
        }
    }
    private struct SavedEdit {
        let id: UUID
        let replaced: UUID
        let index: Int
        let loaded: Int
    }
    private var savedEdit: SavedEdit?
    var isRefreshingSave: Bool { savedEdit != nil }

    /// Delete, Move to Secrets and Never capture wait here for an answer about the selected row.
    @Published public private(set) var pendingConfirmation: RowConfirmation?
    /// A yes given while a refresh was running. It waits for the rows and never outlives its question.
    private var waitingAnswer: RowConfirmation?

    /// Only the selected row can own the inline preview.
    @Published public var peekedID: UUID? {
        didSet {
            if oldValue != peekedID {
                if stripPlayback != nil { stripPlayback = nil }
                previewLifetime.invalidate()
                cancelTransformMenuRequest()
            }
        }
    }
    /// The loaded detail for the pane (or the open peek). In-memory plaintext for a
    /// non-secret row; nil when nothing is selected, the pane is off with no peek, or the
    /// selected row went away. Every close/flip/expiry path nils it.
    @Published public var detail: ItemDetail?
    /// The All filters popover is its own window and lists custom filter names, so masking, locking and
    /// hiding the panel close it here instead of relying on the button behind it.
    @Published var choosingFilter = false
    @Published public var isMaskedForRecording: Bool = false {
        didSet {
            guard isMaskedForRecording != oldValue else { return }
            invalidateContent()
            if isMaskedForRecording {
                OpenMenus.shared.close()
                choosingFilter = false
                activeFilter = .all
                if !searchText.isEmpty { searchText = "" }
            }
            if !isPanelHidden && !isLocked {
                let current = generation
                Task { [weak self] in
                    guard let self, self.generation == current else { return }
                    await self.reload()
                }
            }
        }
    }
    /// ui-18: the Listed slice (Active ∪ Snoozed) shown as banners above the list, fed by an
    /// AppDelegate subscription to the NoticeCenter (like `isMaskedForRecording`). One banner per
    /// notice; empty = no banners. Replaces ui-12's single `notice`.
    @Published public var listedNotices: [UserNotice] = []
    @Published public var showsAccessibilityHint: Bool = false

    /// Paste or Copy, for every label, icon and prompt of the panel.
    public var pastes: Bool { settings.pastes(allowed: !showsAccessibilityHint) }
    /// ui-18: forwards a SPECIFIC notice's banner action up to the AppDelegate's NoticeCenter
    /// handler (the same handler the menu-bar popover + fallback menu use). The notice is carried so
    /// Later/✕/suppress act per-banner. Set after construction in buildPanelIfNeeded.
    public var onNoticeAction: ((NoticeAction, UserNotice) -> Void)?
    /// ui-18: a click on a banner's body opens the menu-bar popover focused on that notice WITHOUT
    /// changing its state. AppDelegate maps this to `noteOpened` + `openPopover(focusing:)`.
    public var onNoticeOpen: ((UserNotice) -> Void)?
    public var onRecordingSettings: (() -> Void)?
    public var onTurnOffMasking: (() -> Void)?
    @Published public private(set) var availableTransforms: [Transform] = []
    private var rowTransformOrder: (selections: ActivitySelections, transforms: [Transform])?

    public func rowTextTransforms(for row: HistoryRow) -> [Transform] {
        guard !isLocked, !isMaskedForRecording, row.canTransformText, row.revision != nil,
              row.isAvailable, row.isLive(at: now()) else { return [] }
        // Resolve activity pins once for the list, before filtering individual rows.
        if rowTransformOrder?.selections != settings.activitySelections {
            rowTransformOrder = (settings.activitySelections, settings.orderedTransforms(availableTransforms))
        }
        return rowTransformOrder?.transforms.filter { row.allowsRowTextTransform($0.id) } ?? []
    }

    private static func eligibleTransforms(_ transforms: [Transform]) -> [Transform] {
        let groups = Dictionary(grouping: transforms, by: \.id)
        return transforms.filter { transform in
            if case .userScript = transform { return false }
            return groups[transform.id]?.count == 1
        }
    }

    public func setAvailableTransforms(_ transforms: [Transform]) {
        let next = Self.eligibleTransforms(transforms)
        guard next != availableTransforms else { return }
        if let id = lastTransformID,
           !next.contains(where: { $0.id == id && availableTransforms.contains($0) }) {
            lastTransformID = nil
        }
        deliveryID = UUID()
        rowTransformOrder = nil
        availableTransforms = next
    }

    /// The most-recently-applied transform this session, for the ⌥⌘↩ "paste with last transform"
    /// hotkey. In-memory only (no persisted "last transform" in v1; see Non-goals). Cleared by
    /// the lock wipe like any session state.
    public private(set) var lastTransformID: TransformID?

    public func recordReviewedTransform(_ id: TransformID) {
        guard !isLocked, let choice = availableTransforms.first(where: { $0.id == id }) else { return }
        if case .recipe(let recipe) = choice, !recipe.enabled { return }
        lastTransformID = id
    }

    /// Which layout the panel renders: the wide-short quick strip or the full list.
    /// Default `.full` so a VM built without quick-strip (every test, and a
    /// non-quick-strip user) behaves exactly as today. Set from settings on every open
    /// (`requestOpen`) and live-snapped when the quick-strip toggle flips (see `settings`).
    @Published public var displayMode: PanelDisplayMode = .full {
        didSet {
            guard displayMode != oldValue else { return }
            deliveryID = UUID()
            pendingConfirmation = nil
            closePeek()
            reconcileSelection()
            refreshDetailForSelection()
        }
    }
    @Published public private(set) var isPanelHidden: Bool = false {
        didSet { if oldValue != isPanelHidden { deliveryID = UUID() } }
    }
    @Published public var settings: AppSettings {
        didSet {
            if settings.requireTouchIDOnOpen != oldValue.requireTouchIDOnOpen {
                invalidateOpenDestination()
            }
            if settings.idleLockSeconds != oldValue.idleLockSeconds { updateIdleLock() }
            if settings.activitySelections.filters != oldValue.activitySelections.filters
                || settings.activitySelections.customFilters != oldValue.activitySelections.customFilters
                || settings.customHistoryFilters != oldValue.customHistoryFilters
                || settings.allowMultipleFilterMatches != oldValue.allowMultipleFilterMatches {
                unlockDestination?.libraryFilter?.revoked = true
                refreshFilterSelection()
            }
            if settings.requireTouchIDForCredentials != oldValue.requireTouchIDForCredentials ||
                settings.credentialRevealPolicy != oldValue.credentialRevealPolicy {
                revealGrant = false
                conceal()
                correctionTask?.cancel()
                deliveryID = UUID()
                pasteGateTask?.cancel()
            }
            // Live-apply the quick-strip toggle: flipping it (popover or Settings) snaps
            // the OPEN panel to/from the strip in place; the app's $displayMode sub then
            // resizes the window. Only on a real change, so an expand-to-full this session
            // isn't undone by an unrelated settings edit (which leaves quickStripMode alone).
            if settings.quickStripMode != oldValue.quickStripMode {
                invalidateOpenDestination()
                if !isLocked { displayMode = settings.quickStripMode ? .strip : .full }
            }
            // Live-apply the preview-pane toggle: the pane replaces (or removes) the peek
            // surface, and the detail follows. Guarded on a real change so the
            // update(settings:) push the app does on every settings write is a no-op
            // unless the flag actually flipped.
            if settings.previewPaneEnabled != oldValue.previewPaneEnabled ||
                settings.peekOnClick != oldValue.peekOnClick || settings.pasteOnSelect != oldValue.pasteOnSelect {
                previewLifetime.invalidate()
                invalidateOpenDestination()
                closePeek()
                refreshDetailForSelection()
            }
            // Automatic Peek opened the card by itself, so turning it off takes the Peek and any reveal with it.
            if oldValue.stripAutomaticPeek && !settings.stripAutomaticPeek && displayMode == .strip {
                closePeek()
                conceal()
            }
        }
    }

    private let query: HistoryQuery
    /// Clock seam. `reload()` passes this into `recent(now:)` so the expiry gate and
    /// the schedule derivation read the same instant; tests move it without sleeping.
    private let now: @MainActor () -> Date
    private let scheduleReload: ExpiryReloadScheduler
    /// The pending expiry reload, if any. Assigning a replacement (or nil) cancels the
    /// previous schedule via AnyCancellable's release-cancels semantics, which is the
    /// cancel-on-reschedule and cancel-on-hide rule in one mechanism.
    private var expiryReloadHandle: AnyCancellable?
    private var scheduledExpiry: Date?
    /// How far past the earliest expires_at the follow-up reload fires. The visibility
    /// gate is `expires_at >= now` (fix-02's boundary rule), so a reload at exactly
    /// expires_at would still see the row and re-schedule the same instant; landing
    /// 0.1 s past the boundary hides it on the first fire. Well inside the light plan's
    /// "within ~1 s" allowance. Internal so tests compute the expected date.
    static let expiryReloadSlack: TimeInterval = 0.1
    private let authGate: AuthGating?
    /// fix-11 review finding 2: how `toggleReveal` reads the bypass-mask content. Defaults to
    /// `query` itself (an `HistoryQuery` actor already conforms); tests inject a fake that parks
    /// the call to pin the post-decrypt re-check. See `RevealBypassing`.
    private let revealBypass: RevealBypassing
    /// feature-16 seam: the reveal logs a metadata-only "Revealed a credential" line (no content,
    /// no row id). Injected, defaulted nil, like the capture/watcher paths.
    private let appLog: AppLogging?
    /// App hook on a successful unlock: clear the re-auth flag, rebuild the index.
    private let onUnlock: () -> Void
    /// App hook when the idle timer fires against a hidden panel: lockNow(false).
    private let onIdleLock: () -> Void
    /// Awaitable handles, internal for tests (the fix-03 rule: no sleeps).
    var unlockTask: Task<Void, Never>?
    private var unlockID: UUID?
    private struct LibraryFilterRequest {
        let id: String
        let sessionPermission: @Sendable () -> Bool
        let isCurrent: @MainActor () -> Bool
        var revoked = false
    }
    private struct UnlockDestination {
        let mode: PanelDisplayMode?
        weak var preview: PreviewController?
        var libraryFilter: LibraryFilterRequest?
    }
    private var unlockDestination: UnlockDestination?
    var revealTask: Task<Void, Never>?
    var pasteGateTask: Task<Void, Never>?
    /// The pending idle auto-lock, armed on hide, cancelled on open. Same
    /// release-cancels mechanism as expiryReloadHandle, same injected scheduler.
    private var idleLockHandle: AnyCancellable?
    private var menuVisible = false
    private var idleSchedule = UUID()
    private let onClose: () -> Void
    /// Propagates a popover edit back to the app's single source of truth (persist +
    /// fan out). Defaulted to a no-op so tests can build a view model without it.
    private let onSettingsChange: (AppSettings) -> Void
    /// Asks the app to paste a row by id (the app owns decrypt + pasteboard + ⌘V).
    /// Args: row id, whether to paste plain text only, and the transform to apply (nil = a plain
    /// paste, or a source-app rule the app decides; feature-06). No-op default for tests.
    private let onPaste: (UUID, Bool, TransformID?) -> Void
    /// Asks the app to pin/unpin a row. The app reads the row's current `pinned` and
    /// writes the negation (single writer), then refreshes the panel. No-op default.
    private let onPin: (UUID) -> Void
    /// Asks the app to delete a row. The app owns the store write + panel refresh.
    /// No-op default for tests.
    private let onDelete: (UUID) -> Void
    /// Asks the app to copy a row to the pasteboard WITHOUT pasting (ui-07). The app
    /// decrypts via pasteRequest and writes through the marker-stamping path. No-op
    /// default for tests.
    private let onCopy: (UUID) -> Void
    /// Asks the app to set (interval from now) or clear (nil) one row's TTL. The app
    /// owns the clock and the store write. No-op default for tests.
    private let onSetTTL: (UUID, TimeInterval?) -> Void
    /// Asks the app to reclassify a row to the Secrets category (feature-14). The app owns the
    /// store write, the credential-TTL recompute, the search-index drop, and the reload. No-op default.
    private let onMoveToSecure: (UUID) -> Void
    /// Opens a validated URL. Production: NSWorkspace. Tests inject a spy so no test
    /// ever launches a browser.
    private let urlOpener: @MainActor (URL) -> Void
    /// In-flight Open URL read. Internal for tests (fix-03 rule: await, never sleep).
    var openURLTask: Task<Void, Never>?
    private var cancellables: Set<AnyCancellable> = []
    /// In-flight detail load. Internal, not private, so tests `await detailTask?.value`
    /// for determinism instead of sleeping (the fix-03 rule: no sleeps, no timeouts).
    var detailTask: Task<Void, Never>?
    /// Decoded row thumbnails keyed by row id, so scrolling re-renders don't re-decrypt.
    /// NSCache bounds the count and evicts the least-useful entries under memory pressure on
    /// its own (no all-or-nothing clear), and is dropped by `wipeInMemoryPlaintext` (lock)
    /// like every other content holder.
    private let imageThumbnailCache: NSCache<NSUUID, NSImage> = {
        let cache = NSCache<NSUUID, NSImage>()
        cache.countLimit = 300
        return cache
    }()
    /// fix-11 D8: the in-memory FTS5 haystack (non-secret, mask-gated, 16 K/row) intentionally
    /// SURVIVES a plain hide -- only the needle (`searchText`, which may itself be a secret
    /// being typed) drops there. The haystack dies on lock (`lockNow` -> `searchIndex.wipe()`,
    /// rebuild gated behind auth).
    private let searchIndex: SearchIndexing?
    /// In-flight index query. Internal, not private, so tests `await searchTask?.value`
    /// for determinism instead of sleeping (the fix-03 rule: no sleeps, no timeouts).
    var searchTask: Task<Void, Never>?

    /// `now` and `scheduleReload` are a pair: production uses the real clock for both
    /// (`{ Date() }` + `systemExpiryScheduler`), tests inject both (a mutable clock + a
    /// scheduler spy). Never inject one without the other, or the schedule date and the
    /// expiry gate read different clocks.
    public init(
        query: HistoryQuery,
        settings: AppSettings = .default,
        now: @escaping @MainActor () -> Date = { Date() },
        scheduleReload: @escaping ExpiryReloadScheduler = HistoryPanelViewModel.systemExpiryScheduler,
        searchIndex: SearchIndexing? = nil,
        authGate: AuthGating? = nil,
        revealBypass: RevealBypassing? = nil,
        onClose: @escaping () -> Void = {},
        onSettingsChange: @escaping (AppSettings) -> Void = { _ in },
        onPaste: @escaping (UUID, Bool, TransformID?) -> Void = { _, _, _ in },
        onPin: @escaping (UUID) -> Void = { _ in },
        onDelete: @escaping (UUID) -> Void = { _ in },
        onCopy: @escaping (UUID) -> Void = { _ in },
        onSetTTL: @escaping (UUID, TimeInterval?) -> Void = { _, _ in },
        onMoveToSecure: @escaping (UUID) -> Void = { _ in },
        urlOpener: @escaping @MainActor (URL) -> Void = { _ = NSWorkspace.shared.open($0) },
        availableTransforms: [Transform] = [],
        onUnlock: @escaping () -> Void = {},
        onIdleLock: @escaping () -> Void = {},
        appLog: AppLogging? = nil
    ) {
        _ = OpenMenus.shared
        self.appLog = appLog
        self.query = query
        self.settings = settings
        self.now = now
        self.scheduleReload = scheduleReload
        self.searchIndex = searchIndex
        self.authGate = authGate
        self.revealBypass = revealBypass ?? query
        self.onClose = onClose
        self.onSettingsChange = onSettingsChange
        self.onPaste = onPaste
        self.onPin = onPin
        self.onDelete = onDelete
        self.onCopy = onCopy
        self.onSetTTL = onSetTTL
        self.onMoveToSecure = onMoveToSecure
        self.urlOpener = urlOpener
        self.availableTransforms = Self.eligibleTransforms(availableTransforms)
        self.onUnlock = onUnlock
        self.onIdleLock = onIdleLock
        // Use the values the publishers deliver, never self.searchText / self.activeFilter.
        // @Published fires in willSet, so reading the property back here returns the OLD
        // value and the list lags one change behind (the category-pill "needs two clicks"
        // bug). searchText hid it only because its debounce defers the read past willSet.
        let searches = $searchText.dropFirst()
            .debounce(for: .milliseconds(120), scheduler: RunLoop.main)
            .prepend("")
        Publishers.CombineLatest(searches, $activeFilter)
            .sink { [weak self] search, filter in
                guard let self, !self.applyingLibraryFilter else { return }
                self.refilter(searchText: search, filter: filter)
            }
            .store(in: &cancellables)
    }

    /// Apply a view-settings change made in the panel popover: update the published
    /// value (re-renders the panel) and propagate to the app for persistence + sync
    /// with the Settings window. Use this for popover edits, not a direct assignment.
    public func setSettings(_ new: AppSettings) {
        settings = new
        onSettingsChange(new)
    }

    /// A binding the panel's view-options popover edits through, so writes route via
    /// `setSettings` (publish + propagate) rather than a raw `settings` assignment.
    public var settingsBinding: Binding<AppSettings> {
        Binding(get: { self.settings }, set: { self.setSettings($0) })
    }

    /// Paste the currently selected row. `asPlainText` maps to ⌥↩. `transform` carries the
    /// ⌥⌘↩ "last transform" id (nil for a plain ↩/⌥↩). No-op if nothing is selected.
    public func pasteSelected(asPlainText: Bool, transform: TransformID? = nil) {
        guard let id = selectedID else { return }
        requestPaste(id: id, asPlainText: asPlainText, transform: transform)
    }

    /// Numbers belong to the unfiltered order. A filtered-out slot has no target.
    public func pasteRow(at index: Int, asPlainText: Bool) {
        guard (0..<9).contains(index), hasCurrentResults else { return }
        let digit = index + 1
        guard let row = rows.first(where: { $0.quickNumber == digit }) ??
                laterShortcuts.first(where: { $0.quickNumber == digit }) else { return }
        requestPaste(id: row.id, asPlainText: asPlainText, shortcut: digit)
    }

    /// Paste a specific row by id (the inline Paste button). Routes through the same
    /// secure path as ↩ / quick numbers; the app decrypts, places, and hides.
    public func pasteRow(id: UUID, asPlainText: Bool) {
        requestPaste(id: id, asPlainText: asPlainText)
    }

    private func deliveryReason(pasting: Bool) -> String {
        pasting
            ? String(localized: "paste a stored credential")
            : String(localized: "copy a stored credential")
    }

    /// Every History and strip paste goes through the same revision-bound approval.
    private func requestPaste(id: UUID, asPlainText: Bool, transform: TransformID? = nil, shortcut: Int? = nil) {
        guard let row = deliveryTarget(id, shortcut: shortcut), !asPlainText || row.hasPlainText else { return }
        if let transform {
            guard row.hasPlainText, !row.isProxy, row.allowsRowTextTransform(transform) else { return }
            lastTransformID = transform
        }
        let pasting = pastes
        deliverGated(id: id, reason: deliveryReason(pasting: pasting), pasting: pasting, shortcut: shortcut) { [weak self] in
            self?.onPaste(id, asPlainText, transform)
        }
    }

    /// Only a numbered command may target a matched row beyond the loaded page.
    private func deliveryTarget(_ id: UUID, shortcut: Int?) -> HistoryRow? {
        guard !isMaskedForRecording, hasCurrentResults else { return nil }
        let row: HistoryRow?
        if let visible = rows.first(where: { $0.id == id }) {
            row = visible
        } else if let shortcut {
            row = laterShortcuts.first { $0.id == id && $0.quickNumber == shortcut }
        } else {
            return nil
        }
        guard let row, row.isAvailable, row.isLive(at: now()),
              shortcut == nil || row.quickNumber == shortcut else { return nil }
        return row
    }

    /// "Copy without pasting" (ui-07): place the row's full content on the pasteboard
    /// with NO synthesized ⌘V. A copy of a credential is exactly as sensitive as a paste
    /// (same plaintext, same system pasteboard), so it shares the SAME gate funnel:
    /// secret-shaped + gate on -> auth first; revealed row -> no second prompt; nil gate
    /// fails closed. The app side stamps ConcealedType via the shared write path.
    public func copyRow(id: UUID) {
        deliverGated(id: id, reason: deliveryReason(pasting: false), pasting: false) { [weak self] in
            self?.onCopy(id)
        }
    }

    /// "Paste with transform" (the ui-07 menu entry + ⌥⌘↩). Records the pick as the session's
    /// last transform (for ⌥⌘↩), then funnels through the same gated path as a plain paste. A
    /// concealed row never reaches a transform app-side, and the menu also never offers this
    /// entry for a secret-shaped row, so a credential cannot be transformed.
    public func pasteWithTransform(rowID: UUID, transform: TransformID) {
        requestPaste(id: rowID, asPlainText: false, transform: transform)
    }

    /// A menu may outlive its row. Bind to the displayed revision before starting a review.
    func reviewRowTransform(_ transform: TransformID, id: UUID, revision: UUID) {
        guard !isMaskedForRecording, canActOnRow(id), let current = row(for: id),
              current.revision == revision,
              rowTextTransforms(for: current).contains(where: { $0.id == transform }) else { return }
        select(id)
        pasteWithTransform(rowID: id, transform: transform)
    }

    /// Open the normal transform review with one proposed format, without changing preferences.
    func reviewColor(_ format: TransformColorFormat, id: UUID, revision: UUID) {
        let transform = BuiltinTransform.colorFormat.id
        guard !isLocked, !isPanelHidden, !isMaskedForRecording, selectedID == id, canActOnRow(id),
              let row = rows.first(where: { $0.id == id }), row.revision == revision,
              row.primaryType == .color, row.canTransformText, row.isAvailable,
              availableTransforms.contains(where: { $0.id == transform }) else { return }
        lastTransformID = transform
        let reason = String(localized: "review a color")
        deliverGated(id: id, reason: reason, pasting: pastes, colorFormat: format) { [weak self] in
            self?.onPaste(id, false, transform)
        }
    }

    /// The one content-delivery gate (feature-05's requestPaste, generalized for ui-07's
    /// copy). Non-secret rows, gate-off, and already-revealed rows deliver synchronously,
    /// byte-identical to the pre-refactor paste behavior. pasteGateTask is shared by
    /// paste and copy on purpose: one auth prompt in flight at a time.
    private func deliverGated(id: UUID, reason: String, pasting: Bool, colorFormat: TransformColorFormat? = nil,
                              shortcut: Int? = nil, deliver: @escaping @MainActor () -> Void) {
        guard let row = deliveryTarget(id, shortcut: shortcut) else { return }
        let permission = startDelivery(for: id)
        let intent = beginDelivery?()
        guard permission() else { return }
        guard settings.requireTouchIDForCredentials, row.isProtected, !isRevealed(id) || row.revision != revealedRevision else {
            authorize(row, pastes: pasting, intent: intent, isCurrent: permission, colorFormat: colorFormat, action: deliver)
            return
        }
        let current = generation
        pasteGateTask = Task { [weak self] in
            guard let self, permission(),
                  await self.authenticate(reason: reason),
                  permission(), self.generation == current, !self.isLocked,
                  let live = try? await self.query.deliveryRow(for: id, now: self.now()),
                  !Task.isCancelled, self.generation == current, live.isLive(at: self.now()), live.isAvailable, live.revision == row.revision,
                  live.isProtected, let target = self.deliveryTarget(id, shortcut: shortcut),
                  target.isProtected, target.revision == row.revision
            else { return }
            self.authorize(live, pastes: pasting, intent: intent, isCurrent: permission, action: deliver)
        }
    }

    /// The popover only needs current authorization metadata. A hidden panel keeps no preview rows.
    public func pasteFromPopover(
        id: UUID, intent selection: PasteCoordinator.Intent? = nil,
        asPlainText: Bool = false, transform: TransformID? = nil, expectedRevision: UUID? = nil,
        copyWithoutPasting: Bool = false,
        ifCurrent original: @escaping @Sendable () -> Bool = { true }
    ) async {
        guard !Task.isCancelled, original(), !isLocked, !isMaskedForRecording else { return }
        guard !copyWithoutPasting || (expectedRevision != nil && !asPlainText && transform == nil) else { return }
        let pasting = pastes && !copyWithoutPasting
        let context = startDelivery(for: id)
        let permission: @Sendable () -> Bool = { original() && context() }
        let intent = selection ?? beginDelivery?()
        let current = generation
        guard permission(), let live = try? await query.deliveryRow(for: id, now: now()),
              expectedRevision == nil || live.revision == expectedRevision,
              permission(), current == generation, live.isAvailable, live.isLive(at: now()) else { return }
        if asPlainText || transform != nil {
            guard live.hasPlainText, !live.isProxy else { return }
        }
        if let transform {
            guard live.canTransformText, live.allowsRowTextTransform(transform),
                  availableTransforms.contains(where: { $0.id == transform }) else { return }
        }
        if live.isProtected && settings.requireTouchIDForCredentials && (!isRevealed(id) || live.revision != revealedRevision) {
            guard await authenticate(reason: deliveryReason(pasting: pasting)),
                  permission(), current == generation,
                  let checked = try? await query.deliveryRow(for: id, now: now()), checked == live else { return }
        }
        guard permission(), current == generation, !isLocked, live.isLive(at: now()) else { return }
        if let transform { lastTransformID = transform }
        authorize(live, pastes: pasting, intent: intent, isCurrent: permission) {
            if copyWithoutPasting { onCopy(id) }
            else { onPaste(id, asPlainText, transform) }
        }
    }

    public func markNeverOpened() {
        isPanelHidden = true
    }

    /// The mode a fresh open (from closed) should start in: strip iff quick-strip is on.
    public func openModeForCurrentSettings() -> PanelDisplayMode {
        settings.quickStripMode ? .strip : .full
    }

    /// Open-from-closed: a locked panel always presents the lock screen in the full
    /// layout (the strip never renders locked cells); otherwise pick the mode from
    /// settings. The app calls this before show, so the panel re-derives its mode on
    /// every open rather than remembering a prior expand.
    ///
    /// fix-11 review finding 1: also clears `isPanelHidden`. `openPanel` calls this BEFORE
    /// `onAppear()` (whose `reload()` is the re-derive finding 4 depends on), so clearing here
    /// guarantees the flag is already false by the time that reload runs. `onAppear` clears it
    /// too, so either reopen entry point alone is enough (a test, or a future caller, may drive
    /// only one of the two).
    public func requestOpen() {
        cancelOpenDestination()
        idleLockHandle = nil
        displayMode = isLocked ? .full : openModeForCurrentSettings()
        isPanelHidden = false
    }

    /// The app sets the lock state on EVERY open and on lockNow. Locking wipes:
    /// "locked implies no plaintext in the VM" is the invariant the tests assert, so
    /// a panel that opens locked cannot hold last session's rows behind the lock
    /// screen. Unlocking only clears the flag; requestUnlock owns the reload.
    public func setLocked(_ locked: Bool, sessionLocked: Bool = false) {
        sessionIsLocked = locked && sessionLocked
        isLocked = locked
        guard locked else { return }
        OpenMenus.shared.close()
        revealGrant = false
        idleLockHandle = nil          // already locked; nothing left for the timer to wipe
        wipeInMemoryPlaintext()
    }

    private func cancelContentWork() {
        generation = UUID()
        conceal()
        correctionTask?.cancel()
        reloadID = UUID()
        clearDetail()
        searchTask?.cancel()
        displayedPage = nil
        laterShortcuts = []
        openURLTask?.cancel()
        pasteGateTask?.cancel()
        imageThumbnailCache.removeAllObjects()
    }

    public func invalidateContent() {
        deliveryID = UUID()
        cancelContentWork()
        expiryReloadHandle = nil
        peekedID = nil
        savedEdit = nil
        firstPage = nil
        displayedSnapshot = nil
        matchedCounts = [:]
        matchedProxyCount = 0
        rows = []
        selectedID = nil
        loadState = .loading
    }

    /// Call after storage replaced `revision` of this item and before the reload that shows the result.
    /// The old text goes at once. The list stays mounted, so selection, scroll position and Peek survive.
    public func refreshAfterSave(_ id: UUID, replacing revision: UUID) {
        guard !isLocked, !isPanelHidden, !isMaskedForRecording, selectedID == id,
              let index = rows.firstIndex(where: { $0.id == id }) else {
            invalidateContent()
            return
        }
        deliveryID = UUID()
        cancelContentWork()
        firstPage = nil
        displayedSnapshot = nil
        savedEdit = SavedEdit(id: id, replaced: revision, index: index, loaded: rows.count)
        rows[index] = rows[index].withoutContent
    }

    /// Only a new, readable and unprotected revision keeps its Peek. A missing item hands over to its neighbor.
    private func settleSavedEdit() {
        guard let saved = savedEdit else { return }
        savedEdit = nil
        guard let row = rows.first(where: { $0.id == saved.id }) else {
            selectedID = rows.isEmpty ? nil : rows[min(saved.index, rows.count - 1)].id
            return
        }
        if row.revision == saved.replaced || !row.isAvailable || row.isProtected { closePeek() }
    }

    private func wipeInMemoryPlaintext() {
        choosingFilter = false
        invalidateContent()
        searchText = ""
        cancelUnlock()
        lastTransformID = nil
    }

    /// How many `authenticate` calls are currently in flight. revealTask/pasteGateTask/
    /// unlockTask are separate slots, and a cancelled task stays parked in `await
    /// gate.authenticate` (LAContext ignores Swift cancellation), so two prompts CAN overlap.
    /// A plain boolean would let the first call's `defer` clear `isAuthenticating` while the
    /// second's sheet is still up, losing the resignKey auto-hide veto mid-auth; the depth
    /// counter keeps the flag true until every in-flight call has resolved.
    private var authDepth = 0

    /// THE seam every `authGate.authenticate` call goes through (fix-09 #3): reveal, the
    /// gated paste/copy, and unlock all share it, so none can forget to flip the flag and
    /// silently reopen the close-on-auth bug. `isAuthenticating` is set before the prompt and
    /// cleared in a `defer`, so it resets on every path the awaited call returns by (success,
    /// failure, or the caller being cancelled mid-await). A nil gate fails closed without ever
    /// touching the flag or the depth counter: no gate means no prompt is shown, so there is
    /// nothing to keep open for.
    private func authenticate(reason: String) async -> Bool {
        guard let gate = authGate else { return false }
        cancelTransformMenuRequest()
        authDepth += 1
        isAuthenticating = true
        defer {
            authDepth -= 1
            isAuthenticating = authDepth > 0
        }
        return await gate.authenticate(reason: reason)
    }

    // An explicit new open can supersede the previous destination on the same prompt.
    public func cancelOpenDestination() {
        unlockDestination = nil
        cancelTransformMenuRequest()
    }

    private func invalidateOpenDestination() {
        // Forgetting a revoked filter would turn its pending unlock into an ordinary open.
        if unlockDestination?.libraryFilter != nil {
            unlockDestination?.libraryFilter?.revoked = true
        } else {
            unlockDestination = nil
        }
        cancelTransformMenuRequest()
    }

    private func cancelUnlock() {
        unlockDestination = nil
        unlockID = nil
        unlockTask?.cancel()
        unlockTask = nil
    }

    public func requestUnlock(mode: PanelDisplayMode? = nil) {
        guard isLocked, !isPanelHidden, unlockTask == nil else { return }
        let attempt = UUID()
        unlockID = attempt
        unlockDestination = UnlockDestination(mode: mode, preview: nil)
        unlockTask = Task { [weak self] in
            guard let self, self.unlockID == attempt else { return }
            defer {
                if self.unlockID == attempt {
                    self.unlockDestination = nil
                    self.unlockTask = nil
                    self.unlockID = nil
                }
            }
            guard !Task.isCancelled, await self.authenticate(reason: String(localized: "unlock your clipboard history")),
                  !Task.isCancelled, self.unlockID == attempt, self.isLocked, !self.isPanelHidden
            else { return }
            let destination = self.unlockDestination
            self.unlockDestination = nil
            // onUnlock advances the session generation even for a valid opening.
            if let request = destination?.libraryFilter,
               request.revoked || !request.sessionPermission() || !request.isCurrent() {
                self.close()
                return
            }
            self.sessionIsLocked = false
            self.isLocked = false
            if let preview = destination?.preview, self.allowsTransformMenu(using: preview) {
                self.displayMode = .full
                self.transformMenuAfterLoad = preview
            } else {
                self.displayMode = destination?.mode ?? self.openModeForCurrentSettings()
            }
            self.onUnlock()
            if let request = destination?.libraryFilter,
               !self.requestLibraryFilter(request.id, ifCurrent: request.isCurrent) {
                // Recheck the live presentation and filter after the application callback.
                self.close()
                return
            }
            await self.reload()
        }
    }

    public func isRevealed(_ id: UUID) -> Bool {
        guard !isLocked, revealedID == id else { return false }
        let visible = menuRevealedRow ?? (isPanelHidden ? nil : row(for: id))
        return visible?.id == id && visible?.revision == revealedRevision && visible?.isLive(at: now()) == true
    }

    private func conceal() {
        if revealedID != nil || isMaskedForRecording { mediaGeneration = UUID() }
        revealTask?.cancel()
        revealExpiry?.cancel()
        menuTarget = nil
        menuRevealedRow = nil
        revealedContent = [:]
        revealedID = nil
        revealedRevision = nil
        if let coveredRow, let index = rows.firstIndex(where: { $0.id == coveredRow.id && $0.revision == coveredRow.revision }) {
            rows[index] = coveredRow
        }
        coveredRow = nil
        if isMaskedForRecording {
            clearDetail()
            imageThumbnailCache.removeAllObjects()
        }
    }

    public func clearMenuReveal() {
        if menuTarget != nil { conceal() }
    }

    public func toggleMenuReveal(rowID: UUID, expectedRevision: UUID? = nil) {
        guard !isLocked else { return }
        let hide = menuTarget == rowID && isRevealed(rowID)
        conceal()
        guard !hide else { return }
        menuTarget = rowID
        revealTask = Task { [weak self] in
            guard let self, !Task.isCancelled,
                  let row = try? await self.query.deliveryRow(for: rowID, now: self.now()),
                  expectedRevision == nil || row.revision == expectedRevision,
                  !Task.isCancelled, self.menuTarget == rowID else { return }
            await self.reveal(row, menu: true)
        }
    }

    func actionTarget(for row: HistoryRow) -> RowActionTarget {
        RowActionTarget(row, recordingMask: isMaskedForRecording, revealed: isRevealed(row.id))
    }

    func permits(_ target: RowActionTarget) -> Bool {
        guard canActOnRow(target.id), let row = row(for: target.id) else { return false }
        return target == actionTarget(for: row)
    }

    func toggleReveal(_ target: RowActionTarget) {
        guard permits(target) else { return }
        toggleReveal(rowID: target.id)
    }

    public func toggleReveal(rowID: UUID?) {
        guard let id = rowID, canActOnRow(id), let row = row(for: id), row.revision != nil,
              row.isLive(at: now()), row.canRevealInRow(recording: isMaskedForRecording) else { return }
        let hide = isRevealed(id)
        select(id)
        conceal()
        guard !hide else { return }
        revealTask = Task { [weak self] in await self?.reveal(row, menu: false) }
    }

    private func reveal(_ row: HistoryRow, menu: Bool) async {
        let id = row.id
        let current = generation
        func valid() -> Bool {
            !Task.isCancelled && !isLocked && generation == current && row.isLive(at: now()) &&
                (menu ? menuTarget == id : selectedID == id && canActOnRow(id))
        }
        guard valid(), row.isAvailable, row.isProtected || isMaskedForRecording,
              !row.isProtected || row.hasPlainText,
              let revision = row.revision else { return }
        let needsAuth = row.isProtected && settings.requireTouchIDForCredentials &&
            (settings.credentialRevealPolicy == .everyTime || !revealGrant)
        if needsAuth {
            guard await authenticate(reason: String(localized: "reveal a stored credential")), valid() else { return }
        }
        guard let visible = try? await query.previewRow(for: id, revision: revision, now: now()),
              valid(), visible.isAvailable else { return }
        var revealed: String?
        if row.isProtected {
            guard row.hasPlainText,
                  let text = try? await revealBypass.revealContentBypassingMask(for: id, revision: revision, now: now()),
                  !text.isEmpty, valid() else { return }
            revealed = text
        }
        guard let live = try? await query.deliveryRow(for: id, now: now()),
              valid(), live.revision == revision, live.isAvailable else { return }
        if needsAuth && settings.credentialRevealPolicy == .onceUntilLock { revealGrant = true }
        if let revealed {
            revealedContent = [id: revealed]
            appLog?.info("security", "Revealed a credential")
        }
        revealedRevision = revision
        revealedID = id
        if menu {
            menuRevealedRow = visible
            if !live.pinned, let deadline = live.expiresAt {
                revealExpiry = Task { [weak self] in
                    while let instant = self?.now(), instant <= deadline {
                        do { try await Task.sleep(for: .seconds(min(86400, deadline.timeIntervalSince(instant) + 0.05))) }
                        catch { return }
                    }
                    if !Task.isCancelled { self?.clearMenuReveal() }
                }
            }
        } else if isMaskedForRecording, let index = rows.firstIndex(where: { $0.id == id }) {
            coveredRow = rows[index]
            rows[index] = visible
            if (displayMode == .full && settings.previewPaneEnabled) || peekedID == id { loadDetail(for: id) }
        }
    }

    /// Strip → full expansion (the second ⌥⌘V while the strip is showing). Idempotent: a
    /// call on an already-full panel stays `.full`.
    public func expandToFull() {
        displayMode = .full
    }

    public var stripRows: [HistoryRow] { rows }

    var stripLayout: StripLayout? {
        guard displayMode == .strip, !isLocked else { return nil }
        return StripLayout(limit: settings.quickStripRows, itemCount: stripRows.count)
    }

    var windowLayoutChanges: AnyPublisher<Void, Never> {
        // Defer until after @Published's willSet. Only counts and settings enter the layout pipeline.
        $displayMode.removeDuplicates().combineLatest(
            $settings.map { ($0.previewPaneEnabled, $0.quickStripRows) }.removeDuplicates(by: ==),
            $rows.map(\.count).removeDuplicates(),
            $isLocked.removeDuplicates()
        )
        .dropFirst()
        .map { _ in () }
        .receive(on: RunLoop.main)
        .eraseToAnyPublisher()
    }

    public func moveRow(id: UUID, to: UUID) {
        guard !isMaskedForRecording, id != to, canActOnRow(id), canActOnRow(to),
              let source = row(for: id), let destination = row(for: to),
              source.pinned == destination.pinned, !source.isDamaged, !destination.isDamaged else { return }
        if peekedID != nil { closePeek() } else { conceal() }
        select(id)
        onMoveRow?(id, to, rows.filter { !$0.isDamaged }.map(\.id))
    }

    public func clickRow(id: UUID) {
        guard canActOnRow(id) else { return }
        if tapAction() == .paste {
            pasteRow(id: id, asPlainText: false)
            return
        }
        select(id)
        if settings.peekOnClick && displayMode == .full && allowsPeek { togglePeek() }
    }

    /// A click on a Quick strip card. The strip has its own click choice and never reads History's.
    public func clickStripCard(id: UUID) {
        guard displayMode == .strip, canActOnRow(id), let row = row(for: id), !row.unreadable else { return }
        // A hidden secret has to be revealed before a click may use it.
        // A missing original is only selected. Its badge is the button that locates it.
        if isMaskedForRecording || row.originalUnavailable || (row.isProtected && !isRevealed(id)) {
            select(id)
        } else if settings.stripPasteOnClick {
            pasteRow(id: id, asPlainText: false)
        } else {
            select(id)
            openAutomaticPeek()
        }
    }

    /// Only content a plain click may show opens by itself: never a protected, masked, locked or missing card.
    private func openAutomaticPeek() {
        guard displayMode == .strip, settings.stripAutomaticPeek, !isLocked, !isMaskedForRecording,
              let id = selectedID, peekedID != id, canActOnRow(id), let row = row(for: id),
              row.isAvailable, !row.isProtected else { return }
        peekedID = id
        loadDetail(for: id)
    }

    /// A card's play button. The Peek starts playing once it has loaded this exact card.
    @Published private(set) var stripPlayback: RowActionTarget?

    public func playInStripPeek(rowID: UUID) {
        guard displayMode == .strip, !isLocked, !isMaskedForRecording, canActOnRow(rowID), let row = row(for: rowID),
              row.isAvailable, !row.isProtected, [.video, .music].contains(row.primaryType) else { return }
        select(rowID)
        if peekedID != rowID {
            peekedID = rowID
            loadDetail(for: rowID)
        }
        stripPlayback = actionTarget(for: row)
    }

    /// One start per request, and only while the same card is still open and unchanged.
    func takeStripPlayback(for row: HistoryRow) -> Bool {
        guard let request = stripPlayback, request.id == row.id else { return false }
        stripPlayback = nil
        return displayMode == .strip && peekedID == row.id && permits(request)
    }

    private func actionable(_ id: UUID) -> HistoryRow? {
        guard canActOnRow(id), let row = row(for: id), !row.unreadable,
              (!row.isProtected && !isMaskedForRecording) || isRevealed(id) else { return nil }
        return row
    }

    public func showInFinder(rowID: UUID) {
        guard let row = actionable(rowID), row.isAvailable, !row.isProtected,
              row.isProxy || [.file, .image, .video, .music].contains(row.primaryType),
              let revision = row.revision else { return }
        select(rowID)
        onShowInFinder?(rowID, revision)
    }

    public func relinkProxy(rowID: UUID) {
        guard let row = actionable(rowID), row.isProxy, !row.isProtected,
              let revision = row.revision else { return }
        select(rowID)
        onRelinkProxy?(rowID, revision)
    }

    public func editItem(rowID: UUID) {
        guard let row = actionable(rowID), row.isAvailable, let revision = row.revision,
              row.hasPlainText || row.primaryType == .file,
              displayMode == .full || !row.isProtected else { return }
        select(rowID)
        onEditItem?(rowID, revision)
    }

    public func moveOutOfSecrets(rowID: UUID) {
        guard canActOnRow(rowID), let row = row(for: rowID), row.isProtected, row.isAvailable,
              !isMaskedForRecording || isRevealed(rowID), let revision = row.revision else { return }
        if let onRequestSecretCorrection {
            select(rowID)
            revealTask?.cancel()
            correctionTask?.cancel()
            onRequestSecretCorrection(rowID, revision)
            return
        }
        guard row.secretOrigin == .manual, onMoveOutOfSecrets != nil else { return }
        select(rowID)
        conceal()
        correctionTask?.cancel()
        let current = generation
        correctionTask = Task { [weak self] in
            guard let self, !Task.isCancelled,
                  await self.authenticate(reason: String(localized: "move an item out of Secrets")),
                  !Task.isCancelled, self.generation == current,
                  let live = try? await self.query.deliveryRow(for: rowID, now: self.now()),
                  !Task.isCancelled, live.revision == revision, self.generation == current,
                  self.selectedID == rowID, self.canActOnRow(rowID) else { return }
            self.onMoveOutOfSecrets?(rowID, revision)
        }
    }

    /// Toggle a row's pinned state. We pass only the id; the app reads the row's
    /// current `pinned` (single writer) and writes the negation. Does NOT close the
    /// panel, since the user often pins several in a row.
    public func togglePin(rowID: UUID) {
        guard canActOnRow(rowID), row(for: rowID)?.isDamaged == false else { return }
        onPin(rowID)
    }

    /// Asking selects the row, so Cancel returns to it.
    public func ask(_ action: RowConfirmation.Action, rowID: UUID) {
        guard !isAuthenticating, canActOnRow(rowID), let row = row(for: rowID),
              row.revision != nil || row.isDamaged, allows(action, on: row) else { return }
        select(rowID)
        pendingConfirmation = RowConfirmation(action, row: row, target: actionTarget(for: row))
    }

    public func cancelConfirmation() {
        if pendingConfirmation != nil { pendingConfirmation = nil }
    }

    /// The answer counts only for the question on screen and the exact revision it named.
    func confirm(_ question: RowConfirmation) {
        guard pendingConfirmation == question else { return }
        guard hasCurrentResults else {
            waitingAnswer = question
            return
        }
        let current = isCurrent(question)
        pendingConfirmation = nil
        guard current else { return }
        let id = question.target.id
        switch question.action {
        case .delete: delete(rowID: id)
        case .moveToSecrets: moveToSecure(rowID: id)
        case .neverCapture: neverCaptureFrom(rowID: id)
        }
    }

    private func isCurrent(_ question: RowConfirmation) -> Bool {
        let id = question.target.id
        guard selectedID == id, canActOnRow(id), let row = row(for: id) else { return false }
        return question.matches(actionTarget(for: row)) && allows(question.action, on: row)
    }

    private func allows(_ action: RowConfirmation.Action, on row: HistoryRow) -> Bool {
        let readable = !isMaskedForRecording || isRevealed(row.id)
        return switch action {
        case .delete: true
        case .moveToSecrets: readable && row.isAvailable && row.primaryType != .credential
        case .neverCapture: !isMaskedForRecording && row.hasIgnorableApp
        }
    }

    /// Delete a row after its question was answered. There is no undo; the app does the store delete
    /// then reloads, which repoints the selection. Does NOT close the panel.
    func delete(rowID: UUID) {
        guard canActOnRow(rowID) else { return }
        onDelete(rowID)
    }

    /// "Set TTL": forward the choice's interval (nil = keep forever) to the app, which
    /// owns the clock and the store write (the ui-03 pin/delete pattern). Counted from
    /// NOW by the app; see the plan's decision 5.
    func setTTL(rowID: UUID, choice: RowMenuTTL) {
        guard canActOnRow(rowID), row(for: rowID)?.isDamaged == false else { return }
        onSetTTL(rowID, choice.interval)
    }

    /// Hand off the displayed revision before changing filters. The old plaintext
    /// must not be available to a refilter while the manager performs the write.
    func moveToSecure(rowID: UUID) {
        guard canActOnRow(rowID), let row = row(for: rowID), allows(.moveToSecrets, on: row) else { return }
        cancelContentWork()
        if let onProtectRow, let revision = row.revision {
            onProtectRow(rowID, revision)
        } else {
            onMoveToSecure(rowID)
        }
        firstPage = nil
        displayedSnapshot = nil
        rows.removeAll { $0.id == rowID }
        if activeFilter != .all && activeFilter != .credential {
            activeFilter = .credential
        }
    }

    /// "Never capture from X": the answered question is the consent (reversible in
    /// Settings -> Capture). Writes through setSettings so the change publishes,
    /// persists, and reaches the live CaptureCoordinator via update(settings:), all
    /// existing plumbing. Blocks FUTURE captures only; rows already stored stay.
    func neverCaptureFrom(rowID: UUID) {
        guard canActOnRow(rowID), let row = row(for: rowID), allows(.neverCapture, on: row) else { return }
        if let bundleID = row.ignorableBundleID { return ignore(bundleID) }
        guard let revision = row.revision else { return }
        // Only a lock stops it. A refresh must not drop an answer without a word.
        ignoreTask = Task { [weak self] in
            guard let self, !self.isLocked,
                  let bundleID = try? await self.query.ignorableBundleID(for: rowID, revision: revision, now: self.now()),
                  !self.isLocked else { return }
            self.ignore(bundleID)
        }
    }

    private func ignore(_ bundleID: String) {
        var updated = settings
        updated.deniedBundleIDs.formUnion(IgnoredApp.identifiers(for: bundleID))
        setSettings(updated)
    }

    // A cold open can wait for exactly the first page. Once selected, the request
    // expires with the row, query or preview that owns the Transform button.
    public var canPresentTransformMenu: @MainActor () -> Bool = { true }
    private weak var transformMenuAfterLoad: PreviewController?
    @Published private(set) var transformMenuRequest: UUID?
    weak var presentedTransformMenu: NSMenu?

    public func cancelTransformMenuRequest() {
        if detailsRequest != nil { detailsRequest = nil }
        transformMenuAfterLoad = nil
        if transformMenuRequest != nil { transformMenuRequest = nil }
        presentedTransformMenu?.cancelTracking()
    }

    private func allowsTransformMenu(using controller: PreviewController) -> Bool {
        displayMode == .full && !isPanelHidden && !isMaskedForRecording &&
            !isAuthenticating && !controller.isEditing && canPresentTransformMenu()
    }

    public func requestTransformMenu(using controller: PreviewController) {
        cancelTransformMenuRequest()
        guard allowsTransformMenu(using: controller) else { return }
        if isLocked {
            // Settings calls synchronously after opening History, before its
            // prompt starts. Never queue a menu against a reveal or a later retry.
            guard settings.requireTouchIDOnOpen, !sessionIsLocked,
                  let unlockDestination, unlockDestination.mode != .strip,
                  unlockDestination.libraryFilter == nil else { return }
            self.unlockDestination = UnlockDestination(mode: nil, preview: controller)
            return
        }
        if loadState == .loading, rows.isEmpty, selectedID == nil {
            transformMenuAfterLoad = controller
            return
        }
        guard loadState == .loaded, let id = selectedID, canActOnRow(id), let row = row(for: id),
              row.revision != nil, row.isAvailable, !row.isProtected else { return }
        let media = onActivityMedia != nil && !ActivityMediaAction.available(for: row).isEmpty
        let file = row.primaryType == .file && (row.hasFileURL || row.isProxy) && controller.saveFile != nil
        guard media || (!availableTransforms.isEmpty && (row.canTransformText || file)) else { return }
        showDetails(rowID: id)
        transformMenuRequest = UUID()
    }

    func takeTransformMenuRequest(_ request: UUID, for row: HistoryRow, using controller: PreviewController) async -> Bool {
        func current() -> Bool {
            transformMenuRequest == request && !Task.isCancelled && allowsTransformMenu(using: controller) &&
                !row.isProtected && row.isSelectedInPreview(self) && permits(actionTarget(for: row))
        }
        defer { if transformMenuRequest == request { transformMenuRequest = nil } }
        // Storage can change before the panel receives its replacement page.
        guard current(), let live = try? await query.deliveryRow(for: row.id, now: now()),
              current(), live.isLive(at: now()) else { return false }
        return actionTarget(for: live) == actionTarget(for: row)
    }

    /// The row whose preview should open its details popover once it can.
    @Published private(set) var detailsRequest: UUID?

    /// "Show details": the row's preview, with the details of its info button.
    public func openDetails(rowID: UUID) {
        guard canActOnRow(rowID) else { return }
        showDetails(rowID: rowID)
        detailsRequest = rowID
    }

    func takeDetailsRequest(for id: UUID) -> Bool {
        guard detailsRequest == id else { return false }
        detailsRequest = nil
        return true
    }

    /// Brings up the row's preview. Pane on -> selecting IS showing (the pane follows selectedID);
    /// pane off -> select and open the peek. Idempotent, unlike Space's toggle: invoking
    /// it on an already-peeked row keeps the peek open.
    public func showDetails(rowID: UUID) {
        guard canActOnRow(rowID) else { return }
        select(rowID)
        if allowsPeek, peekedID != rowID {
            peekedID = rowID
            loadDetail(for: rowID)
        }
    }

    /// "Open URL" (link rows only). The read reuses fullPreview, which carries BOTH
    /// gates (expiry, then mask before any decrypt), so an expired or secret-shaped row
    /// yields nothing even if the menu raced a state change. http/https only: a
    /// clipboard string must never fire arbitrary URL-scheme handlers. Opens, then
    /// closes the panel (the browser takes focus anyway). The URL is never logged.
    func openEmbeddedLink(_ address: String, id: UUID, revision: UUID) {
        guard selectedID == id, canActOnRow(id), !isMaskedForRecording,
              let source = row(for: id), source.revision == revision,
              source.primaryType == .text, !source.isProtected, source.canTransformText,
              let url = Self.openableURL(from: address), url.host?.isEmpty == false else { return }
        let granted = generation
        openURLTask?.cancel()
        openURLTask = Task { [weak self] in
            guard let self,
                  let item = try? await query.fullPreview(for: id, revision: revision, now: now()),
                  case .text(let currentText) = item.body,
                  !Task.isCancelled, self.generation == granted,
                  self.selectedID == id, self.canActOnRow(id), !self.isMaskedForRecording,
                  let current = self.row(for: id), current.revision == revision, current.isAvailable,
                  !current.isProtected, current.primaryType == .text,
                  PreviewText.containsEmbeddedLink(address, in: currentText) else { return }
            self.urlOpener(url)
        }
    }

    public func openLinkRow(id: UUID) {
        guard canActOnRow(id), !isMaskedForRecording,
              let row = row(for: id), row.isAvailable,
              row.primaryType == .link, !row.isProtected
        else { return }
        openURLTask?.cancel()
        openURLTask = Task { [weak self] in
            guard let self else { return }
            guard let detail = try? await self.query.fullPreview(for: id, revision: row.revision, now: self.now()),
                  case .text(let text) = detail.body,
                  !Task.isCancelled, self.canActOnRow(id), self.row(for: id)?.revision == row.revision,
                  !self.isMaskedForRecording, let url = Self.openableURL(from: text), url.host?.isEmpty == false
            else { return }
            self.urlOpener(url)
            self.close()
        }
    }

    /// Pure and unit-tested: trim, parse, allow only http/https.
    static func openableURL(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
        else { return nil }
        return url
    }

    /// The single dispatch for both menu surfaces (.contextMenu and the ⌘. NSMenu).
    func performMenuAction(_ action: RowMenuAction, rowID: UUID) {
        guard canActOnRow(rowID) else { return }
        switch action {
        case .paste: pasteRow(id: rowID, asPlainText: false)
        case .pastePlainText: pasteRow(id: rowID, asPlainText: true)
        case .copyWithoutPasting: copyRow(id: rowID)
        case .saveToFile: requestSaveToFile(rowID)
        case .togglePin: togglePin(rowID: rowID)
        case .setTTL(let choice): setTTL(rowID: rowID, choice: choice)
        case .pasteWithTransform(let id): pasteWithTransform(rowID: rowID, transform: id)
        case .openURL: openLinkRow(id: rowID)
        case .neverCaptureFromApp: ask(.neverCapture, rowID: rowID)
        case .showDetails: openDetails(rowID: rowID)
        case .moveToSecure: ask(.moveToSecrets, rowID: rowID)
        case .moveOutOfSecrets: moveOutOfSecrets(rowID: rowID)
        case .showInFinder: showInFinder(rowID: rowID)
        case .relinkProxy: relinkProxy(rowID: rowID)
        case .editItem: editItem(rowID: rowID)
        case .reveal: toggleReveal(rowID: rowID)
        case .delete: ask(.delete, rowID: rowID)
        }
    }

    public func requestSaveToFile(_ id: UUID) {
        guard !isMaskedForRecording, canActOnRow(id), let row = row(for: id),
              !row.unreadable, !row.requiresRecopy, row.revision != nil, row.isAvailable || row.isProxy else { return }
        select(id)
        onRequestExport?(row)
    }

    public func requestFileTransform(_ id: UUID, transform: TransformID) {
        guard !isMaskedForRecording, canActOnRow(id), let row = row(for: id),
              !row.isProtected, row.isAvailable, row.primaryType == .file, row.revision != nil,
              row.isProxy || row.hasFileURL,
              availableTransforms.contains(where: { $0.id == transform }) else { return }
        select(id)
        onFileTransform?(row, transform)
    }

    public func tapAction() -> RowTapAction {
        let pastes = displayMode == .strip ? settings.stripPasteOnClick : settings.pasteOnSelect
        return pastes ? .paste : .select
    }

    /// Reflect the outcome of an auto-paste attempt in the one-key-paste hint. `.notPermitted`
    /// (Accessibility missing) turns the hint on so the user learns why nothing pasted; a
    /// `.posted` success clears it. `.disabled` (auto-paste off) and `.eventCreationFailed`
    /// leave the hint as-is: neither is an Accessibility-grant problem.
    public func notePasteResult(_ result: AutoPasteResult) {
        switch result {
        case .notPermitted: showsAccessibilityHint = true
        case .posted: showsAccessibilityHint = false
        default: break
        }
    }

    public func onAppear() {
        idleLockHandle = nil          // the panel is in use; idle starts at the next hide
        // fix-11 review finding 1: the other reopen entry point (see requestOpen) -- cleared
        // BEFORE the reload below, so the reload's re-derive (finding 4) is never blocked by a
        // stale "hidden" flag on a panel that is, in fact, back open.
        isPanelHidden = false
        guard !isLocked else { return }   // nothing decrypts until auth (ux #9)
        Task { await reload() }
    }

    public func select(_ id: UUID) {
        selectedID = id
    }

    var allowsPeek: Bool {
        displayMode == .strip || !settings.previewPaneEnabled
    }

    /// An editor replaces the side pane or the open Peek. The strip never edits a protected item, even a revealed one.
    func hostsEditor(for row: HistoryRow) -> Bool {
        if peekedID == row.id { return displayMode == .full || !row.isProtected }
        return displayMode == .full && settings.previewPaneEnabled
    }

    /// The button and the key ask the same question.
    var canTogglePeek: Bool {
        guard allowsPeek, let id = selectedID, canActOnRow(id), let row = row(for: id) else { return false }
        return row.isAvailable || peeksStatus(row)
    }

    public func togglePeek() {
        guard canTogglePeek, let id = selectedID else { return }
        if peekedID == id {
            closePeek()
            return
        }
        peekedID = id
        loadDetail(for: id)
    }

    /// A missing original in the strip still peeks its status and Locate. `loadDetail` reads nothing for it.
    func peeksStatus(_ row: HistoryRow) -> Bool {
        displayMode == .strip && row.originalUnavailable && !isLocked && !isMaskedForRecording
    }

    /// Escape can also dismiss an explicit Show details or Edit preview.
    func closePeek() {
        guard peekedID != nil else { return }
        conceal()
        peekedID = nil
        clearDetail()
    }

    /// Cancel an in-flight load so it cannot republish plaintext after dismissal.
    private func clearDetail() {
        detailTask?.cancel()
        detailTask = nil
        detail = nil
    }

    /// Pane on: (re)load the detail for the current selection. Pane off (and no peek,
    /// which the callers guarantee): drop it.
    ///
    /// fix-11 review finding 1: also refuses while `isPanelHidden` -- a hidden panel has nothing
    /// to show a detail TO, and `selectedID`'s didSet (which calls this) can still fire after
    /// hide via the debounced-search cascade (see `loadDetail`'s guard). Falls through to
    /// `clearDetail()`, exactly the "nothing to show" branch below, so a hidden panel always
    /// ends up with no detail rather than a stale one.
    private func refreshDetailForSelection() {
        guard !isPanelHidden, displayMode == .full, settings.previewPaneEnabled, let id = selectedID else {
            clearDetail()
            return
        }
        loadDetail(for: id)
    }

    /// fix-11 review finding 1: refuses while `isPanelHidden` -- the SECOND decrypt entry point
    /// (`showDetails`/`togglePeek`/`reloadClearedOpenDetail` all funnel here too), so the guard
    /// holds even for a caller that reaches this directly rather than through
    /// `refreshDetailForSelection`. A real reopen clears the flag before `reload()` runs
    /// (`requestOpen`/`onAppear`), so this never blocks the legitimate re-derive (finding 4).
    func loadDetail(for id: UUID) {
        guard !isPanelHidden, !isLocked, !isMaskedForRecording || isRevealed(id) else { return }
        clearDetail()
        // Missing originals use only the status and metadata already on the card.
        if displayMode == .strip, row(for: id)?.originalUnavailable == true { return }
        let current = generation
        detailTask = Task { [weak self] in
            guard let self, !Task.isCancelled, current == self.generation,
                  let selected = self.row(for: id) else { return }
            let loaded = try? await self.query.fullPreview(for: id, revision: selected.revision, now: self.now())
            guard !Task.isCancelled, current == self.generation, self.selectedID == id,
                  let row = self.row(for: id), row.revision == selected.revision, row.isLive(at: self.now()),
                  !self.isMaskedForRecording || self.isRevealed(id) else { return }
            self.detail = loaded
            if loaded?.body == .unreadable { await self.showUnreadable(row) }
        }
    }

    /// A thumbnail or preview can be the first read that finds an image damaged. Its row then changes in
    /// place: a reload would stop the other thumbnails.
    private func showUnreadable(_ row: HistoryRow) async {
        guard let revision = row.revision,
              let current = try? await query.previewRow(for: row.id, revision: revision, now: now()),
              current.unreadable, let index = rows.firstIndex(of: row) else { return }
        rows[index] = current
        if let first = firstPage?.rows.firstIndex(of: row) { firstPage?.rows[first] = current }
    }

    /// An editor reads its exact selected revision independently. A simultaneous History
    /// refresh can cancel or replace the display task without invalidating this selection.
    func editingText(for id: UUID, revision: UUID) async -> String? {
        func eligible() -> Bool {
            guard !Task.isCancelled, !isPanelHidden, !isLocked, !isMaskedForRecording, selectedID == id,
                  let row = row(for: id), hostsEditor(for: row), row.revision == revision,
                  row.isLive(at: now()), row.isAvailable, !row.isProtected,
                  row.hasPlainText, !row.hasFileURL, !row.isProxy, row.primaryType != .image else { return false }
            return true
        }
        for attempt in 0...1 {
            let session = generation
            guard eligible(), let read = try? await query.fullPreview(for: id, revision: revision, now: now()),
                  eligible(), read.id == id, case .text(let text) = read.body else { return nil }
            if generation == session { return text }
            // Discard the old result. A refresh completed while the draft was opening.
            // Only an unchanged, live selection on a current page can request a new read.
            guard attempt == 0, canActOnRow(id) else { return nil }
        }
        return nil
    }

    /// Only raw image thumbnails can be cached. External media require fresh access
    /// and matching policy both before and after the provider runs.
    public func thumbnail(for row: HistoryRow) async -> NSImage? {
        let current = generation
        let media = mediaGeneration
        let page = thumbnailGeneration
        func eligible() -> Bool {
            !Task.isCancelled && generation == current && mediaGeneration == media && page == thumbnailGeneration &&
                (displayMode == .strip || settings.showImageThumbnails) && canActOnRow(row.id) && (!isMaskedForRecording || isRevealed(row.id)) &&
                row.isAvailable && !row.isProtected && rows.contains(row)
        }
        guard eligible(), [.image, .video, .music, .file].contains(row.primaryType) else { return nil }
        if row.isProxy || row.hasFileURL || row.primaryType != .image {
            guard let mediaThumbnail, let revision = row.revision,
                  let live = try? await query.deliveryRow(for: row.id, now: now()),
                  live.revision == revision, live.isAvailable, !live.isProtected, eligible(),
                  let image = await mediaThumbnail(row), eligible(),
                  let checked = try? await query.deliveryRow(for: row.id, now: now()),
                  live == checked, eligible() else { return nil }
            return image
        }
        if let cached = imageThumbnailCache.object(forKey: row.id as NSUUID) { return cached }
        guard let data = try? await query.imagePayload(for: row.id, revision: row.revision, now: now()) else {
            if eligible() { await showUnreadable(row) }
            return nil
        }
        guard eligible(), let thumbData = await Self.makeThumbnailData(from: data, maxPixel: 192), eligible(),
              let thumb = NSImage(data: thumbData) else { return nil }
        imageThumbnailCache.setObject(thumb, forKey: row.id as NSUUID)
        return thumb
    }

    /// Test seam: the decoded thumbnail currently cached for `id`, or nil. Internal (not public)
    /// so the eviction tests can prove a secured image's decoded bytes are dropped from the cache,
    /// without exposing the cache to app callers (they go through the gated `thumbnail(for:)`).
    func cachedThumbnail(for id: UUID) -> NSImage? {
        imageThumbnailCache.object(forKey: id as NSUUID)
    }

    /// Decode and downscale to a thumbnail OFF the main actor (a nonisolated async function runs
    /// on the global executor, not the caller's). ImageIO decodes straight to the target size, so
    /// a large screenshot never fully decodes and never touches the main thread - scrolling can't
    /// hitch on it. Returns small PNG bytes: `Data` is Sendable, so the result crosses back to the
    /// main actor with no non-Sendable `NSImage` race, and the caller rebuilds a cheap image from
    /// them. nil on any decode failure, matching the degrade-not-crash contract of the preview path.
    nonisolated private static func makeThumbnailData(from data: Data, maxPixel: Int) async -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, PasteboardUTI.png as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    /// Move the selection by `offset` within the currently navigable rows, clamped to the
    /// ends of the loaded page and request another page when needed.
    public func moveSelection(by offset: Int) {
        let navigable = displayMode == .strip ? stripRows : rows
        guard !navigable.isEmpty else { return }
        guard let current = navigable.firstIndex(where: { $0.id == selectedID }) else {
            selectedID = navigable.first?.id
            openAutomaticPeek()
            return
        }
        if current + offset >= rows.count, hasMoreRows {
            loadMore()
        }
        let target = min(max(current + offset, 0), navigable.count - 1)
        selectedID = navigable[target].id
        if settings.peekOnClick && displayMode == .full && allowsPeek && !isMaskedForRecording,
           peekedID != selectedID {
            togglePeek()
        }
        openAutomaticPeek()
    }

    public func close() {
        onClose()
    }

    public func count(for filter: CategoryFilter) -> Int {
        guard !isMaskedForRecording || filter == .all else { return 0 }
        if filter != .all, activityContext(for: filter) != nil {
            return activityCounts[filter.activityID, default: 0]
        }
        if filter == .proxies { return matchedProxyCount }
        guard let mapped = filter.primaryType else { return matchedCounts.values.reduce(0, +) }
        return matchedCounts[mapped, default: 0]
    }

    /// feature-17: resolves a row by id for the mask helpers below (`ItemDetail` itself carries no
    /// `char_count`/fragment columns). Checks `rows` first (the common case), falling back to
    /// `allRows` for a row hidden by the active filter/search but still the open detail.
    private func row(for id: UUID) -> HistoryRow? {
        rows.first(where: { $0.id == id }) ?? allRows.first(where: { $0.id == id })
    }

    /// feature-17 R6.2: wraps `SecretMaskPolicy.renderFragments` with a row's OWN stored
    /// `maskHead`/`maskTail`/`charCount` columns and the active style. Returns nil while locked
    /// or recording-masked (defense in depth: the shim's recording branch ignores fragments
    /// anyway, and a locked panel holds no rows to begin with, but this stays correct even if a
    /// stale `HistoryRow` value is passed from elsewhere). Fragments are now ordinary row
    /// metadata -- no decrypt, no cache, no wipe list entry needed: `rows`/`allRows` already
    /// carry (and already get wiped along with) these columns.
    func rowMaskFragments(_ row: HistoryRow) -> MaskFragments? {
        guard !isLocked, !isPanelHidden, !isMaskedForRecording, row.isLive(at: now()) else { return nil }
        return SecretMaskPolicy.renderFragments(
            style: settings.secretMaskStyle, head: row.maskHead, tail: row.maskTail, charCount: row.charCount
        )
    }

    /// The currently open detail's fragments, resolved through the `row(for:)` lookup so a
    /// filtered-out-but-still-open detail still renders its fragments.
    public var detailMaskFragments: MaskFragments? {
        detail.flatMap { row(for: $0.id) }.flatMap { rowMaskFragments($0) }
    }

    /// A saved item may sit beyond the first page. Read as far as the list already reached.
    private var pageLimit: Int { max(500, savedEdit?.loaded ?? 0) }

    public func reload() async {
        guard !isLocked, !isPanelHidden, !Task.isCancelled else { return }
        let request = UUID()
        reloadID = request
        searchTask?.cancel()
        displayedPage = nil
        if firstPage == nil { loadState = .loading }
        do {
            let page = try await query.panelPage(limit: pageLimit, order: .display, includePreviews: !isMaskedForRecording,
                                                 now: now(), activity: activityContext(for: .all))
            guard request == reloadID, !Task.isCancelled else { return }
            cancelContentWork()
            firstPage = page
            scheduleExpiryReload(force: true)
            loadState = .loaded
            if savedEdit == nil,
               !searchText.isEmpty || (activeFilter != .all && page.total > page.rows.count) {
                matchedCounts = [:]
                matchedProxyCount = 0
                rows = []
            }
            refilter()
        } catch {
            guard request == reloadID, !Task.isCancelled else { return }
            invalidateContent()
            loadState = .failed
        }
    }

    /// Re-derive the detail for the currently open surface (the pane's selection, or an open peek)
    /// when a reload left it cleared. `moveToSecure` drops the shown row's plaintext detail at once;
    /// once the store write has landed and reload ran, this loads the now-masked `ItemDetail` so the
    /// surface shows blocks rather than staying blank. Guarded on `detailTask == nil` so a normal
    /// reload (detail already loaded, or a load already in flight from the `selectedID` didSet) never
    /// re-decrypts.
    private func reloadClearedOpenDetail() {
        guard detail == nil, detailTask == nil else { return }
        if displayMode == .full, settings.previewPaneEnabled, let id = selectedID {
            loadDetail(for: id)
        } else if let id = peekedID {
            loadDetail(for: id)
        }
    }

    /// A temporary activity filter can age out before the next unfiltered retention deadline.
    private func scheduleExpiryReload(including filteredExpiry: Date? = nil, force: Bool = false) {
        let earliest = [firstPage?.nextExpiry, filteredExpiry].compactMap { $0 }.min()
        guard force || earliest != scheduledExpiry else { return }
        scheduledExpiry = earliest
        expiryReloadHandle = nil // cancel-on-reschedule
        guard let earliest else { return }
        expiryReloadHandle = scheduleReload(earliest.addingTimeInterval(Self.expiryReloadSlack)) { [weak self] in
            // The query gate does the hiding; this only re-runs it. reload() then
            // re-derives the NEXT earliest expiry, so a panel left open walks each
            // TTL boundary with exactly one pending schedule at a time.
            await self?.reload()
        }
    }

    public func panelDidHide() {
        isPanelHidden = true
        choosingFilter = false
        cancelUnlock()
        invalidateContent()
        searchText = ""
        updateIdleLock()
    }

    public func menuDidShow() {
        menuSelectionDidChange()
        menuVisible = true
        idleLockHandle = nil
    }

    public func menuDidClose() {
        clearMenuReveal()
        menuVisible = false
        updateIdleLock()
    }

    private func updateIdleLock() {
        idleLockHandle = nil
        let token = UUID()
        idleSchedule = token
        let idle = TimeInterval(settings.idleLockSeconds)
        guard idle > 0, !isLocked, isPanelHidden, !menuVisible else { return }
        idleLockHandle = scheduleReload(now().addingTimeInterval(idle)) { [weak self] in
            guard let self, self.idleSchedule == token, !self.isLocked,
                  self.isPanelHidden, !self.menuVisible else { return }
            self.onIdleLock()
        }
    }

    /// Production scheduler: one cancellable Task that sleeps until `fireAt`, then runs
    /// the action on the MainActor. Cancellation (re-schedule or panel hide) aborts the
    /// sleep via CancellationError; a cancel that lands between sleep-end and the action
    /// is caught by the isCancelled check.
    @MainActor
    public static func systemExpiryScheduler(
        fireAt: Date,
        action: @escaping @MainActor () async -> Void
    ) -> AnyCancellable {
        let task = Task { @MainActor in
            let interval = fireAt.timeIntervalSinceNow
            if interval > 0 {
                do { try await Task.sleep(for: .seconds(interval)) } catch { return }
            }
            guard !Task.isCancelled else { return }
            await action()
        }
        return AnyCancellable { task.cancel() }
    }

    /// Called from `reload()` (async, so the properties have settled) and from the
    /// Combine sink (which passes the delivered values to dodge the willSet staleness).
    private func refilter() {
        refilter(searchText: searchText, filter: activeFilter)
    }

    /// Reuse a complete first page when possible. Larger histories filter before paging.
    func refilter(searchText: String, filter: CategoryFilter) {
        searchTask?.cancel()
        guard !isPanelHidden, !isLocked, let firstPage else { return }
        let key = PageKey(searchText, filter)
        if displayedPage != key {
            conceal()
            correctionTask?.cancel()
            pasteGateTask?.cancel()
            openURLTask?.cancel()
        }
        let complete = firstPage.total == firstPage.rows.count
        if activityContext(for: filter) != nil && (filter != .all || !key.needle.isEmpty) {
            fetchPage(key, offset: 0)
        } else if key.needle.isEmpty && (filter == .all || complete) {
            apply(firstPage, key: key)
        } else if searchIndex == nil && complete && !HistoryTextMatch.isPattern(key.needle) {
            let matches = allRows.filter { Self.rowMatches($0, needle: key.needle, contentIDs: nil) }
            let counts = Dictionary(grouping: matches, by: Self.category).mapValues(\.count)
            apply(HistoryPage(rows: matches, counts: counts, nextExpiry: firstPage.nextExpiry,
                              proxyCount: matches.filter { $0.isProxy && !$0.isProtected }.count), key: key)
        } else {
            fetchPage(key, offset: 0)
        }
    }

    public func libraryFilter(for id: String) -> CategoryFilter? {
        let ids = PaperNestCatalog.filters.map(\.id) + settings.customHistoryFilters.map(\.id)
        guard id != "all", ids.filter({ $0 == id }).count == 1,
              let choice = filter(for: id), choice.activityID == id else { return nil }
        return choice
    }

    @discardableResult
    public func requestLibraryFilter(
        _ id: String, sessionPermission: @escaping @Sendable () -> Bool = { true },
        ifCurrent: @escaping @MainActor () -> Bool = { true }
    ) -> Bool {
        guard !isPanelHidden, displayMode == .full, !isMaskedForRecording, !isAuthenticating,
              !sessionIsLocked, sessionPermission(), ifCurrent(),
              let choice = libraryFilter(for: id) else { return false }
        if isLocked {
            guard settings.requireTouchIDOnOpen, unlockDestination?.mode == .full,
                  unlockDestination?.libraryFilter == nil else { return false }
            unlockDestination?.libraryFilter = LibraryFilterRequest(
                id: id, sessionPermission: sessionPermission, isCurrent: ifCurrent)
            return true
        }

        deliveryID = UUID()
        conceal()
        peekedID = nil
        clearDetail()
        displayedPage = nil
        rows = []
        // Publish the new query as one change. The debounced search may still hold the old text.
        applyingLibraryFilter = true
        if !searchText.isEmpty { searchText = "" }
        activeFilter = choice
        applyingLibraryFilter = false
        refilter()
        return true
    }

    private func refreshFilterSelection() {
        guard !isMaskedForRecording else { return }
        let visible = Set(chosenFilters.map(\.activityID))
        let reset = !visible.contains(activeFilter.activityID)
        activityCounts = [:]
        guard !isLocked, !isPanelHidden else {
            if reset { activeFilter = .all }
            return
        }
        invalidateContent()
        if reset { activeFilter = .all }
        Task { [weak self] in await self?.reload() }
    }

    public var hasMoreRows: Bool {
        displayedPage == PageKey(searchText, activeFilter) && rows.count < count(for: activeFilter)
    }

    public func loadMore() {
        guard hasMoreRows, let displayedPage, !isLocked, !isPanelHidden, loadState == .loaded else { return }
        fetchPage(displayedPage, offset: rows.count)
    }

    private func fetchPage(_ key: PageKey, offset: Int) {
        searchTask?.cancel()
        // The visible rows belong to the previous query until a replacement has finished.
        displayedPage = nil
        let current = generation
        searchTask = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            var ids: Set<UUID>?
            if !key.needle.isEmpty && !self.isMaskedForRecording {
                ids = await self.searchIndex?.matchingIDs(for: key.needle)
            }
            guard !Task.isCancelled, self.generation == current else { return }
            do {
                let activity = self.activityContext(for: key.filter)
                let page = try await self.query.panelPage(
                    limit: self.pageLimit, offset: offset, filter: activity == nil ? key.filter.primaryType : nil,
                    proxiesOnly: activity == nil && key.filter == .proxies, needle: key.needle, contentIDs: ids,
                    order: .display, includePreviews: !self.isMaskedForRecording, now: self.now(), activity: activity
                )
                guard !Task.isCancelled, self.generation == current else { return }
                if offset > 0 {
                    guard offset == self.rows.count, key == PageKey(self.searchText, self.activeFilter) else { return }
                    if self.displayedSnapshot != page.snapshot {
                        // Never merge pages separated by expiry, an edit, a capture or a reorder.
                        self.searchTask = nil
                        self.invalidateContent()
                        await self.reload()
                        return
                    }
                }
                self.apply(page, key: key, append: offset > 0)
            } catch {
                guard !Task.isCancelled, self.generation == current else { return }
                self.invalidateContent()
                self.loadState = .failed
            }
        }
    }

    static func rowMatches(_ row: HistoryRow, needle: String, contentIDs: Set<UUID>?) -> Bool {
        let source = WatcherSource.shownName(row.sourceAppName)
        if HistoryTextMatch.isPattern(needle) {
            guard !row.isProtected, !row.unreadable else { return false }
            let metadata = [source, row.referenceName].compactMap { $0 }
            if metadata.contains(where: { HistoryTextMatch.matches($0, query: needle) }) { return true }
            return contentIDs?.contains(row.id) ?? HistoryTextMatch.matches(row.preview, query: needle)
        }
        if source?.lowercased().contains(needle) == true { return true }
        guard !row.isProtected else { return false }
        if row.referenceName?.lowercased().contains(needle) == true { return true }
        return contentIDs?.contains(row.id) ?? row.preview.lowercased().contains(needle)
    }

    nonisolated private static func category(_ row: HistoryRow) -> PrimaryType {
        row.isProtected ? .credential : row.primaryType
    }

    private func apply(_ page: HistoryPage, key: PageKey, append: Bool = false) {
        scheduleExpiryReload(including: page.nextExpiry)
        if displayedPage != key || thumbnailQueryChanged { thumbnailGeneration = UUID() }
        thumbnailQueryChanged = key.needle != PageKey(searchText, key.filter).needle
        displayedPage = key
        displayedSnapshot = page.snapshot
        laterShortcuts = page.laterShortcuts
        let filter = key.filter
        activityCounts = page.activityCounts
        matchedCounts = page.counts
        matchedProxyCount = page.proxyCount
        let assigned = activityContext(for: filter) != nil
        let visible = page.rows.filter { row in
            guard row.isLive(at: now()) else { return false }
            if assigned { return true }
            return (filter != .proxies || (row.isProxy && !row.isProtected))
                && (filter.primaryType == nil || Self.category(row) == filter.primaryType)
        }
        let existing = append ? rows.filter { $0.isLive(at: now()) } : []
        let ids = Set(existing.map(\.id))
        let working = existing + visible.filter { !ids.contains($0.id) }
        rows = working
        let preview = transformMenuAfterLoad
        transformMenuAfterLoad = nil
        settleSavedEdit()
        reconcileSelection()
        if let pendingConfirmation, !isCurrent(pendingConfirmation) { self.pendingConfirmation = nil }
        reloadClearedOpenDetail()
        if let preview { requestTransformMenu(using: preview) }
        if let answer = waitingAnswer {
            waitingAnswer = nil
            confirm(answer)
        }
    }

    private func reconcileSelection() {
        let visible = displayMode == .strip ? stripRows : rows
        if !visible.contains(where: { $0.id == selectedID }) {
            selectedID = visible.first?.id
        }
    }

    public var hasCurrentResults: Bool {
        !isLocked && !isPanelHidden && displayedPage == PageKey(searchText, activeFilter)
    }

    private func canActOnRow(_ id: UUID) -> Bool {
        guard hasCurrentResults else { return false }
        let visible = displayMode == .strip ? stripRows : rows
        return visible.contains { $0.id == id && $0.isLive(at: now()) }
    }
}

/// What a body click on a row resolves to. `paste` only in the paste-on-select +
/// preview-off corner; `select` is today's default. See `tapAction()`.
public enum RowTapAction: Equatable {
    case select, paste
}

/// Which layout the panel renders. A view swap over the same VM, not a data path:
/// both modes read the same `rows`, the same masked `preview`, the same paste path.
public enum PanelDisplayMode: String, Equatable, Sendable {
    case strip, full
}

/// feature-17: the mask lengths shared by `maskedDisplay`, `detailDisplay`, and
/// `secretMaskSpec` so no surface can drift from another. `hiddenCount` is the neutral default
/// (replaces the old `8`/`12` literals). fix-25 removed the real-size disclosure entirely: a
/// rendered total is ALWAYS a constant, on every surface, never the secret's real length.
public enum SecretMaskDefaults {
    public static let hiddenCount = 16
    /// The bullets of a row hidden from a screen recording.
    public static let recordingCount = 12
}

/// feature-17 Decision 4: a masked row's render payload -- a bullet count plus optional
/// head/tail plaintext fragments (partial-identification styles). `head`/`tail` are nil for
/// `.hideAll` or when `SecretMaskPolicy`'s short-secret guard refused to show a fragment.
public struct MaskSpec: Equatable, Sendable {
    public var bulletCount: Int
    public var head: String?
    public var tail: String?

    public init(bulletCount: Int, head: String? = nil, tail: String? = nil) {
        self.bulletCount = bulletCount
        self.head = head
        self.tail = tail
    }
}

/// fix-25: the final bullet count is ALWAYS `SecretMaskDefaults.hiddenCount` minus any guarded
/// head/tail fragment width -- independent of `charCount`. `charCount` (the `char_count` column)
/// stays a parameter only so callers can keep passing the row's stored count through unchanged;
/// it is metadata read solely by `SecretMaskPolicy.renderFragments`' short-secret guard upstream
/// of this call, never by this function, and never rendered. Pure -> unit-tested without a decrypt.
public func secretMaskSpec(charCount: Int?, fragments: MaskFragments?) -> MaskSpec {
    let head = fragments?.head
    let tail = fragments?.tail
    let visible = (head?.count ?? 0) + (tail?.count ?? 0)
    return MaskSpec(bulletCount: max(0, SecretMaskDefaults.hiddenCount - visible), head: head, tail: tail)
}

/// The on-screen text for a row's preview after the one mask gate runs. `.masked` carries a
/// `MaskSpec` (bullet count + optional head/tail fragments) so a caller can render
/// `MaskedBlocks`; `.text` is the (already length-capped) preview or "(empty)". Lets
/// `maskedDisplay` be unit-tested.
public enum RowDisplayText: Equatable {
    case masked(MaskSpec)
    case text(String)
    /// Source-compat factory for the pre-feature-17 shape (a bullet count, no fragments): keeps
    /// `.masked(count: 8)`-style call sites and test expectations compiling unchanged.
    public static func masked(count: Int) -> RowDisplayText {
        .masked(MaskSpec(bulletCount: count))
    }
    /// An unmasked image clip: render the image, not text. Carries no bytes (the detail
    /// pane reads them from `ItemDetail.body`, the row loads a thumbnail asynchronously),
    /// so the marker stays cheap to compare and the mask decision stays the one gate.
    case image
    /// fix-21 E2: this row's preview-path decrypt failed. Rendered as a neutral caption ("Can't
    /// read this item"), never bullets (it is not a secret) and never blank (that would hide the
    /// failure, the F5 defect this exists to close).
    case unreadable
}

/// The single mask gate shared by the list row and the strip cell, so neither can
/// leak a masked secret with its own divergent `if`. A credential (whose preview is
/// empty because feature-01 never decrypts it), a redacted row, or recording-masked
/// mode yields `.masked`; otherwise the preview text. Pure → unit-testable.
/// `revealedText` is the ONE sanctioned mask bypass (feature-05). Callers pass it
/// only from HistoryPanelViewModel.revealedContent, which is populated exclusively
/// after the auth gate; the shim itself never decrypts. Precedence: the recording
/// mask beats the reveal beats the credential mask, so a revealed secret still hides
/// from a live recording. `fragments` (feature-17) feeds ONLY the credential/redacted
/// branch: the recording branch never consumes it (R6.6), rendering the CONSTANT
/// `recordingCount` for every row -- zero on-air length signal, harmonized with
/// `detailDisplay`'s recording branch.
public func maskedDisplay(
    for row: HistoryRow,
    isMasked: Bool,
    revealedText: String? = nil,
    fragments: MaskFragments? = nil
) -> RowDisplayText {
    if isMasked {
        return .masked(count: SecretMaskDefaults.recordingCount)
    }
    if row.requiresRecopy {
        return row.isProtected ? .masked(count: SecretMaskDefaults.hiddenCount) : .text(String(localized: "Copy the original file again in Finder"))
    }
    if let revealedText {
        return .text(revealedText)
    }
    if row.isProtected {
        return .masked(secretMaskSpec(charCount: row.charCount, fragments: fragments))
    }
    // fix-21 E2: a broken row's caption, before the empty-text branch (a genuine empty copy is
    // NOT unreadable) and before the image branch (a broken row is never mistaken for a photo).
    if row.unreadable {
        return .unreadable
    }
    // An unmasked image row shows a thumbnail instead of "(empty)". Reached only after the
    // recording/reveal/credential branches above, so a secret image never lands here.
    if row.primaryType == .image {
        return .image
    }
    return .text(row.preview.isEmpty ? String(localized: "(empty)") : row.preview)
}

/// The display name for an image clip: its stored filename (a watched-folder screenshot's real
/// name, or the synthesized "Image.png" set at capture), falling back to "Image" for an older
/// row captured before the name column. Plaintext metadata, never clipboard content.
public func imageDisplayName(for row: HistoryRow) -> String {
    if let name = row.fileName, !name.isEmpty { return name }
    return String(localized: "Image")
}

public func isSecretShaped(_ row: HistoryRow) -> Bool {
    row.isProtected
}

/// The detail counterpart of `maskedDisplay`: one routing for the pane and the peek,
/// so neither can leak with its own `if`. A masked body (the Core gate fired before
/// decrypt, so there is no content here at all) or recording-masked mode renders blocks.
/// Recording renders the CONSTANT default length (no length signal); the masked-body
/// branch (feature-17) routes fragments through the same `secretMaskSpec` the row shim
/// uses. `revealedText` is the same sanctioned bypass as the row shim, with the same
/// precedence: recording mask beats reveal beats the credential mask.
public func detailDisplay(
    for detail: ItemDetail,
    isMasked: Bool,
    revealedText: String? = nil,
    fragments: MaskFragments? = nil
) -> RowDisplayText {
    if isMasked { return .masked(count: SecretMaskDefaults.recordingCount) }
    if let revealedText { return .text(revealedText) }
    switch detail.body {
    case .masked: return .masked(secretMaskSpec(charCount: nil, fragments: fragments))
    case .image: return .image
    case .unreadable: return .unreadable
    case .text(let text): return .text(text.isEmpty ? String(localized: "(empty)") : text)
    }
}

/// In-preview match highlighting (feature-03 v1). Bolds and tints each
/// case-insensitive occurrence of each whitespace-separated search term inside a
/// preview string. Callers pass text from maskedDisplay's .text branch ONLY; the
/// .masked branch never reaches here, so highlighting cannot leak a secret or its
/// length. Case-insensitive but diacritic-SENSITIVE, matching what the trigram
/// index folds, so the highlight never claims a match the index would not make.
public func highlightedPreview(_ text: String, needle: String) -> AttributedString {
    var attributed = AttributedString(text)
    for term in needle.split(whereSeparator: \.isWhitespace).map(String.init) {
        var searchRange = text.startIndex..<text.endIndex
        while let found = text.range(of: term, options: .caseInsensitive, range: searchRange) {
            if let attrRange = Range(found, in: attributed) {
                attributed[attrRange].inlinePresentationIntent = .stronglyEmphasized
                attributed[attrRange].foregroundColor = .accentColor
            }
            searchRange = found.upperBound..<text.endIndex
        }
    }
    return attributed
}

public enum CategoryFilter: CaseIterable, Identifiable, Hashable, RawRepresentable, Sendable {
    case all, proxies, text, link, image, code, data, credential, personalInfo, file, color, video, music
    case activity(String, String)

    public static let allCases: [CategoryFilter] = [
        .all, .proxies, .text, .link, .image, .code, .data, .credential, .personalInfo, .file, .color, .video, .music
    ]

    public var id: String { rawValue }
    public var rawValue: String {
        switch self {
        case .all: "all"
        case .proxies: "proxies"
        case .text: "text"
        case .link: "link"
        case .image: "image"
        case .code: "code"
        case .data: "data"
        case .credential: "credential"
        case .personalInfo: "personalInfo"
        case .file: "file"
        case .color: "color"
        case .video: "video"
        case .music: "music"
        case let .activity(id, _): id
        }
    }

    var activityID: String {
        switch self {
        case .music: "audio"
        case .credential: "secret"
        case .personalInfo: "personal"
        default: rawValue
        }
    }

    public init?(rawValue id: String) {
        if let match = Self.allCases.first(where: { $0.rawValue == id || $0.activityID == id }) {
            self = match
        } else if let other = ActivityFilterCatalog.builtIns.first(where: { $0.id == id }) {
            self = .activity(id, other.name)
        } else {
            return nil
        }
    }

    public var label: String {
        switch self {
        case let .activity(_, title): return title
        case .all: return String(localized: "filter.all", defaultValue: "All", comment: "The filter All, which shows every record")
        case .proxies: return String(localized: "Proxies")
        case .data: return String(localized: "Data")
        case .file: return String(localized: "Files")
        case .color: return String(localized: "Colors")
        case .video: return String(localized: "Video")
        case .music: return String(localized: "Music")
        case .text: return String(localized: "Text")
        case .link: return String(localized: "Links")
        case .image: return String(localized: "Images")
        case .code: return String(localized: "Code")
        case .credential: return String(localized: "Secrets")
        case .personalInfo: return String(localized: "Personal", comment: "Filter of records with personal details")
        }
    }

    public var primaryType: PrimaryType? {
        switch self {
        case .activity, .all, .proxies: return nil
        case .data: return .data
        case .file: return .file
        case .color: return .color
        case .video: return .video
        case .music: return .music
        case .text: return .text
        case .link: return .link
        case .image: return .image
        case .code: return .code
        case .credential: return .credential
        case .personalInfo: return .personalInfo
        }
    }
}
#endif
