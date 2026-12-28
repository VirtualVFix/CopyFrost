// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import CopyFrostUI

@MainActor
final class SettingsComponentLayoutTests: XCTestCase {
    private func height(_ view: some View, width: CGFloat) -> CGFloat {
        NSHostingView(rootView: view.frame(width: width).fixedSize(horizontal: false, vertical: true))
            .fittingSize.height
    }

    func testStandardActionFitsFortyPointRowWithInsetSeparator() {
        let button = Button("Choose…") {}.buttonStyle(ReviewButtonStyle(width: 100))
        XCTAssertEqual(height(button, width: 100), 28)
        let row = SettingsRow("Default folder") { button }
        let one = SettingsGroup("Save to File") { row }
        let two = SettingsGroup("Save to File") {
            row
            SettingsRow("Text format") { button }
        }
        for width: CGFloat in [468, 508, 696] {
            let extra = height(two, width: width) - height(one, width: width)
            XCTAssertEqual(extra, 41, accuracy: 0.5)
        }
    }

    func testWideActionsReflowAtMinimumWidthButShortActionsStayInline() {
        func group(_ width: CGFloat) -> some View {
            SettingsGroup("Save to File") {
                SettingsRow("Folder") {
                    Button("Choose…") {}.buttonStyle(ReviewButtonStyle(width: width))
                }
            }
        }
        let normal = height(group(320), width: 696)
        XCTAssertEqual(height(group(125), width: 468), normal)
        XCTAssertGreaterThan(height(group(320), width: 468), normal + 16)
    }

    func testRowButtonsComeInTheTwoDesignSizes() {
        let text = NSHostingView(rootView: Text("Show again").font(.system(size: 12, weight: .medium))).fittingSize.width
        for (metrics, tall, inset): (ReviewButtonStyle.Metrics, CGFloat, CGFloat) in [
            (.settingsRow, 28, 12), (.settingsSmall, 24, 10)
        ] {
            let size = NSHostingView(rootView: Button("Show again") {}.buttonStyle(ReviewButtonStyle(metrics))).fittingSize
            XCTAssertEqual(size.height, tall)
            XCTAssertEqual(size.width, text + 2 * inset, accuracy: 1)
        }
    }

    func testStandaloneRowKeepsThePopupHeightAndAllowsLongNotesToWrap() {
        let picker = MenuField("Density", selection: .constant(0), choices: [(0, "Comfortable")]).frame(width: 141)
        let row = SettingsRow("Row density") { picker }
        XCTAssertEqual(height(row, width: 300), 28)
        let long = SettingsRow("Row density", note: String(repeating: "A longer description. ", count: 6)) {
            picker
        }
        XCTAssertGreaterThan(height(long, width: 300), height(long, width: 600))
    }

    func testRadioChoicesFillTheirGroupWithoutShrinkingStandaloneBounds() {
        let choices = [
            SettingsChoice(value: true, identifier: "first", title: "First", note: "First option"),
            SettingsChoice(value: false, identifier: "second", title: "Second", note: "Second option")
        ]
        let radio = SettingsRadioGroup(title: "Delivery", selection: .constant(true), choices: choices)
        let group = SettingsGroup("Delivery") { radio }
        let reference = SettingsGroup("Delivery") { Color.clear.frame(height: 60) }
        let standalone = height(radio, width: 468)
        XCTAssertGreaterThan(standalone, 90)
        let grouped = height(group, width: 468) - height(reference, width: 468) + 60 + 12
        // In a group, each of the two notes takes the design's line, 1.5 points more than standalone.
        XCTAssertEqual(grouped, standalone + 3, accuracy: 1)
    }

    private func width(_ view: some View) -> CGFloat {
        NSHostingView(rootView: view.fixedSize()).fittingSize.width
    }

    /// The labels as the app builds them. A clear frame stands for the private 14 point glyph.
    private func moveOut(_ title: String) -> some View {
        HStack(spacing: 5) {
            Color.clear.frame(width: 14, height: 14)
            Text(verbatim: title)
        }
        .font(.system(size: 12, weight: .medium))
        .fixedSize()
    }

