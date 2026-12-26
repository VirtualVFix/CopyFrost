// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Combine
import CopyFrostCore
import SwiftUI
import XCTest
@testable import CopyFrostUI

@MainActor
final class ViewMediaEligibilityTests: XCTestCase {
    private func row(_ type: PrimaryType = .image, id: UUID = UUID(), revision: UUID? = UUID(),
                     availability: FileAvailability? = nil, redacted: Bool = false,
                     expires: Date? = nil, original: Bool = false) -> HistoryRow {
        HistoryRow(id: id, primaryType: type, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: Date(timeIntervalSince1970: 1), expiresAt: expires, pinned: false,
                   redacted: redacted, byteSize: 1, preview: "", labels: [], revision: revision,
                   fileAvailability: availability, hasFileURL: original)
    }

    private func panel(with item: HistoryRow) async throws -> HistoryPanelViewModel {
        let model = try CN91DeliveryFixture().model
        model.setAvailableTransforms(TransformConfig.empty.availableTransforms())
        await model.reload()
        model.rows = [item]
        model.select(item.id)
        return model
    }

    private func imageFile() throws -> URL {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let bytes = try Data(contentsOf: root.appendingPathComponent("UITestHost/Samples/EveningSail.jpg"))
        return try mediaFixture(bytes, ext: "jpg")
    }

    func testColdPreviewOffersTransformOnlyWhileOriginalIsAvailable() async throws {
        let item = row(original: true)
        let vm = try await panel(with: item)
        defer { vm.panelDidHide() }
        vm.settings.previewPaneEnabled = true
        vm.onActivityMedia = { _, _ in XCTFail("Opening a preview must not run a transform") }
        let file = try imageFile()
        let original = HistoryMedia.original(try FileResolver().capture(file))
        XCTAssertTrue(PreviewIdentity.matchesMedia(original, row: item))
        let preview = MediaPreviewModel()
        let access = PreviewActionAccess(row: item, recording: false, revealed: false)
        func choices() -> PreviewTransformChoices {
            access.transformChoices(file: false, editable: false, in: vm, preview: preview)
        }
        XCTAssertTrue(choices().hasMedia)
        XCTAssertTrue(choices().all.isEmpty)
        let load = Task { await preview.load(original, type: .image) }
        defer { load.cancel(); preview.reset() }
        guard await reachedTestGate({ preview.preview != nil || preview.error != nil }) else { return }
        XCTAssertNil(preview.error)
        let prepared = try XCTUnwrap(preview.preview)
        XCTAssertNotNil(prepared.image)
        XCTAssertTrue(prepared.metadata.summary.contains("960 × 540 px"))
        XCTAssertEqual(choices().all.map(\.id), ["dimensions"])

        try FileManager.default.removeItem(at: file)
        guard await reachedTestGate({ preview.error != nil }) else { return }
        XCTAssertEqual(preview.error, .unavailable)
        XCTAssertNil(preview.preview)
        XCTAssertTrue(item.isSelectedInPreview(vm))
        XCTAssertTrue(choices().hasMedia, "Selection must still allow media while the source is unavailable")
        XCTAssertTrue(choices().all.isEmpty)
    }

    func testOriginalReplacedDuringPreparationNeverBecomesReady() async throws {
        let bytes = Data("Synthetic document".utf8)
        let file = try mediaFixture(bytes, ext: "txt")
        let original = HistoryMedia.original(try FileResolver().capture(file))
        let model = MediaPreviewModel()
        defer { model.reset() }
        var ready = 0
        let observation = model.$preview.sink { if $0 != nil { ready += 1 } }
        defer { observation.cancel() }

        let load = Task { await model.load(original, type: .file) }
        defer { load.cancel() }
        guard await reachedTestGate({ model.preview != nil || model.error != nil }) else { return }
        XCTAssertEqual(ready, 1)
        XCTAssertNotNil(model.preview?.text)
        model.reset()
        load.cancel()
        await load.value

        let reload = Task {
            await model.load(original, type: .file, prepare: { media, type, pixels in
                let prepared = try await MediaPreviewSupport.prepare(media, type: type, pixels: pixels)
                try bytes.write(to: file, options: .atomic)
                return prepared
            })
        }
        defer { reload.cancel() }
        guard await reachedTestGate({ model.error != nil }) else { return }
        XCTAssertEqual(model.error, .unavailable)
        XCTAssertNil(model.preview)
        XCTAssertEqual(ready, 1, "The replacement must never enable a transform, even before the first poll")
    }

