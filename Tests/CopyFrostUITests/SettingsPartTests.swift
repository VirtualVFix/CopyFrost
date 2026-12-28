// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import SwiftUI
import XCTest
@testable import CopyFrostCore
@testable import CopyFrostUI

final class SettingsPartTests: XCTestCase {
    private struct BarHost: View {
        let part: SettingsPart
        @State private var focus = SettingsPartFocus()

        var body: some View {
            SettingsPartBar(selection: part, focus: focus, choose: { _ in })
        }
    }

    @MainActor
    func testPaneButtonsFitRegularCompactAndMinimumDetailWidths() {
        for section in SettingsSection.allCases {
            guard let part = SettingsPart.parts(for: section).first else { continue }
            let host = NSHostingController(rootView: BarHost(part: part))
            for width: CGFloat in [908, 720, 680] {
                let sidebar = width == 908 ? SettingsLayout.regularSidebarWidth : SettingsLayout.sidebarWidth
                let available = width - sidebar - 40
                let size = host.sizeThatFits(in: CGSize(width: available, height: 100))
                XCTAssertEqual(size.width, available, accuracy: 1, section.id)
                XCTAssertGreaterThanOrEqual(size.height, 30, section.id)
                XCTAssertLessThanOrEqual(size.height, width == 908 ? 31 : 48, section.id)
            }
        }
    }

    @MainActor
    func testSubsectionKeysLeaveShortcutsTabAndTypingAlone() {
        XCTAssertEqual(SettingsPartResponder.step(key: 123, flags: [.numericPad, .function]), -1)
        XCTAssertEqual(SettingsPartResponder.step(key: 124, flags: []), 1)
        for flag: NSEvent.ModifierFlags in [.shift, .command, .option, .control] {
            XCTAssertNil(SettingsPartResponder.step(key: 123, flags: flag))
            XCTAssertNil(SettingsPartResponder.step(key: 124, flags: flag))
        }
        for key: UInt16 in [0, 36, 48, 49, 53, 125, 126] {
            XCTAssertNil(SettingsPartResponder.step(key: key, flags: []))
        }
    }

    @MainActor
    func testOrderedPartsAndEnglishLabels() {
        let expected: [SettingsSection: [(String, String)]] = [
            .general: [("setup", "Setup & files"), ("startup", "Startup & icons"),
                       ("delivery", AppSettings.offersAutoPaste ? "Menu & paste" : "Menu"), ("reset", "Updates & reset")],
            .view: [("layout", "Layout"), ("rows", "Row actions"), ("content", "Content"),
                    ("strip", "Quick strip"), ("font", "Font & window")],
            .capture: [("limits", "History & limits"), ("media", "Images, video & audio"),
                       ("proxies", "Proxies"), ("excluded", "Ignored apps")],
            .security: [("recording", "Recording"), ("lock", "Lock & secrets"),
                        ("expiration", "Expiration"), ("history", "Protected items")],
            .transforms: [("pinned", "Pinned"), ("recipes", "Recipes & examples"),
                          ("format", "Terminal & color"), ("rules", "App rules"), ("builtins", "Built-ins")],
            .keyboard: [("keys", "Global & numbered"), ("panel", "History & editor")],
            .permissions: [("macos", "macOS"), ("app", "CopyFrost"), ("protection", "App protections")]
        ]
        let selection = SettingsPartSelection()
        for section in SettingsSection.allCases + [.sync] {
            let entries = expected[section, default: []]
            XCTAssertEqual(SettingsPart.slugs(for: section), entries.map { $0.0 })
            XCTAssertEqual(SettingsPart.parts(for: section).map(\.title), entries.map { $0.1 })
            XCTAssertEqual(selection.current(in: section)?.slug, entries.first?.0)
            for (index, entry) in entries.enumerated() {
                let slug = entry.0
                let link = "part.\(section.id).\(slug)"
                let part = SettingsPart.link(link)
                XCTAssertEqual(part?.section, section)
                XCTAssertEqual(part?.slug, slug)
                for offset in [-1, 1] {
                    let neighbor = index + offset
                    let target = entries.indices.contains(neighbor) ? entries[neighbor].0 : nil
                    XCTAssertEqual(part?.adjacent(offset: offset)?.slug, target, link)
                }
            }
        }
        XCTAssertNil(EnvironmentValues().settingsPart)
    }

