// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CopyFrostCore

@MainActor
public final class HistoryExportPanel: NSObject {
    private var operation: Task<Void, Never>?
    private var onFinish: (@MainActor (URL?) -> Void)?
    private var token = UUID()
    private var picker: NSSavePanel?
    private let questions = ContentDialog()
    private var progressPanel: NSPanel?
    private var indicator: NSProgressIndicator?

    private var leavesForSettings = false
    /// Replaced by tests, which cannot run a modal panel.
    var runPanel: @MainActor (NSSavePanel) -> NSApplication.ModalResponse = { $0.runModal() }

    public var isPresenting: Bool { operation != nil }

    public func present(
        row: HistoryRow, query: HistoryQuery, defaultFolder: URL?,
        textFormat: HistoryExportTextFormat, access: HistoryExportAccess,
        content: HistoryExportContent = .record,
        locateOriginal: @escaping @MainActor (UUID, UUID) -> Void,
        openSettings: @escaping @MainActor () -> Void,
        completion: @escaping @MainActor (URL?) -> Void = { _ in }
    ) {
        cancel()
        onFinish = completion
        let current = token
        operation = Task { [weak self] in
            guard let self, token == current, !Task.isCancelled else { return }
            var saved: URL?
            var toSettings = false
            defer {
                if token == current {
                    closeProgress()
                    operation = nil
                    let finish = onFinish
                    onFinish = nil
                    finish?(saved)
                    if toSettings { openSettings() }
                }
            }
            do {
                let source = try await HistoryExportSource.prepare(
                    row: row, query: query, access: access, content: content
                )
                guard token == current, !Task.isCancelled else { return }
                try source.checkAccess()
                saved = try await save(source, defaultFolder: defaultFolder, textFormat: textFormat)
                // Checked before the caller ends this selection: a lock or masking keeps Settings closed.
                if leavesForSettings, token == current { toSettings = (try? source.checkAccess()) != nil }
            } catch {
                guard token == current, !Task.isCancelled, let revision = row.revision else { return }
                let failure = error as? HistoryExportError ?? .unavailable
                if failure == .originalUnavailable, !row.isProtected, row.isProxy {
                    let message = row.fileAvailability == .inBin
                        ? String(localized: "Restore the original in Finder before saving. Its reference stays in History.")
                        : String(localized: "Reconnect the drive or locate the same original. A different file cannot replace it.")
                    if await ask(String(localized: "Original file unavailable"), message,
                                 choices: [String(localized: "Locate original…")]) == 1,
                       token == current, !Task.isCancelled {
                        locateOriginal(row.id, revision)
                    }
                } else if failure != .cancelled {
                    _ = await ask(String(localized: "Couldn’t save the file"), Self.message(for: failure),
                                  cancel: String(localized: "Done"))
                }
            }
        }
    }

    /// The owner also revokes the selection ticket on lock, masking, dismissal or a new selection.
    @objc public func cancel() {
        token = UUID()
        leavesForSettings = false
        operation?.cancel()
        operation = nil
        picker?.cancel(nil)
        picker = nil
        questions.cancel()
        closeProgress()
        let finish = onFinish
        onFinish = nil
        finish?(nil)
    }

    /// The written file, or nil when the user gave up.
    private func save(
        _ source: HistoryExportSource, defaultFolder: URL?, textFormat: HistoryExportTextFormat
    ) async throws -> URL? {
        let scoped = defaultFolder?.startAccessingSecurityScopedResource() == true
        defer { if scoped { defaultFolder?.stopAccessingSecurityScopedResource() } }
        var folder = defaultFolder
        var usableDefault = defaultFolder
        if let url = defaultFolder, !Self.availableDirectory(url) {
            guard await ask(String(localized: "Default folder unavailable"),
                            String(localized: "Choose another folder for this copy. Your default will stay the same."),
                            choices: [String(localized: "Choose folder…")]) == 1, !Task.isCancelled,
                  let chosen = chooseFolder() else { return nil }
            folder = chosen
            usableDefault = nil
        }
        var format = source.preferredFormat(textFormat)
        var base = source.suggestedBase
        while !Task.isCancelled {
            try source.checkAccess()
            let panel = HistoryExportOptions.makePanel()
            let options = HistoryExportOptions(
                panel: panel, source: source, selected: format, defaultFolder: usableDefault,
                onOpenSettings: { [weak self, weak panel] in
                    self?.leavesForSettings = true
                    panel?.cancel(nil)
                }
            )
            panel.nameFieldStringValue = try format.filename(base: base)
            if let folder { panel.directoryURL = folder }
            if source.isProtected { panel.prompt = String(localized: "Continue…") }
            // The panel holds its buttons' target weakly.
            guard let destination = withExtendedLifetime(options, { pick(panel) }) else { return nil }
            format = options.format
            base = HistoryExportOptions.removingSuffix(format.fileExtension, from: destination.lastPathComponent)
            folder = destination.deletingLastPathComponent()
            do {
                try await HistoryExportWriter.write(source, format: format, to: destination, collision: { [weak self] in
                    await self?.collisionChoice() ?? .cancel
                }, confirmUnprotected: { [weak self] in
                    await self?.ask(String(localized: "Save an unprotected copy?"),
                              String(localized: "Anyone with access to this file can read it. Locking CopyFrost or expiring the record won’t remove the file."),
                              choices: [String(localized: "Save unprotected copy")]) == 1
                }, progress: { [weak self] fraction in
                    guard !Task.isCancelled else { return }
                    self?.showProgress(fraction)
                })
                return destination
            } catch let failure as HistoryExportError {
                guard !Task.isCancelled else { return nil }
                closeProgress()
                switch failure {
                case .cancelled: return nil
                case .collision:
                    // Keep Both needs a grant for the new URL, even if the directory is unchanged.
                    base = Self.nextBase(base)
                case .destinationUnavailable, .insufficientSpace:
                    let choice = await ask(String(localized: "Couldn’t save the file"), Self.message(for: failure),
                                           choices: [String(localized: "Choose folder…"), String(localized: "Try again")])
                    guard choice > 0 else { return nil }
                    if choice == 1 {
                        guard !Task.isCancelled, let chosen = chooseFolder() else { return nil }
                        folder = chosen
                    }
                case .destinationChanged, .sourceDestination, .invalidName:
                    guard await ask(String(localized: "Couldn’t save the file"), Self.message(for: failure),
                                    choices: [String(localized: "Try again")]) == 1
                    else { return nil }
                    if failure == .invalidName { base = source.suggestedBase }
                default: throw failure
                }
            }
        }
        return nil
    }

