// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(AppKit)
import XCTest
import AppKit
@testable import CopyFrostCore

/// PasteCoordinator writes to an injected private pasteboard, so these assert the
/// re-place behavior without touching the user's real clipboard. The security point:
/// a concealed request must stamp the ConcealedType marker so the re-placed secret is
/// not re-captured by other managers or our own poller (CLAUDE.md §6).
@MainActor
final class PasteCoordinatorTests: XCTestCase {
    func testRepeatableDeliveryIncludesManualPasteFallbacksButNeverCancelledResults() {
        for result in [AutoPasteResult.copied, .posted, .disabled, .notPermitted, .targetUnavailable, .eventCreationFailed] {
            XCTAssertTrue(result.retainsDeliveredCopy)
        }
        for result in [AutoPasteResult.cancelled, .cancelledAfterWrite, .writeFailed, .unsupportedFormat, .clipboardChanged] {
            XCTAssertFalse(result.retainsDeliveredCopy)
        }
    }

    private func makePasteboard() -> NSPasteboard {
        let pb = NSPasteboard(name: NSPasteboard.Name("copyfrost-test-\(UUID().uuidString)"))
        pb.clearContents()
        addTeardownBlock { pb.releaseGlobally() }
        return pb
    }

    private func request(
        formats: [PasteRequest.Format],
        plainText: String?,
        concealed: Bool,
        sourceBundleID: String? = nil
    ) -> PasteRequest {
        PasteRequest(formats: formats, plainText: plainText, concealed: concealed, sourceBundleID: sourceBundleID)
    }

    func testOriginalFileBlocksPathOnlyRequestsAndSamePathReplacement() async throws {
        let url = try makeSyntheticDirectory().appendingPathComponent("note.txt")
        try Data([1]).write(to: url)
        let reference = try FileResolver().capture(url)
        let board = makePasteboard()
        let coordinator = PasteCoordinator(pasteboard: board)
        let valid = PasteRequest(formats: [], plainText: nil, concealed: false,
                                 sourceBundleID: nil, fileReference: reference)
        let copied = await coordinator.copyToClipboard(valid)
        XCTAssertEqual(copied, .copied)
        XCTAssertTrue(board.types?.contains(.fileURL) == true)
        XCTAssertFalse(board.types?.contains(.init(PasteboardUTI.originalFile)) == true)
        let prior = board.changeCount
        let formats: [PasteRequest.Format] = [
            .init(uti: PasteboardUTI.fileURL, data: Data(url.absoluteString.utf8)),
            .init(uti: PasteboardUTI.originalFile, data: try reference.encoded())
        ]
        for format in formats {
            let legacy = PasteRequest(formats: [format], plainText: nil, concealed: false, sourceBundleID: nil)
            let result = await coordinator.copyToClipboard(legacy)
            XCTAssertEqual(result, .unsupportedFormat)
            let mixed = PasteRequest(formats: [format, .init(uti: PasteboardUTI.utf8PlainText, data: Data([65]))],
                                     plainText: "A", concealed: false, sourceBundleID: nil)
            let plain = await coordinator.paste(mixed, mode: .plainTextOnly, autoPasteEnabled: false)
            XCTAssertEqual(plain, .unsupportedFormat)
        }
        try Data([2]).write(to: url, options: .atomic)
        let stale = await coordinator.copyToClipboard(valid)
        XCTAssertEqual(stale, .unsupportedFormat)
        XCTAssertEqual(board.changeCount, prior)
    }

    func testEncodedResultNeverLosesRequiredProtectionAtPublication() async throws {
        let input = "The trail continues beside the lake."
        let engine = TransformEngine()
        let prepared = try await engine.preparePaste(
            PasteRequest(formats: [], plainText: input, concealed: false, sourceBundleID: "com.example.notes"),
            transform: .builtin(.base64Encode)
        )
        let text = try XCTUnwrap(prepared.plainText)
        let result = Classifier().classify(text: text, types: [PasteboardUTI.utf8PlainText])
        XCTAssertTrue(result.labels.contains(.highEntropySecret))
        XCTAssertTrue(prepared.concealed)
        let board = makePasteboard()
        let coordinator = PasteCoordinator(pasteboard: board)
        var published = false
        coordinator.publish = { item, options in
            published = true
            XCTAssertTrue(options.contains(.currentHostOnly))
            XCTAssertTrue(item.types.contains(.init(PasteboardMarker.concealed.rawValue)))
            XCTAssertEqual(item.string(forType: .init(PasteboardMarker.source.rawValue)), "com.example.notes")
            return board.changeCount
        }
        let delivered = await coordinator.copyToClipboard(prepared)
        XCTAssertEqual(delivered, .copied)
        XCTAssertTrue(published)
        let ordinary = try await engine.preparePaste(
            PasteRequest(formats: [], plainText: "hello%20world", concealed: false, sourceBundleID: nil),
            transform: .builtin(.urlDecode)
        )
        XCTAssertFalse(ordinary.concealed)
    }

