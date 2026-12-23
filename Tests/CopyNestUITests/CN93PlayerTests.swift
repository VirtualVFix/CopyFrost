// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyNestCore
import CoreGraphics
import XCTest
@testable import CopyNestUI

@MainActor
final class CN93PlayerTests: XCTestCase {
    func testMetadataAndReaderAreReadyWhilePosterIsSuspended() async throws {
        let model = MediaPreviewModel()
        let movie = PendingMovie()
        let load = movie.select(in: model)
        defer { load.cancel(); model.reset(); movie.finish() }
        let poster = try await movie.started(in: model)

        XCTAssertEqual(model.preview?.metadata.duration, 6)
        XCTAssertNil(model.preview?.image)
        XCTAssertNil(model.player)
        XCTAssertFalse(model.playing)
        let reader = try XCTUnwrap(model.preview?.asset)
        XCTAssertTrue(reader === movie.reader)
        try reader.permitPlayback()

        let frame = try image()
        movie.finish(frame)
        await poster.value
        XCTAssertTrue(model.preview?.image === frame)
        XCTAssertNil(model.player)
        XCTAssertFalse(model.playing)
        try reader.permitPlayback()
    }

    func testPosterFailureLeavesNewSelectionPlayableWithoutPreviousFrame() async throws {
        let model = MediaPreviewModel()
        let first = PendingMovie()
        let oldLoad = first.select(in: model)
        defer { oldLoad.cancel(); model.reset(); first.finish() }
        let oldPoster = try await first.started(in: model)
        first.finish(try image())
        await oldPoster.value
        XCTAssertNotNil(model.preview?.image)

        let next = PendingMovie()
        let load = next.select(in: model)
        defer { load.cancel(); next.finish() }
        let poster = try await next.started(in: model)
        XCTAssertNil(model.preview?.image)
        next.finish()
        await poster.value
        XCTAssertNil(model.error)
        XCTAssertNil(model.preview?.image)
        XCTAssertEqual(model.preview?.metadata.duration, 6)
        XCTAssertNil(model.player)
        try XCTUnwrap(model.preview?.asset).permitPlayback()
    }

    func testLatePosterCannotReplaceReselectedMovie() async throws {
        let model = MediaPreviewModel()
        let first = PendingMovie()
        let oldLoad = first.select(in: model)
        defer { oldLoad.cancel(); model.reset(); first.finish() }
        let oldPoster = try await first.started(in: model)
        let oldReader = try XCTUnwrap(model.preview?.asset)

        let next = PendingMovie()
        let load = next.select(in: model)
        defer { load.cancel(); next.finish() }
        let poster = try await next.started(in: model)
        XCTAssertTrue(oldPoster.isCancelled)
        XCTAssertThrowsError(try oldReader.permitPlayback())
        let frame = try image()
        next.finish(frame)
        await poster.value
        first.finish(try image())
        await oldPoster.value
        XCTAssertTrue(model.preview?.image === frame)
        XCTAssertTrue(model.preview?.asset === next.reader)
        XCTAssertNil(model.error)
    }

    func testSourceLossCancelsPendingPosterBeforeItReturns() async throws {
        let model = MediaPreviewModel()
        let movie = PendingMovie()
        let load = movie.select(in: model)
        defer { load.cancel(); model.reset(); movie.finish() }
        let poster = try await movie.started(in: model)
        let source = try XCTUnwrap(model.preview?.source)
        source.close()
        guard await reachedTestGate({ model.error == .unavailable }) else { return }
        XCTAssertTrue(poster.isCancelled)
        movie.finish(try image())
        await poster.value
        XCTAssertNil(model.preview)
        XCTAssertEqual(model.error, .unavailable)
    }

    func testPosterDeliveryRechecksSourceAfterDecode() async throws {
        let model = MediaPreviewModel()
        let movie = PendingMovie()
        let load = movie.select(in: model)
        defer { load.cancel(); model.reset(); movie.finish() }
        let poster = try await movie.started(in: model)
        let source = try XCTUnwrap(model.preview?.source)
        source.close()
        movie.finish(try image())
        await poster.value
        XCTAssertNil(model.preview)
        XCTAssertEqual(model.error, .unavailable)
    }

    func testCancellingLoadRevokesReaderWithoutWaitingForPoster() async throws {
        let model = MediaPreviewModel()
        let movie = PendingMovie()
        let load = movie.select(in: model)
        defer { load.cancel(); model.reset(); movie.finish() }
        let poster = try await movie.started(in: model)
        let reader = try XCTUnwrap(model.preview?.asset)
        load.cancel()
        guard await reachedTestGate({ model.preview == nil }) else { return }
        XCTAssertTrue(poster.isCancelled)
        XCTAssertThrowsError(try reader.permitPlayback())
        movie.finish(try image())
        await poster.value
        XCTAssertNil(model.preview)
        XCTAssertNil(model.error)
    }

    private func image() throws -> CGImage {
        let context = try XCTUnwrap(CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        return try XCTUnwrap(context.makeImage())
    }
}

@MainActor
private final class PendingMovie {
    private(set) var reader: MediaAsset?
    private var request: CheckedContinuation<CGImage, any Error>?

    func select(in model: MediaPreviewModel) -> Task<Void, Never> {
        let media = HistoryMedia.inline(uti: "public.mpeg-4", data: Data("0000ftyp".utf8))
        return Task {
            await model.load(media, type: .video, prepare: { media, type, pixels in
                XCTAssertEqual(type, .video)
                XCTAssertNil(pixels)
                let source = try MediaSource(media)
                var metadata = source.metadata
                metadata.duration = 6
                return PreparedMedia(source: source, metadata: metadata, asset: try MediaAsset(source: source))
            }, videoPoster: { reader, size in
                XCTAssertEqual(size, MediaPreviewSupport.maxDimension)
                self.reader = reader
                // Simulate a decoder that may still deliver a frame after cancellation.
                return try await withCheckedThrowingContinuation { self.request = $0 }
            })
        }
    }

    func started(in model: MediaPreviewModel) async throws -> Task<Void, Never> {
        _ = await reachedTestGate { self.request != nil }
        return try XCTUnwrap(model.posterTask)
    }

    func finish(_ image: CGImage? = nil) {
        if let image { request?.resume(returning: image) }
        else { request?.resume(throwing: MediaPreviewError.unsupported) }
        request = nil
    }
}