    private func setUp(_ title: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkle").font(.system(size: 14))
            Text(verbatim: title)
        }
    }

    private func assertDesignWidth(_ design: CGFloat, english: some View, translated: some View, _ name: String,
                                   file: StaticString = #filePath, line: UInt = #line) {
        let style = ReviewButtonStyle(width: design)
        XCTAssertEqual(width(Button(action: {}) { english }.buttonStyle(style)), design, accuracy: 0.5,
                       name, file: file, line: line)
        let long = width(Button(action: {}) { translated }.buttonStyle(style))
        // The label alone, in the font that the style gives it.
        let label = width(translated.font(.system(size: 12.5, weight: .medium)).lineLimit(1))
        XCTAssertGreaterThan(long, design, name, file: file, line: line)
        XCTAssertGreaterThanOrEqual(long, label + 20, "Cut: \(name)", file: file, line: line)
    }

    func testDesignWidthButtonsKeepTheirWidthInEnglishAndGrowForALongerLabel() {
        assertDesignWidth(168, english: moveOut("Move out of Secrets…"),
                          translated: moveOut("Aus den Geheimnissen verschieben …"), "move out")
        assertDesignWidth(64, english: Text("Cancel"), translated: Text("Abbrechen und schließen"), "cancel")
        assertDesignWidth(106, english: Text("Save changes"), translated: Text("Änderungen sichern"), "save")
        assertDesignWidth(145, english: setUp("Set Up CopyFrost…"),
                          translated: setUp("CopyFrost neu einrichten …"), "set up")
    }

    func testModeSegmentsStayEqualAndGrowWithTheLongerLabel() {
        func picker(_ first: String, _ second: String, selected: Bool = false) -> CGFloat {
            width(ModeSegments(title: "Mode", first: first, second: second, segmentWidth: 58,
                               secondSelected: .constant(selected)))
        }
        XCTAssertEqual(picker("Raw", "Preview"), 120)
        let longest = ["Quelltext", "Vorschau"]
            .map { width(Text(verbatim: $0).font(.system(size: 12, weight: .medium))) }.max() ?? 0
        let grown = picker("Quelltext", "Vorschau")
        XCTAssertGreaterThan(grown, 120)
        // Two segments of the longer label's width, with 9 points on each side, inside a 2 point frame.
        XCTAssertEqual(grown, 2 * (ceil(longest) + 18) + 4, accuracy: 1)
        for selected in [false, true] {
            XCTAssertEqual(picker("Vorschau", "Quelltext", selected: selected), grown, accuracy: 0.5)
        }
    }

    func testPopupKeepsItsDesignWidthUnlessAChoiceNeedsMore() {
        func popup(_ other: String) -> CGFloat {
            width(MenuField("Size", selection: .constant(0), choices: [(0, "Small"), (1, other)]).popupWidth(150))
        }
        XCTAssertEqual(popup("Large"), 150)
        XCTAssertGreaterThan(popup("Eine sehr viel längere Auswahl als vorgesehen"), 150)
    }

    func testEnglishSidebarKeepsTheDesignWidths() {
        XCTAssertEqual(SettingsLayout.sidebar(compact: true), 172)
        XCTAssertEqual(SettingsLayout.sidebar(compact: false), 178)
    }
}

/// The sizes a layout answers with, for proposals that a window never makes.
private final class Answers: @unchecked Sendable { var sizes: [CGSize] = [] }

private struct Asked: Layout {
    let proposals: [ProposedViewSize]
    let answers: Answers

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        answers.sizes = proposals.map { subviews[0].sizeThatFits($0) }
        return CGSize(width: 1, height: 1)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
}

@MainActor
private final class Frames { var first = CGRect.null, last = CGRect.null }

extension SettingsComponentLayoutTests {
    private func part(_ width: CGFloat, _ height: CGFloat) -> some View {
        Color.red.frame(width: width, height: height)
    }

    private func sizes(first: CGFloat, last: CGFloat, for proposals: [ProposedViewSize]) -> [CGSize] {
        let answers = Answers()
        let view = LaidOutView(Asked(proposals: proposals, answers: answers) {
            SplitRow {
                part(first, 20)
                part(last, 16)
            }
        }, size: CGSize(width: 10, height: 10))
        view.close()
        return answers.sizes
    }

    private func places(first: CGFloat, last: CGFloat, width: CGFloat) -> Frames {
        let frames = Frames()
        let row = SplitRow {
            part(first, 20).onGeometryChange(for: CGRect.self) { $0.frame(in: .named("row")) } action: { frames.first = $0 }
            part(last, 16).onGeometryChange(for: CGRect.self) { $0.frame(in: .named("row")) } action: { frames.last = $0 }
        }
        let view = LaidOutView(row.frame(width: width).coordinateSpace(.named("row")),
                               size: CGSize(width: width, height: 80))
        view.close()
        return frames
    }

    private func proposal(_ width: CGFloat?) -> ProposedViewSize { ProposedViewSize(width: width, height: nil) }

    /// 100 and 120 points with a gap of 8 need 228.
    func testSplitRowWrapsOnlyWhenBothPartsAndTheGapDoNotFit() {
        let answers = sizes(first: 100, last: 120, for: [nil, .infinity, 228, 227, 100].map(proposal))
        XCTAssertEqual(answers, [CGSize(width: 228, height: 20), CGSize(width: 228, height: 20),
                                 CGSize(width: 228, height: 20), CGSize(width: 227, height: 45),
                                 CGSize(width: 100, height: 45)])
    }

    func testSplitRowPutsThePartsAtBothEndsOrTheSecondUnderTheFirst() {
        let line = places(first: 100, last: 120, width: 300)
        XCTAssertEqual(line.first, CGRect(x: 0, y: 0, width: 100, height: 20))
        XCTAssertEqual(line.last, CGRect(x: 180, y: 2, width: 120, height: 16))
        let wrapped = places(first: 100, last: 120, width: 200)
        XCTAssertEqual(wrapped.first, CGRect(x: 0, y: 0, width: 100, height: 20))
        XCTAssertEqual(wrapped.last, CGRect(x: 80, y: 29, width: 120, height: 16))
    }

    /// An empty first part takes no gap and never adds a line.
    func testSplitRowIgnoresAnEmptyFirstPart() {
        let answers = sizes(first: 0, last: 120, for: [nil, .infinity, 124, 100].map(proposal))
        XCTAssertEqual(answers, [CGSize(width: 120, height: 16), CGSize(width: 120, height: 16),
                                 CGSize(width: 124, height: 16), CGSize(width: 100, height: 16)])
        XCTAssertEqual(places(first: 0, last: 120, width: 124).last.maxX, 124)
    }
}
#endif
