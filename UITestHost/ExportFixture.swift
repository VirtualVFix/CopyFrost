// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import CopyFrostCore
import CopyFrostUI
import CryptoKit
import Darwin
import os

@MainActor
final class ExportFixture: NSViewController {
    private struct Gate: AuthGating {
        let approved: Bool
        let calls = OSAllocatedUnfairLock(initialState: 0)

        func authenticate(reason: String) async -> Bool {
            let first = calls.withLock { count in
                count += 1
                return count == 1
            }
            return first && approved
        }
    }

    private let presenter = HistoryExportPanel()
    private let query: HistoryQuery
    private let textRow: HistoryRow
    private let protectedRow: HistoryRow
    private let approval = NSButton(checkboxWithTitle: "Allow the next protected export", target: nil, action: nil)
    private let status = NSTextField(labelWithString: "Ready")
    private var selection: UUID?
    private var commitAttempted = false

    static func window() async throws -> NSWindow {
        guard Guest.isEnabled, Bundle.main.bundleIdentifier == Guest.hostID else {
            throw FixtureConfiguration.Failure.invalidLaunch
        }
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)

        func seed(_ sample: String, protected: Bool) async throws -> HistoryRow {
            let bytes = Data(sample.utf8)
            let item = ClipItem(
                contentRefs: [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: protected ? .credential : .text, redacted: protected,
                byteSize: bytes.count, contentHash: crypto.mac(bytes), encryption: EncryptionMetadata(keyID: crypto.keyID)
            )
            try await store.insert(item)
            guard let row = try await query.deliveryRow(for: item.id),
                  row.revision != nil, row.hasPlainText, row.isAvailable, row.isProtected == protected else {
                throw FixtureConfiguration.Failure.inconsistentSeed
            }
            return row
        }

        let text = try await seed("Studio notes\nReview the cover layout.", protected: false)
        let secret = try await seed("Synthetic protected example", protected: true)
        let fixture = ExportFixture(query: query, text: text, secret: secret)
        let window = NSWindow(contentViewController: fixture)
        window.setContentSize(fixture.view.frame.size)
        window.title = "Save to File"
        window.setAccessibilityIdentifier("fixture.export.window")
        window.isReleasedWhenClosed = false
        ScreenCaptureExclusion.apply(to: window)
        window.center()
        return window
    }

    private static let savedPanel = FileSavedPanel()

    /// The panel after a save, for pictures. The destination is made up and nothing is written.
    static func savedWindow(protected: Bool) -> NSWindow {
        let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        let summary = FileSavedSummary(destination: folder.appendingPathComponent("Studio notes.txt"),
                                       protected: protected)
        return savedPanel.show(summary, on: nil, again: {})
    }

    private init(query: HistoryQuery, text: HistoryRow, secret: HistoryRow) {
        self.query = query
        textRow = text
        protectedRow = secret
        super.init(nibName: nil, bundle: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(stop(_:)),
                                               name: NSApplication.willTerminateNotification, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { return nil }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 480, height: 242))
        let title = NSTextField(labelWithString: "Synthetic History")
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        let text = row("Studio notes", symbol: "doc.text", identifier: "fixture.export.text", action: #selector(openText))
        let secret = row("Protected item", symbol: "lock", identifier: "fixture.export.protected",
                         action: #selector(openProtected))
        approval.setAccessibilityIdentifier("fixture.export.allow")
        approval.state = .off
        status.textColor = .secondaryLabelColor
        status.setAccessibilityIdentifier("fixture.export.ready")
        let stack = NSStackView(views: [title, text, secret, approval, status])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            stack.centerYAnchor.constraint(equalTo: root.centerYAnchor),
            text.widthAnchor.constraint(equalTo: stack.widthAnchor),
            secret.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        view = root
    }

    private func row(_ name: String, symbol: String, identifier: String, action: Selector) -> NSStackView {
        let image = NSImageView()
        image.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        image.contentTintColor = .secondaryLabelColor
        let button = NSButton(title: "Save to File…", target: self, action: action)
        button.setAccessibilityLabel("Save \(name) to File")
        button.setAccessibilityIdentifier(identifier)
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return NSStackView(views: [image, NSTextField(labelWithString: name), spacer, button])
    }

    @objc private func openText() { present(textRow) }
    @objc private func openProtected() { present(protectedRow) }
    @objc private func stop(_ notification: Notification) { presenter.cancel() }

    private func report(_ state: String, _ message: String) {
        status.stringValue = message
        status.setAccessibilityIdentifier("fixture.export." + state)
    }

    private func present(_ row: HistoryRow) {
        guard Guest.isEnabled, Bundle.main.bundleIdentifier == Guest.hostID,
              !presenter.isPresenting, selection == nil, let revision = row.revision else { return }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("CopyFrost-Export-" + UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
        } catch {
            report("failed", "Temporary folder unavailable")
            return
        }

        let gate = Gate(approved: row.isProtected && approval.state == .on)
        if row.isProtected { approval.state = .off }
        let ticket = OSAllocatedUnfairLock(initialState: true)
        selection = row.id
        commitAttempted = false
        report("pending", "Reviewing a synthetic copy")
        let access = HistoryExportAccess.requiringAuthentication(
            id: row.id, revision: revision, gate: gate,
            ifCurrent: { ticket.withLock { $0 } },
            isSelected: { [weak self] in self?.selection == row.id },
            willCommit: { [weak self] _ in
                self?.commitAttempted = true
                return false
            }
        )
        presenter.present(
            row: row, query: query, defaultFolder: folder, textFormat: .matchContent, access: access,
            locateOriginal: { _, _ in ticket.withLock { $0 = false } },
            openSettings: { [weak self] in self?.report("settings", "Save options opens Settings") },
            completion: { [weak self] saved in
                let current = ticket.withLock { valid in
                    defer { valid = false }
                    return valid
                }
                // Remove only our empty directory. Any output is a failed safety check.
                let empty = rmdir(folder.path) == 0
                guard let self else { return }
                selection = nil
                guard current, empty, saved == nil, !commitAttempted,
                      gate.calls.withLock({ $0 }) == (row.isProtected ? 1 : 0) else {
                    report("failed", "Unexpected export result")
                    return
                }
                if row.isProtected && !gate.approved {
                    report("denied", "Authorization denied. No file saved.")
                } else {
                    report("cancelled", "Cancelled. No file saved.")
                }
            }
        )
    }
}
#endif
