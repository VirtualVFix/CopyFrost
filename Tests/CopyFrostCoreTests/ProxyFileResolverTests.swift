// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import CryptoKit
@testable import CopyFrostCore

final class ProxyFileResolverTests: XCTestCase {
    private let resolver = FileResolver()

    func testEncodingIsBoundedAndIdentityIsIndependentOfBookmarkAndName() throws {
        let directory = try makeSyntheticDirectory()
        let url = directory.appendingPathComponent("one.txt")
        let moved = directory.appendingPathComponent("two.txt")
        try Data([1]).write(to: url)
        let first = try resolver.capture(url)
        let data = try first.encoded()
        let decoded = try FileReference.decode(data)
        XCTAssertTrue(decoded == first)
        XCTAssertEqual(resolver.availability(of: decoded), .available)
        XCTAssertThrowsError(try FileReference.decode(data.dropLast()))
        var damaged = data
        damaged[damaged.endIndex - 1] = 1
        XCTAssertThrowsError(try FileReference.decode(damaged))

        try FileManager.default.moveItem(at: url, to: moved)
        let linked = try resolver.relink(decoded, to: moved)
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        XCTAssertTrue(first.fingerprint(using: crypto) == linked.fingerprint(using: crypto))
        let large = directory.appendingPathComponent("different.txt")
        try Data(repeating: 0x2a, count: 100_000).write(to: large)
        let other = try resolver.capture(large)
        XCTAssertEqual(try other.encoded().count, data.count)
        XCTAssertFalse(first.fingerprint(using: crypto) == other.fingerprint(using: crypto))
        XCTAssertThrowsError(try resolver.relink(decoded, to: large))
    }

    func testReplacementAndEditedOriginalCannotReuseAccess() throws {
        let directory = try makeSyntheticDirectory()
        let url = directory.appendingPathComponent("sample.txt")
        try Data([1]).write(to: url)
        let original = try resolver.capture(url)
        let lease = try resolver.openPreview(original)
        defer { lease.close() }
        XCTAssertTrue(try lease.withVerifiedURL { $0.lastPathComponent == url.lastPathComponent })
        try Data([1, 2]).write(to: url)
        XCTAssertThrowsError(try lease.verifiedURL())
        XCTAssertEqual(resolver.availability(of: original), .unavailable)
        XCTAssertThrowsError(try resolver.relink(original, to: url))

        let edited = try resolver.capture(url)
        let observation = try resolver.observe(edited)
        defer { observation.close() }
        try Data([1, 2]).write(to: url, options: .atomic)
        XCTAssertEqual(observation.poll(), .unavailable)
        XCTAssertEqual(resolver.availability(of: edited), .unavailable)
        XCTAssertThrowsError(try resolver.withVerifiedURL(edited) { _ in XCTFail("Replacement was exposed") })
        XCTAssertThrowsError(try resolver.relink(edited, to: url))
    }

    func testPreviewCloseAndObservationCloseRevokeAccess() throws {
        let directory = try makeSyntheticDirectory()
        let url = directory.appendingPathComponent("picture.png")
        try Data([1]).write(to: url)
        let ref = try resolver.capture(url)
        let lease = try resolver.openPreview(ref)
        let observation = try resolver.observe(ref)
        XCTAssertEqual(observation.poll(), .available)
        lease.close()
        lease.close()
        XCTAssertThrowsError(try lease.verifiedURL())
        observation.close()
        observation.close()
        XCTAssertEqual(observation.poll(), .unavailable)
        XCTAssertEqual(resolver.availability(of: ref), .available)
    }

    func testOnlyLiveDescriptorCanConfirmUnlink() throws {
        let directory = try makeSyntheticDirectory()
        let url = directory.appendingPathComponent("note.txt")
        try Data([1]).write(to: url)
        let ref = try resolver.capture(url)
        let observation = try resolver.observe(ref)
        defer { observation.close() }
        try FileManager.default.removeItem(at: url)
        XCTAssertEqual(resolver.availability(of: ref), .unavailable)
        XCTAssertEqual(observation.poll(), .deleted)
        try Data([1]).write(to: url)
        XCTAssertEqual(observation.poll(), .unavailable)
        XCTAssertThrowsError(try resolver.relink(ref, to: url))
    }

    func testRejectsDirectoriesLinksAndNonlocalOrAmbiguousOffers() throws {
        let directory = try makeSyntheticDirectory()
        let url = directory.appendingPathComponent("one.txt")
        let link = directory.appendingPathComponent("alias.txt")
        try Data([1]).write(to: url)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
        XCTAssertThrowsError(try resolver.capture(link))
        XCTAssertThrowsError(try resolver.capture(directory))
        for value in ["https://example.invalid/a", "file://example.invalid/a", "file:///a%00b",
                      "file:///a%2fb", "file:///a#fragment", "file:///a?query", "file:relative"] {
            XCTAssertTrue(FileResolver.localURL(from: Data(value.utf8)) == nil)
        }
    }

    func testCleanupOnlyAppliesToNewConfirmedEventsAndNeverToPins() {
        for bin in [false, true] {
            for deletion in [false, true] {
                let policy = ProxyPolicy(removeOnBin: bin, removeOnDelete: deletion)
                for pinned in [false, true] {
                    let allowed = !pinned
                    XCTAssertEqual(FileAvailability.inBin.shouldRemoveReference(after: .available, policy: policy,
                                                                                 pinned: pinned), bin && allowed)
                    for previous in [FileAvailability.available, .inBin] {
                        XCTAssertEqual(FileAvailability.deleted.shouldRemoveReference(after: previous, policy: policy,
                                                                                        pinned: pinned), deletion && allowed)
                    }
                    for state in [FileAvailability.available, .inBin, .deleted, .unavailable] {
                        XCTAssertFalse(state.shouldRemoveReference(after: state, policy: policy, pinned: pinned))
                        XCTAssertFalse(state.shouldRemoveReference(after: .unavailable, policy: policy, pinned: pinned))
                        XCTAssertFalse(FileAvailability.unavailable.shouldRemoveReference(after: state, policy: policy,
                                                                                           pinned: pinned))
                    }
                }
            }
        }
    }
}

extension XCTestCase {
    /// A new name each time, without digits. About one UUID in 8,000 passes the card number check,
    /// and the capture code then files the copy as a credential.
    func syntheticName() -> String {
        let letters = Array("GHIJKLMNOP")
        return String(UUID().uuidString.map { $0.wholeNumberValue.map { letters[$0] } ?? $0 })
    }

    func makeSyntheticDirectory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(syntheticName(), isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }
}
