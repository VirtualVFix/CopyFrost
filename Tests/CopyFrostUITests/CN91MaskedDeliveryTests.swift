// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import CopyFrostCore
import CryptoKit
import XCTest
@testable import CopyFrostUI

@MainActor
final class CN91DeliveryFixture {
    actor AllowAuthentication: AuthGating {
        private(set) var prompts = 0

        func authenticate(reason: String) async -> Bool {
            prompts += 1
            return true
        }
    }

    private let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
    let gate = AllowAuthentication()
    let store: ClipStore
    let trim = BuiltinTransform.trimWhitespace.id
    private(set) var intents = 0
    private(set) var approval: (@Sendable () -> Bool)?
    private(set) var pastes: [(id: UUID, plain: Bool, transform: TransformID?)] = []
    private(set) var copies: [UUID] = []

    private(set) lazy var model: HistoryPanelViewModel = {
        var settings = AppSettings.default
        settings.requireTouchIDForCredentials = true
        settings.previewPaneEnabled = false
        settings.idleLockSeconds = 0
        let vm = HistoryPanelViewModel(
            query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings,
            authGate: gate, onPaste: { [weak self] id, plain, transform in
                guard let self else { return }
                self.approval = self.model.deliveryApproval?.isCurrent
                self.pastes.append((id, plain, transform))
            },
            onCopy: { [weak self] in self?.copies.append($0) }, availableTransforms: [.builtin(.trimWhitespace)]
        )
        vm.beginDelivery = { [weak self] in
            self?.intents += 1
            return nil
        }
        return vm
    }()

    init(masked: Bool = false) throws {
        store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        model.markNeverOpened()
        model.isMaskedForRecording = masked
        model.requestOpen()
    }

    func insert(_ type: PrimaryType, sample: String = "Sample", maskTail: String? = nil) async throws -> UUID {
        let bytes = Data(sample.utf8)
        let part = ContentRef(uti: type == .image ? PasteboardUTI.png : PasteboardUTI.utf8PlainText,
                              storage: .inline(bytes), byteSize: bytes.count)
        let item = ClipItem(contentRefs: [part], primaryType: type, byteSize: bytes.count,
                            contentHash: crypto.mac(bytes), encryption: EncryptionMetadata(keyID: crypto.keyID),
                            charCount: sample.count, maskTail: maskTail)
        try await store.insert(item)
        return item.id
    }
}

@MainActor
final class CN91MaskedDeliveryTests: XCTestCase {
    func testMaskedPanelRejectsDirectShortcutAndMenuRequestsEvenAfterReveal() async throws {
        for type in [PrimaryType.text, .image, .credential] {
            let fixture = try CN91DeliveryFixture(masked: true)
            let vm = fixture.model
            let id = try await fixture.insert(type)
            await vm.reload()
            let row = try XCTUnwrap(vm.rows.first)
            let digit = try XCTUnwrap(row.quickNumber)
            for revealed in [false, true] {
                if revealed {
                    vm.toggleReveal(rowID: id)
                    await vm.revealTask?.value
                }
                XCTAssertEqual(vm.selectedID, id)
                XCTAssertEqual(vm.isRevealed(id), revealed)
                let before = await fixture.gate.prompts
                vm.pasteRow(id: id, asPlainText: false)
                vm.pasteRow(at: digit - 1, asPlainText: false)
                vm.copyRow(id: id)
                vm.performMenuAction(.copyWithoutPasting, rowID: id)
                if row.hasPlainText { vm.pasteSelected(asPlainText: true) }
                if type == .text { vm.pasteWithTransform(rowID: id, transform: fixture.trim) }
                await vm.pasteGateTask?.value
                let after = await fixture.gate.prompts
                XCTAssertEqual(after, before)
                XCTAssertEqual(fixture.intents, 0)
                XCTAssertTrue(fixture.pastes.isEmpty)
                XCTAssertTrue(fixture.copies.isEmpty)
                XCTAssertNil(vm.lastTransformID)
            }
        }
    }

    func testMaskedPopoverRejectsFullPlainAndTransformAfterMenuReveal() async throws {
        for type in [PrimaryType.image, .text] {
            let fixture = try CN91DeliveryFixture(masked: true)
            let id = try await fixture.insert(type)
            let vm = fixture.model
            vm.markNeverOpened()
            vm.menuDidShow()
            vm.toggleMenuReveal(rowID: id)
            await vm.revealTask?.value
            let revision = try XCTUnwrap(vm.menuRevealedRow?.revision)
            XCTAssertTrue(vm.isRevealed(id))
            await vm.pasteFromPopover(id: id, expectedRevision: revision)
            if type == .text {
                await vm.pasteFromPopover(id: id, asPlainText: true, expectedRevision: revision)
                await vm.pasteFromPopover(id: id, transform: fixture.trim, expectedRevision: revision)
            }
            XCTAssertEqual(fixture.intents, 0)
            XCTAssertTrue(fixture.pastes.isEmpty)
            XCTAssertNil(vm.lastTransformID)
        }
    }

    func testPreviewMoreOmitsDeliveryWhileMaskedAndKeepsProtectedCopyOtherwise() async throws {
        for type in [PrimaryType.text, .image, .credential] {
            let fixture = try CN91DeliveryFixture()
            _ = try await fixture.insert(type)
            await fixture.model.reload()
            let row = try XCTUnwrap(fixture.model.rows.first)
            for revealed in [false, true] {
                for masked in [false, true] {
                    let entries = PreviewMoreMenu.sections(
                        row: row, locked: false, recording: masked, revealed: revealed,
                        transforms: [.builtin(.trimWhitespace)], canEdit: false, file: false, customExpiration: false
                    ).flatMap { $0 }
                    let actions = (entries + entries.flatMap(\.submenu)).compactMap(\.action)
                    XCTAssertTrue(actions.contains(.togglePin))
                    XCTAssertEqual(actions.contains(.copyWithoutPasting), !masked)
                    if masked {
                        XCTAssertFalse(actions.contains(.paste))
                        XCTAssertFalse(actions.contains(.pastePlainText))
                        XCTAssertFalse(actions.contains(.pasteWithTransform(fixture.trim)))
                    }
                }
            }
        }
    }

    func testUnmaskedMediaAndAuthenticatedProtectedTextStillDeliver() async throws {
        for type in [PrimaryType.image, .text, .credential] {
            let fixture = try CN91DeliveryFixture()
            let id = try await fixture.insert(type)
            let vm = fixture.model
            await vm.reload()
            XCTAssertFalse(vm.isRevealed(id))
            vm.pasteRow(id: id, asPlainText: false)
            await vm.pasteGateTask?.value
            vm.copyRow(id: id)
            await vm.pasteGateTask?.value
            if type != .image {
                vm.pasteSelected(asPlainText: true)
                await vm.pasteGateTask?.value
            }
            XCTAssertEqual(fixture.pastes.map { $0.plain }, type == .image ? [false] : [false, true])
            XCTAssertTrue(fixture.pastes.allSatisfy { $0.id == id && $0.transform == nil })
            XCTAssertEqual(fixture.copies, [id])
            let prompts = await fixture.gate.prompts
            XCTAssertEqual(prompts, type == .credential ? 3 : 0)
        }
    }
}
