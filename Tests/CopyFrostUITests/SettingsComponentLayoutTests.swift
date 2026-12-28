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

    func testDesignWidthButtonsKeepTheirWidthInEnglishAndGrowForALongerLabel() throws {
        assertDesignWidth(168, english: moveOut("Move out of Secrets…"),
                          translated: moveOut("Aus den Geheimnissen verschieben …"), "move out")
        assertDesignWidth(64, english: Text("Cancel"), translated: Text("Abbrechen und schließen"), "cancel")
        assertDesignWidth(106, english: Text("Save changes"), translated: Text("Änderungen sichern"), "save")
        let german = try catalogText("Set Up CopyFrost…", "de")
        assertDesignWidth(168, english: setUp("Set Up CopyFrost…"), translated: setUp(german), "set up")
    }

    /// The width of a label alone, in the font that the style gives it.
    private func labelWidth(_ label: some View, _ style: ReviewButtonStyle) -> CGFloat {
        width(label.font(.system(size: style.metrics.fontSize, weight: .medium)).lineLimit(1))
    }

    private func delivery(_ title: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "doc.on.doc")
            Text(verbatim: title)
        }
        .font(.system(size: 12, weight: .medium))
    }

    private func plain(_ title: String) -> some View {
        Text(verbatim: title).font(.system(size: 12, weight: .medium))
    }

    func testPreviewButtonsGrowForALabelThatOnlyJustFits() {
        func check(_ label: some View, _ style: ReviewButtonStyle, _ design: CGFloat, grows: Bool, _ name: String,
                   file: StaticString = #filePath, line: UInt = #line) {
            let text = labelWidth(label, style)
            let button = width(Button(action: {}) { label }.buttonStyle(style))
            if grows {
                XCTAssertGreaterThanOrEqual(button, text + 16, "Cramped: \(name)", file: file, line: line)
            } else {
                XCTAssertEqual(button, design, accuracy: 0.5, name, file: file, line: line)
            }
            let roomy = abs(button - design) <= 0.5 && design - text >= 16
            XCTAssertTrue(roomy || button > design + 0.5,
                          "\(name): button \(button), label \(text)", file: file, line: line)
        }
        check(delivery("Copy"), .previewDelivery, 80, grows: false, "Copy")
        check(delivery("Kopieren"), .previewDelivery, 80, grows: true, "Kopieren")
        check(plain("Copy as text"), .previewPlain, 104, grows: false, "Copy as text")
        check(plain("Paste as text"), .previewPlain, 104, grows: false, "Paste as text")
        check(plain("Kopieer als tekst"), .previewPlain, 104, grows: true, "Kopieer als tekst")
    }

    func testDesignWidthKeepsItsPaddingMinusThreeAroundTheLabel() {
        func held(_ label: CGFloat, padding: CGFloat) -> CGFloat {
            width(DesignWidth(80, padding: padding) { Color.clear.frame(width: label, height: 10) })
        }
        // Standard padding 11 needs 8 points on each side, compact padding 8 needs 5.
        for (padding, fits): (CGFloat, CGFloat) in [(11, 64), (8, 70)] {
            XCTAssertEqual(held(fits, padding: padding), 80, accuracy: 0.5, "padding \(padding)")
            XCTAssertEqual(held(fits + 1, padding: padding), fits + 1 + 2 * padding, accuracy: 0.5,
                           "padding \(padding)")
        }
    }

    func testEveryEnglishLabelKeepsTheDesignWidth() {
        func button(_ name: String, _ style: ReviewButtonStyle, _ design: CGFloat, _ label: some View,
                    file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertEqual(width(Button(action: {}) { label }.buttonStyle(style)), design, accuracy: 0.5,
                           "\(name): label \(labelWidth(label, style))", file: file, line: line)
        }
        func compact(_ design: CGFloat) -> ReviewButtonStyle { ReviewButtonStyle(compact: true, width: design) }
        func standard(_ design: CGFloat) -> ReviewButtonStyle { ReviewButtonStyle(width: design) }
        func symbol(_ name: String, _ title: String, spacing: CGFloat = 5) -> some View {
            HStack(spacing: spacing) {
                Image(systemName: name)
                Text(verbatim: title)
            }
            .font(.system(size: 12, weight: .medium))
        }

        // Keyboard shortcut editor, preview editor and activity log.
        button("shortcut cancel", standard(64), 64, Text(verbatim: "Cancel"))
        button("shortcut save", standard(51), 51, Text(verbatim: "Save"))
        button("editor cancel", standard(64), 64, Text(verbatim: "Cancel"))
        button("editor save changes", standard(106), 106, Text(verbatim: "Save changes"))
        button("editor save file", standard(106), 106, Text(verbatim: "Save file…"))
        button("logs retry", compact(96), 96, Text(verbatim: "Retry loading"))
        button("logs export", compact(84), 84, Label("Export…", systemImage: "doc.text"))
        button("logs clear", compact(94), 94, Label("Clear All…", systemImage: "trash"))
        button("export cancel", standard(64), 64, Text(verbatim: "Cancel"))
        button("export save", standard(104), 104, Text(verbatim: "Save JSON…"))

        // The pager has symbols for titles, not page numbers.
        for title in ["«", "‹", "›", "»"] {
            button("page \(title)", compact(28), 28, Text(verbatim: title))
        }

        // Preview.
        for (icon, title) in [("eye", "Reveal…"), ("eye.slash", "Hide again")] {
            button(title, standard(104), 104, symbol(icon, title).fixedSize())
        }
        button("move out", standard(168), 168, moveOut("Move out of Secrets…"))
        button("locate", standard(122), 122, Text(verbatim: "Locate original…"))
        button("proxy", ReviewButtonStyle(rowHeight: 26, width: 77), 77, symbol("folder", "Proxy"))
        for title in ["Copy", "Paste"] {
            let icon = HStack(spacing: 5) {
                if title == "Paste" {
                    Image(systemName: "return").font(.system(size: 9, weight: .medium))
                } else {
                    Image(systemName: "doc.on.doc")
                }
                Text(verbatim: title)
            }
            .font(.system(size: 12, weight: .medium))
            button(title, .previewDelivery, 80, icon)
        }
        button("Copy as text", .previewPlain, 104, plain("Copy as text"))
        button("Paste as text", .previewPlain, 104, plain("Paste as text"))

        // The setup sample gives its labels no font of their own.
        button("sample Copy", .previewDelivery, 80, Label("Copy", systemImage: "doc.on.doc"))
        button("sample Paste", .previewDelivery, 80, Label("Paste", systemImage: "return"))
        button("sample Copy as text", .previewPlain, 104, Text(verbatim: "Copy as text"))
        button("sample Paste as text", .previewPlain, 104, Text(verbatim: "Paste as text"))

        // Setup tour, What's New and About.
        button("tour done", standard(94), 94, Text(verbatim: "Done"))
        button("tour next", standard(94), 94, Text(verbatim: "Next"))
        button("what's new", standard(80), 80, Text(verbatim: "Continue"))
        button("website", standard(94), 94, Text(verbatim: "Website"))
        button("source", standard(94), 94,
               HStack(spacing: 6) {
                   Image(systemName: "chevron.left.forwardslash.chevron.right")
                       .font(.system(size: 11, weight: .medium))
                   Text(verbatim: "Source")
               })
        button("license", standard(94), 94, Text(verbatim: "License"))
        button("about set up", standard(168), 168, setUp("Set Up CopyFrost…"))
        button("about settings", standard(122), 122,
               HStack(spacing: 6) {
                   Image(systemName: "gearshape").font(.system(size: 14))
                   Text(verbatim: "Settings…")
               })

        // The form of a new transform rule.
        button("add rule", ReviewButtonStyle(primary: true, rowHeight: 30, width: 294), 294,
               Text(verbatim: "Add rule"))
        button("rule cancel", ReviewButtonStyle(rowHeight: 30, width: 294), 294, Text(verbatim: "Cancel"))

        // DesignWidth used directly.
        XCTAssertEqual(width(PreviewTransformLabel()), 120, accuracy: 0.5, "transform")
        let more = DesignWidth(76) {
            HStack(spacing: 5) {
                Image(systemName: "ellipsis")
                Text(verbatim: "More")
            }
        }
        XCTAssertEqual(width(more.font(.system(size: 12.5, weight: .medium))), 76, accuracy: 0.5, "more")
    }

    /// Package tests show English, so this reads the catalog from the source tree. English is mostly the key itself.
    private func catalogText(_ key: String, _ language: String,
                             file: StaticString = #filePath, line: UInt = #line) throws -> String {
        let catalog = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Sources/CopyFrostApp/Resources/Localizable.xcstrings")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: catalog)) as? [String: Any]
        let entry = (json?["strings"] as? [String: Any])?[key] as? [String: Any]
        let translation = (entry?["localizations"] as? [String: Any])?[language] as? [String: Any]
        let value = (translation?["stringUnit"] as? [String: Any])?["value"] as? String
        if language == "en" { return value ?? key }
        return try XCTUnwrap(value, "\(language) has no text for \(key)", file: file, line: line)
    }

    /// The frame of each button as the row places it. A button measured alone never gets less than it asks for.
    private func frames(_ buttons: [AboutButton], titles: [AboutButton: String],
                        _ language: String) throws -> [AboutButton: CGRect] {
        let row = AboutButtonRow(buttons: buttons, title: { titles[$0] ?? "" }, action: { _ in })
        // The window is wider than the row's room, so a row that is too long shows its whole length.
        let view = LaidOutView(row.frame(width: AboutButtonRow.room),
                               size: CGSize(width: 3 * AboutButtonRow.room, height: 40))
        defer { view.close() }
        var queue: [AnyObject] = [view.host], seen: Set<ObjectIdentifier> = []
        var found: [String: [CGRect]] = [:]
        while let next = queue.popLast() {
            guard seen.insert(ObjectIdentifier(next)).inserted else { continue }
            let element = unsafeBitCast(next, to: RowElement.self)
            if let identifier = element.accessibilityIdentifier?() ?? nil, let frame = element.accessibilityFrame?() {
                found[identifier, default: []].append(frame)
            }
            queue += (element.accessibilityChildren?() ?? nil)?.map { $0 as AnyObject } ?? []
        }
        var result: [AboutButton: CGRect] = [:]
        for button in buttons {
            let matches = found[button.rawValue] ?? []
            XCTAssertEqual(matches.count, 1, "\(language) \(button.rawValue)")
            result[button] = try XCTUnwrap(matches.first, "\(language) \(button.rawValue)")
        }
        return result
    }

    func testAboutRowsGiveEveryTranslatedButtonItsRoom() throws {
        let enhanced = NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")
        // SwiftUI builds its accessibility tree only once a client asks for it.
        NSApplication.shared.accessibilitySetValue(true, forAttribute: enhanced)
        defer { NSApplication.shared.accessibilitySetValue(false, forAttribute: enhanced) }
        let keys: [AboutButton: String] = [.website: "Website", .source: "about.source", .license: "License",
                                           .setup: "Set Up CopyFrost…", .settings: "Settings…"]
        let rows: [[AboutButton]] = [[.website, .source, .license], [.setup, .settings]]
        for language in ["en", "de", "ja", "fr", "es", "zh-Hans", "ko", "ru", "it", "zh-Hant", "pt-BR", "nl"] {
            for buttons in rows {
                var titles: [AboutButton: String] = [:]
                for button in buttons {
                    titles[button] = try catalogText(try XCTUnwrap(keys[button]), language)
                }
                if language == "en" && buttons.contains(.source) { XCTAssertEqual(titles[.source], "Source") }
                let placed = try frames(buttons, titles: titles, language)
                for button in buttons {
                    let frame = try XCTUnwrap(placed[button])
                    let label = labelWidth(HStack(spacing: 6) {
                        button.symbol?
                            .font(button == .source ? .system(size: 11, weight: .medium) : .system(size: 14))
                        Text(verbatim: titles[button] ?? "")
                    }, ReviewButtonStyle(width: button.width))
                    let name = "\(language) \(button.rawValue): button \(frame.width), label \(label)"
                    XCTAssertGreaterThanOrEqual(frame.width, label + 15.5, "Cramped: " + name)
                    if language == "en" {
                        XCTAssertEqual(frame.width, button.width, accuracy: 0.5, name)
                    }
                }
                let whole = placed.values.reduce(CGRect.null) { $0.union($1) }
                XCTAssertLessThanOrEqual(whole.width, AboutButtonRow.room + 0.5,
                                         "\(language) \(buttons.map(\.rawValue)): row \(whole.width)")
            }
        }
        let long = try frames([.setup, .settings], titles: [.setup: String(repeating: "CopyFrost ", count: 4),
                                                            .settings: "Settings…"], "too long")
        XCTAssertGreaterThan(long.values.reduce(CGRect.null) { $0.union($1) }.width, AboutButtonRow.room + 0.5,
                             "A row that is too long goes unnoticed")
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

/// The accessibility calls, on whatever object SwiftUI puts in the tree.
@objc private protocol RowElement {
    @objc optional func accessibilityChildren() -> [Any]?
    @objc optional func accessibilityIdentifier() -> String?
    @objc optional func accessibilityFrame() -> NSRect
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