    func testProxyPublishesOnlyVerifiedFileAndProtectedMetadata() async throws {
        let url = try makeSyntheticDirectory().appendingPathComponent("clip.txt")
        try Data([1]).write(to: url)
        let reference = try FileResolver().capture(url)
        let board = makePasteboard()
        let coordinator = PasteCoordinator(pasteboard: board)
        let request = PasteRequest(formats: [], plainText: nil, concealed: true,
                                   sourceBundleID: "org.example.source", fileReference: reference)
        var published = false
        coordinator.publish = { item, options in
            published = true
            XCTAssertTrue(options.contains(.currentHostOnly))
            let publishedURL = item.string(forType: .fileURL).flatMap { URL(string: $0) }
            XCTAssertTrue(publishedURL?.resolvingSymlinksInPath() == url.resolvingSymlinksInPath())
            XCTAssertTrue(item.types.contains(.init(PasteboardMarker.concealed.rawValue)))
            XCTAssertEqual(item.string(forType: .init(PasteboardMarker.source.rawValue)), "org.example.source")
            XCTAssertFalse(item.types.contains(.init(PasteboardUTI.fileReference)))
            XCTAssertFalse(item.types.contains(.string))
            return board.changeCount
        }
        let result = await coordinator.copyToClipboard(request)
        XCTAssertEqual(result, .copied)
        XCTAssertTrue(published)
    }

    func testProxyReplacementDuringWriteHookLeavesClipboardAndTargetAlone() async throws {
        let url = try makeSyntheticDirectory().appendingPathComponent("clip.txt")
        try Data([1]).write(to: url)
        let reference = try FileResolver().capture(url)
        let board = makePasteboard()
        XCTAssertTrue(board.setString("control", forType: .string))
        let count = board.changeCount
        let events = EventRecorder()
        let coordinator = PasteCoordinator(
            pasteboard: board, onBeforePasteboardWrite: {
                events.note("begin")
                do { try Data([2]).write(to: url, options: .atomic) }
                catch { XCTFail("Fixture replacement failed") }
            },
            onPasteboardWriteAborted: { events.note("abort") },
            accessibilityGranted: { true },
            sendKeystroke: { events.note("sent"); return .posted }
        )
        coordinator.target = .init(isFrontmost: { true }, activate: { true })
        let request = PasteRequest(formats: [], plainText: nil, concealed: false,
                                   sourceBundleID: nil, fileReference: reference)
        let result = await coordinator.paste(request, mode: .fullFormats, autoPasteEnabled: true)
        XCTAssertEqual(result, .unsupportedFormat)
        XCTAssertEqual(board.changeCount, count)
        XCTAssertEqual(events.events, ["begin", "abort"])
    }

