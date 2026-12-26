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
}
#endif
