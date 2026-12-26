// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

/// What a masked or protected record shows must not depend on what it holds.
@MainActor
final class CoveredStateTests: XCTestCase {
    private let types: [PrimaryType] = [.text, .code, .data, .link, .color, .image, .video, .music, .file]

    func testEveryMaskedRowShowsTheSameWordsAndNothingAboutItsRecord() throws {
        var expected: Data?
        for density in [RowDensity.rich, .comfortable] {
            expected = nil
            for (index, type) in (types + [.personalInfo, .credential, .other]).enumerated() {
                var view = maskedRow(type, index: index)
                view.density = density
                XCTAssertEqual(view.maskedNote, "Masked record")
                XCTAssertNil(view.visibleSource)
                XCTAssertNil(view.detailLine)
                let rendered = try pixels(view.frame(width: 360))
                XCTAssertEqual(rendered, expected ?? rendered, "\(type.rawValue), \(density.rawValue)")
                expected = rendered
            }
        }
        var open = maskedRow(.text, index: 0, masked: false)
        XCTAssertNil(open.maskedNote)
        XCTAssertNotEqual(try pixels(open.frame(width: 360)), expected)
        open = maskedRow(.text, index: 0)
        open.isMenu = true
        XCTAssertNil(open.maskedNote)
    }

    /// The filter bar is hidden while records are masked, so the notice itself keeps its distance from the list.
    func testTheLastNoticeAboveTheMaskedListKeepsItsGapAndALine() throws {
        let fixture = try CN91DeliveryFixture(masked: true)
        let vm = fixture.model
        func height(_ detected: Bool) -> CGFloat {
            vm.isRecordingDetected = detected
            let panel = HistoryPanelView(viewModel: vm)
            let view = VStack(spacing: 0) { panel.aboveList }
            return NSHostingController(rootView: view).sizeThatFits(in: CGSize(width: 720, height: 560)).height
        }
        // 8 above the notice, the notice, 8 below it and the line.
        XCTAssertEqual(height(false), 8 + 59 + 8 + 1, accuracy: 0.5)
        XCTAssertEqual(height(true), 8 + 59 + 8 + 59 + 8 + 1, accuracy: 0.5)
    }

    func testCoveredRowsKeepTheSameLinesForEveryType() {
        for protected in [false, true] {
            let lines = types.enumerated().map { index, type in
                maskedRow(type, index: index, masked: !protected, protected: protected).captionLines
            }
            XCTAssertEqual(Set(lines).count, 1, "protected: \(protected), lines: \(lines)")
        }
    }

    func testEveryUnreadableRowLooksTheSame() throws {
        for menu in [false, true] {
            var expected: Data?
            for type in types {
                let row = HistoryRow(id: UUID(), primaryType: type, sourceBundleID: "com.example.synthetic",
                                     sourceAppName: "App " + type.rawValue, capturedAt: Date(timeIntervalSinceNow: -60),
                                     expiresAt: nil, pinned: false, redacted: false, byteSize: 10,
                                     preview: "Synthetic", labels: [], unreadable: true, quickNumber: 1, revision: UUID())
                var view = HistoryRowView(row: row, isSelected: false, isMasked: false)
                view.isMenu = menu
                XCTAssertEqual(view.typeTile, .none, type.rawValue)
                XCTAssertEqual(clipAccessibilityLabel(row, masked: false, number: 1), "Can’t read this item")
                let rendered = try pixels(view.frame(width: 360))
                XCTAssertEqual(rendered, expected ?? rendered, "\(type.rawValue), menu: \(menu)")
                expected = rendered
            }
        }
    }

    func testCoveredPreviewLooksTheSameForEveryRecord() async throws {
        let fixture = try CN91DeliveryFixture(masked: true)
        let vm = fixture.model
        vm.settings.previewPaneEnabled = true
        let text = try await fixture.insert(.text, sample: "Synthetic note")
        let image = try await fixture.insert(.image, sample: "Synthetic picture bytes")
        await vm.reload()
        let empty = try preview(vm, nil)
        let covered = try preview(vm, text)
        XCTAssertNotEqual(covered, empty)
        XCTAssertEqual(try preview(vm, image), covered)
    }

    func testProtectedPreviewShowsNoPartOfTheRecord() async throws {
        let fixture = try CN91DeliveryFixture()
        let vm = fixture.model
        vm.settings.previewPaneEnabled = true
        vm.settings.secretMaskStyle = .showTail
        let first = try await fixture.insert(.credential, sample: "synthetic-value-123", maskTail: "123")
        let second = try await fixture.insert(.credential, sample: "synthetic-value-789", maskTail: "789")
        await vm.reload()
        var rendered: [Data] = []
        for id in [first, second] {
            vm.selectedID = id
            for _ in 0..<200 where vm.detail?.id != id { try await Task.sleep(nanoseconds: 10_000_000) }
            XCTAssertNotNil(vm.detailMaskFragments?.tail, "The fixture must have a tail that could show")
            rendered.append(try preview(vm, id))
        }
        XCTAssertEqual(rendered[0], rendered[1])
    }

    func testHiddenRecordTileBrightensOnlyWhileRevealed() async throws {
        let hidden = try median(red: Color(.sRGB, red: 210/255, green: 68/255, blue: 80/255))
        let open = try median(red: Color(.sRGB, red: 246/255, green: 74/255, blue: 63/255))
        for masked in [false, true] {
            let fixture = try CN91DeliveryFixture(masked: masked)
            let vm = fixture.model
            let id = try await fixture.insert(.credential)
            await vm.reload()
            let panel = HistoryPanelView(viewModel: vm)
            func tile() throws -> CGFloat {
                try tileRed(panel.historyRow(try XCTUnwrap(vm.rows.first)).frame(width: 360))
            }
            let before = try tile()
            XCTAssertLessThan(abs(before - hidden), abs(before - open), "masking: \(masked)")
            vm.toggleReveal(rowID: id)
            await vm.revealTask?.value
            XCTAssertTrue(vm.isRevealed(id))
            let revealed = try tile()
            XCTAssertLessThan(abs(revealed - open), abs(revealed - hidden), "masking: \(masked)")
            vm.toggleReveal(rowID: id)
            await vm.revealTask?.value
            XCTAssertFalse(vm.isRevealed(id))
            XCTAssertEqual(try tile(), before, accuracy: 0.01, "masking: \(masked)")
        }
    }

