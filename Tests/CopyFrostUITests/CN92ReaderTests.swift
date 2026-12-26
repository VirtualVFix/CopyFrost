// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import CoreGraphics
import Foundation
import XCTest
@testable import CopyFrostUI

final class CN92ReaderTests: XCTestCase {
    private func movie() throws -> HistoryMedia {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let sample = root.appendingPathComponent("UITestHost/Samples/EveningSail.mp4")
        return .inline(uti: "public.mpeg-4", data: try XCTUnwrap(try? Data(contentsOf: sample)))
    }

    private func preparedMovie() async throws -> PreparedMedia {
        let preview = try await MediaPreviewSupport.prepare(movie(), type: .video, pixels: nil)
        XCTAssertNil(preview.image)
        XCTAssertGreaterThan(try XCTUnwrap(preview.metadata.width), 0)
        return preview
    }

    private func sampleFrame() throws -> CGImage {
        try XCTUnwrap(CGContext(data: nil, width: 2, height: 1, bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage())
    }

    func testLateMetadataTimeoutDuringPosterCannotRevokePlayback() async throws {
        let preview = try await preparedMovie()
        defer { preview.close() }
        let reader = try XCTUnwrap(preview.asset)
        let frame = try sampleFrame()
        let image = try await reader.requestPoster { result in
            reader.cancel(ifLoadingMetadata: true)
            result.yield(frame)
        } cancel: { XCTFail("Completed generation was cancelled") }
        XCTAssertEqual(image?.width, 2)
        try reader.permitPlayback()
        reader.cancel()
        try preview.source.verify()
        XCTAssertThrowsError(try reader.permitPlayback())
    }

    func testMetadataTimeoutWinsBeforeCompletionAndCannotBeUndone() async throws {
        let source = try MediaSource(movie())
        defer { source.close() }
        let reader = try MediaAsset(source: source)
        reader.cancel(ifLoadingMetadata: true)
        do {
            _ = try await reader.details(video: true, posterSize: nil)
            XCTFail("Cancelled metadata was accepted")
        } catch {
            XCTAssertEqual(error as? MediaPreviewError, .unavailable)
        }
        try source.verify()
        XCTAssertThrowsError(try reader.permitPlayback())
    }

    func testPosterDeadlineCancelsOnlyTheGenerator() async throws {
        let preview = try await preparedMovie()
        defer { preview.close() }
        let reader = try XCTUnwrap(preview.asset)
        var cancelled = false
        let image = try await reader.requestPoster(timeout: .zero) { _ in
            // Simulate a decoder that never calls back.
        } cancel: { cancelled = true }
        XCTAssertNil(image)
        XCTAssertTrue(cancelled)
        try reader.permitPlayback()
        preview.close()
        XCTAssertThrowsError(try reader.permitPlayback())
    }

    func testCancellingPendingPosterLeavesSelectedReaderLive() async throws {
        let preview = try await preparedMovie()
        defer { preview.close() }
        let reader = try XCTUnwrap(preview.asset)
        let (started, signal) = AsyncStream<Void>.makeStream()
        let task = Task {
            var cancelled = false
            defer { signal.finish() }
            do {
                _ = try await reader.requestPoster { _ in signal.yield(()) } cancel: { cancelled = true }
                XCTFail("A cancelled poster request succeeded")
            } catch {
                XCTAssertTrue(error is CancellationError)
            }
            return cancelled
        }
        var iterator = started.makeAsyncIterator()
        _ = await iterator.next()
        task.cancel()
        let cancelled = await task.value
        XCTAssertTrue(cancelled)
        try reader.permitPlayback()
    }

    func testReaderRevocationStopsPendingPosterAndRejectsNewRequests() async throws {
        let preview = try await preparedMovie()
        defer { preview.close() }
        let reader = try XCTUnwrap(preview.asset)
        var cancelled = false
        do {
            _ = try await reader.requestPoster { _ in reader.cancel() } cancel: { cancelled = true }
            XCTFail("A revoked reader completed a poster request")
        } catch {
            XCTAssertEqual(error as? MediaPreviewError, .unavailable)
        }
        XCTAssertTrue(cancelled)
        try preview.source.verify()
        XCTAssertThrowsError(try reader.permitPlayback())
        do {
            _ = try await reader.videoPoster(maxPixelSize: 64)
            XCTFail("A revoked reader generated another poster")
        } catch {
            XCTAssertEqual(error as? MediaPreviewError, .unavailable)
        }
    }

    func testSourceLossDiscardsAnAlreadyDecodedFrame() async throws {
        let preview = try await preparedMovie()
        defer { preview.close() }
        let reader = try XCTUnwrap(preview.asset)
        let frame = try sampleFrame()
        do {
            _ = try await reader.requestPoster { result in
                result.yield(frame)
                preview.source.close()
            } cancel: {}
            XCTFail("A poster was delivered after source loss")
        } catch {
            XCTAssertEqual(error as? MediaPreviewError, .unavailable)
        }
        XCTAssertThrowsError(try reader.permitPlayback())
    }
}
