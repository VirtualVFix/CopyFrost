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
    private var alert: NSAlert?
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
                        ? "Restore the original in Finder before saving. Its reference stays in History."
                        : "Reconnect the drive or locate the same original. A different file cannot replace it."
                    if ask("Original file unavailable", message, choices: ["Locate original…"]) == 1,
                       token == current, !Task.isCancelled {
                        locateOriginal(row.id, revision)
                    }
                } else if failure != .cancelled {
                    _ = ask("Couldn’t save the file", Self.message(for: failure), cancel: "Done")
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
        if let alert, NSApp.modalWindow === alert.window { NSApp.abortModal() }
        alert = nil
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
            guard ask("Default folder unavailable", "Choose another folder for this copy. Your default will stay the same.",
                      choices: ["Choose folder…"]) == 1, !Task.isCancelled,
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
            if source.isProtected { panel.prompt = "Continue…" }
            // The panel holds its buttons' target weakly.
            guard let destination = withExtendedLifetime(options, { pick(panel) }) else { return nil }
            format = options.format
            base = HistoryExportOptions.removingSuffix(format.fileExtension, from: destination.lastPathComponent)
            folder = destination.deletingLastPathComponent()
            do {
                try await HistoryExportWriter.write(source, format: format, to: destination, collision: { [weak self] in
                    self?.collisionChoice() ?? .cancel
                }, confirmUnprotected: { [weak self] in
                    self?.ask("Save an unprotected copy?",
                              "Anyone with access to this file can read it. Locking CopyFrost or expiring the record won’t remove the file.",
                              choices: ["Save unprotected copy"]) == 1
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
                    let choice = ask("Couldn’t save the file", Self.message(for: failure),
                                     choices: ["Choose folder…", "Try again"])
                    guard choice > 0 else { return nil }
                    if choice == 1 {
                        guard !Task.isCancelled, let chosen = chooseFolder() else { return nil }
                        folder = chosen
                    }
                case .destinationChanged, .sourceDestination, .invalidName:
                    guard ask("Couldn’t save the file", Self.message(for: failure), choices: ["Try again"]) == 1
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
        panel.prompt = "Choose folder"
        CopyFrostAppearance.prepare(panel)
        return pick(panel)
    }

    private func collisionChoice() -> HistoryExportCollision {
        switch ask("File already exists", "Keep Both suggests a numbered copy. Replace overwrites the existing file.",
                   choices: ["Keep Both", "Replace"], removing: "Replace") {
        case 1: return .keepBoth
        case 2: return .replace
        default: return .cancel
        }
    }

    /// The chosen button, counted from Cancel at 0.
    private func ask(_ title: String, _ detail: String, cancel: String = "Cancel", choices: [String] = [],
                     removing: String? = nil) -> Int {
        guard !Task.isCancelled else { return -1 }
        let prompt = NSAlert.question(title, detail, cancel: cancel, choices: choices, removing: removing)
        alert = prompt
        defer { if alert === prompt { alert = nil } }
        let result = prompt.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        return Task.isCancelled ? -1 : result
    }

    private func showProgress(_ fraction: Double) {
        if indicator == nil {
            guard fraction < 1 else { return }
            let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 92),
                                 styleMask: [.titled], backing: .buffered, defer: false)
            window.title = "Saving a copy"
            window.isReleasedWhenClosed = false
            CopyFrostAppearance.prepare(window)
            let bar = NSProgressIndicator(frame: NSRect(x: 20, y: 54, width: 300, height: 16))
            bar.isIndeterminate = false
            bar.maxValue = 1
            bar.setAccessibilityLabel("File copy progress")
            let button = NSButton(title: "Cancel", target: self, action: #selector(cancel))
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
        case .unavailable: "The item expired or changed. Select it again in History."
        case .originalUnavailable: "Restore or reconnect the original file. A changed file must be copied again."
        case .unsupported: "This format is unavailable. Choose a different representation."
        case .invalidName: "Use a shorter name without slashes or colons and keep the selected extension."
        case .sourceDestination: "Choose a different name or location to protect the original."
        case .destinationChanged, .collision: "The destination changed. Review it again before saving."
        case .destinationUnavailable: "Choose a writable folder or restore access to this destination."
        case .insufficientSpace: "There isn’t enough space. Choose another destination or free some space."
        case .cancelled: "Save cancelled."
        }
    }
}