    func testOpenPeekRechecksOriginalWhenChoosingAnActionBeforeTheNextPoll() async throws {
        for mode in [PanelDisplayMode.full, .strip] {
            let item = row(original: true)
            let vm = try await panel(with: item)
            defer { vm.panelDidHide() }
            vm.settings.previewPaneEnabled = false
            vm.displayMode = mode
            vm.togglePeek()
            var requests: [ActivityMediaAction] = []
            vm.onActivityMedia = { _, action in requests.append(action) }
            let file = try imageFile()
            let original = HistoryMedia.original(try FileResolver().capture(file))
            let preview = MediaPreviewModel()
            let action = ActivityMediaAction.dimensions
            action.request(for: item, in: vm, preview: preview)
            XCTAssertTrue(requests.isEmpty)
            let load = Task { await preview.load(original, type: .image) }
            defer { load.cancel(); preview.reset() }
            guard await reachedTestGate({ preview.preview != nil || preview.error != nil }) else { return }
            action.request(for: item, in: vm, preview: preview)
            XCTAssertEqual(requests, [.dimensions])

            try Data(contentsOf: file).write(to: file, options: .atomic)
            XCTAssertTrue(action.isSelected(item, in: vm))
            action.request(for: item, in: vm, preview: preview)
            XCTAssertEqual(requests, [.dimensions])
            XCTAssertEqual(preview.error, .unavailable)
            XCTAssertNil(preview.preview)
        }
    }

    func testPreviewMoreUsesDeliveryVerbOnlyForTextChoicesOnCaptionedImage() throws {
        let item = HistoryRow(id: UUID(), primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                              capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: false,
                              byteSize: 1, preview: "", labels: [], hasPlainText: true, revision: UUID())
        let trim = BuiltinTransform.trimWhitespace.id
        let dimensions = TransformID("builtin.dimensions")
        for automatic in [true, false] {
            func parent(mediaReady: Bool, text: [Transform]) throws -> RowMenuEntry {
                let choices = PreviewTransformChoices(media: [.dimensions], text: text,
                                                      pinIDs: ["trim"], mediaReady: mediaReady)
                let entries = PreviewMoreMenu.sections(row: item, locked: false, recording: false, revealed: false,
                                                       canEdit: true, file: false, customExpiration: false,
                                                       autoPasteEnabled: automatic, choices: choices).flatMap { $0 }
                return try XCTUnwrap(entries.first { $0.id == "transform" })
            }
            let caption = try parent(mediaReady: false, text: [.builtin(.trimWhitespace)])
            XCTAssertEqual(caption.title, automatic ? "Paste with transform" : "Copy with transform")
            XCTAssertEqual(caption.submenu.compactMap(\.action), [.pasteWithTransform(trim)])

            let mixed = try parent(mediaReady: true, text: [.builtin(.trimWhitespace)])
            XCTAssertEqual(mixed.title, "Transform")
            XCTAssertEqual(mixed.submenu.compactMap(\.action), [.pasteWithTransform(trim), .pasteWithTransform(dimensions)])

            let media = try parent(mediaReady: true, text: [])
            XCTAssertEqual(media.title, "Transform")
            XCTAssertEqual(media.submenu.compactMap(\.action), [.pasteWithTransform(dimensions)])
        }
    }

