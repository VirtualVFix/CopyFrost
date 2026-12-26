// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import CopyFrostCore

final class ClassifierTests: XCTestCase {
    let classifier = Classifier()

    func testConcealedMarkerDrops() {
        let outcome = classifier.classify(text: "secret", types: [PasteboardMarker.concealed.rawValue])
        XCTAssertEqual(outcome.rule, .drop)
    }

    func testTransientMarkerDrops() {
        let outcome = classifier.classify(text: nil, types: [PasteboardMarker.transient.rawValue])
        XCTAssertEqual(outcome.rule, .drop)
    }

    func testGithubPATIsCredentialShape() {
        let pat = "ghp_" + String(repeating: "A", count: 40)
        let outcome = classifier.classify(text: pat, types: [PasteboardUTI.utf8PlainText])
        XCTAssertEqual(outcome.rule, .shortTTL)
        XCTAssertTrue(outcome.labels.contains(.githubPAT))
    }

    func testJWTIsCredentialShape() {
        let jwt = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"
        let outcome = classifier.classify(text: jwt, types: [PasteboardUTI.utf8PlainText])
        XCTAssertEqual(outcome.rule, .shortTTL)
        XCTAssertTrue(outcome.labels.contains(.jwt))
    }

    func testAWSKey() {
        let key = "AKIAIOSFODNN7EXAMPLE"
        let outcome = classifier.classify(text: key, types: [PasteboardUTI.utf8PlainText])
        XCTAssertTrue(outcome.labels.contains(.awsKey))
        XCTAssertEqual(outcome.rule, .shortTTL)
    }

    func testPathUncertaintyAndRecognizedSecretsUseDifferentRetention() {
        for text in ["https://example.org/guides/Local-Notes-2026", "/Users/Example/Archive/Local-Notes-2026"] {
            let result = classifier.classify(text: text, types: [])
            XCTAssertEqual(result.rule, .storeMasked)
            XCTAssertFalse(result.labels.contains(where: { $0.isCredentialShape }))
        }
        let fixture = String(repeating: "a", count: 40)
        for text in ["https://example.org/?access_token=" + fixture, "paste ghp_" + fixture + " here",
                     "https://example.org/?value=ghp_" + fixture, "-----BEGIN PRIVATE KEY-----"] {
            XCTAssertEqual(classifier.classify(text: text, types: []).rule, .shortTTL)
        }
    }

    func testEmbeddedURLCredentialsOverrideOrdinaryEmailAndProse() {
        let marker = String(repeating: "A", count: 40)
        let samples = [
            "Visit https://demo:sample@example.org/path now",
            "Visit https://demo:a'b@example.org/path now",
            "Contact user@example.org\nSee <HTTPS://demo:sample@example.org/a>.",
            "Visit (https://example.org/%67hp%5F" + marker + ") now",
            "Look here https://example.org/?access%5Ftoken%3D" + marker + " today",
            "Start https://example.org/ and then https://demo%3Asample@example.org/path"
        ]
        for sample in samples {
            let outcome = classifier.classify(text: sample, types: [])
            XCTAssertTrue(outcome.labels.contains(where: { $0.isCredentialShape }))
            XCTAssertEqual(outcome.rule, .shortTTL)
        }
        let ordinary = classifier.classify(text: "Please email user@example.org or visit https://example.org", types: [])
        XCTAssertEqual(ordinary.rule, .tag)
        XCTAssertTrue(ordinary.labels.contains(.email))
    }

    func testEmbeddedUncertainQueryIsMaskedWithoutCredentialTTL() {
        let result = classifier.classify(text: "Read https://example.org/?q=sample later", types: [])
        XCTAssertEqual(result.rule, .storeMasked)
    }

    func testUninspectedTailCannotBecomePreviewable() {
        let text = String(repeating: "words ", count: 12_000) + "trailing text"
        XCTAssertEqual(classifier.classify(text: text, types: []).rule, .storeMasked)
    }

    func testHighEntropyToken() {
        let token = "x9F2vBq7Z3pLs6Wm4Yt8H1eK0NjQ"
        let outcome = classifier.classify(text: token, types: [PasteboardUTI.utf8PlainText])
        XCTAssertTrue(outcome.labels.contains(.highEntropySecret))
    }

    func testLuhnValidCreditCardDetected() {
        let card = "4111 1111 1111 1111"
        XCTAssertTrue(FormatMatcher.containsLuhnValidCardNumber(card))
    }

    func testEmailIsTaggedNotShortTTL() {
        let outcome = classifier.classify(text: "user@example.com", types: [PasteboardUTI.utf8PlainText])
        XCTAssertTrue(outcome.labels.contains(.email))
        XCTAssertEqual(outcome.rule, .tag)
    }

    func testPlainProseIsNotFlagged() {
        // A no-op tagger so this proves only the format + entropy layers don't
        // false-positive on plain prose; the live NER's behaviour on prose is
        // covered by SystemPIITaggerTests.testRealTaggerIgnoresPlainProse. Without
        // it, an OS NLTagger model update that tagged a token here as a name would
        // flip [] -> [.personName] and break CI.
        let classifier = Classifier(pii: NoopPIITagger())
        let outcome = classifier.classify(text: "Hello, can we meet at 3pm to review the rate-limit fix?",
                                          types: [PasteboardUTI.utf8PlainText])
        XCTAssertEqual(outcome.rule, .tag)
        XCTAssertTrue(outcome.labels.isEmpty)
    }
}

/// A no-op `PIITagging` that returns no labels for any input, so the prose test
/// above exercises only the format/entropy layers deterministically. (`StubPIITagger`
/// in `ClassifierPIITests.swift` is file-private there, hence this local fake.)
private struct NoopPIITagger: PIITagging {
    func labels(in text: String) -> Set<ClassifierLabel> { [] }
}
