// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import AppKit
import CryptoKit
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

/// Real modal loops. A timer ends a loop that a broken rule leaves open, so a failure can't hold the test run.
@MainActor
final class ContentDialogTests: XCTestCase {
    @MainActor
    private final class Rescue { var count = 0 }

    private let rescue = Rescue()
    private var timer: Timer?

    override func setUp() async throws {
        _ = NSApplication.shared
        let rescue = rescue
        let timer = Timer(timeInterval: 4, repeats: true) { _ in
            MainActor.assumeIsolated {
                guard NSApp.modalWindow != nil else { return }
                rescue.count += 1
                NSApp.stopModal(withCode: .alertSecondButtonReturn)
                if let wake = NSEvent.otherEvent(
                    with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                    context: nil, subtype: 0, data1: 0, data2: 0) { NSApp.postEvent(wake, atStart: true) }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    override func tearDown() async throws {
        timer?.invalidate()
        XCTAssertNil(NSApp.modalWindow)
    }

    private func question() -> NSAlert {
        let alert = NSAlert()
        alert.messageText = "Synthetic question"
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Continue")
        return alert
    }

    func testMainActorWorkGoesOnWhileADialogIsOpen() async {
        let dialog = ContentDialog(), alert = question()
        let answer = Task { await dialog.run(alert) }
        guard await reachedTestGate({ NSApp.modalWindow === alert.window }) else { return }
        // The expiry purge, the idle lock and the index wipe are tasks like this one.
        var purged = false
        let purge = Task {
            try? await Task.sleep(for: .milliseconds(20))
            purged = NSApp.modalWindow === alert.window
        }
        await purge.value
        XCTAssertTrue(purged)
        dialog.cancel()
        let response = await answer.value
        XCTAssertEqual(response, .cancel)
        XCTAssertEqual(rescue.count, 0)
    }

    func testCancelClosesAnAlertAndTheCallerGoesOn() async {
        let dialog = ContentDialog(), alert = question()
        let answer = Task { await dialog.run(alert) }
        guard await reachedTestGate({ NSApp.modalWindow === alert.window && alert.window.isVisible }) else { return }
        var locked = false
        dialog.cancel()
        locked = true
        XCTAssertTrue(locked)
        let response = await answer.value
        XCTAssertEqual(response, .cancel)
        XCTAssertFalse(alert.window.isVisible)
        XCTAssertEqual(rescue.count, 0)
    }

    func testCancelClosesAFilePicker() async {
        let dialog = ContentDialog(), panel = NSOpenPanel()
        panel.message = "Select synthetic-name.txt"
        let answer = Task { await dialog.run(panel) }
        guard await reachedTestGate({ panel.isVisible }) else { return }
        dialog.cancel()
        let response = await answer.value
        XCTAssertEqual(response, .cancel)
        XCTAssertFalse(panel.isVisible)
        XCTAssertEqual(rescue.count, 0)
    }

    func testCancellingTheTaskClosesTheDialog() async {
        let dialog = ContentDialog(), alert = question()
        let answer = Task { await dialog.run(alert) }
        guard await reachedTestGate({ NSApp.modalWindow === alert.window }) else { return }
        answer.cancel()
        let response = await answer.value
        XCTAssertEqual(response, .cancel)
        XCTAssertEqual(rescue.count, 0)
    }

    func testCancelReachesADialogBehindAnother() async {
        let dialog = ContentDialog(), behind = question(), front = question()
        let answer = Task { await dialog.run(behind) }
        guard await reachedTestGate({ NSApp.modalWindow === behind.window }) else { return }
        let failure = Task { await ContentDialog.modal { front.runModal() } }
        guard await reachedTestGate({ NSApp.modalWindow === front.window }) else { return }
        dialog.cancel()
        XCTAssertFalse(behind.window.isVisible, "The name is gone at once")
        XCTAssertTrue(NSApp.modalWindow === front.window)
        front.buttons[0].performClick(nil)
        let first = await failure.value
        XCTAssertEqual(first, .alertFirstButtonReturn)
        let response = await answer.value
        XCTAssertEqual(response, .cancel)
        XCTAssertEqual(rescue.count, 0)
    }

    func testAConfirmationThatMeetsALockIsACancel() async {
        let dialog = ContentDialog()
        let response = await dialog.run(ContentDialog.Dialog {}) {
            dialog.cancel()
            return .alertSecondButtonReturn
        }
        XCTAssertEqual(response, .cancel)
    }

    func testCancelBeforeTheDialogAppearsKeepsItClosed() async {
        let dialog = ContentDialog()
        var shown = false
        let entry = ContentDialog.Dialog {}
        entry.cancel()
        let response = await dialog.run(entry) { shown = true; return .OK }
        XCTAssertEqual(response, .cancel)
        XCTAssertFalse(shown)
    }

    func testAConfirmationReachesTheCallerAndACancelEndsWithItsDialog() async {
        let dialog = ContentDialog(), alert = question()
        dialog.cancel()
        let answer = Task { await dialog.run(alert) }
        guard await reachedTestGate({ NSApp.modalWindow === alert.window }) else { return }
        alert.buttons[1].performClick(nil)
        let response = await answer.value
        XCTAssertEqual(response, .alertSecondButtonReturn)
    }

    // MARK: - Save to File

    /// The questions that come up without an answer of the save panel, which has no URL until it is on screen.
    private enum ExportQuestion: String, CaseIterable {
        case defaultFolder = "Default folder unavailable"
        case expired = "Couldn’t save the file"
        case original = "Original file unavailable"
    }

    @MainActor
    private final class ExportRun {
        let folder: URL
        let presenter = HistoryExportPanel()
        var finished: [URL?] = []

        init() throws {
            folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("export-question-" + UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        }

        var files: [String] { (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] }
    }

    private struct ApprovingGate: AuthGating {
        func authenticate(reason: String) async -> Bool { true }
    }

    /// Starts a save that stops at `question`.
    private func export(stoppingAt question: ExportQuestion) async throws -> ExportRun {
        let run = try ExportRun()
        let folder = run.folder
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let query = HistoryQuery(dbQueue: store.dbQueue, crypto: crypto)
        let bytes = Data("Synthetic note".utf8)
        let item = ClipItem(
            contentRefs: [ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: .text, redacted: false,
            byteSize: bytes.count, contentHash: crypto.mac(bytes), encryption: EncryptionMetadata(keyID: crypto.keyID)
        )
        try await store.insert(item)
        let stored = try await query.deliveryRow(for: item.id)
        let live = try XCTUnwrap(stored)
        let row = HistoryRow(
            id: live.id, primaryType: live.primaryType, sourceBundleID: nil, sourceAppName: nil,
            capturedAt: live.capturedAt, expiresAt: question == .expired ? .distantPast : nil, pinned: false,
            redacted: live.redacted, byteSize: live.byteSize, preview: "", labels: live.labels, hasPlainText: true,
            revision: live.revision, fileAvailability: question == .original ? .unavailable : nil
        )
        run.presenter.runPanel = { _ in .cancel }
        run.presenter.present(
            row: row, query: query,
            defaultFolder: question == .defaultFolder ? folder.appendingPathComponent("gone") : folder,
            textFormat: .matchContent,
            access: .requiringAuthentication(
                id: row.id, revision: try XCTUnwrap(row.revision), gate: ApprovingGate(), ifCurrent: { true },
                isSelected: { true }, willCommit: { _ in false }
            ),
            locateOriginal: { _, _ in XCTFail("Nobody chose to locate") },
            openSettings: { XCTFail("Nobody chose Settings") },
            completion: { run.finished.append($0) }
        )
        return run
    }

    private static func names(_ title: String, in view: NSView?) -> Bool {
        guard let view else { return false }
        return (view as? NSTextField)?.stringValue == title || view.subviews.contains { names(title, in: $0) }
    }

    /// Lock, masking and dismissal all cancel the export first. What they do next must run.
    /// The timer acts inside the modal loop, where the main queue may be held.
    func testCancelClosesAnExportQuestionAndTheCallerGoesOn() async throws {
        for question in ExportQuestion.allCases {
            let run = try await export(stoppingAt: question)
            var seen: NSWindow?, wentOn = false
            let done = expectation(description: question.rawValue)
            let lock = Timer(timeInterval: 0.02, repeats: true) { _ in
                MainActor.assumeIsolated {
                    guard seen == nil, let window = NSApp.modalWindow,
                          Self.names(question.rawValue, in: window.contentView) else { return }
                    seen = window
                    done.fulfill()
                    run.presenter.cancel()
                    wentOn = true
                }
            }
            RunLoop.main.add(lock, forMode: .common)
            await fulfillment(of: [done], timeout: 10)
            lock.invalidate()
            defer { run.presenter.cancel() }
            guard let seen, await reachedTestGate({ NSApp.modalWindow == nil }) else { continue }
            XCTAssertTrue(wentOn, "\(question): the rest of the lock was skipped")
            XCTAssertFalse(seen.isVisible, "\(question)")
            XCTAssertFalse(run.presenter.isPresenting, "\(question)")
            XCTAssertEqual(run.finished, [nil], "\(question)")
            XCTAssertEqual(run.files, [], "\(question)")
        }
        XCTAssertEqual(rescue.count, 0)
    }

    func testCancelReachesAnExportQuestionBehindAnotherDialog() async throws {
        let run = try await export(stoppingAt: .defaultFolder), front = question()
        guard await reachedTestGate({ Self.names(ExportQuestion.defaultFolder.rawValue, in: NSApp.modalWindow?.contentView) })
        else { return }
        let behind = try XCTUnwrap(NSApp.modalWindow)
        let other = Task { await ContentDialog.modal { front.runModal() } }
        guard await reachedTestGate({ NSApp.modalWindow === front.window }) else { return }
        run.presenter.cancel()
        XCTAssertFalse(behind.isVisible)
        XCTAssertTrue(NSApp.modalWindow === front.window)
        front.buttons[0].performClick(nil)
        _ = await other.value
        guard await reachedTestGate({ NSApp.modalWindow == nil }) else { return }
        XCTAssertEqual(run.finished, [nil])
        XCTAssertEqual(run.files, [])
        XCTAssertEqual(rescue.count, 0)
    }

    // MARK: - The app's own calls. The package tests cannot import the executable.

    private func sources(_ module: String) -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/" + module, isDirectory: true)
    }

    func testNothingAbortsAModalLoop() throws {
        var read = 0
        for module in ["CopyFrostUI", "CopyFrostApp"] {
            let files = try XCTUnwrap(FileManager.default.enumerator(at: sources(module), includingPropertiesForKeys: nil))
            for case let file as URL in files where file.pathExtension == "swift" {
                read += 1
                XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("abortModal("),
                               "\(file.lastPathComponent): it is documented to raise, which would skip the rest of a lock")
            }
        }
        XCTAssertGreaterThan(read, 100)
    }

    private func appSources() throws -> [String: String] {
        let files = try FileManager.default.contentsOfDirectory(at: sources("CopyFrostApp"), includingPropertiesForKeys: nil)
        return try Dictionary(uniqueKeysWithValues: files.filter { $0.pathExtension == "swift" }.map {
            ($0.deletingPathExtension().lastPathComponent, try String(contentsOf: $0, encoding: .utf8))
        })
    }

    private func body(of start: String, in source: String?) throws -> Substring {
        let source = try XCTUnwrap(source)
        let begin = try XCTUnwrap(source.range(of: start), start).upperBound
        return source[begin..<(try XCTUnwrap(source[begin...].range(of: "\n    }\n"), start)).lowerBound]
    }

    func testTheAppNamesItemsOnlyInDialogsThatALockCloses() throws {
        let app = try appSources()
        let lock = try body(of: "func lockNow(", in: app["AppDelegate"])
        XCTAssertTrue(lock.contains("        endContentPresentation()\n"))
        XCTAssertTrue(try body(of: "func endContentPresentation(", in: app["AppDelegate+History"])
            .contains("        contentDialog.cancel()\n"))
        XCTAssertTrue(try body(of: "func correctSecret(", in: app["AppDelegate+Editing"]).contains("contentDialog.run(alert)"))
        XCTAssertTrue(try body(of: "func selectOriginal(", in: app["AppDelegate+Files"]).contains("contentDialog.run(picker)"))
        XCTAssertTrue(try body(of: "func presentFolderGrantFailed(", in: app["AppDelegate"]).contains("contentDialog.run(alert)"))
        // "File saved" names a file too. It opens only for a written file and leaves with a lock.
        XCTAssertTrue(try body(of: "func endContentPresentation(", in: app["AppDelegate+History"])
            .contains("        fileSaved.close()\n"))
        let export = try XCTUnwrap(app["AppDelegate+Export"])
        XCTAssertEqual(export.components(separatedBy: "showFileSaved(").count, 3, "one declaration and one call")
        XCTAssertTrue(export.contains("if let destination { showFileSaved(destination,"))
        XCTAssertFalse(try body(of: "func showFileSaved(", in: export).contains("appLog"))
        for (name, source) in app {
            let direct = source.components(separatedBy: "\n").filter {
                $0.contains(".runModal(") && !$0.contains("ContentDialog.modal")
            }
            XCTAssertEqual(direct, [], "\(name): a modal loop started in a task holds the main queue")
        }
    }
}
#endif