    /// Paste on click drops the explicit button, so a preview with no bar draws the same either way.
    func testMaskedPreviewOffersNoBarUntilItsRecordIsRevealed() async throws {
        for peek in [false, true] {
            var covered: [Data] = []
            var revealed: [Data] = []
            for pasteOnClick in [false, true] {
                let fixture = try CN91DeliveryFixture(masked: true)
                let vm = fixture.model
                vm.settings.previewPaneEnabled = !peek
                vm.settings.pasteOnSelect = pasteOnClick
                let id = try await fixture.insert(.text, sample: "Synthetic note")
                await vm.reload()
                vm.selectedID = id
                if peek { vm.peekedID = id }
                covered.append(try preview(vm, id, peek: peek))
                vm.toggleReveal(rowID: id)
                await vm.revealTask?.value
                XCTAssertTrue(vm.isRevealed(id))
                for _ in 0..<200 where vm.detail?.id != id { try await Task.sleep(nanoseconds: 10_000_000) }
                revealed.append(try preview(vm, id, peek: peek))
            }
            XCTAssertEqual(covered[0], covered[1], "A masked preview has no Paste, peek: \(peek)")
            XCTAssertNotEqual(revealed[0], revealed[1], "The bar is back after Reveal, peek: \(peek)")
        }
    }

    func testMaskDotsNumberTheSameForEveryLength() {
        let rows = [1, 16, 400].map { length in
            HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil, capturedAt: Date(),
                       expiresAt: nil, pinned: false, redacted: false, byteSize: length,
                       preview: String(repeating: "a", count: length), labels: [], charCount: length,
                       quickNumber: 1, revision: UUID())
        }
        for row in rows {
            XCTAssertEqual(maskedDisplay(for: row, isMasked: true), .masked(count: 12))
        }
    }

    func testMenuMaskDotsAreDimAndListDotsKeepFullInk() throws {
        var row = maskedRow(.text, index: 0)
        XCTAssertLessThan(try darkest(row.frame(width: 360)), 0.3, "The list keeps full ink")
        row.isMenu = true
        XCTAssertGreaterThan(try darkest(row.frame(width: 360)), 0.33, "The menu dots are dim")
    }

    /// The darkest point left of the row buttons, where only the record's own marks are.
    private func darkest(_ view: some View) throws -> CGFloat {
        let bitmap = try bitmap(view, scale: 2)
        var darkest: CGFloat = 1
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<240 {
                let color = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                darkest = min(darkest, 0.299 * color.redComponent + 0.587 * color.greenComponent
                              + 0.114 * color.blueComponent)
            }
        }
        return darkest
    }

    private func median(red swatch: Color) throws -> CGFloat {
        try tileRed(swatch.frame(width: 28, height: 28))
    }

    /// The middle red of the lock tile. Its two designed fills differ mostly in that channel.
    private func tileRed(_ view: some View) throws -> CGFloat {
        let bitmap = try bitmap(view, scale: 2)
        var reds: [CGFloat] = []
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<min(160, bitmap.pixelsWide) {
                let color = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                if color.redComponent > 0.65 && color.greenComponent < 0.42
                    && color.redComponent - color.greenComponent > 0.4 { reds.append(color.redComponent) }
            }
        }
        XCTAssertGreaterThan(reds.count, 100, "No red tile")
        return reds.isEmpty ? 0 : reds.sorted()[reds.count / 2]
    }

    private func bitmap(_ view: some View, scale: CGFloat) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view.background(Color.white).environment(\.colorScheme, .light))
        renderer.scale = scale
        return NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
    }

    private func maskedRow(_ type: PrimaryType, index: Int, masked: Bool = true,
                           protected: Bool = false) -> HistoryRowView {
        let row = HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: "App \(index)",
                             capturedAt: Date(timeIntervalSinceNow: Double(index) * -86_400),
                             expiresAt: index.isMultiple(of: 2) ? nil : Date(timeIntervalSinceNow: 300),
                             pinned: false, redacted: protected, byteSize: 10 * (index + 1),
                             preview: "Synthetic \(index)", labels: [], hasPlainText: true, quickNumber: 1,
                             revision: UUID())
        var view = HistoryRowView(row: row, isSelected: false, isMasked: masked)
        view.recordingMaskEnabled = masked
        return view
    }

    private func preview(_ vm: HistoryPanelViewModel, _ id: UUID?, peek: Bool = false) throws -> Data {
        vm.selectedID = id
        let row = id.flatMap { id in vm.rows.first { $0.id == id } } ?? vm.rows.first
        let controller = PreviewController()
        controller.bind(to: vm)
        return try pixels(DetailPaneView(detail: vm.detail, row: try XCTUnwrap(row),
                                         isMaskedForRecording: vm.isMaskedForRecording,
                                         fixedPaneWidth: false, viewModel: vm, controller: controller)
            .frame(width: 420, height: 420))
    }

    private func pixels(_ view: some View) throws -> Data {
        let renderer = ImageRenderer(content: view.background(Color.white).environment(\.colorScheme, .light))
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
        return try XCTUnwrap(bitmap.tiffRepresentation)
    }
}
#endif