    private static func availableDirectory(_ url: URL) -> Bool {
        guard url.isFileURL, url.host?.isEmpty != false else { return false }
        let manager = FileManager.default
        var directory: ObjCBool = false
        return manager.fileExists(atPath: url.path, isDirectory: &directory) && directory.boolValue &&
            manager.isReadableFile(atPath: url.path)
    }

    static func nextBase(_ base: String) -> String {
        if let space = base.lastIndex(of: " "), let number = Int(base[base.index(after: space)...]),
           number >= 2 && number < Int.max {
            return String(base[..<space]) + " \(number + 1)"
        }
        return base + " 2"
    }

    private func pick(_ panel: NSSavePanel) -> URL? {
        guard !Task.isCancelled else { return nil }
        picker = panel
        defer { if picker === panel { picker = nil } }
        guard runPanel(panel) == .OK, !Task.isCancelled else { return nil }
        return panel.url
    }

    private func chooseFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = String(localized: "Choose folder")
        CopyFrostAppearance.prepare(panel)
        return pick(panel)
    }

    private func collisionChoice() async -> HistoryExportCollision {
        let replace = String(localized: "Replace")
        switch await ask(String(localized: "File already exists"),
                         String(localized: "Keep Both suggests a numbered copy. Replace overwrites the existing file."),
                         choices: [String(localized: "Keep Both"), replace], removing: replace) {
        case 1: return .keepBoth
        case 2: return .replace
        default: return .cancel
        }
    }

    /// The chosen button, counted from Cancel at 0. Negative when a lock, masking or dismissal closed the question.
    private func ask(_ title: String, _ detail: String, cancel: String = String(localized: "Cancel"), choices: [String] = [],
                     removing: String? = nil) async -> Int {
        let answer = await questions.run(.question(title, detail, cancel: cancel, choices: choices, removing: removing))
        return Task.isCancelled ? -1 : answer.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
    }

    private func showProgress(_ fraction: Double) {
        if indicator == nil {
            guard fraction < 1 else { return }
            let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 92),
                                 styleMask: [.titled], backing: .buffered, defer: false)
            window.title = String(localized: "Saving a copy")
            window.isReleasedWhenClosed = false
            CopyFrostAppearance.prepare(window)
            let bar = NSProgressIndicator(frame: NSRect(x: 20, y: 54, width: 300, height: 16))
            bar.isIndeterminate = false
            bar.maxValue = 1
            bar.setAccessibilityLabel(String(localized: "File copy progress"))
            let button = NSButton(title: String(localized: "Cancel"), target: self, action: #selector(cancel))
            button.frame = NSRect(x: 235, y: 12, width: 90, height: 32)
            button.keyEquivalent = "\u{1b}"
            window.contentView?.addSubview(bar)
            window.contentView?.addSubview(button)
            window.center()
            window.orderFront(nil)
            indicator = bar
            progressPanel = window
        }
        indicator?.doubleValue = fraction
    }

    private func closeProgress() {
        progressPanel?.close()
        progressPanel = nil
        indicator = nil
    }

    public static func message(for failure: HistoryExportError) -> String {
        switch failure {
        case .unavailable: String(localized: "The item expired or changed. Select it again in History.")
        case .originalUnavailable:
            String(localized: "Restore or reconnect the original file. A changed file must be copied again.")
        case .unsupported: String(localized: "This format is unavailable. Choose a different representation.")
        case .invalidName:
            String(localized: "Use a shorter name without slashes or colons and keep the selected extension.")
        case .sourceDestination: String(localized: "Choose a different name or location to protect the original.")
        case .destinationChanged, .collision:
            String(localized: "The destination changed. Review it again before saving.")
        case .destinationUnavailable:
            String(localized: "Choose a writable folder or restore access to this destination.")
        case .insufficientSpace:
            String(localized: "There isn’t enough space. Choose another destination or free some space.")
        case .cancelled: String(localized: "Save cancelled.")
        }
    }
}