    func testEveryGroupedDestinationRoutesByStableID() {
        var expected: [String: [String]] = [
            "setup": ["general.setup", "general.save", "general.updates", "general.whatsNew"],
            "startup": ["general.login", "general.language", "general.app", "general.animations", "general.symbol"],
            "delivery": ["general.recent"],
            "reset": ["general.muted", "general.reset"],
            "layout": ["view.appearance", "view.icon", "view.wrap", "view.layout"],
            "rows": ["view.actions", "view.buttons", "view.inline"],
            "content": ["view.density", "view.thumbnails", "view.markdown", "view.preview", "view.peek"],
            "strip": ["view.strip", "view.stripPaste", "view.stripPeek", "view.rows"],
            "font": ["view.font", "view.restore", "view.open"],
            "limits": ["capture.history", "capture.limits", "capture.files"],
            "media": ["capture.mediaGate", "capture.media", "capture.folders", "capture.ocr", "capture.videos",
                      "capture.videoFolders", "capture.audio"],
            "proxies": ["capture.proxy", "capture.cleanup"],
            "excluded": ["capture.ignored"],
            "recording": ["security.recording"],
            "lock": ["security.authentication", "security.lock", "security.reveal"],
            "expiration": ["security.expiration"],
            "history": ["security.mask", "security.protect"],
            "pinned": ["transforms.pinned", "transforms.selection"],
            "recipes": ["transforms.custom", "transforms.examples"],
            "format": ["transforms.terminal", "transforms.color"],
            "rules": ["transforms.rules"],
            "builtins": ["transforms.menu"],
            "keys": ["keyboard.global", "keyboard.numbered", "keyboard.save"],
            "panel": ["keyboard.panel"],
            "macos": ["permissions.clipboard", "permissions.recording", "permissions.folders"],
            "app": ["permissions.managed"],
            "protection": ["permissions.protections"]
        ]
        if AppSettings.offersAutoPaste {
            expected["delivery"]? += ["general.promote", "general.delivery"]
            expected["macos"]?.append("permissions.accessibility")
            expected["app"]?.append("permissions.paste")
        }
        #if COPYFROST_NEW_TRANSFORM
        expected["recipes"]?.append("transforms.new")
        #endif
        var routed = Set<String>()
        for item in SettingsSearch.catalog {
            let slug = SettingsPart.slug(for: item)
            if SettingsPart.slugs(for: item.section).isEmpty {
                XCTAssertNil(slug, item.id)
            } else {
                XCTAssertTrue(expected[slug ?? ""]?.contains(item.id) == true, item.id)
                routed.insert(item.id)
            }
        }
        XCTAssertEqual(routed, Set(expected.values.flatMap { $0 }))
    }

    func testInitialPartAndVisitsStayLocalToTheWindow() throws {
        var selection = SettingsPartSelection(section: .view, initialPart: "font")
        let font = try XCTUnwrap(selection.current(in: .view))
        XCTAssertEqual(font.slug, "font")
        XCTAssertNil(font.adjacent(offset: 1))
        selection.select(try XCTUnwrap(font.adjacent(offset: -1)))
        selection.select(try XCTUnwrap(SettingsPart.link("part.security.expiration")))
        XCTAssertEqual(selection.current(in: .security)?.slug, "expiration")
        XCTAssertEqual(selection.current(in: .view)?.slug, "strip")
        XCTAssertEqual(SettingsPartSelection(section: .view, initialPart: "lock").current(in: .view)?.slug, "layout")
        XCTAssertEqual(SettingsPartSelection().current(in: .view)?.slug, "layout")
    }

    func testPartLinksDoNotShadowSearchIDsOrAcceptUnknownPanes() throws {
        let rows = try XCTUnwrap(SettingsSearch.catalog.first { $0.id == "view.rows" })
        XCTAssertEqual(SettingsPart.slug(for: rows), "strip")
        XCTAssertEqual(SettingsPart.link("part.view.rows")?.slug, "rows")
        for id in ["view.rows", "part.view", "part.view.lock", "part.view.rows.", "part.sync.setup", "part.logs.clear"] {
            XCTAssertNil(SettingsPart.link(id), id)
        }
    }
}
#endif
