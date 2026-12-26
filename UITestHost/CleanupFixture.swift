// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import CopyFrostCore
import CopyFrostUI
import CryptoKit
import SwiftUI

@MainActor
enum CleanupFixture {
    private struct Sample {
        let type: PrimaryType
        let text: String
        let app: String
        let minutes: Int
        let pinned: Bool
        let file: String?

        init(_ type: PrimaryType, _ text: String, _ app: String, _ minutes: Int,
             pinned: Bool = false, file: String? = nil) {
            self.type = type
            self.text = text
            self.app = app
            self.minutes = minutes
            self.pinned = pinned
            self.file = file
        }
    }

    private static let samples: [Sample] = [
        .init(.text, "Revision notes", "Notes", 3),
        .init(.credential, "Hidden fixture A", "Hidden fixture source", 5),
        .init(.personalInfo, "Hidden fixture B", "Hidden fixture source", 7, file: "Hidden fixture.txt"),
        .init(.text, "Studio brief", "Pages", 15, pinned: true),
        .init(.link, "https://example.invalid/coastlines", "Safari", 25, pinned: true),
        .init(.text, "Review Chapter 2 before Friday.", "Notes", 2 * 1440),
        .init(.text, "Send the proof to the editor", "Mail", 3 * 1440),
        .init(.data, "title: Coastlines", "TextEdit", 4 * 1440),
        .init(.link, "https://example.invalid/harbor", "Safari", 6 * 1440),
        .init(.text, "Review the draft before sending it.", "Notes", 9 * 1440),
        .init(.color, "#854DCC", "Design", 10 * 1440),
        .init(.text, "Print checklist", "Pages", 12 * 1440),
        .init(.code, "let edition = 2", "Xcode", 14 * 1440),
        .init(.text, "Cover options", "Mail", 18 * 1440),
        .init(.data, "format: paperback", "TextEdit", 24 * 1440),
        .init(.text, "Review final captions for the harbor video.", "Notes", 32 * 1440),
        .init(.text, "Evening sail", "Pages", 33 * 1440),
        .init(.text, "Forest walk", "Pages", 39 * 1440),
        .init(.file, "Release notes", "Finder", 42 * 1440, file: "Release notes.txt"),
        .init(.text, "Harbor map", "Mail", 55 * 1440),
        .init(.color, "#0A84FF", "Design", 62 * 1440),
        .init(.data, "item,count\nPencil,12", "Numbers", 75 * 1440, file: "Inventory.csv"),
        .init(.code, "let copies = 12", "Xcode", 81 * 1440),
        .init(.link, "https://example.invalid/journal", "Safari", 90 * 1440),
        .init(.text, "First edition", "Pages", 120 * 1440)
    ]

    /// Records on their own in-memory store. `expected` are the two that the review test deletes.
    static func seed(_ store: ClipStore, crypto: CryptoBox) async throws -> (ids: Set<UUID>, expected: Set<UUID>) {
        let now = Date()
        var ids = Set<UUID>()
        var expected = Set<UUID>()
        for sample in samples {
            let bytes = Data(sample.text.utf8)
            let item = ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: sample.type, sourceAppName: sample.app,
                capturedAt: now.addingTimeInterval(-60 * Double(sample.minutes)), pinned: sample.pinned,
                byteSize: bytes.count, contentHash: crypto.mac(bytes),
                encryption: .init(keyID: crypto.keyID), fileName: sample.file
            )
            try await store.insert(item)
            ids.insert(item.id)
            if sample.app == "Notes" && (sample.text.hasPrefix("Review Chapter") || sample.text.hasPrefix("Review final")) {
                expected.insert(item.id)
            }
        }
        return (ids, expected)
    }

    /// Refuses every challenge, like a user who cancels the macOS prompt.
    private struct RefusingGate: AuthGating {
        func authenticate(reason: String) async -> Bool { false }
    }

    static func controller(_ store: ClipStore, settings: AppSettings, blocked: @escaping @MainActor () -> Bool,
                           onCommitted: @escaping @MainActor (HistoryCleanupReceipt) -> Void = { _ in }) -> HistoryCleanupController {
        HistoryCleanupController(host: .init(
            store: { store },
            permission: {
                guard Guest.isEnabled, !blocked() else { return nil }
                return { true }
            },
            settings: { settings }, gate: RefusingGate(), onCommitted: onCommitted
        ))
    }

    static func window() async throws -> NSWindow {
        guard Guest.isEnabled, Bundle.main.bundleIdentifier == Guest.hostID else {
            throw FixtureConfiguration.Failure.invalidLaunch
        }
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
        let (original, pair) = try await seed(store, crypto: crypto)
        guard original.count == 25, pair.count == 2, try await storedIDs(query) == original else {
            throw FixtureConfiguration.Failure.inconsistentSeed
        }

        let settings = try FixtureConfiguration().settings
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .resizable],
                              backing: .buffered, defer: false)
        window.identifier = NSUserInterfaceItemIdentifier("fixture.cleanup")
        window.setAccessibilityIdentifier("fixture.cleanup")
        window.isReleasedWhenClosed = false
        let controller = controller(store, settings: settings, blocked: { false }) { [weak window] receipt in
            let remaining = original.subtracting(pair)
            Task { @MainActor [weak window] in
                guard let window else { return }
                guard receipt.removedIDs.count == pair.count, Set(receipt.removedIDs) == pair,
                      receipt.remainingCount == remaining.count, (try? await storedIDs(query)) == remaining else {
                    window.setAccessibilityIdentifier("fixture.cleanup.failed")
                    return
                }
                window.setAccessibilityIdentifier("fixture.cleanup.verified.23")
            }
        }
        UserDefaults.standard.set(SettingsSection.cleanup.rawValue, forKey: SettingsSection.selectionDefaultsKey)
        let hosting = NSHostingController(rootView: SettingsView(settings: .constant(settings), cleanup: controller,
                                                                 savesCopies: true))
        hosting.sizingOptions = [.minSize, .maxSize]
        window.contentViewController = hosting
        window.setContentSize(NSSize(width: SettingsLayout.windowIdealWidth, height: SettingsLayout.windowIdealHeight))
        ScreenCaptureExclusion.apply(to: window)
        window.center()
        return window
    }

    private static func storedIDs(_ query: HistoryQuery) async throws -> Set<UUID> {
        let rows = try await query.recent(limit: 26, includePreviews: false)
        return Set(rows.map(\.id))
    }
}
#endif
