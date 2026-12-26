// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
import CopyFrostCore
@testable import CopyFrostUI

@MainActor
final class LayoutSettingsTests: XCTestCase {
    private let windowSizes = [
        CGSize(width: SettingsLayout.windowMinWidth, height: SettingsLayout.windowMinHeight),
        CGSize(width: SettingsLayout.windowIdealWidth, height: SettingsLayout.windowIdealHeight)
    ]

    func testDefaultAndSelectedItemExpirationHaveDifferentScopeAndActions() {
        let defaults = CustomExpirationPicker.Scope.newItems
        let item = CustomExpirationPicker.Scope.selectedItem
        XCTAssertEqual(defaults.caption(for: "Secrets"), "Secrets · New items only")
        XCTAssertEqual(defaults.actionTitle, "Save default")
        XCTAssertEqual(item.caption(for: "Selected item"), "Selected item")
        XCTAssertEqual(item.actionTitle, "Apply")
    }

    func testExpandedCapturePageFitsBothViewports() {
        var settings = AppSettings.default
        settings.deniedBundleIDs = []
        settings.proxyPolicy = ProxyPolicy(thresholdBytes: 84_000_000, mediaTypes: [.image, .music])
        let binding = Binding(get: { settings }, set: { settings = $0 })
        let host = NSHostingController(rootView: CaptureTab(settings: binding))

        for window in windowSizes {
            let viewport = CGSize(width: window.width - SettingsLayout.sidebarWidth, height: window.height)
            let size = host.sizeThatFits(in: viewport)
            XCTAssertGreaterThan(size.width, 0)
            XCTAssertLessThanOrEqual(size.width, viewport.width)
            XCTAssertGreaterThan(size.height, 0)
            XCTAssertLessThanOrEqual(size.height, viewport.height)
        }
    }

    func testCaptureCleanupSwitchesWriteIndependentlyAndPreserveSizeAndMediaRules() {
        var settings = AppSettings.default
        settings.proxyPolicy = ProxyPolicy(thresholdBytes: 84_000_000, mediaTypes: [.image, .music])
        let initial = settings
        let binding = Binding(get: { settings }, set: { settings = $0 })
        let proxy = CaptureTab(settings: binding).proxySection

        func check(bin: Bool, deletion: Bool, line: UInt = #line) {
            var expected = initial
            expected.proxyPolicy.removeOnBin = bin
            expected.proxyPolicy.removeOnDelete = deletion
            XCTAssertEqual(settings, expected, line: line)
            XCTAssertEqual(proxy.removeOnBinSwitch.isOn, bin, line: line)
            XCTAssertEqual(proxy.removeOnDeleteSwitch.isOn, deletion, line: line)
        }

        check(bin: false, deletion: false)
        proxy.removeOnBinSwitch.isOn = true
        check(bin: true, deletion: false)
        proxy.removeOnDeleteSwitch.isOn = true
        check(bin: true, deletion: true)
        proxy.removeOnBinSwitch.isOn = false
        check(bin: false, deletion: true)
        proxy.removeOnDeleteSwitch.isOn = false
        check(bin: false, deletion: false)
    }

    func testMarkdownPickerCommitsRawAndPreviewToViewSettings() {
        var settings = AppSettings.default
        settings.renderMarkdown = true
        let initial = settings
        let view = ViewSettingsControls(settings: Binding(get: { settings }, set: { settings = $0 }))
        XCTAssertTrue(view.markdownPicker.preview)
        view.markdownPicker.preview = false
        XCTAssertFalse(settings.renderMarkdown)
        XCTAssertFalse(view.markdownPicker.preview)
        view.markdownPicker.preview = true
        XCTAssertEqual(settings, initial)
    }

    func testProxyRulesAndCleanupFitTogetherAtMinimumAndIdealSize() {
        func height(at width: CGFloat, largeFiles: Bool, media: Set<PrimaryType> = []) -> CGFloat {
            var settings = AppSettings.default
            settings.proxyPolicy.largeFilesEnabled = largeFiles
            settings.proxyPolicy.mediaTypes = media
            let binding = Binding(get: { settings }, set: { settings = $0 })
            let groups = VStack(alignment: .leading, spacing: 17) {
                CaptureTab(settings: binding).proxySection
            }
            .padding(.horizontal, 19)
            .frame(width: width - SettingsLayout.sidebarWidth)
            .fixedSize(horizontal: false, vertical: true)
            return NSHostingView(rootView: groups).fittingSize.height
        }

        for window in windowSizes {
            let collapsed = height(at: window.width, largeFiles: false)
            let expanded = height(at: window.width, largeFiles: true)
            let choosingTypes = height(at: window.width, largeFiles: true, media: [.video])
            XCTAssertGreaterThan(collapsed, 0)
            XCTAssertGreaterThan(expanded, collapsed, "Enabling large files must expose the size limit")
            XCTAssertGreaterThan(choosingTypes, expanded, "Choosing specific media must expose the type checkboxes")
            XCTAssertLessThanOrEqual(expanded, window.height,
                                     "At \(window.width) pt, proxy cleanup should follow the real rules without sample rows")
        }
    }
}
#endif
