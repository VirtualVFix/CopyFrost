// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import Darwin
import Foundation
import os

public actor ScreenshotWatcher {
    public static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "tif", "gif"]
    private static let videoExtensions: Set<String> = ["mov", "qt", "mp4", "m4v", "mpeg", "mpg"]
    /// Stands in for the source app of a watched file that names none.
    static let placeholderBundleID = "file.watcher"

    /// Folder-access diagnostics: why a folder's notice was posted or resolved. Metadata only
    /// (a folder UUID + a fixed reason string), never a path or content. Pairs with the
    /// AppDelegate "folder-access" grant log so one run shows whether a grant cleared the notice
    /// or the watcher re-posted it.
    private static let log = Logger(subsystem: "ai.copyfrost.CopyFrost", category: "folder-access")

    public typealias NoticeHandler = @Sendable (UserNotice) -> Void
    /// Called with a folder id when its access-lost notice should be cleared: the folder became
    /// readable (access granted), was dropped from watching, or capture was turned off. The
    /// watcher posts the notice, so the watcher must also resolve it.
    public typealias ResolveHandler = @Sendable (UUID) -> Void

    private let coordinator: CaptureCoordinator
    private var settings: AppSettings
    private let onNotice: NoticeHandler?
    private let onResolveNotice: ResolveHandler?
    private let appLog: AppLogging?
    private var folderStates: [UUID: FolderState] = [:]
    /// Folder ids with an outstanding access-lost notice, so the watcher can clear exactly those
    /// (and only those) when a folder recovers or leaves, even folders it isn't watching now.
    private var notifiedFolders: Set<UUID> = []
    private var monotonicChangeCount: Int = 1
    private var isStarted: Bool = false
    /// fix-15: while true, `handleEvent` ignores new FSEvents entirely -- pause is a user consent
    /// boundary, so folder watch must go as silent as the poller. See `setPaused(_:)` for the
    /// resume re-baseline.
    private var isPaused: Bool = false
    private let stabilizationWait: @Sendable () async throws -> Void
    private let readFile: @Sendable (FileHandle, Int) throws -> Data?

    public init(coordinator: CaptureCoordinator, settings: AppSettings, onNotice: NoticeHandler? = nil, onResolveNotice: ResolveHandler? = nil, appLog: AppLogging? = nil) {
        self.coordinator = coordinator
        self.settings = settings
        self.onNotice = onNotice
        self.onResolveNotice = onResolveNotice
        self.appLog = appLog
        self.stabilizationWait = { try await Task.sleep(for: .milliseconds(250)) }
        self.readFile = { try $0.read(upToCount: $1) }
    }

    /// Testability hook: bypass security-scoped bookmarks and watch a single URL directly.
    /// Production code path always uses `init(coordinator:settings:)` + `start()`.
    internal init(
        coordinator: CaptureCoordinator, settings: AppSettings, directURL: URL, folder: WatchedFolder,
        onNotice: NoticeHandler? = nil, onResolveNotice: ResolveHandler? = nil, appLog: AppLogging? = nil,
        readFile: @escaping @Sendable (FileHandle, Int) throws -> Data? = { try $0.read(upToCount: $1) },
        stabilizationWait: @escaping @Sendable () async throws -> Void = { try await Task.sleep(for: .milliseconds(250)) }
    ) {
        self.stabilizationWait = stabilizationWait
        self.readFile = readFile
        self.coordinator = coordinator
        self.settings = settings
        self.onNotice = onNotice
        self.onResolveNotice = onResolveNotice
        self.appLog = appLog
        let media = Self.media(for: folder, securityScoped: false, settings: settings)
        let baseline = Self.listMedia(at: directURL, media: media) ?? [:]
        let state = FolderState(folder: folder, url: directURL, securityScoped: false, lastSeen: baseline, stream: nil)
        self.folderStates = [folder.id: state]
    }

    public func updateSettings(_ settings: AppSettings) async {
        let wasEnabled = self.settings.watchesAnyFolders
        let before = folderStates.mapValues { media(for: $0) }
        self.settings = settings
        // A folder that gains or loses a kind keeps its stream and takes a new baseline, so
        // files of the new kind that were already there are never imported.
        if settings.watchesAnyFolders, !isPaused {
            for (id, state) in folderStates {
                let now = media(for: state)
                guard now != before[id], !now.isEmpty else { continue }
                folderStates[id]?.invalidatePending()
                _ = refresh(id)
            }
        }
        if !wasEnabled, settings.watchesAnyFolders {
            await start()
        } else if wasEnabled, !settings.watchesAnyFolders {
            stop()
        } else if isStarted {
            await reconcileFolders()
        }
    }

    /// The kinds to take from a folder. A folder handed in directly for a test has no list
    /// entry: it delivers images, plus videos while the video switch is on. Videos are not even
    /// listed while the menu switch is off; the coordinator skips images in that state.
    private static func media(
        for folder: WatchedFolder, securityScoped: Bool, settings: AppSettings
    ) -> Set<WatchedMedia> {
        var kinds = settings.watchedMedia(in: folder.id)
        if !securityScoped, settings.watchedFolder(id: folder.id) == nil { kinds = [.images, .videos] }
        if !settings.allowsWatchedVideos { kinds.remove(.videos) }
        return kinds
    }

    private func media(for state: FolderState) -> Set<WatchedMedia> {
        Self.media(for: state.folder, securityScoped: state.securityScoped, settings: settings)
    }

    public func start() async {
        guard !isStarted, settings.watchesAnyFolders else { return }
        isStarted = true
        await reconcileFolders()
    }

    public func stop() {
        isStarted = false
        for state in folderStates.values {
            release(state)
        }
        folderStates.removeAll()
        // Capture is off: any outstanding folder-access notice is moot, so clear it. Array()
        // snapshots so resolveAccessLost can mutate notifiedFolders during the loop.
        for id in Array(notifiedFolders) {
            resolveAccessLost(id)
        }
    }

    public func setPaused(_ paused: Bool) {
        guard isPaused != paused else { return }
        isPaused = paused
        for id in Array(folderStates.keys) {
            folderStates[id]?.invalidatePending()
            if !paused { _ = refresh(id) }
        }
    }

    private func refresh(_ id: UUID) -> [String: FileStamp]? {
        guard var state = folderStates[id] else { return nil }
        guard let directory = state.directory, FileIdentity.directory(at: state.url) == directory,
              let listing = Self.listMedia(at: state.url, media: media(for: state)) else {
            state.invalidatePending()
            folderStates[id] = state
            postAccessLost(state.folder, reason: "listing-failed")
            return nil
        }
        if state.needsRebaseline {
            state.lastSeen = listing
            state.needsRebaseline = false
        } else {
            state.lastSeen = state.lastSeen.filter { listing[$0.key] != nil }
        }
        folderStates[id] = state
        resolveAccessLost(id)
        return listing
    }

    private func reconcileFolders() async {
        let folders = settings.activeWatchedFolders
        let desired = Set(folders.map(\.id))

        for id in Array(folderStates.keys) {
            guard let current = folderStates[id],
                  !folders.contains(current.folder) || notifiedFolders.contains(id) else { continue }
            if let state = folderStates.removeValue(forKey: id) {
                release(state)
            }
        }

        // Clear notices for folders no longer in settings. The drop loop above only covers
        // folders we were actively watching; a folder that LOST access (never entered
        // folderStates) and is then removed via Settings would otherwise keep its stale notice.
        // filter() snapshots so resolveAccessLost can mutate notifiedFolders during the loop.
        for id in notifiedFolders.filter({ !desired.contains($0) }) {
            resolveAccessLost(id)
        }

        for folder in folders {
            if folderStates[folder.id] != nil { continue }
            await startWatching(folder)
        }
    }

    private func release(_ state: FolderState) {
        for task in state.deliveries.values { task.cancel() }
        state.stream?.invalidate()
        if state.securityScoped {
            state.url.stopAccessingSecurityScopedResource()
        }
    }

    private func startWatching(_ folder: WatchedFolder) async {
        guard let bookmark = folder.bookmarkData else {
            postAccessLost(folder, reason: "no-bookmark")
            return
        }
        guard let (url, stale) = try? FolderAccess.resolve(bookmark: bookmark), !stale,
              url.startAccessingSecurityScopedResource() else {
            postAccessLost(folder, reason: "scope-unavailable")
            return
        }

        // Capability test, not a POSIX R_OK: actually list the directory. isReadableFile can
        // return false for a security-scoped dir even when the scope is active, which would
        // (wrongly) re-post an access-lost notice the user just cleared. Listing is also exactly
        // what the relay needs, and matches FolderAccess.isAccessible so grant-verify and the
        // watcher never disagree about the same bookmark.
        let media = Self.media(for: folder, securityScoped: true, settings: settings)
        guard let baseline = Self.listMedia(at: url, media: media),
              FileIdentity.directory(at: url) != nil else {
            url.stopAccessingSecurityScopedResource()
            postAccessLost(folder, reason: "not-listable")
            return
        }

        let stream = DirectoryStream(url: url) { [weak self] changed in
            Task { await self?.handleEvent(folderID: folder.id, urls: changed) }
        }
        let state = FolderState(folder: folder, url: url, securityScoped: true, lastSeen: baseline, stream: stream)
        guard stream.start() else {
            release(state)
            postAccessLost(folder, reason: "watch-start-failed")
            return
        }
        folderStates[folder.id] = state
        // Access is confirmed readable: clear any access-lost notice we'd posted for this folder.
        resolveAccessLost(folder.id)
    }

    /// Post the access-lost notice and remember the folder, so the watcher can later clear
    /// exactly this notice once the folder recovers or leaves.
    private func postAccessLost(_ folder: WatchedFolder, reason: String) {
        guard notifiedFolders.insert(folder.id).inserted else { return }
        Self.log.error("watcher: post access-lost folder=\(folder.id, privacy: .public) reason=\(reason, privacy: .public)")
        onNotice?(.watchedFolderAccessLost(folderID: folder.id, folderDisplayName: folder.displayName))
    }

    /// Clear the outstanding access-lost notice for a folder, if one was posted. No-op otherwise,
    /// so a folder that never failed doesn't fire a spurious resolve.
    private func resolveAccessLost(_ folderID: UUID) {
        guard notifiedFolders.remove(folderID) != nil else { return }
        Self.log.info("watcher: resolve access-lost folder=\(folderID, privacy: .public)")
        onResolveNotice?(folderID)
    }

    /// The real (non-container) ~/Desktop, resolved via the password database so it works even
    /// under the App Sandbox where `NSHomeDirectory()` returns the container. Access still
    /// requires a grant in the sandboxed build; this only resolves the path to watch.
    public static func realHomeDesktopURL() -> URL {
        let home: String
        if let pw = getpwuid(getuid()) {
            home = String(cString: pw.pointee.pw_dir)
        } else {
            home = NSHomeDirectory()
        }
        return URL(fileURLWithPath: home, isDirectory: true).appendingPathComponent("Desktop", isDirectory: true)
    }

    internal func handleEvent(folderID: UUID, urls: [URL]) async {
        guard !isPaused, let epoch = coordinator.activeEpoch,
              let listing = refresh(folderID), var state = folderStates[folderID] else { return }
        let generation = state.generation
        // A directory notification often arrives just once, when a movie file is
        // created. Keep observing changing revisions under the original consent.
        // Sample all pending paths together so a long recording cannot delay an image.
        var probes: [String: PendingFile] = [:]
        for (path, stamp) in listing where state.lastSeen[path] != stamp && !state.pending.contains(path) {
            probes[path] = PendingFile(stamp: stamp)
        }
        guard !probes.isEmpty else { return }
        state.pending.formUnion(probes.keys)
        folderStates[folderID] = state
        defer {
            if isActive(folderID, generation) { folderStates[folderID]?.pending.subtract(probes.keys) }
        }

        while !probes.isEmpty {
            do { try await stabilizationWait() } catch { return }
            for path in Array(probes.keys) {
                guard !Task.isCancelled, coordinator.isCurrent(epoch), isActive(folderID, generation),
                      let directory = state.directory, FileIdentity.directory(at: state.url) == directory else { return }
                let url = URL(fileURLWithPath: path)
                let video = Self.videoExtensions.contains(url.pathExtension.lowercased())
                if let stamp = FileStamp.read(path), var probe = probes[path] {
                    guard probe.isSettled(at: stamp, video: video) else {
                        probes[path] = probe
                        continue
                    }
                    if stamp.size > 0 {
                        let delivered = await ingest(fileURL: url, folder: state.folder,
                                                     generation: generation, stamp: stamp, epoch: epoch)
                        guard !Task.isCancelled, coordinator.isCurrent(epoch), isActive(folderID, generation),
                              FileIdentity.directory(at: state.url) == directory else { return }
                        if delivered { folderStates[folderID]?.lastSeen[path] = stamp }
                        // A directory event may have arrived while this path was still pending.
                        // Don't lose a replacement that raced the read or store transaction.
                        if let newer = FileStamp.read(path), newer != stamp {
                            probes[path] = PendingFile(stamp: newer)
                            continue
                        }
                    }
                }
                folderStates[folderID]?.pending.remove(path)
                probes.removeValue(forKey: path)
            }
        }
    }

    private func isActive(_ id: UUID, _ generation: UUID) -> Bool {
        !isPaused && folderStates[id]?.generation == generation
    }

    /// Test seam. Drains a single event cycle on demand.
    internal func pumpForTesting(folderID: UUID) async {
        await handleEvent(folderID: folderID, urls: [])
    }

    /// fix-22: pure read-decision from a file's ATTRIBUTE size (no I/O), so `ingest` can reject
    /// an oversized file before ever calling `Data(contentsOf:)`. The oversize check downstream is
    /// a strict `>`, so a file exactly at the cap is in bounds and may be read.
    static func shouldReadBytes(forAttributeSize size: Int, maxImageBytes: Int) -> Bool {
        size <= maxImageBytes
    }

    private struct PendingFile {
        var stamp: FileStamp
        var unchanged = 0

        mutating func isSettled(at next: FileStamp, video: Bool) -> Bool {
            unchanged = stamp == next ? unchanged + 1 : 0
            stamp = next
            // A zero-byte placeholder has no media. Give it the existing grace
            // period. A growing file restarts the quiet interval on each write.
            if next.size == 0 { return unchanged >= 8 }
            return unchanged >= (video ? 4 : 1)
        }
    }

    static func awaitStableSize(at url: URL) async -> Bool {
        guard let stamp = FileStamp.read(url.path) else { return false }
        var pending = PendingFile(stamp: stamp)
        let video = videoExtensions.contains(url.pathExtension.lowercased())
        while !Task.isCancelled {
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return false }
            guard let next = FileStamp.read(url.path) else { return false }
            if pending.isSettled(at: next, video: video) { return next.size > 0 }
        }
        return false
    }

    private func ingest(
        fileURL: URL, folder: WatchedFolder, generation: UUID, stamp: FileStamp, epoch: UUID
    ) async -> Bool {
        guard isActive(folder.id, generation), coordinator.isCurrent(epoch) else { return false }
        let isVideo = Self.videoExtensions.contains(fileURL.pathExtension.lowercased())
        let (sourceBundleID, sourceAppName) = await attribution(for: fileURL, isVideo: isVideo)
        guard isActive(folder.id, generation), coordinator.isCurrent(epoch),
              refresh(folder.id)?[fileURL.path] == stamp, let state = folderStates[folder.id],
              state.generation == generation, let directory = state.directory else { return false }

        let decision = await coordinator.watchedMediaAdmission(
            source: sourceBundleID, size: stamp.size, isVideo: isVideo, epoch: epoch
        )
        guard isActive(folder.id, generation), coordinator.isCurrent(epoch) else { return false }
        let limit: Int
        switch decision {
        case .skip: return true
        case .retry: return false
        case .reference:
            guard FileIdentity.directory(at: state.url) == directory,
                  let (revision, availability) = try? FileResolver.inspect(fileURL), availability == .available,
                  FileIdentity.directory(at: state.url) == directory,
                  FileStamp.read(fileURL.path) == stamp, revision.inode == stamp.identity.inode,
                  revision.size == stamp.size, revision.modified == stamp.seconds,
                  revision.modifiedNanos == stamp.nanoseconds else { return false }
            return await deliver(
                [PasteboardUTI.fileURL: Data(fileURL.absoluteString.utf8)], fileURL: fileURL,
                folder: folder, generation: generation, epoch: epoch, sourceBundleID: sourceBundleID,
                sourceAppName: sourceAppName, watchedRevision: revision
            )
        case .inline(let budget): limit = budget
        }
        guard Self.shouldReadBytes(forAttributeSize: stamp.size, maxImageBytes: limit) else {
            onNotice?(.oversizedWatchedImage(limitBytes: limit))
            return true
        }

        // Pin both descriptors so a rename or symlink swap cannot redirect a read outside the grant.
        let dir = open(state.url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard dir >= 0 else {
            postAccessLost(folder, reason: "open-failed")
            return false
        }
        defer { close(dir) }
        var info = stat()
        guard fstat(dir, &info) == 0, FileIdentity(info) == directory else { return false }
        let fd = openat(dir, fileURL.lastPathComponent, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return false }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        guard fstat(fd, &info) == 0, FileStamp(info) == stamp, coordinator.isCurrent(epoch),
              let data = try? readFile(file, stamp.size), data.count == stamp.size,
              fstat(fd, &info) == 0, FileStamp(info) == stamp,
              FileIdentity.directory(at: state.url) == directory, FileStamp.read(fileURL.path) == stamp,
              coordinator.isCurrent(epoch) else { return false }
        let uti = Self.uti(forExtension: fileURL.pathExtension.lowercased())
        guard ImageBudget.matchesFileType(uti, data: data) else { return false }
        return await deliver([uti: data], fileURL: fileURL, folder: folder, generation: generation,
                             epoch: epoch, sourceBundleID: sourceBundleID, sourceAppName: sourceAppName)
    }

    private func deliver(
        _ payload: [String: Data], fileURL: URL, folder: WatchedFolder, generation: UUID, epoch: UUID,
        sourceBundleID: String?, sourceAppName: String?, watchedRevision: FileRevision? = nil
    ) async -> Bool {
        guard isActive(folder.id, generation), coordinator.isCurrent(epoch) else { return false }
        let snapshot = InMemoryPasteboardSnapshot(changeCount: nextChangeCount(), payload: payload)
        appLog?.info("folder-access", "Detected new media in a watched folder")
        let delivery = Task { [coordinator] in
            let outcome = await coordinator.process(
                snapshot: snapshot, sourceBundleID: sourceBundleID, sourceAppName: sourceAppName,
                suggestedName: fileURL.lastPathComponent, gateClipboardImages: false, expectedEpoch: epoch,
                watchedRevision: watchedRevision
            )
            switch outcome {
            case .committed, .skipped: return true
            case .retry: return false
            }
        }
        folderStates[folder.id]?.deliveries[fileURL.path] = delivery
        let processed = await delivery.value
        if isActive(folder.id, generation) {
            folderStates[folder.id]?.deliveries[fileURL.path] = nil
        }
        return processed
    }

    private func attribution(for fileURL: URL, isVideo: Bool) async -> (String?, String?) {
        let fallback = (isVideo ? WatcherSource.folder : .screenshots).rawValue
        if let bundle = Self.extendedAttribute(name: "com.apple.metadata:kMDItemCFBundleIdentifier", at: fileURL) {
            let resolved = await Self.appName(forBundleID: bundle)
            return (bundle, resolved ?? fallback)
        }
        return (Self.placeholderBundleID, fallback)
    }

    /// Launch Services lookup. Returns the localized app name (e.g. `Slack`) for a known
    /// bundle ID, or nil if the system has no app registered for it.
    @MainActor
    private static func appName(forBundleID bundleID: String) -> String? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        let display = FileManager.default.displayName(atPath: url.path)
        return display.isEmpty ? nil : display
    }

    private func nextChangeCount() -> Int {
        monotonicChangeCount += 1
        return monotonicChangeCount
    }

    private static func listMedia(at url: URL, media: Set<WatchedMedia>) -> [String: FileStamp]? {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: url.path) else { return nil }
        var result: [String: FileStamp] = [:]
        for name in entries where !name.hasPrefix(".") {
            let ext = (name as NSString).pathExtension.lowercased()
            let image = media.contains(.images) && imageExtensions.contains(ext)
            guard image || (media.contains(.videos) && videoExtensions.contains(ext)) else { continue }
            let file = url.appendingPathComponent(name, isDirectory: false)
            guard image || PasteboardUTI.fileType(for: file) == .video else { continue }
            result[file.path] = FileStamp.read(file.path)
        }
        return result
    }

    public static func uti(forExtension ext: String) -> String {
        switch ext.lowercased() {
        case "png":         return "public.png"
        case "jpg", "jpeg": return "public.jpeg"
        case "heic":        return "public.heic"
        case "tiff", "tif": return "public.tiff"
        case "gif":         return "com.compuserve.gif"
        default:            return "public.image"
        }
    }

    private static func extendedAttribute(name: String, at url: URL) -> String? {
        let bufSize = getxattr(url.path, name, nil, 0, 0, XATTR_NOFOLLOW)
        guard bufSize > 0, bufSize <= 4096 else { return nil }
        var buf = [UInt8](repeating: 0, count: bufSize)
        let read = getxattr(url.path, name, &buf, bufSize, 0, XATTR_NOFOLLOW)
        guard read > 0 else { return nil }
        let data = Data(buf.prefix(read))
        // Spotlight `com.apple.metadata:*` xattrs are bplist-wrapped. If the data sniffs
        // as a bplist, only the parsed value counts; a fall-through UTF-8 decode of the
        // bplist bytes would yield "bplist00…" garbage and become a bogus bundle ID.
        if data.starts(with: [0x62, 0x70, 0x6C, 0x69, 0x73, 0x74]) { // "bplist"
            guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) else {
                return nil
            }
            if let s = plist as? String { return s }
            if let arr = plist as? [String], let first = arr.first { return first }
            return nil
        }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: CharacterSet(charactersIn: "\0"))
    }
}

