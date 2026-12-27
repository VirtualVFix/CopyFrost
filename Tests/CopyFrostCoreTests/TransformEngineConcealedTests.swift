// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

/// feature-06: `preparePaste` is the one place a transform meets a PasteRequest. A concealed request is
/// refused before any transform runs. The result holds plain text only, because the other formats no longer
/// match it, and keeps `sourceBundleID`. A failure throws, so the caller never delivers a half-made result.
final class TransformEngineConcealedTests: XCTestCase {

    private let plainUTI = PasteboardUTI.utf8PlainText

    /// A request with a plain-text payload plus an extra rich format, so the plain-text-only
    /// rebuild is observable (the rich format must be dropped). `concealed`/`sourceBundleID`
    /// are parameters because the cases vary them.
    private func textRequest(
        _ text: String,
        concealed: Bool,
        sourceBundleID: String? = nil,
        extraRich: Bool = true
    ) -> PasteRequest {
        var formats: [PasteRequest.Format] = [
            PasteRequest.Format(uti: plainUTI, data: Data(text.utf8))
        ]
        if extraRich {
            formats.append(PasteRequest.Format(uti: "public.rtf", data: Data("{\\rtf1}".utf8)))
        }
        return PasteRequest(formats: formats, plainText: text, concealed: concealed, sourceBundleID: sourceBundleID)
    }

    private var convert: Transform { .builtin(.base64Encode) }

    func testLiveTransformFailureDoesNotReturnOriginalForDelivery() async {
        let engine = TransformEngine()
        let input = textRequest("invalid JSON", concealed: false)
        await XCTAssertThrowsErrorAsync(try await engine.preparePaste(input, transform: .builtin(.jsonPretty)))
    }

    func testTrimValidationAcceptsNonemptyResultForPreviewAndPaste() async throws {
        let engine = TransformEngine()
        let trim = Transform.builtin(.trimWhitespace)
        let input = " \tOne   two\t "
        let preview = try await engine.apply(trim, to: input)
        let prepared = try await engine.preparePaste(textRequest(input, concealed: false), transform: trim)

        XCTAssertTrue(preview == "One two")
        XCTAssertTrue(prepared.plainText == preview)
    }

    func testTrimValidationRejectsEmptyResultForPreviewAndPaste() async {
        let engine = TransformEngine()
        let trim = Transform.builtin(.trimWhitespace)
        let input = " \t "
        let request = textRequest(input, concealed: false)

        await XCTAssertThrowsErrorAsync(try await engine.preparePaste(request, transform: trim),
                                        "An empty result must not produce a paste request")
        await XCTAssertThrowsErrorAsync(try await engine.apply(trim, to: input),
                                        "An empty result must not pass preview validation")
    }

    // 1. THE invariant: a credential is never transformed.
    func testAConcealedRequestIsRefused() async {
        let engine = TransformEngine()
        let secret = textRequest("ghp_aSecretTokenValue000000000000000000", concealed: true,
                                 sourceBundleID: "com.example.pw")
        for transform in [convert, .builtin(.trimWhitespace)] {
            await XCTAssertThrowsErrorAsync(try await engine.preparePaste(secret, transform: transform)) { error in
                guard case TransformEngine.EngineError.unavailable = error else { return XCTFail("\(error)") }
            }
        }
    }

    // 2. The rich format is dropped and the text is the transformed string.
    func testNonConcealedRequestIsTransformedPlainTextOnly() async throws {
        let result = try await TransformEngine().preparePaste(textRequest("hello", concealed: false), transform: convert)
        XCTAssertEqual(result.plainText, "aGVsbG8=")
        XCTAssertFalse(result.concealed, "a transformed paste is not concealed")
        XCTAssertEqual(result.formats.map(\.uti), [plainUTI])
        XCTAssertEqual(result.formats.first?.data, Data("aGVsbG8=".utf8))
    }

    // 3. An image-only clip has nothing to transform and must not become a wrong plain-text write.
    func testARequestWithoutPlainTextIsRefused() async {
        let engine = TransformEngine(), convert = convert
        let image = PasteRequest(
            formats: [PasteRequest.Format(uti: PasteboardUTI.png, data: Data([0x89, 0x50, 0x4E, 0x47]))],
            plainText: nil, concealed: false, sourceBundleID: "com.example.shot"
        )
        await XCTAssertThrowsErrorAsync(try await engine.preparePaste(image, transform: convert))
    }

    // 4. The originating app (the nspasteboard.org source marker) survives a transform.
    func testTransformedRequestKeepsSourceBundleID() async throws {
        let request = textRequest("data", concealed: false, sourceBundleID: "com.example.notes")
        let result = try await TransformEngine().preparePaste(request, transform: convert)
        XCTAssertEqual(result.plainText, "ZGF0YQ==", "precondition: the transform ran")
        // Two padding characters can match an environment assignment. Keep the stronger output policy.
        XCTAssertTrue(result.concealed)
        XCTAssertEqual(result.sourceBundleID, "com.example.notes", "attribution survives a transform")
    }
}
