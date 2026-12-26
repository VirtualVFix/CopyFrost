// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import CryptoKit
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class StripSurfaceTests: XCTestCase {
    private var pasted: [UUID] = []
    private var located: [UUID] = []

    private func model(_ change: (inout AppSettings) -> Void = { _ in }) throws -> HistoryPanelViewModel {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        var settings = AppSettings.default
        change(&settings)
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: settings,
                                       onPaste: { [weak self] id, _, _ in self?.pasted.append(id) })
        vm.onRelinkProxy = { [weak self] id, _ in self?.located.append(id) }
        vm.displayMode = .strip
        return vm
    }

    private func row(_ type: PrimaryType = .text, missing: Bool = false) -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                   byteSize: 4, preview: "Test", labels: [], hasPlainText: !missing, revision: UUID(),
                   fileAvailability: missing ? .deleted : nil)
    }

    func testNineFullCardsFillTheDefaultWidth() {
        XCTAssertEqual(StripLayout.singleRow, CGSize(width: 984, height: 174))
        XCTAssertEqual(StripLayout.columns(width: StripLayout.singleRow.width), 9)
        XCTAssertEqual(StripLayout.columns(width: StripLayout.singleRow.width - 1), 8)
        // Nine cards and eight gaps leave exactly the two margins.
        XCTAssertEqual(9 * StripLayout.card.width + 8 * StripLayout.spacing + 2 * StripLayout.margin, 984)
    }

    func testHeaderNoticeAndCardsKeepTheSameGapInTheStudiosFrame() {
        XCTAssertEqual(StripLayout.sectionGap, 9)
        // The window edge, the header, one gap, the cards and the window edge again.
        XCTAssertEqual(StripLayout.inset * 2 + StripLayout.headerHeight + StripLayout.sectionGap
                       + StripLayout.card.height, StripLayout.singleRow.height)
    }

    func testCardRowsGiveWayBeforeThePeekStopsGrowing() {
        var layout = StripLayout(limit: 3, itemCount: 40, expanded: true)
        layout.peekHeight = 340
        let three = StripLayout.height(rows: 3, overflowing: true)
        let two = StripLayout.height(rows: 2, overflowing: true)
        let one: CGFloat = 174 + 9
        XCTAssertEqual(layout.fit(width: 984, height: three + 9 + 340), .init(rows: 3, overflowing: true, peek: 340))
        XCTAssertEqual(layout.fit(width: 984, height: three + 9 + 339), .init(rows: 2, overflowing: true, peek: 340))
        XCTAssertEqual(layout.fit(width: 984, height: two + 9 + 339), .init(rows: 1, overflowing: true, peek: 340))
        XCTAssertEqual(layout.fit(width: 984, height: one + 200), .init(rows: 1, overflowing: true, peek: 200))
        XCTAssertEqual(layout.fit(width: 984, height: one + 20).peek, StripLayout.minimumPeek)
        layout.peekHeight = 5_000
        XCTAssertEqual(layout.size(fitting: CGSize(width: 984, height: 800)), CGSize(width: 984, height: 800))
        layout.expanded = false
        XCTAssertEqual(layout.fit(width: 984, height: 200), .init(rows: 3, overflowing: true, peek: 0))
    }

    func testTheRecordingNoticeAddsItsHeightOnlyToAWideStripAndGivesItBack() {
        var layout = StripLayout(limit: 1, itemCount: 9)
        let available = CGSize(width: 984, height: 800)
        let narrow = CGSize(width: StripLayout.hintWidth - 1, height: 800)
        XCTAssertEqual(layout.size(fitting: available).height, 174)
        layout.recording = true
        XCTAssertEqual(layout.size(fitting: available).height, 174 + 68)
        XCTAssertEqual(layout.size(fitting: narrow, preferredWidth: narrow.width).height, 174)
        layout.recording = false
        XCTAssertEqual(layout.size(fitting: available).height, 174)
    }

    func testATallPeekMovesThePanelUpOnlyAsFarAsItMust() {
        let visible = CGRect(x: 0, y: 0, width: 1_440, height: 900)
        let strip = CGRect(x: 100, y: 0, width: 984, height: 174)
        XCTAssertEqual(PanelWindow.placed(strip, top: 500, visible: visible).minY, 326)
        let tall = CGRect(x: 100, y: 0, width: 984, height: 700)
        let pushed = PanelWindow.placed(tall, top: 500, visible: visible)
        XCTAssertEqual(pushed.minY, 0)
        XCTAssertEqual(pushed.maxY, 700)
        XCTAssertEqual(PanelWindow.placed(CGRect(x: 900, y: 40, width: 984, height: 174), top: nil, visible: visible).origin,
                       CGPoint(x: 456, y: 40))
    }

    func testClosingATallPeekReturnsTheStripToItsPlace() throws {
        let vm = try model { $0.quickStripMode = true }
        let one = row()
        vm.rows = [one]
        vm.requestOpen()
        vm.select(one.id)
        let panel = PanelWindow(rootView: QuickStripView(viewModel: vm))
        defer { panel.close() }
        panel.configure(for: vm)
        let visible = try XCTUnwrap((panel.screen ?? NSScreen.main)?.visibleFrame)
        panel.setFrameTopLeftPoint(CGPoint(x: visible.minX + 20, y: visible.minY + 200))
        let closed = panel.frame
        vm.togglePeek()
        panel.configure(for: vm)
        XCTAssertEqual(panel.frame.minY, visible.minY, accuracy: 1)
        XCTAssertGreaterThan(panel.frame.maxY, closed.maxY)
        vm.closePeek()
        panel.configure(for: vm)
        XCTAssertEqual(panel.frame, closed)
    }

    func testArrowPagesKeepACardInSightAndNeverGoBelowTheMinimumStep() {
        let wide = StripEdges(visible: CGRect(x: 0, y: 0, width: 956, height: 122),
                              content: CGSize(width: 2133, height: 122), horizontal: true)
        XCTAssertEqual(wide.page(before: false), 855)
        let narrow = StripEdges(visible: CGRect(x: 300, y: 0, width: 150, height: 122),
                                content: CGSize(width: 2133, height: 122), horizontal: true)
        XCTAssertEqual(narrow.page(before: false), 396)
        XCTAssertEqual(narrow.page(before: true), 204)
        let last = StripEdges(visible: CGRect(x: 1100, y: 0, width: 956, height: 122),
                              content: CGSize(width: 2133, height: 122), horizontal: true)
        XCTAssertEqual(last.page(before: false), 1177, "A page stops at the end of the cards")
    }

    func testSelectionScrollsWithAMarginThatClearsTheFadedEdge() {
        let pitch = StripLayout.card.width + StripLayout.spacing
        let margin = StripLayout.selectionMargin(horizontal: true)
        XCTAssertEqual(margin, StripLayout.fade)
        XCTAssertEqual(StripLayout.selectionMargin(horizontal: false), StripLayout.rowFade)
        XCTAssertEqual(StripLayout.fade, 38)
        let start = StripEdges(visible: CGRect(x: 0, y: 0, width: 956, height: 122),
                               content: CGSize(width: 2133, height: 122), horizontal: true)
        XCTAssertEqual(start.offset(revealing: 3 * pitch, length: 100, margin: margin), 0, "A visible card stays put")
        XCTAssertEqual(start.offset(revealing: 9 * pitch, length: 100, margin: margin), 9 * pitch + 138 - 956)
        XCTAssertEqual(start.offset(revealing: 19 * pitch, length: 100, margin: margin), 1177,
                       "The last card stops at the end, not past it")

        let middle = StripEdges(visible: CGRect(x: 500, y: 0, width: 956, height: 122),
                                content: CGSize(width: 2133, height: 122), horizontal: true)
        XCTAssertEqual(middle.offset(revealing: 4 * pitch, length: 100, margin: margin), 4 * pitch - 38)
        XCTAssertEqual(middle.offset(revealing: 0, length: 100, margin: margin), 0)

        let rows = StripEdges(visible: CGRect(x: 0, y: 0, width: 956, height: 270),
                              content: CGSize(width: 956, height: 600), horizontal: false)
        XCTAssertEqual(rows.offset(revealing: 246, length: 114, margin: StripLayout.rowFade),
                       246 + 114 + StripLayout.rowFade - 270)
        XCTAssertEqual(rows.offset(revealing: 246, length: 114, margin: 0), 90)

        let fits = StripEdges(visible: CGRect(x: 0, y: 0, width: 956, height: 122),
                              content: CGSize(width: 956, height: 122), horizontal: true)
        XCTAssertNil(fits.offset(revealing: 0, length: 100, margin: margin))
    }

    func testEveryCardScrollsClearOfTheFadedEdges() throws {
        let pitch = StripLayout.card.width + StripLayout.spacing
        var offset: CGFloat = 0
        for index in Array(0..<30) + Array((0..<30).reversed()) {
            offset = try XCTUnwrap(StripLayout.scrollOffset(
                revealing: index, of: 30, columns: 1, horizontal: true,
                viewport: CGSize(width: 956, height: 122), from: offset))
            let left = CGFloat(index) * pitch - offset
            // The first and last cards rest against an edge that does not fade.
            if offset > 0 { XCTAssertGreaterThanOrEqual(left, StripLayout.fade, "card \(index)") }
            if offset < 30 * pitch - StripLayout.spacing - 956 {
                XCTAssertLessThanOrEqual(left + StripLayout.card.width, 956 - StripLayout.fade, "card \(index)")
            }
        }
        let bank = CGSize(width: 956, height: 270)
        func rows(_ index: Int, from offset: CGFloat, viewport: CGSize) -> CGFloat? {
            StripLayout.scrollOffset(revealing: index, of: 30, columns: 9, horizontal: false,
                                     viewport: viewport, from: offset)
        }
        XCTAssertEqual(rows(20, from: 0, viewport: bank), 121)
        XCTAssertEqual(rows(11, from: 121, viewport: bank), 94)
        XCTAssertEqual(rows(11, from: 0, viewport: CGSize(width: 956, height: 122)), 117,
                       "A bank one card high has no room for a margin")
        XCTAssertNil(StripLayout.scrollOffset(revealing: 3, of: 8, columns: 1, horizontal: true,
                                              viewport: CGSize(width: 956, height: 122), from: 0))
    }

    func testALinkOnACardFillsItsFirstLine() throws {
        let link = HistoryRow(id: UUID(), primaryType: .link, sourceBundleID: nil, sourceAppName: nil,
                              capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                              byteSize: 29, preview: "https://example.org/review/42", labels: [])
        // How far the ink of the first line reaches, on a card 82 points wide.
        func reach(breaksLinks: Bool, needle: String = "") throws -> CGFloat {
            let renderer = ImageRenderer(content: ClipCaption(
                row: link, masked: false, revealedText: nil, fragments: nil, needle: needle, fontSize: 11.5,
                breaksLinks: breaksLinks)
                .frame(width: 82, alignment: .leading))
            renderer.scale = 2
            let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
            let last = (0..<bitmap.pixelsWide).last { x in
                (0..<24).contains { (bitmap.colorAt(x: x, y: $0)?.alphaComponent ?? 0) > 0.3 }
            }
            return CGFloat(try XCTUnwrap(last)) / 2
        }
        XCTAssertGreaterThan(try reach(breaksLinks: true), 72, "The address breaks inside a word")
        XCTAssertGreaterThan(try reach(breaksLinks: true), try reach(breaksLinks: false) + 15)
        XCTAssertEqual(try reach(breaksLinks: true, needle: "example"), try reach(breaksLinks: false, needle: "example"),
                       accuracy: 0.5, "A searched address is not broken up, so its matches still show")
    }

    func testTheOptionsButtonTakesTheStudiosSize() throws {
        let button = StripOptionsButton(viewModel: try model(), options: .constant(StripOptionsPresentation()))
        let size = NSHostingController(rootView: button).sizeThatFits(in: CGSize(width: 400, height: 100))
        XCTAssertEqual(size.width, 86, accuracy: 1.5)
        XCTAssertEqual(size.height, 25, accuracy: 0.5)
    }

    func testManualWidthIsDroppedWhenTheRowLimitChanges() throws {
        let name = "StripSurfaceTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertNil(PanelWindow.savedStripWidth(limit: 1, defaults: defaults))

        PanelWindow.saveStripWidth(700, limit: 2, defaults: defaults)
        XCTAssertEqual(PanelWindow.savedStripWidth(limit: 2, defaults: defaults), 700)
        XCTAssertNil(PanelWindow.savedStripWidth(limit: 3, defaults: defaults))
        XCTAssertNil(PanelWindow.savedStripWidth(limit: 2, defaults: defaults), "The dropped width does not come back")
        XCTAssertNil(defaults.object(forKey: "history.geometry.stripWidth"))

        // A width saved before the limit was recorded belongs to the first limit that reads it.
        defaults.set(640.0, forKey: "history.geometry.stripWidth")
        XCTAssertEqual(PanelWindow.savedStripWidth(limit: 1, defaults: defaults), 640)
        XCTAssertNil(PanelWindow.savedStripWidth(limit: 4, defaults: defaults))

        PanelWindow.saveStripWidth(StripLayout.minimumWidth - 1, limit: 1, defaults: defaults)
        XCTAssertNil(PanelWindow.savedStripWidth(limit: 1, defaults: defaults))
    }

    func testClickOnAMissingOriginalOnlySelectsIt() throws {
        for peek in [false, true] {
            let vm = try model { $0.stripAutomaticPeek = peek }
            let rows = [row(), row(.file, missing: true)]
            vm.rows = rows
            vm.clickStripCard(id: rows[1].id)
            XCTAssertEqual(vm.selectedID, rows[1].id)
            XCTAssertNil(vm.peekedID)
            XCTAssertTrue(pasted.isEmpty && located.isEmpty, "Only the badge button locates the original")
            vm.relinkProxy(rowID: rows[1].id)
            XCTAssertEqual(located, [rows[1].id])
            located = []
        }
    }

    func testCardPlayButtonOpensPeekAndStartsOnlyThatCardOnce() throws {
        let vm = try model()
        let rows = [row(.video), row(.music), row(), row(.video, missing: true)]
        vm.rows = rows
        vm.playInStripPeek(rowID: rows[2].id)
        XCTAssertNil(vm.peekedID, "Only video and audio cards have a play button")
        vm.playInStripPeek(rowID: rows[3].id)
        XCTAssertNil(vm.peekedID, "A missing original never opens by itself")

        vm.playInStripPeek(rowID: rows[0].id)
        XCTAssertEqual(vm.selectedID, rows[0].id)
        XCTAssertEqual(vm.peekedID, rows[0].id)
        XCTAssertTrue(pasted.isEmpty)
        XCTAssertFalse(vm.takeStripPlayback(for: rows[1]))
        XCTAssertTrue(vm.takeStripPlayback(for: rows[0]))
        XCTAssertFalse(vm.takeStripPlayback(for: rows[0]), "One request starts playback once")

        vm.playInStripPeek(rowID: rows[1].id)
        XCTAssertEqual(vm.peekedID, rows[1].id)
        vm.moveSelection(by: -1)
        XCTAssertFalse(vm.takeStripPlayback(for: rows[1]), "Leaving the card drops its request")

        vm.playInStripPeek(rowID: rows[0].id)
        vm.closePeek()
        XCTAssertFalse(vm.takeStripPlayback(for: rows[0]), "A closed Peek never starts playing")
    }

    func testCardPlayButtonDoesNothingWhileMaskedLockedOrInHistory() async throws {
        let vm = try model()
        let rows = [row(.video)]
        vm.rows = rows
        vm.displayMode = .full
        vm.playInStripPeek(rowID: rows[0].id)
        XCTAssertNil(vm.peekedID)
        vm.displayMode = .strip

        vm.isMaskedForRecording = true
        for _ in 0..<20 where !vm.hasCurrentResults { await vm.reload() }
        vm.rows = rows
        vm.playInStripPeek(rowID: rows[0].id)
        XCTAssertNil(vm.peekedID)
        XCTAssertNil(vm.stripPlayback)

        vm.isMaskedForRecording = false
        for _ in 0..<20 where !vm.hasCurrentResults { await vm.reload() }
        vm.setLocked(true)
        vm.rows = rows
        vm.playInStripPeek(rowID: rows[0].id)
        XCTAssertNil(vm.peekedID)
        XCTAssertNil(vm.stripPlayback)
    }

    func testMoreNeedsThePointerOrKeyboardFocusAndNeverShowsOnAHiddenCard() {
        func shows(_ item: HistoryRow, masked: Bool = false, hovered: Bool = false, focus: Bool = false,
                   voiceOver: Bool = false) -> Bool {
            item.showsStripMore(masked: masked, hovered: hovered, keyboardFocus: focus, voiceOver: voiceOver)
        }
        let one = row()
        XCTAssertFalse(shows(one), "Being selected is not enough")
        XCTAssertTrue(shows(one, hovered: true))
        XCTAssertTrue(shows(one, focus: true))
        XCTAssertTrue(shows(one, voiceOver: true), "VoiceOver has no pointer")
        XCTAssertFalse(shows(one, masked: true, hovered: true, focus: true, voiceOver: true))
        let broken = HistoryRow(id: UUID(), primaryType: .text, sourceBundleID: nil, sourceAppName: nil,
                                capturedAt: Date(), expiresAt: nil, pinned: false, redacted: false,
                                byteSize: 4, preview: "", labels: [], unreadable: true)
        XCTAssertFalse(shows(broken, hovered: true, focus: true, voiceOver: true))
    }

    func testTheTextMarkIsOnlyForAPictureThatShowsItsPosterAndCarriesText() {
        XCTAssertTrue(row(.image).showsStripTextMark(masked: false))
        XCTAssertFalse(row(.image).showsStripTextMark(masked: true))
        XCTAssertFalse(row(.image, missing: true).showsStripTextMark(masked: false), "No text to mark")
        for type in [PrimaryType.text, .video, .music, .file, .credential] {
            XCTAssertFalse(row(type).showsStripTextMark(masked: false), "\(type)")
        }
        let protected = HistoryRow(id: UUID(), primaryType: .image, sourceBundleID: nil, sourceAppName: nil,
                                   capturedAt: Date(), expiresAt: nil, pinned: false, redacted: true,
                                   byteSize: 4, preview: "", labels: [], hasPlainText: true)
        XCTAssertTrue(protected.isProtected)
        XCTAssertFalse(protected.showsStripTextMark(masked: false))
    }

    private func record(_ type: PrimaryType, preview: String = "Test", protected: Bool = false,
                        unreadable: Bool = false) -> HistoryRow {
        HistoryRow(id: UUID(), primaryType: type, sourceBundleID: nil, sourceAppName: nil,
                   capturedAt: Date(), expiresAt: nil, pinned: false, redacted: protected,
                   byteSize: 4, preview: preview, labels: [], unreadable: unreadable,
                   hasPlainText: true, revision: UUID())
    }

    func testACardTakesThePictureLayoutOnlyWithALoadedPicture() {
        func layout(_ item: HistoryRow, masked: Bool = false, picture: Bool = false,
                    icons: Bool = true) -> StripCardLayout {
            item.stripCardLayout(masked: masked, hasPicture: picture, showsIcons: icons)
        }
        for type in [PrimaryType.image, .video] {
            XCTAssertEqual(layout(record(type), picture: true), .picture, "\(type)")
            XCTAssertEqual(layout(record(type)), .tile, "\(type) without a picture")
            XCTAssertEqual(layout(record(type), icons: false), .text, "\(type) without a picture or icons")
            XCTAssertEqual(layout(record(type), masked: true, picture: true), .dots, "\(type) masked")
            XCTAssertEqual(layout(record(type, protected: true), picture: true), .tile, "\(type) protected")
            XCTAssertEqual(layout(record(type, protected: true), picture: true, icons: false), .text)
        }
        XCTAssertEqual(layout(record(.music)), .picture, "The album art is drawn, so nothing has to load")
        XCTAssertEqual(layout(record(.music), masked: true), .dots)
        XCTAssertEqual(layout(record(.file, preview: "Notes.pdf"), picture: true), .tile)
    }

    func testOnlyAnOpenReadableColorCardGetsASwatch() {
        let color = record(.color, preview: "#0A84FF")
        XCTAssertNotNil(color.colorSwatch(masked: false))
        XCTAssertNil(color.colorSwatch(masked: true))
        XCTAssertNil(record(.color, preview: "#0A84FF", protected: true).colorSwatch(masked: false))
        XCTAssertNil(record(.color, preview: "#0A84FF", unreadable: true).colorSwatch(masked: false))
        XCTAssertNil(record(.text, preview: "#0A84FF").colorSwatch(masked: false))
    }

    func testCommandPeriodOpensTheActionsMenuInTheStrip() {
        XCTAssertEqual(PanelKeyCommand.resolve(key: 47, characters: ".", flags: .command,
                                               mode: .strip, editing: false, locked: false), .actions)
    }

    private func badgeWidth(_ label: String, in room: CGFloat, missing: Bool = false) -> CGFloat {
        let badge = ProxyBadge(label: label, unavailable: missing, strip: true).lineLimit(1)
        return NSHostingController(rootView: badge).sizeThatFits(in: CGSize(width: room, height: 20)).width
    }

    func testTheRecordingNoticeKeepsTheHeightTheStripReserves() {
        for width in [StripLayout.hintWidth, StripLayout.singleRow.width] {
            let notice = RecordingWarning(detected: true, masked: false, onSettings: {}, strip: true)
            let height = NSHostingController(rootView: notice)
                .sizeThatFits(in: CGSize(width: width - 2 * StripLayout.margin, height: 400)).height
            XCTAssertEqual(height, HistoryNoticeLayout.height, accuracy: 0.5, "\(width)")
        }
    }

    func testAProxyBadgeKeepsItsWholeTextOrShowsOnlyTheIcon() {
        // The pin and Play take 20 each inside the card, with gaps of 3.
        let besidePin = StripLayout.card.width - 2 * StripLayout.cardPadding - 20 - 2 * 3
        XCTAssertEqual(besidePin, 56)
        let besidePlay = besidePin - 20 - 3
        let full = badgeWidth("Proxy", in: 200)
        XCTAssertGreaterThan(full, besidePlay)
        XCTAssertEqual(badgeWidth("Proxy", in: besidePin), full, accuracy: 1)
        // A 10-point icon with 4 points on both sides, not a cut text that fills the room.
        XCTAssertEqual(badgeWidth("Proxy", in: besidePlay), 18, accuracy: 1)
        for label in ["In Bin", "Deleted", "Unavailable"] {
            let width = badgeWidth(label, in: 200, missing: true)
            // Text may shrink to 85 percent before it would be cut.
            XCTAssertLessThanOrEqual((width - 6) * 0.85 + 6, besidePin, "\(label) needs \(width)")
            XCTAssertGreaterThan(badgeWidth(label, in: besidePin, missing: true), 18, "\(label) must not become an icon")
        }
    }

    private func pixels(_ view: some View) throws -> [NSColor] {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 4
        let bitmap = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
        return (0..<bitmap.pixelsWide).flatMap { x in
            (0..<bitmap.pixelsHigh).compactMap { bitmap.colorAt(x: x, y: $0)?.usingColorSpace(.sRGB) }
        }
    }

    private func distance(_ one: NSColor, _ two: NSColor) -> CGFloat {
        max(abs(one.redComponent - two.redComponent), abs(one.greenComponent - two.greenComponent),
            abs(one.blueComponent - two.blueComponent))
    }

    func testAProxyBadgeUsesTheDesignLinkColor() throws {
        for appearance in [AppearanceChoice.light, .dark] {
            let scheme: ColorScheme = appearance == .dark ? .dark : .light
            // A swatch from the same renderer, because its color space shifts every value a little.
            func swatch(_ color: Color) throws -> NSColor {
                try XCTUnwrap(pixels(color.frame(width: 2, height: 2).environment(\.colorScheme, scheme)).first)
            }
            let link = try swatch(StripColors.link(appearance, scheme))
            XCTAssertGreaterThan(distance(try swatch(.accentColor), link), 0.1)
            for strip in [false, true] {
                let badge = ProxyBadge(label: "Proxy", unavailable: false, strip: strip).fixedSize()
                    .padding(4).background(scheme == .dark ? Color.black : .white)
                    .paperNestAppearance(appearance)
                let nearest = try pixels(badge).map { distance($0, link) }.min()
                XCTAssertLessThan(try XCTUnwrap(nearest), 0.03, "\(appearance) strip \(strip)")
            }
        }
    }

    func testMoreOnARevealedCardOffersTheMaskedCommandsWhileMasking() async throws {
        let crypto = CryptoBox(key: SymmetricKey(size: .bits256), keyID: UUID())
        let store = try ClipStore(databasePath: ":memory:", crypto: crypto)
        let bytes = Data("https://example.com".utf8)
        try await store.insert(ClipItem(
            contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
            primaryType: .link, sourceBundleID: "com.example.notes", sourceAppName: "Example Notes",
            byteSize: bytes.count, contentHash: crypto.mac(bytes), encryption: .init(keyID: crypto.keyID)
        ))
        let vm = HistoryPanelViewModel(query: HistoryQuery(dbQueue: store.dbQueue, crypto: crypto), settings: .default)
        vm.displayMode = .strip
        vm.requestOpen()
        await vm.reload()
        let open = vm.rowMenuSections(for: try XCTUnwrap(vm.rows.first)).flatMap { $0 }
        XCTAssertTrue(open.contains { $0.title.contains("Example Notes") })
        XCTAssertTrue(open.contains { $0.action == .openURL })

        vm.isMaskedForRecording = true
        for _ in 0..<20 where !vm.hasCurrentResults { await vm.reload() }
        let row = try XCTUnwrap(vm.rows.first)
        vm.toggleReveal(rowID: row.id)
        await vm.revealTask?.value
        XCTAssertTrue(vm.isRevealed(row.id))
        let masked = vm.rowMenuSections(for: row)
        XCTAssertEqual(masked, RecordingRowMenu.sections(for: row, locked: false, revealed: true))
        let entries = masked.flatMap { $0 }
        XCTAssertFalse(entries.contains { $0.title.contains("Example Notes") })
        for action in [RowMenuAction.paste, .pastePlainText, .copyWithoutPasting, .saveToFile, .openURL, .editItem] {
            XCTAssertFalse(entries.contains { $0.action == action }, "\(action)")
        }
        vm.setLocked(true)
        XCTAssertTrue(vm.rowMenuSections(for: row).isEmpty)
    }
}
#endif
