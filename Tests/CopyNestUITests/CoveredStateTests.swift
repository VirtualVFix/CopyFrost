// CopyNest: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI)
import SwiftUI
import XCTest
import CopyNestCore
@testable import CopyNestUI

/// What a masked or protected record shows must not depend on what it holds.
@MainActor
final class CoveredStateTests: XCTestCase {
    private let types: [PrimaryType] = [.text, .code, .data, .link, .color, .image, .video, .music, .file]

    func testEveryMaskedRowShowsTheSameWordsAndNothingAboutItsRecord() throws {
        var expected: Data?
        for (index, type) in types.enumerated() {
            let view = maskedRow(type, index: index)
            XCTAssertEqual(view.maskedNote, "Masked record")
            XCTAssertNil(view.visibleSource)
            let rendered = try pixels(view.frame(width: 360))
            XCTAssertEqual(rendered, expected ?? rendered, type.rawValue)
            expected = rendered
        }
        var open = maskedRow(.text, index: 0, masked: false)
        XCTAssertNil(open.maskedNote)
        XCTAssertNotEqual(try pixels(open.frame(width: 360)), expected)
        open = maskedRow(.text, index: 0)
        open.isMenu = true
        XCTAssertNil(open.maskedNote)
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

    private func maskedRow(_ type: PrimaryType, index: Int, masked: Bool = true,
                           protected: Bool = false) -> HistoryRowView {
        let row = HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: "App \(index)",
                             capturedAt: Date(timeIntervalSinceNow: Double(index) * -86_400),
                             expiresAt: index.isMultiple(of: 2) ? nil : Date(timeIntervalSinceNow: 300),
                             pinned: false, redacted: protected, byteSize: 10 * (index + 1),
                             preview: "Synthetic \(index)", labels: [], quickNumber: 1, revision: UUID())
        var view = HistoryRowView(row: row, isSelected: false, isMasked: masked)
        view.recordingMaskEnabled = masked
        return view
    }

    private func preview(_ vm: HistoryPanelViewModel, _ id: UUID?) throws -> Data {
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
