// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import XCTest
@testable import CopyFrostUI

@MainActor
final class RowTransformEligibilityTests: XCTestCase {
    private let transforms: [Transform] = [
        .builtin(.fileName), .builtin(.imageMd), .builtin(.duration),
        .builtin(.jsonPretty), .builtin(.trimWhitespace)
    ]

    private func row(_ type: PrimaryType, caption: Bool = true) -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: false,
                   byteSize: 1, preview: "", labels: [], fileName: "Sample.jpg",
                   hasPlainText: caption, revision: UUID())
    }

    func testStatusMenuRejectsMediaCommandsForCaptionsButRetainsTextCommands() throws {
        let text = row(.text)
        for type in [PrimaryType.image, .music, .video] {
            let item = row(type)
            let model = MenuBarPopoverModel(recentClips: [item, text], availableTransforms: transforms)
            let revision = try XCTUnwrap(item.revision)
            let textRevision = try XCTUnwrap(text.revision)
            let target = model.actionTarget(for: item)
            let trim = BuiltinTransform.trimWhitespace.id
            XCTAssertTrue(model.permitsTransform(trim, id: item.id, revision: revision, now: Date()))
            XCTAssertTrue(model.permits(.transform(item.id, revision, trim), target: target, at: Date()))
            for action in [BuiltinTransform.fileName, .imageMd, .duration] {
                XCTAssertTrue(model.permitsTransform(action.id, id: text.id, revision: textRevision, now: Date()))
                XCTAssertFalse(model.permitsTransform(action.id, id: item.id, revision: revision, now: Date()))
                XCTAssertFalse(model.permits(.transform(item.id, revision, action.id), target: target, at: Date()))
            }
        }
    }

    func testRowMenuInlineAndRepeatRejectCaptionAsMediaSource() async throws {
        let fixture = try CN91DeliveryFixture()
        let vm = fixture.model
        defer { vm.panelDidHide() }
        vm.setAvailableTransforms(transforms)
        await vm.reload()
        let item = row(.image)
        let revision = try XCTUnwrap(item.revision)
        vm.rows = [item]
        vm.select(item.id)
        vm.reviewRowTransform(fixture.trim, id: item.id, revision: revision)
        XCTAssertEqual(fixture.pastes.map { $0.id }, [item.id])
        for action in [BuiltinTransform.fileName, .imageMd, .duration] {
            vm.reviewRowTransform(action.id, id: item.id, revision: revision)
            vm.performMenuAction(.pasteWithTransform(action.id), rowID: item.id)
            vm.pasteSelected(asPlainText: false, transform: action.id)
        }
        XCTAssertEqual(fixture.intents, 1)
        XCTAssertEqual(fixture.pastes.compactMap { $0.transform }, [fixture.trim])
        XCTAssertEqual(vm.lastTransformID, fixture.trim)
    }

    func testHistoryWandKeepsCompatiblePinsAheadOfOtherTextChoices() async throws {
        let fixture = try CN91DeliveryFixture()
        let vm = fixture.model
        defer { vm.panelDidHide() }
        vm.setAvailableTransforms(transforms)
        vm.settings.historyRowButtons[.transform] = true
        vm.settings.activitySelections.transforms = "custom"
        vm.settings.activitySelections.customTransforms = ["fileName", "trim", "duration"]
        await vm.reload()
        let item = row(.image)
        let binary = row(.image, caption: false)
        vm.rows = [item, binary]
        vm.select(item.id)
        let panel = HistoryPanelView(viewModel: vm)
        XCTAssertTrue(panel.historyRow(binary).transformOptions.isEmpty)
        let choices = panel.historyRow(item).transformOptions
        XCTAssertEqual(choices.map(\.id), [fixture.trim, BuiltinTransform.jsonPretty.id])
        XCTAssertEqual(choices.map(\.label), ["Trim & collapse whitespace", "JSON pretty-print"])
        vm.settings.activitySelections.customTransforms = ["pretty", "trim"]
        XCTAssertEqual(panel.historyRow(item).transformOptions.map(\.id), [BuiltinTransform.jsonPretty.id, fixture.trim])
        vm.setAvailableTransforms([.builtin(.fileName)])
        XCTAssertTrue(panel.historyRow(item).transformOptions.isEmpty)
    }

    func testPopoverRepeatChecksLiveVideoTypeWithoutNeedingPreviewMetadata() async throws {
        let fixture = try CN91DeliveryFixture()
        let vm = fixture.model
        vm.setAvailableTransforms(transforms)
        let id = try await fixture.insert(.video)
        await vm.reload()
        let revision = try XCTUnwrap(vm.rows.first { $0.id == id }?.revision)
        vm.panelDidHide()
        vm.menuDidShow()
        defer { vm.menuDidClose() }
        await vm.pasteFromPopover(id: id, transform: fixture.trim, expectedRevision: revision)
        XCTAssertEqual(fixture.pastes.map { $0.id }, [id])
        await vm.pasteFromPopover(id: id, transform: BuiltinTransform.duration.id, expectedRevision: revision)
        XCTAssertEqual(fixture.pastes.compactMap { $0.transform }, [fixture.trim])
        XCTAssertEqual(vm.lastTransformID, fixture.trim)
    }
}