    func testProxyMissingOriginalPlainOrMixedOffersCannotPublish() async throws {
        let url = try makeSyntheticDirectory().appendingPathComponent("clip.txt")
        try Data([1]).write(to: url)
        let reference = try FileResolver().capture(url)
        let board = makePasteboard()
        let count = board.changeCount
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: board, events: events, granted: true)
        let request = PasteRequest(formats: [], plainText: nil, concealed: false,
                                   sourceBundleID: nil, fileReference: reference)
        let mixed = PasteRequest(formats: [.init(uti: PasteboardUTI.utf8PlainText, data: Data([65]))],
                                 plainText: "A", concealed: false, sourceBundleID: nil, fileReference: reference)
        let leaked = PasteRequest(formats: [.init(uti: PasteboardUTI.fileReference, data: try reference.encoded())],
                                  plainText: nil, concealed: false, sourceBundleID: nil)
        let plain = await coordinator.paste(request, mode: .plainTextOnly, autoPasteEnabled: true)
        XCTAssertEqual(plain, .unsupportedFormat)
        for invalid in [mixed, leaked] {
            let result = await coordinator.copyToClipboard(invalid)
            XCTAssertEqual(result, .unsupportedFormat)
        }
        try FileManager.default.removeItem(at: url)
        let unavailable = await coordinator.copyToClipboard(request)
        XCTAssertEqual(unavailable, .unsupportedFormat)
        XCTAssertEqual(board.changeCount, count)
        XCTAssertTrue(events.events.isEmpty)
    }

    func testFullFormatsWritesEachUTI() {
        let pb = makePasteboard()
        PasteCoordinator(pasteboard: pb).writeToPasteboard(
            request(
                formats: [
                    .init(uti: PasteboardUTI.utf8PlainText, data: Data("hello".utf8)),
                    .init(uti: PasteboardUTI.rtf, data: Data("rtf-bytes".utf8))
                ],
                plainText: "hello",
                concealed: false
            ),
            mode: .fullFormats
        )
        XCTAssertEqual(pb.data(forType: .init(PasteboardUTI.utf8PlainText)), Data("hello".utf8))
        XCTAssertEqual(pb.data(forType: .init(PasteboardUTI.rtf)), Data("rtf-bytes".utf8))
    }

    func testPlainTextOnlyWritesStringAndDropsRichFormats() {
        let pb = makePasteboard()
        // rtf is the "rich" format that must be dropped; .string IS public.utf8-plain-text,
        // so the plain text legitimately lands under that UTI.
        PasteCoordinator(pasteboard: pb).writeToPasteboard(
            request(
                formats: [.init(uti: PasteboardUTI.rtf, data: Data("rtf".utf8))],
                plainText: "just text",
                concealed: false
            ),
            mode: .plainTextOnly
        )
        XCTAssertEqual(pb.string(forType: .string), "just text")
        XCTAssertNil(pb.data(forType: .init(PasteboardUTI.rtf)), "plain-text mode must not write rich formats")
    }

    func testConcealedRequestStampsConcealedMarker() {
        let pb = makePasteboard()
        PasteCoordinator(pasteboard: pb).writeToPasteboard(
            request(
                formats: [.init(uti: PasteboardUTI.utf8PlainText, data: Data("secret".utf8))],
                plainText: "secret",
                concealed: true
            ),
            mode: .fullFormats
        )
        let concealed = NSPasteboard.PasteboardType(PasteboardMarker.concealed.rawValue)
        XCTAssertEqual(pb.types?.contains(concealed), true, "a re-placed secret must carry ConcealedType")
    }

    func testNonConcealedRequestDoesNotStampMarker() {
        let pb = makePasteboard()
        PasteCoordinator(pasteboard: pb).writeToPasteboard(
            request(
                formats: [.init(uti: PasteboardUTI.utf8PlainText, data: Data("public".utf8))],
                plainText: "public",
                concealed: false
            ),
            mode: .fullFormats
        )
        let concealed = NSPasteboard.PasteboardType(PasteboardMarker.concealed.rawValue)
        XCTAssertEqual(pb.types?.contains(concealed), false)
    }

    func testSourceMarkerWrittenWhenPresent() {
        let pb = makePasteboard()
        PasteCoordinator(pasteboard: pb).writeToPasteboard(
            request(
                formats: [.init(uti: PasteboardUTI.utf8PlainText, data: Data("x".utf8))],
                plainText: "x",
                concealed: false,
                sourceBundleID: "com.example.app"
            ),
            mode: .fullFormats
        )
        let source = NSPasteboard.PasteboardType(PasteboardMarker.source.rawValue)
        XCTAssertEqual(pb.string(forType: source), "com.example.app")
    }

    // MARK: - Paste targeting (which app receives the synthesized ⌘V)

    /// Any running app other than this test process, to stand in for the app the user was
    /// in before opening the panel. Skips on the rare environment with no other app.
    private func someOtherApp() throws -> NSRunningApplication {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        guard let other = NSWorkspace.shared.runningApplications.first(where: { $0.processIdentifier != ownPID })
        else { throw XCTSkip("no other running app to stand in for a paste target") }
        return other
    }

    func testRemembersFrontmostApp() throws {
        let other = try someOtherApp()
        let coordinator = PasteCoordinator(pasteboard: makePasteboard(), frontmost: { other })
        coordinator.rememberActiveApp()
        XCTAssertEqual(coordinator.capturedActiveApp?.processIdentifier, other.processIdentifier)
    }

    func testOwnProcessFrontmostDoesNotClobberPreviousTarget() throws {
        // A headless test session can hand out NSRunningApplication.current with pid -1
        // (not registered with the window server), which breaks this test's "we are
        // frontmost" stand-in, not the production guard (it compares the REAL ProcessInfo
        // pid). Skip rather than flap; same escape as someOtherApp().
        guard NSRunningApplication.current.processIdentifier == ProcessInfo.processInfo.processIdentifier else {
            throw XCTSkip("NSRunningApplication.current is not this process in this session")
        }
        let other = try someOtherApp()
        var current: NSRunningApplication? = other
        let coordinator = PasteCoordinator(pasteboard: makePasteboard(), frontmost: { current })
        coordinator.rememberActiveApp()                 // user was in `other`
        current = .current                              // CopyFrost itself is now frontmost (Settings up)
        coordinator.rememberActiveApp()
        XCTAssertEqual(coordinator.capturedActiveApp?.processIdentifier, other.processIdentifier,
                       "remembering ourselves would send the next ⌘V into CopyFrost")
    }

    func testNilFrontmostKeepsPreviousTarget() throws {
        let other = try someOtherApp()
        var current: NSRunningApplication? = other
        let coordinator = PasteCoordinator(pasteboard: makePasteboard(), frontmost: { current })
        coordinator.rememberActiveApp()
        current = nil
        coordinator.rememberActiveApp()
        XCTAssertEqual(coordinator.capturedActiveApp?.processIdentifier, other.processIdentifier)
    }

    // MARK: - ui-07: copyToClipboard (place without pasting)

    /// Thread-safe box for the `onPasteboardWrite(_:) async` callback. The closure type is
    /// not isolated, so the recorded changeCount is read back after the `await` completes
    /// (the SkipRecorder pattern, narrowed to an Int).
    private final class ChangeCountRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [Int] = []
        func record(_ value: Int) { lock.lock(); defer { lock.unlock() }; storage.append(value) }
        var values: [Int] { lock.lock(); defer { lock.unlock() }; return storage }
    }

    // 1. copyToClipboard writes the full formats and stamps the source marker, exactly
    // like a paste write (it shares writeToPasteboard), with no ⌘V.
    func testCopyToClipboardWritesFormatsAndSourceMarker() async {
        let pb = makePasteboard()
        await PasteCoordinator(pasteboard: pb).copyToClipboard(
            request(
                formats: [
                    .init(uti: PasteboardUTI.utf8PlainText, data: Data("hello".utf8)),
                    .init(uti: PasteboardUTI.rtf, data: Data("rtf-bytes".utf8))
                ],
                plainText: "hello",
                concealed: false,
                sourceBundleID: "com.example.app"
            )
        )
        XCTAssertEqual(pb.data(forType: .init(PasteboardUTI.utf8PlainText)), Data("hello".utf8))
        XCTAssertEqual(pb.data(forType: .init(PasteboardUTI.rtf)), Data("rtf-bytes".utf8), "full formats land")
        let source = NSPasteboard.PasteboardType(PasteboardMarker.source.rawValue)
        XCTAssertEqual(pb.string(forType: source), "com.example.app", "org.nspasteboard.source is set")
    }

    // 2. A concealed copy stamps ConcealedType, so other managers AND our own poller skip
    // the re-placed secret (the CLAUDE.md §6 marker; same assertion shape as the paste test).
    func testCopyToClipboardStampsConcealedForSecret() async {
        let pb = makePasteboard()
        await PasteCoordinator(pasteboard: pb).copyToClipboard(
            request(
                formats: [.init(uti: PasteboardUTI.utf8PlainText, data: Data("secret".utf8))],
                plainText: "secret",
                concealed: true
            )
        )
        let concealed = NSPasteboard.PasteboardType(PasteboardMarker.concealed.rawValue)
        XCTAssertEqual(pb.types?.contains(concealed), true, "a copied secret must carry ConcealedType")
    }

    // 3. copyToClipboard reports the written changeCount to the poller so our own write is
    // not re-captured as a fresh top row (the self-recapture skip). That it never activates
    // an app or synthesizes ⌘V is structural (the method body contains neither) and is
    // review-verified: there is no AutoPaster/capturedActiveApp touch here to assert against.
    func testCopyToClipboardReportsChangeCountToPoller() async {
        let pb = makePasteboard()
        let recorder = ChangeCountRecorder()
        let coordinator = PasteCoordinator(pasteboard: pb, onPasteboardWrite: { recorder.record($0) })
        await coordinator.copyToClipboard(
            request(
                formats: [.init(uti: PasteboardUTI.utf8PlainText, data: Data("x".utf8))],
                plainText: "x",
                concealed: false
            )
        )
        XCTAssertEqual(recorder.values.count, 1, "the poller is told exactly once")
        XCTAssertEqual(recorder.values.first, pb.changeCount,
                       "the reported changeCount matches the write, so the self-write is skipped")
    }

    // fix-13 D5/D7.6: onBeforePasteboardWrite (the poller's begin-self-write registration) must
    // fire BEFORE the confirmed changeCount is reported, not after -- proves the seams are wired
    // in the order that closes the self-write race, not just that both fire.
    //
    // Recording only "begin"/"write" labels is vacuous: it never observes the actual pasteboard
    // write, so a regression that reorders the write to happen BEFORE `onBeforePasteboardWrite`
    // (reopening the exact actor-hop race fix-13 D5 closes) would still leave the label sequence
    // ["begin", "write"] unchanged. Instead, read the live pasteboard changeCount from inside the
    // begin closure and assert it still matches the pre-write count: proof the write had not yet
    // landed when begin fired, not just that begin was called before onPasteboardWrite.
    func testOnBeforePasteboardWriteFiresBeforeTheReportedChangeCount() async {
        let pb = makePasteboard()
        let preWriteChangeCount = pb.changeCount
        let events = EventRecorder()
        let coordinator = PasteCoordinator(
            pasteboard: pb,
            onBeforePasteboardWrite: { events.note("begin@\(pb.changeCount)") },
            onPasteboardWrite: { _ in events.note("write") }
        )
        await coordinator.copyToClipboard(
            request(
                formats: [.init(uti: PasteboardUTI.utf8PlainText, data: Data("x".utf8))],
                plainText: "x",
                concealed: false
            )
        )
        XCTAssertEqual(
            events.events,
            ["begin@\(preWriteChangeCount)", "write"],
            "begin must fire while the pasteboard changeCount is still the pre-write value, proving the write had not landed yet"
        )
    }

    // MARK: - fix-09 S2: hide-before-keystroke ordering

    /// Thread-safe event recorder shared by the three delivery closures (the ChangeCountRecorder
    /// pattern, widened to strings): `onPasteboardWrite` is a non-isolated async closure, the
    /// other two are MainActor, so the lock covers every context.
    private final class EventRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [String] = []
        func note(_ event: String) { lock.lock(); defer { lock.unlock() }; storage.append(event) }
        var events: [String] { lock.lock(); defer { lock.unlock() }; return storage }
    }

    private func orderedCoordinator(
        pasteboard: NSPasteboard,
        events: EventRecorder,
        granted: Bool
    ) -> PasteCoordinator {
        let coordinator = PasteCoordinator(
            pasteboard: pasteboard,
            onBeforePasteboardWrite: { events.note("begin") },
            onPasteboardWrite: { _ in events.note("write") },
            accessibilityGranted: { granted },
            sendKeystroke: { events.note("keystroke"); return .posted }
        )
        coordinator.target = .init(isFrontmost: { true }, activate: { true })
        coordinator.onBeforeKeystroke = { events.note("hide") }
        return coordinator
    }

    // MARK: - Publication and delivery boundaries

    func testPlainTextPasteOfImagePreservesClipboardAndSkipsDelivery() async {
        let pb = makePasteboard()
        XCTAssertTrue(pb.setString("previous", forType: .string))
        let count = pb.changeCount
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: true)
        let image = request(
            formats: [.init(uti: PasteboardUTI.png, data: makeFakePNG())],
            plainText: nil, concealed: false, sourceBundleID: "com.example.editor"
        )

        let result = await coordinator.paste(image, mode: .plainTextOnly, autoPasteEnabled: true)

        XCTAssertEqual(pb.changeCount, count)
        XCTAssertEqual(pb.string(forType: .string), "previous")
        XCTAssertEqual(events.events, [])
        XCTAssertEqual(result, .unsupportedFormat)
    }

    func testFullFormatImageCopyNeedsNoPlainText() async {
        let pb = makePasteboard()
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: true)
        let png = makeFakePNG()
        let image = request(
            formats: [.init(uti: PasteboardUTI.png, data: png)],
            plainText: nil, concealed: false
        )

        await coordinator.copyToClipboard(image)

        XCTAssertEqual(pb.data(forType: .png), png)
        XCTAssertEqual(events.events, ["begin", "write"])
    }

    func testEmptyCopyPreservesClipboardWithoutReportingSelfWrite() async {
        let pb = makePasteboard()
        XCTAssertTrue(pb.setString("previous", forType: .string))
        let count = pb.changeCount
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: true)

        await coordinator.copyToClipboard(request(formats: [], plainText: nil, concealed: false))

        XCTAssertEqual(pb.changeCount, count)
        XCTAssertEqual(pb.string(forType: .string), "previous")
        XCTAssertEqual(events.events, [])
    }

    func testSourceMetadataAloneCannotReplaceClipboard() async {
        let pb = makePasteboard()
        XCTAssertTrue(pb.setString("previous", forType: .string))
        let count = pb.changeCount
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: true)
        let source = PasteboardMarker.source.rawValue
        let metadata = request(
            formats: [.init(uti: source, data: Data("com.example.editor".utf8))],
            plainText: nil, concealed: true, sourceBundleID: "com.example.editor"
        )

        let result = await coordinator.paste(metadata, mode: .fullFormats, autoPasteEnabled: true)

        XCTAssertEqual(pb.changeCount, count)
        XCTAssertEqual(pb.string(forType: .string), "previous")
        XCTAssertEqual(events.events, [])
        XCTAssertEqual(result, .unsupportedFormat)
    }

    #if COPYFROST_AUTO_PASTE
    func testMissingGrantLeavesMixedPayloadAndProtectionOnOneItem() async throws {
        let pb = makePasteboard()
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: false)
        let png = makeFakePNG()
        let mixed = request(
            formats: [
                .init(uti: PasteboardUTI.png, data: png),
                .init(uti: PasteboardUTI.utf8PlainText, data: Data("caption".utf8))
            ],
            plainText: "caption", concealed: true, sourceBundleID: "com.example.editor"
        )

        let result = await coordinator.paste(mixed, mode: .fullFormats, autoPasteEnabled: true)

        XCTAssertEqual(result, .notPermitted)
        XCTAssertEqual(events.events, ["begin", "write"])
        let items = try XCTUnwrap(pb.pasteboardItems)
        XCTAssertEqual(items.count, 1)
        let item = try XCTUnwrap(items.first)
        XCTAssertEqual(item.data(forType: .png), png)
        XCTAssertEqual(item.string(forType: .string), "caption")
        XCTAssertTrue(item.types.contains(.init(PasteboardMarker.concealed.rawValue)))
        XCTAssertEqual(item.string(forType: .init(PasteboardMarker.source.rawValue)), "com.example.editor")
    }
    #endif

    func testAlreadyCancelledCopyNeverBeginsSelfWrite() async {
        let pb = makePasteboard()
        XCTAssertTrue(pb.setString("previous", forType: .string))
        let count = pb.changeCount
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: true)
        let clip = request(
            formats: [.init(uti: PasteboardUTI.utf8PlainText, data: Data("clip".utf8))],
            plainText: "clip", concealed: true
        )
        let delivery = Task { @MainActor in
            await coordinator.copyToClipboard(clip)
        }
        delivery.cancel()
        _ = await delivery.value

        XCTAssertEqual(pb.changeCount, count)
        XCTAssertEqual(pb.string(forType: .string), "previous")
        XCTAssertEqual(events.events, [])
    }

    func testCancellationDuringSelfWriteRegistrationPreservesClipboard() async {
        let pb = makePasteboard()
        XCTAssertTrue(pb.setString("previous", forType: .string))
        let count = pb.changeCount
        let events = EventRecorder()
        let coordinator = PasteCoordinator(
            pasteboard: pb,
            onBeforePasteboardWrite: {
                events.note("begin")
                withUnsafeCurrentTask { $0?.cancel() }
            },
            onPasteboardWrite: { _ in events.note("write") },
            accessibilityGranted: { true },
            sendKeystroke: { events.note("keystroke"); return .posted }
        )
        let clip = request(formats: [], plainText: "clip", concealed: false)
        let delivery = Task { @MainActor in
            await coordinator.paste(clip, mode: .plainTextOnly, autoPasteEnabled: true)
        }
        let result = await delivery.value

        XCTAssertEqual(pb.changeCount, count)
        XCTAssertEqual(pb.string(forType: .string), "previous")
        XCTAssertEqual(events.events, ["begin"])
        XCTAssertEqual(result, .cancelled)
    }

    #if COPYFROST_AUTO_PASTE
    func testCancellationAfterPanelHidePreventsKeystroke() async {
        let pb = makePasteboard()
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: true)
        coordinator.onBeforeKeystroke = {
            events.note("hide")
            withUnsafeCurrentTask { $0?.cancel() }
        }
        let clip = request(formats: [], plainText: "clip", concealed: false)
        let delivery = Task { @MainActor in
            await coordinator.paste(clip, mode: .plainTextOnly, autoPasteEnabled: true)
        }
        let result = await delivery.value

        XCTAssertEqual(events.events, ["begin", "write", "hide"])
        XCTAssertEqual(result, .cancelledAfterWrite)
    }

    func testNewCopyAfterPanelHidePreventsKeystroke() async {
        let pb = makePasteboard()
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: true)
        coordinator.onBeforeKeystroke = {
            events.note("hide")
            pb.clearContents()
            XCTAssertTrue(pb.setString("newer", forType: .string))
        }
        let clip = request(formats: [], plainText: "clip", concealed: false)

        let result = await coordinator.paste(clip, mode: .plainTextOnly, autoPasteEnabled: true)

        XCTAssertEqual(pb.string(forType: .string), "newer")
        XCTAssertEqual(events.events, ["begin", "write", "hide"])
        XCTAssertEqual(result, .clipboardChanged)
    }

    func testMissingTargetLeavesManualCopyWithoutKeystroke() async {
        let pb = makePasteboard()
        let coordinator = PasteCoordinator(
            pasteboard: pb,
            frontmost: { nil },
            accessibilityGranted: { true },
            sendKeystroke: { XCTFail("No target was remembered"); return .posted }
        )
        coordinator.rememberActiveApp()
        let clip = request(formats: [], plainText: "clip", concealed: false)

        let result = await coordinator.paste(clip, mode: .plainTextOnly, autoPasteEnabled: true)

        XCTAssertEqual(pb.string(forType: .string), "clip")
        XCTAssertEqual(result, .targetUnavailable)
    }

    func testChangingRememberedTargetDuringDeliveryNeverRetargetsKeystroke() async {
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: makePasteboard(), events: events, granted: true)
        coordinator.onBeforeKeystroke = { [weak coordinator] in
            events.note("hide")
            coordinator?.target = .init(isFrontmost: { true }, activate: { true })
        }
        let clip = request(formats: [], plainText: "clip", concealed: false)
        let result = await coordinator.paste(clip, mode: .plainTextOnly, autoPasteEnabled: true)
        XCTAssertEqual(result, .targetUnavailable)
        XCTAssertEqual(events.events, ["begin", "write", "hide"])
    }
    #endif

    func testFailedPublicationReceivesCompleteLocalItemAndAbortsRegistration() async {
        let pb = makePasteboard()
        let events = EventRecorder()
        let coordinator = PasteCoordinator(
            pasteboard: pb,
            onBeforePasteboardWrite: { events.note("begin") },
            onPasteboardWrite: { _ in events.note("write") },
            onPasteboardWriteAborted: { events.note("abort") },
            accessibilityGranted: { true },
            sendKeystroke: { events.note("sent"); return .posted }
        )
        coordinator.target = .init(isFrontmost: { true }, activate: { true })
        coordinator.publish = { item, options in
            events.note("publish")
            XCTAssertTrue(options.contains(.currentHostOnly))
            XCTAssertEqual(item.string(forType: .string), "clip")
            XCTAssertTrue(item.types.contains(.init(PasteboardMarker.concealed.rawValue)))
            XCTAssertEqual(item.string(forType: .init(PasteboardMarker.source.rawValue)), "com.example")
            return nil
        }
        let clip = request(formats: [], plainText: "clip", concealed: true, sourceBundleID: "com.example")
        let result = await coordinator.paste(clip, mode: .plainTextOnly, autoPasteEnabled: true)
        XCTAssertEqual(result, .writeFailed)
        XCTAssertEqual(events.events, ["begin", "publish", "abort"])
    }

    #if COPYFROST_AUTO_PASTE
    func testActivationFailureAndFocusLossPreventDispatch() async {
        for activates in [false, true] {
            let pb = makePasteboard()
            let events = EventRecorder()
            let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: true)
            coordinator.target = .init(
                isFrontmost: { !activates || !events.events.contains("activate") },
                activate: { events.note("activate"); return activates }
            )
            let clip = request(formats: [], plainText: "clip", concealed: false)
            let result = await coordinator.paste(clip, mode: .plainTextOnly, autoPasteEnabled: true)
            XCTAssertEqual(result, .targetUnavailable)
            XCTAssertEqual(events.events, ["begin", "write", "hide", "activate"])
        }
    }
    #endif

    func testInvalidatedSessionCannotPublishOrSend() async {
        let pb = makePasteboard()
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: true)
        let clip = request(formats: [], plainText: "clip", concealed: false)
        let cancelled = await coordinator.paste(clip, mode: .plainTextOnly, autoPasteEnabled: true,
                                                isCurrent: { !events.events.contains("begin") })
        XCTAssertEqual(cancelled, .cancelled)
        XCTAssertEqual(events.events, ["begin"])
        XCTAssertNil(pb.string(forType: .string))

        let late = await coordinator.paste(clip, mode: .plainTextOnly, autoPasteEnabled: true,
                                           isCurrent: { !events.events.contains("write") })
        XCTAssertEqual(late, .cancelledAfterWrite)
        XCTAssertEqual(events.events, ["begin", "begin", "write"])
    }

    // MARK: - Hide ordering and manual fallback

    #if COPYFROST_AUTO_PASTE
    // 4. THE S2 regression pin: the panel-hide hook fires after the clipboard write and BEFORE
    // the synthesized ⌘V. The history panel is a nonactivating KEY window; a keystroke posted
    // while it is still up lands in the panel (system beep), never the target app. fix-13 D5:
    // "begin" (the poller's self-write registration) must precede everything else, including the
    // write itself -- the property that closes the self-write race.
    func testAutoPasteFiresHideHookBeforeKeystroke() async {
        let pb = makePasteboard()
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: true)

        let result = await coordinator.paste(
            request(formats: [.init(uti: PasteboardUTI.utf8PlainText, data: Data("clip".utf8))],
                    plainText: "clip", concealed: false),
            mode: .fullFormats,
            autoPasteEnabled: true
        )

        XCTAssertEqual(result, .posted)
        XCTAssertEqual(events.events, ["begin", "write", "hide", "keystroke"],
                       "begin precedes the write, hide is released after the write and before the ⌘V")
    }

    // 5. Missing Accessibility grant: checked UPFRONT, so the hide hook never fires (the app closes
    // the panel afterwards, as for any copy), no keystroke is attempted, the result is .notPermitted,
    // and the clipboard is still written (the user can ⌘V manually). "begin" still fires: the
    // self-write registration is unconditional, ahead of the grant check.
    func testMissingGrantSkipsHideAndKeystrokeButWritesClipboard() async {
        let pb = makePasteboard()
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: false)

        let result = await coordinator.paste(
            request(formats: [], plainText: "clip", concealed: false),
            mode: .plainTextOnly,
            autoPasteEnabled: true
        )

        XCTAssertEqual(result, .notPermitted)
        XCTAssertEqual(events.events, ["begin", "write"],
                       "no hide and no keystroke attempt")
        XCTAssertEqual(pb.string(forType: .string), "clip", "the clipboard is written regardless")
    }

    // 5b. The hook is optional: a coordinator with no onBeforeKeystroke wired (the default,
    // and every non-app caller) still posts the keystroke -- pre-hook behavior unchanged.
    func testNilHideHookStillPostsKeystroke() async {
        let pb = makePasteboard()
        let events = EventRecorder()
        let coordinator = PasteCoordinator(
            pasteboard: pb,
            onPasteboardWrite: { _ in events.note("write") },
            accessibilityGranted: { true },
            sendKeystroke: { events.note("keystroke"); return .posted }
        )

        coordinator.target = .init(isFrontmost: { true }, activate: { true })
        let result = await coordinator.paste(
            request(formats: [], plainText: "clip", concealed: false),
            mode: .plainTextOnly,
            autoPasteEnabled: true
        )

        XCTAssertEqual(result, .posted)
        XCTAssertEqual(events.events, ["write", "keystroke"], "an unwired hook is skipped, not fatal")
    }
    #endif

    #if !COPYFROST_AUTO_PASTE
    /// A saved "on" from another build changes nothing here.
    func testABuildWithoutPasteOnlyCopies() async {
        let pb = makePasteboard()
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: true)

        let result = await coordinator.paste(
            request(formats: [], plainText: "clip", concealed: false),
            mode: .plainTextOnly,
            autoPasteEnabled: true
        )

        XCTAssertEqual(result, .disabled)
        XCTAssertEqual(events.events, ["begin", "write"])
        XCTAssertEqual(pb.string(forType: .string), "clip")
    }
    #endif

    // 6. Auto-paste off: no hide hook, no keystroke, .disabled, clipboard written. The panel's
    // close on this path stays with the app's post-result handling, unchanged.
    func testDisabledAutoPasteNeverFiresHideHook() async {
        let pb = makePasteboard()
        let events = EventRecorder()
        let coordinator = orderedCoordinator(pasteboard: pb, events: events, granted: true)

        let result = await coordinator.paste(
            request(formats: [], plainText: "clip", concealed: false),
            mode: .plainTextOnly,
            autoPasteEnabled: false
        )

        XCTAssertEqual(result, .disabled)
        XCTAssertEqual(events.events, ["begin", "write"], "no keystroke path is entered at all")
        XCTAssertEqual(pb.string(forType: .string), "clip", "the clipboard is written regardless")
    }
}
#endif