private struct FileIdentity: Equatable, Sendable {
    let device: dev_t
    let inode: ino_t

    init(_ info: stat) {
        device = info.st_dev
        inode = info.st_ino
    }

    static func directory(at url: URL) -> Self? {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR else { return nil }
        return Self(info)
    }
}

private struct FileStamp: Equatable, Sendable {
    let identity: FileIdentity
    let size: Int
    let seconds: Int
    let nanoseconds: Int

    init?(_ info: stat) {
        guard info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1, info.st_size >= 0 else { return nil }
        identity = FileIdentity(info)
        size = Int(info.st_size)
        seconds = info.st_mtimespec.tv_sec
        nanoseconds = info.st_mtimespec.tv_nsec
    }

    static func read(_ path: String) -> Self? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        return Self(info)
    }
}

private struct FolderState {
    let folder: WatchedFolder
    let url: URL
    let securityScoped: Bool
    var lastSeen: [String: FileStamp]
    let stream: DirectoryStream?
    let directory: FileIdentity?
    var pending: Set<String> = []
    var deliveries: [String: Task<Bool, Never>] = [:]
    var generation = UUID()
    var needsRebaseline = false

    mutating func invalidatePending() {
        for task in deliveries.values { task.cancel() }
        deliveries.removeAll()
        pending.removeAll()
        generation = UUID()
        needsRebaseline = true
    }

    init(folder: WatchedFolder, url: URL, securityScoped: Bool, lastSeen: [String: FileStamp], stream: DirectoryStream?) {
        self.folder = folder
        self.url = url
        self.securityScoped = securityScoped
        self.lastSeen = lastSeen
        self.stream = stream
        directory = FileIdentity.directory(at: url)
    }
}

private final class DirectoryStream {
    private let url: URL
    private let onChange: @Sendable ([URL]) -> Void
    private var source: DispatchSourceFileSystemObject?

    init(url: URL, onChange: @escaping @Sendable ([URL]) -> Void) {
        self.url = url
        self.onChange = onChange
    }

    func start() -> Bool {
        let fd = open(url.path, O_EVTONLY | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else { return false }
        let queue = DispatchQueue(label: "ai.copyfrost.screenshot-watcher")
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .extend, .delete, .rename, .attrib, .revoke], queue: queue)
        let captured = url
        src.setEventHandler { [onChange] in
            onChange([captured])
        }
        src.setCancelHandler { [fd] in
            close(fd)
        }
        source = src
        src.resume()
        return true
    }

    func invalidate() {
        source?.cancel()
        source = nil
    }
}
#endif