    func testPreviewMoreDispatchesPinnedNamedImageThroughReviewAndRejectsStaleChoices() async throws {
        let item = HistoryRow(id: UUID(), primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                              capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: false,
                              byteSize: 1, preview: "", labels: [], fileName: "Evening sail.jpg",
                              hasPlainText: true, revision: UUID())
        let vm = try await panel(with: item)
        defer { vm.panelDidHide() }
        vm.settings.previewPaneEnabled = false
        vm.displayMode = .strip
        vm.togglePeek()
        vm.settings.activitySelections.transforms = "custom"
        vm.settings.activitySelections.customTransforms = ["fileName", "trim", "dimensions"]
        vm.setAvailableTransforms([.builtin(.imageMd), .builtin(.trimWhitespace), .builtin(.fileName), .builtin(.duration)])
        var reviews: [ActivityMediaAction] = []
        vm.onActivityMedia = { _, action in reviews.append(action) }
        let access = PreviewActionAccess(row: item, recording: false, revealed: false)
        let preview = MediaPreviewModel()
        let controller = PreviewController()
        controller.bind(to: vm)
        func choices() -> PreviewTransformChoices {
            access.transformChoices(file: false, editable: true, in: vm, preview: preview)
        }
        let trim = BuiltinTransform.trimWhitespace.id
        XCTAssertEqual(choices().all.map(\.id), ["trim"])
        let media = HistoryMedia.inline(uti: "public.jpeg", data: try Data(contentsOf: imageFile()))
        let load = Task { await preview.load(media, type: .image) }
        defer { load.cancel(); preview.reset() }
        guard await reachedTestGate({ preview.preview != nil || preview.error != nil }) else { return }
        let menu = choices()
        let entries = PreviewMoreMenu.sections(row: item, locked: false, recording: false, revealed: false,
                                               canEdit: true, file: false, customExpiration: false, choices: menu)
            .flatMap { $0 }
        let parent = try XCTUnwrap(entries.first { $0.id == "transform" })
        XCTAssertEqual(parent.title, "Transform")
        let children = parent.submenu
        XCTAssertEqual(children.map(\.title), [ActivityMediaAction.fileName.title, BuiltinTransform.trimWhitespace.title,
                                              ActivityMediaAction.dimensions.title, ActivityMediaAction.imageMd.title])
        let named = try XCTUnwrap(children.first?.action)
        func pick(_ action: RowMenuAction) {
            menu.choice(for: action)?.request(access: access, file: false, editable: true, in: vm,
                                              preview: preview, controller: controller)
        }
        pick(named)
        XCTAssertEqual(reviews, [.fileName])
        XCTAssertNil(vm.lastTransformID)
        await preview.load(.inline(uti: PasteboardUTI.png, data: Data([0])), type: .image)
        XCTAssertNotNil(preview.error)
        pick(named)
        XCTAssertEqual(reviews, [.fileName])
        XCTAssertNil(vm.lastTransformID)
        XCTAssertEqual(choices().all.map(\.id), ["trim"])
        vm.closePeek()
        pick(.pasteWithTransform(trim))
        XCTAssertNil(vm.lastTransformID)
        vm.togglePeek()
        pick(.pasteWithTransform(trim))
        XCTAssertNil(vm.lastTransformID)
        choices().choice(for: .pasteWithTransform(trim))?.request(
            access: access, file: false, editable: true, in: vm, preview: preview, controller: controller
        )
        XCTAssertEqual(vm.lastTransformID, trim)
    }

    func testPreviewMoreOnlyOffersCompatibleBinaryActionsOnAvailableUnmaskedRows() throws {
        let choices = PreviewTransformChoices(media: [.dimensions, .frame, .mediaInfo, .duration, .fileName],
                                              text: [.builtin(.trimWhitespace)], pinIDs: ["duration", "trim", "frame"])
        func submenu(_ item: HistoryRow, masked: Bool = false, locked: Bool = false) -> RowMenuEntry? {
            PreviewMoreMenu.sections(row: item, locked: locked, recording: masked, revealed: true,
                                     canEdit: false, file: false, customExpiration: false, choices: choices)
                .flatMap { $0 }.first { $0.id == "transform" }
        }
        let video = try XCTUnwrap(submenu(row(.video)))
        XCTAssertEqual(video.title, "Transform")
        XCTAssertNil(video.keyHint)
        XCTAssertEqual(video.submenu.map(\.title), ["Duration as timecode", "Save frame as PNG…", "Media summary"])
        XCTAssertEqual(submenu(row(.music))?.submenu.map(\.title), ["Duration as timecode", "Media summary"])
        XCTAssertEqual(submenu(row())?.submenu.map(\.title), ["Image dimensions"])
        XCTAssertNil(submenu(row(), masked: true))
        XCTAssertNil(submenu(row(), locked: true))
        for unavailable in [row(redacted: true), row(revision: nil), row(expires: .distantPast),
                            row(availability: .inBin), row(availability: .deleted), row(availability: .unavailable)] {
            XCTAssertNil(submenu(unavailable))
        }
    }

    func testFailedMediaKeepsCaptionTransformsWithoutRedirectingNamedActions() {
        let choices = PreviewTransformChoices(media: [.dimensions, .imageMd, .fileName],
                                              text: [.builtin(.fileName), .builtin(.imageMd), .builtin(.trimWhitespace)],
                                              pinIDs: ["fileName", "trim"], mediaReady: false)
        XCTAssertEqual(choices.all.map(\.id), ["trim"])
        XCTAssertEqual(choices.pins.map(\.id), ["trim"])
        XCTAssertTrue(choices.unpinned.isEmpty)
    }

    func testMediaReviewUnavailableFeedbackHasAnEnglishFallback() {
        XCTAssertEqual(ActivityMediaReview.unavailableMessage, "This item is unavailable. Check the original and try again.")
    }

