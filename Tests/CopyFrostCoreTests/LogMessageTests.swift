// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

/// The pure paste/copy log-line builders. The no-content invariant lives here so it is provable
/// without a live AppDelegate: a credential line names only the target app, never the plaintext and
/// never even the byte size.
final class LogMessageTests: XCTestCase {
    private let secret = "ghp_" + String(repeating: "A", count: 40)

    // Test 2 (RELEASE BLOCKER): a concealed paste logs no payload AND no size.
    func testPastingASecretLogsNoPayloadAndNoSize() {
        let request = PasteRequest(formats: [], plainText: secret, concealed: true, sourceBundleID: nil)
        let message = LogMessage.paste(request: request, targetApp: "VS Code")
        XCTAssertEqual(message, "Paste command sent to VS Code · credential")
        XCTAssertFalse(message.contains(secret), "a paste line must never carry the secret plaintext")
        XCTAssertFalse(message.contains(where: \.isNumber), "a credential paste discloses no byte size")
    }

    func testPasteNamesNoByteCount() {
        let text = "hello"
        let request = PasteRequest(formats: [], plainText: text, concealed: false, sourceBundleID: nil)
        let message = LogMessage.paste(request: request, targetApp: "Notes")
        XCTAssertEqual(message, "Paste command sent to Notes")
    }

    func testCopyToClipboardMirrorsPasteDiscipline() {
        let concealed = PasteRequest(formats: [], plainText: secret, concealed: true, sourceBundleID: nil)
        XCTAssertEqual(LogMessage.copyToClipboard(request: concealed), "Copied a credential to clipboard")
        XCTAssertFalse(LogMessage.copyToClipboard(request: concealed).contains(secret))

        let plain = PasteRequest(formats: [], plainText: "abc", concealed: false, sourceBundleID: nil)
        XCTAssertEqual(LogMessage.copyToClipboard(request: plain), "Copied to clipboard")
    }

    // A password the classifier missed must not leave its length behind.
    func testTextCopyLineNamesNoByteCount() {
        let item = ClipItem(contentRefs: [], primaryType: .text, byteSize: 987,
                            contentHash: Data(), encryption: EncryptionMetadata(keyID: UUID()))
        XCTAssertEqual(LogMessage.stored(item: item, sourceAppName: "VS Code"), "Copied from VS Code · text")
    }

    // Images keep their size: it says nothing about a secret.
    func testImageCaptureLineKeepsItsSize() {
        let item = ClipItem(contentRefs: [], primaryType: .image, byteSize: 2048,
                            contentHash: Data(), encryption: EncryptionMetadata(keyID: UUID()))
        XCTAssertEqual(LogMessage.stored(item: item, sourceAppName: "Safari"),
                       "Captured image from Safari · \(LogMessage.formatBytes(2048)) · image")
    }
}

#if canImport(AppKit)
extension LogMessageTests {
    // L2 (ui-15): the .accessUndecided skip maps to an .info, metadata-only line naming the source
    // app and the reason. Mirrors the .accessDenied phrasing; never carries content.
    func testAccessUndecidedSkipPhrase() {
        let (level, message) = LogMessage.skip(
            reason: .accessUndecided, sourceAppName: "Notes",
            maxImageBytes: 0, maxInlineTextBytes: 0
        )
        XCTAssertEqual(level, .info)
        XCTAssertEqual(message, "Skipped copy from Notes · clipboard access undecided")
    }

    // fix-19: the oversized-text skip line is .info (a notable capture observation, like oversizedImage),
    // names the reason via the INLINE-TEXT cap (never maxImageBytes), and carries no content. The two
    // caps are passed distinctly here to prove the text line reads maxInlineTextBytes.
    func testOversizedTextSkipPhrase() {
        let (level, message) = LogMessage.skip(
            reason: .oversizedText, sourceAppName: "Safari",
            maxImageBytes: 10 * 1024 * 1024, maxInlineTextBytes: 512
        )
        XCTAssertEqual(level, .info)
        XCTAssertEqual(message, "Skipped text · over \(LogMessage.formatBytes(512)) cap",
                       "the text skip line reads the inline-text cap, not the image cap")
    }
}
#endif
