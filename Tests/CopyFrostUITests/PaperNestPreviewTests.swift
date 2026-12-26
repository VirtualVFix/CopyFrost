// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
import CryptoKit
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class PaperNestPreviewTests: XCTestCase {
    private func row(_ type: PrimaryType, origin: SecretOrigin? = nil, revision: UUID? = UUID(),
                     proxy: FileAvailability? = nil, id: UUID = UUID(), expiry: Date? = nil) -> HistoryRow {
        HistoryRow(id: id, primaryType: type, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: .distantPast, expiresAt: expiry, pinned: false, redacted: origin != nil,
                   byteSize: 0, preview: "", labels: [], hasPlainText: type != .file,
                   revision: revision, fileAvailability: proxy, secretOrigin: origin,
                   hasFileURL: type == .file && proxy == nil)
    }

    private func menu(_ item: HistoryRow, editable: Bool = false, file: Bool = false,
                      locked: Bool = false, recording: Bool = false, revealed: Bool = false) -> [RowMenuEntry] {
        PreviewMoreMenu.sections(row: item, locked: locked, recording: recording, revealed: revealed,
                                 transforms: [.builtin(.trimWhitespace)], canEdit: editable,
                                 file: file, customExpiration: false).flatMap { $0 }
    }

    func testVisibleURLKeepsItsUnderlineAcrossSearchWithoutAnExternalLinkAttribute() {
        let address = "https://example.invalid/notes"
        let styled = PreviewText.styled(address, syntax: nil, search: "notes")
        XCTAssertEqual(String(styled.characters), address)
        XCTAssertNotNil(HistoryPanelViewModel.openableURL(from: address))
        XCTAssertNil(HistoryPanelViewModel.openableURL(from: "file:///example"))
        XCTAssertTrue(styled.runs.allSatisfy { $0.link == nil })
        XCTAssertTrue(styled.runs.allSatisfy { run in
            let underline: Text.LineStyle? = run.underlineStyle
            return underline != nil
        })
    }

    func testAddressesInThePreviewUseTheGivenLinkInk() {
        let ink = Color(.sRGB, red: 67/255, green: 164/255, blue: 1)
        let styled = PreviewText.styled("See https://example.invalid/notes", syntax: nil, link: ink)
        let linked = styled.runs.filter { run in
            let color: Color? = run.foregroundColor
            return color == ink
        }.map { String(styled.characters[$0.range]) }.joined()
        XCTAssertEqual(linked, "https://example.invalid/notes")
        let markdown = MarkdownInline.render("[Notes](https://example.invalid)", search: "",
                                             typography: ContentTypography(.default), link: ink)
        XCTAssertTrue(markdown.runs.allSatisfy { run in
            let color: Color? = run.foregroundColor
            return color == ink
        })
    }

    func testEmphasisAloneSelectsTheSamePreviewForCopiedTextAndMarkdownFiles() {
        let source = "Read *this* first.\r\n"
        let file = PreviewEditor.draftPreview(source, row: row(.file), documentIsMarkdown: true)
        let clip = PreviewEditor.draftPreview(source, row: row(.text), documentIsMarkdown: nil)
        XCTAssertTrue(file.markdown)
        XCTAssertTrue(clip.source.utf8.elementsEqual(source.utf8))
        XCTAssertFalse(PreviewText.markdown("Multiply 3 * 4 * 5"))
        XCTAssertFalse(PreviewEditor.draftPreview(source, row: row(.text, origin: .manual),
                                                documentIsMarkdown: nil).markdown)
        XCTAssertEqual(clip.markdown, file.markdown)
    }

    func testOrderedItemsAreListBlocksAndFencedMarkersStayLiteral() {
        let source = "# Steps\nStart here\n- First\n12. Next\n```swift\n13. Literal\n```"
        let blocks = MarkdownBlock.parse(source)
        XCTAssertEqual(blocks.first?.style, .heading(1))
        XCTAssertTrue(blocks.contains { $0.style == .bullet && $0.text == "• First" })
        XCTAssertEqual(blocks.last, MarkdownBlock(style: .code(.swift), text: "13. Literal"))
        XCTAssertTrue(blocks.contains { $0.text == "12. Next" && $0.style != .prose })
        XCTAssertEqual(blocks.filter { $0.style == .prose }.map(\.text), ["Start here"])
    }

    func testPreviewMoreWithoutPreparedImageKeepsTrimButNeverUsesCaptionForNamedActions() async throws {
        let item = HistoryRow(id: UUID(), primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                              capturedAt: .distantPast, expiresAt: nil, pinned: false, redacted: false,
                              byteSize: 1, preview: "", labels: [], fileName: "Evening sail.jpg",
                              hasPlainText: true, revision: UUID())
        let transforms: [Transform] = [.builtin(.fileName), .builtin(.trimWhitespace), .builtin(.imageMd)]
        func actions(_ row: HistoryRow) throws -> [RowMenuAction] {
            let entries = PreviewMoreMenu.sections(row: row, locked: false, recording: false, revealed: false,
                                                   transforms: transforms, canEdit: true, file: false,
                                                   customExpiration: false).flatMap { $0 }
            return try XCTUnwrap(entries.first { $0.id == "transform" }).submenu.compactMap(\.action)
        }
        XCTAssertEqual(try actions(row(.text)), transforms.map { .pasteWithTransform($0.id) })
        XCTAssertEqual(try actions(item), [.pasteWithTransform(BuiltinTransform.trimWhitespace.id)])

        let fixture = try CN91DeliveryFixture()
        let vm = fixture.model
        defer { vm.panelDidHide() }
        await vm.reload()
        vm.settings.previewPaneEnabled = true
        vm.setAvailableTransforms(transforms)
        vm.rows = [item]
        vm.select(item.id)
        let access = PreviewActionAccess(row: item, recording: false, revealed: false)
        for transform in transforms {
            access.requestTransform(transform.id, file: false, editable: true, in: vm) { _, _ in
                XCTFail("An inline caption cannot start a file review")
            }
        }
        XCTAssertEqual(fixture.pastes.map { $0.transform }, [fixture.trim])
        XCTAssertEqual(fixture.intents, 1)
        let prompts = await fixture.gate.prompts
        XCTAssertEqual(prompts, 0)
    }

    func testEditableFilePreviewOffersTheSameTransformAsTextOnlyWhileEligible() {
        func choices(_ entries: [RowMenuEntry]) -> [RowMenuAction] {
            entries.flatMap(\.submenu).compactMap(\.action).filter {
                if case .pasteWithTransform = $0 { return true }
                return false
            }
        }
        let text = choices(menu(row(.text), editable: true))
        XCTAssertEqual(text, [.pasteWithTransform(BuiltinTransform.trimWhitespace.id)])
        for file in [row(.file), row(.file, proxy: .available)] {
            let editable = menu(file, editable: true, file: true)
            XCTAssertTrue(editable.contains { $0.action == .editItem && $0.title == "Edit file" })
            XCTAssertEqual(choices(editable), text)
            XCTAssertTrue(choices(menu(file, file: true)).isEmpty)
            XCTAssertTrue(choices(menu(file, editable: true, file: true, recording: true)).isEmpty)
            XCTAssertTrue(choices(menu(file, editable: true, file: true, locked: true)).isEmpty)
        }
        XCTAssertTrue(choices(menu(row(.file, proxy: .deleted), editable: true, file: true)).isEmpty)
    }

    func testRevealedSecretCorrectionRequiresARevisionAndPreservesOriginSafeguards() {
        for origin in [SecretOrigin.manual, .automatic, .legacy] {
            let secret = row(.credential, origin: origin)
            let actions = menu(secret, revealed: true)
            XCTAssertEqual(actions.filter { $0.action == .moveOutOfSecrets }.map(\.title), ["Move out of Secrets…"])
            XCTAssertFalse(actions.contains { $0.id == "transform" || $0.action == .openURL })
            XCTAssertTrue(menu(secret, locked: true, revealed: true).isEmpty)
            XCTAssertFalse(menu(secret, recording: true).contains { $0.action == .moveOutOfSecrets })
            let unversioned = row(.credential, origin: origin, revision: nil)
            XCTAssertFalse(menu(unversioned, revealed: true).contains { $0.action == .moveOutOfSecrets })
        }
        XCTAssertFalse(menu(row(.text), revealed: true).contains { $0.action == .moveOutOfSecrets })
    }

    func testDetailsDistinguishOriginalMediaBytesFromStoredBytes() {
        let inline = MediaMetadata(fileName: nil, byteCount: 384, format: "PNG")
        var original = MediaMetadata(fileName: "Sample.png", byteCount: 384, format: "PNG")
        original.width = 24
        original.height = 16
        XCTAssertTrue(inline.detailFields.contains { $0.label == "Size" && $0.value == "384 B" })
        XCTAssertTrue(original.detailFields.contains { $0.label == "Dimensions" && $0.value == "24 × 16 px" })
        XCTAssertTrue(original.detailFields.contains { $0.label == "Original size" && $0.value == "384 B" })
        XCTAssertFalse(original.detailFields.contains { $0.label == "Size" })
    }

    // The private SwiftUI reader and details popover expose no action model to package tests.
    private func detailPaneSource() throws -> String {
        let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: package.appendingPathComponent("Sources/CopyFrostUI/Panel/DetailPaneView.swift"),
                          encoding: .utf8)
    }

    func testVisibleLinkRoutesThroughTheRowOpenerInsteadOfADuplicateFooterAction() throws {
        let source = try detailPaneSource()
        let reader = try XCTUnwrap(source.range(of: "private func textViewer("))
        let footer = try XCTUnwrap(source.range(of: "private var footer:", range: reader.upperBound..<source.endIndex))
        let viewer = source[reader.upperBound..<footer.lowerBound]
        XCTAssertTrue(viewer.contains("PreviewTextView("))
        XCTAssertTrue(viewer.contains("openLinkRow(id: row.id)"))
        XCTAssertFalse(source[footer.upperBound...].contains(#"icon("arrow.up.right.square", "Open link")"#))
    }

    func testItemDetailsOffersSaveToFileAlongsideDoneForTheDisplayedRow() throws {
        let source = try detailPaneSource()
        let info = try XCTUnwrap(source.range(of: "struct PreviewInfo: View"))
        let popover = source[info.upperBound...]
        XCTAssertTrue(popover.contains("preview.info.done"))
        XCTAssertTrue(popover.contains("Save to File…"))
        XCTAssertTrue(source.contains("requestSaveToFile(row.id)"))
    }

    func testURLActionRequiresAnEligibleWebLinkRecord() {
        let address = "https://example.invalid/path"
        let link = PreviewActionAccess(row: row(.link), recording: false, revealed: false)
        XCTAssertTrue(link.canOpenLink(address))
        XCTAssertTrue(link.canOpenLink(" http://example.invalid/ "))
        for value in ["file:///tmp/sample", "mailto:sample@example.invalid", "https:", address + " more"] {
            XCTAssertFalse(link.canOpenLink(value))
        }
        for item in [row(.link, origin: .manual), row(.link, revision: nil), row(.text), row(.code)] {
            XCTAssertFalse(PreviewActionAccess(row: item, recording: false, revealed: true).canOpenLink(address))
        }
        XCTAssertFalse(PreviewActionAccess(row: row(.link), recording: true, revealed: true).canOpenLink(address))
    }

    func testRenderedMarkdownUsesInertLabelsAndKeepsFormattingThroughSearch() {
        let source = "**Bold** and *light* with `code` [Guide](https://example.invalid/a(b)) ![Map](file:///map)"
        let value = MarkdownInline.render(source, search: "LIGHT WITH", typography: ContentTypography(.default))
        XCTAssertEqual(String(value.characters), "Bold and light with code Guide Image · Map")
        XCTAssertTrue(value.runs.allSatisfy { $0.link == nil })
        XCTAssertTrue(value.runs.contains { $0.inlinePresentationIntent == .stronglyEmphasized })
        XCTAssertTrue(value.runs.contains { $0.inlinePresentationIntent == .code })
        XCTAssertTrue(value.runs.contains { run in
            let background: Color? = run.backgroundColor
            return run.inlinePresentationIntent == .emphasized && background != nil
        })
        XCTAssertTrue(value.runs.contains { run in
            let underline: Text.LineStyle? = run.underlineStyle
            return underline != nil && String(value.characters[run.range]) == "Guide"
        })
        XCTAssertTrue(String(PreviewText.styled(source, syntax: nil).characters).utf8.elementsEqual(source.utf8))
    }

    func testFileTransformRoutingRequiresAnEditableDocumentAndNeverUsesTheTextRoute() {
        let text = PreviewActionAccess(row: row(.text), recording: false, revealed: false)
        XCTAssertEqual(text.transformTarget(file: false, editable: false), .text)
        XCTAssertNil(text.transformTarget(file: true, editable: true))
        for file in [row(.file), row(.file, proxy: .available)] {
            let access = PreviewActionAccess(row: file, recording: false, revealed: false)
            XCTAssertEqual(access.transformTarget(file: true, editable: true), .file)
            XCTAssertNil(access.transformTarget(file: true, editable: false))
            XCTAssertNil(access.transformTarget(file: false, editable: true))
            let masked = PreviewActionAccess(row: file, recording: true, revealed: true)
            XCTAssertNil(masked.transformTarget(file: true, editable: true))
        }
        for item in [row(.file, origin: .manual), row(.file, revision: nil), row(.file, expiry: .distantPast),
                     row(.file, proxy: .unavailable), row(.file, proxy: .inBin)] {
            let access = PreviewActionAccess(row: item, recording: false, revealed: true)
            XCTAssertNil(access.transformTarget(file: true, editable: true))
            XCTAssertFalse(access.canSave)
        }
    }

    func testDetailsExportAndCorrectionHaveDistinctProtectionRequirements() {
        for origin in [SecretOrigin.manual, .automatic, .legacy] {
            let secret = row(.credential, origin: origin)
            let hidden = PreviewActionAccess(row: secret, recording: false, revealed: false)
            XCTAssertFalse(hidden.canSave)
            let visible = PreviewActionAccess(row: secret, recording: false, revealed: true)
            XCTAssertTrue(visible.canCorrect)
            XCTAssertTrue(visible.canSave)
            XCTAssertNil(visible.transformTarget(file: false, editable: true))
            let covered = PreviewActionAccess(row: secret, recording: true, revealed: false)
            XCTAssertFalse(covered.canCorrect)
            XCTAssertFalse(covered.canSave)
        }
        for item in [row(.text), row(.image), row(.file, proxy: .available)] {
            let ordinary = PreviewActionAccess(row: item, recording: false, revealed: false)
            XCTAssertTrue(ordinary.canSave)
            XCTAssertFalse(ordinary.canCorrect)
            XCTAssertFalse(PreviewActionAccess(row: item, recording: true, revealed: true).canSave)
        }
    }

    func testPreviewSelectionRejectsOldRevisionOtherRecordAndLock() throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        settings.previewPaneEnabled = true
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings)
        let manual = row(.credential, origin: .manual)
        let other = row(.credential, origin: .automatic)
        vm.rows = [manual, other]
        vm.select(manual.id)
        XCTAssertTrue(manual.isSelectedInPreview(vm))
        XCTAssertFalse(other.isSelectedInPreview(vm))
        let replacement = row(.credential, origin: .manual, id: manual.id)
        vm.rows = [replacement, other]
        XCTAssertFalse(manual.isSelectedInPreview(vm))
        XCTAssertTrue(replacement.isSelectedInPreview(vm))
        vm.select(other.id)
        XCTAssertFalse(replacement.isSelectedInPreview(vm))
        vm.setLocked(true)
        XCTAssertFalse(other.isSelectedInPreview(vm))
    }

    func testFileRequestsUseOnlyTheDisplayedRecordAndCancelStaleActions() throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        settings.previewPaneEnabled = true
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings,
                                       onPaste: { _, _, _ in XCTFail("File transforms must use file review") },
                                       availableTransforms: [.builtin(.trimWhitespace)])
        let file = row(.file, proxy: .available)
        let other = row(.text)
        vm.rows = [file, other]
        vm.select(file.id)
        let controller = PreviewController()
        controller.bind(to: vm)
        let access = PreviewActionAccess(row: file, recording: false, revealed: false)
        let choice = BuiltinTransform.trimWhitespace.id
        var reviews = 0
        var exports = 0
        func requestBoth() {
            access.requestTransform(choice, file: true, editable: true, in: vm) { id, transform in
                XCTAssertEqual(id, file.id)
                XCTAssertEqual(transform, choice)
                reviews += 1
            }
            access.requestSave(in: vm, controller: controller) { target in
                XCTAssertEqual(target.id, file.id)
                XCTAssertEqual(target.revision, file.revision)
                XCTAssertFalse(controller.showingDetails)
                exports += 1
            }
        }
        controller.showingDetails = true
        requestBoth()
        XCTAssertEqual(reviews, 1)
        XCTAssertEqual(exports, 1)
        XCTAssertNil(vm.lastTransformID)
        vm.setAvailableTransforms([])
        requestBoth()
        XCTAssertEqual(reviews, 1)
        XCTAssertEqual(exports, 1)
        vm.setAvailableTransforms([.builtin(.trimWhitespace)])
        vm.select(other.id)
        controller.showingDetails = true
        requestBoth()
        XCTAssertTrue(controller.showingDetails)
        XCTAssertEqual(reviews, 1)
        XCTAssertEqual(exports, 1)
    }

    func testRevealedManualCorrectionUsesTheDisplayedRevisionAndRejectsConcealment() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let data = Data("Synthetic example".utf8)
        let part = ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(data), byteSize: data.count)
        let item = ClipItem(contentRefs: [part], primaryType: .text, byteSize: data.count,
                            contentHash: crypto.mac(data), encryption: EncryptionMetadata(keyID: crypto.keyID))
        try await store.insert(item)
        let classified = try await store.reclassifyAsCredential(id: item.id)
        XCTAssertTrue(classified)
        var settings = AppSettings.default
        settings.previewPaneEnabled = true
        settings.requireTouchIDForCredentials = false
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings)
        await vm.reload()
        let manual = try XCTUnwrap(vm.rows.first)
        XCTAssertEqual(manual.secretOrigin, .manual)
        let revision = try XCTUnwrap(manual.revision)
        vm.toggleReveal(rowID: manual.id)
        await vm.revealTask?.value
        XCTAssertTrue(vm.isRevealed(manual.id))
        let target = PreviewActionAccess(row: manual, recording: false, revealed: true)
        var requests = 0
        vm.onMoveOutOfSecrets = { _, _ in XCTFail("Correction must use the confirmation flow") }
        vm.onRequestSecretCorrection = { id, version in
            XCTAssertEqual(id, manual.id)
            XCTAssertEqual(version, revision)
            requests += 1
        }
        target.requestCorrection(in: vm)
        XCTAssertEqual(requests, 1)
        vm.toggleReveal(rowID: manual.id)
        XCTAssertFalse(vm.isRevealed(manual.id))
        target.requestCorrection(in: vm)
        XCTAssertEqual(requests, 1)
    }

    func testAShortSecretStandsAboveItsReminderAndALongOneReadsFromTheTop() throws {
        /// The first and last points of a 120-point pane that carry ink, without the reminder's own line.
        func ink(_ text: String) throws -> ClosedRange<Int> {
            let view = LaidOutView(RevealedText(text: text, spacing: 8)
                .frame(width: 300, height: 120, alignment: .bottom).background(Color.white))
            defer { view.close() }
            let bitmap = try view.bitmap()
            let rows = try (0..<98).filter { y in
                try stride(from: 1, to: 299, by: 1).contains { x in
                    try bitmap.rgb(CGFloat(x), CGFloat(y), width: 300).contains { $0 < 120 }
                }
            }
            return try XCTUnwrap(rows.first)...XCTUnwrap(rows.last)
        }
        let short = try ink("sample-only-000456")
        XCTAssertGreaterThan(short.lowerBound, 75)
        XCTAssertLessThan(try ink("sample-only-000456\nsecond line").lowerBound, 12)
        XCTAssertLessThan(try ink(String(repeating: "sample-only-", count: 60)).lowerBound, 12)
        XCTAssertEqual(RevealedText(text: "sample-only\n", spacing: 8).oneLine, "sample-only")
        XCTAssertNil(RevealedText(text: "one\r\ntwo", spacing: 8).oneLine)
    }

    func testInfoActionsKeepThePreviewButtonHeightWithAndWithoutExport() {
        let done = NSHostingView(rootView: PreviewInfoActions(save: nil).fixedSize())
        let both = NSHostingView(rootView: PreviewInfoActions(save: {}).fixedSize())
        XCTAssertEqual(done.fittingSize, CGSize(width: 72, height: 28))
        XCTAssertEqual(both.fittingSize, CGSize(width: 191, height: 28))
    }

    func testInfoActionsUseDialogHeightWhenOfferedTheItemDetailsWidth() {
        for save in [nil, {}] as [(() -> Void)?] {
            let actions = PreviewInfoActions(save: save)
            let intrinsic = NSHostingView(rootView: actions.fixedSize())
            XCTAssertEqual(intrinsic.fittingSize.height, 28)
            let dialog = NSHostingView(rootView: actions.frame(width: 293))
            XCTAssertEqual(dialog.fittingSize, CGSize(width: 293, height: 30))
        }
    }

    func testInfoFormatsKeepCompanionRepresentationsAfterMediaVerification() {
        let jpeg = "public.jpeg"
        let types = [jpeg, PasteboardUTI.utf8PlainText, PasteboardUTI.html, PasteboardUTI.png]
        XCTAssertEqual(PreviewInfoFormats.kindName(.text, text: "Synthetic"), "Text snippet")
        XCTAssertEqual(PreviewInfoFormats.kindName(.code, text: "struct Sample { let id: Int }"), "Swift code")
        XCTAssertNil(PreviewInfoFormats.kindName(.image, text: nil))
        XCTAssertEqual(PreviewInfoFormats.names(types, verifiedUTI: jpeg), ["Text", "HTML", "PNG"])
        XCTAssertEqual(PreviewInfoFormats.names([jpeg], verifiedUTI: jpeg), [])
        XCTAssertEqual(PreviewInfoFormats.names([PasteboardUTI.png], verifiedUTI: nil), ["PNG"])
        XCTAssertEqual(PreviewInfoFormats.names([PasteboardUTI.rtf, PasteboardUTI.url], verifiedUTI: nil),
                       ["RTF", "URL"])
    }
}
#endif