    func testDisabledDurationCannotBeInvokedFromAnOpenPreview() async throws {
        let audio = row(.music)
        let model = try await panel(with: audio)
        defer { model.panelDidHide() }
        model.settings.previewPaneEnabled = true
        XCTAssertTrue(ActivityMediaAction.duration.isSelected(audio, in: model))
        var config = TransformConfig.empty
        config.disabledBuiltins.insert(BuiltinTransform.duration.id)
        model.setAvailableTransforms(config.availableTransforms())
        XCTAssertFalse(ActivityMediaAction.duration.isSelected(audio, in: model))
        XCTAssertTrue(ActivityMediaAction.mediaInfo.isSelected(audio, in: model))
    }

    func testHistorySidePreviewAndPeekRequireAnOpenSurface() async throws {
        let image = row()
        let model = try await panel(with: image)
        defer { model.panelDidHide() }
        model.settings.previewPaneEnabled = true
        XCTAssertTrue(ActivityMediaAction.dimensions.isSelected(image, in: model))
        model.settings.previewPaneEnabled = false
        XCTAssertFalse(ActivityMediaAction.dimensions.isSelected(image, in: model))
        model.togglePeek()
        XCTAssertTrue(ActivityMediaAction.dimensions.isSelected(image, in: model))
        model.togglePeek()
        XCTAssertFalse(ActivityMediaAction.dimensions.isSelected(image, in: model))
    }

    func testQuickStripOnlyPermitsTheOpenPeekRegardlessOfHistoryPanePreference() async throws {
        let video = row(.video)
        let model = try await panel(with: video)
        defer { model.panelDidHide() }
        model.displayMode = .strip
        for enabled in [false, true] {
            model.settings.previewPaneEnabled = enabled
            XCTAssertFalse(ActivityMediaAction.frame.isSelected(video, in: model))
            model.togglePeek()
            XCTAssertEqual(model.peekedID, video.id)
            XCTAssertTrue(ActivityMediaAction.frame.isSelected(video, in: model))
            XCTAssertTrue(ActivityMediaAction.mediaInfo.isSelected(video, in: model))
            XCTAssertTrue(ActivityMediaAction.duration.isSelected(video, in: model))
            XCTAssertFalse(ActivityMediaAction.dimensions.isSelected(video, in: model))
            model.togglePeek()
            XCTAssertFalse(ActivityMediaAction.frame.isSelected(video, in: model))
        }
    }

    func testOpenPeekRejectsStaleRevisionUnavailableProxyAndProtection() async throws {
        let image = row(availability: .available)
        let model = try await panel(with: image)
        defer { model.panelDidHide() }
        model.displayMode = .strip
        model.togglePeek()
        let action = ActivityMediaAction.dimensions
        XCTAssertTrue(action.isSelected(image, in: model))
        let newer = row(id: image.id, availability: .available)
        model.rows = [newer]
        XCTAssertFalse(action.isSelected(image, in: model))
        XCTAssertTrue(action.isSelected(newer, in: model))
        for replacement in [
            row(id: image.id, revision: nil),
            row(id: image.id, revision: image.revision, availability: .inBin),
            row(id: image.id, revision: image.revision, availability: .deleted),
            row(id: image.id, revision: image.revision, availability: .unavailable),
            row(id: image.id, redacted: true),
            row(id: image.id, expires: .distantPast)
        ] {
            model.rows = [replacement]
            XCTAssertFalse(action.isSelected(image, in: model))
            XCTAssertFalse(action.isSelected(replacement, in: model))
        }
    }

    func testSelectionSearchMaskAndLockRevokeActionsAndSaveRequests() async throws {
        let audio = row(.music)
        let model = try await panel(with: audio)
        defer { model.panelDidHide() }
        var requests: [HistoryRow] = []
        model.onRequestExport = { requests.append($0) }
        model.displayMode = .strip
        model.togglePeek()
        let action = ActivityMediaAction.duration
        XCTAssertTrue(action.isSelected(audio, in: model))
        model.requestSaveToFile(audio.id)
        XCTAssertEqual(requests, [audio])
        model.selectedID = nil
        XCTAssertFalse(action.isSelected(audio, in: model))
        model.select(audio.id)
        XCTAssertFalse(action.isSelected(audio, in: model))
        model.togglePeek()
        model.searchText = "pending"
        XCTAssertFalse(action.isSelected(audio, in: model))
        model.requestSaveToFile(audio.id)
        model.searchText = ""
        model.isMaskedForRecording = true
        XCTAssertFalse(action.isSelected(audio, in: model))
        model.requestSaveToFile(audio.id)
        model.setLocked(true)
        XCTAssertFalse(action.isSelected(audio, in: model))
        model.requestSaveToFile(audio.id)
        XCTAssertEqual(requests, [audio])
    }
}
