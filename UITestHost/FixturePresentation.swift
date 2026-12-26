// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later


#if DEBUG
import AppKit
import CopyFrostCore
import Foundation

/// FileResolver sees real originals generated from the same synthetic media as the
/// other gallery scenes. The in-memory store receives only their verified references.
final class FixtureOriginals: Sendable {
    private let directory: URL

    init() throws {
        guard Guest.isEnabled, Bundle.main.bundleIdentifier == Guest.hostID else {
            throw FixtureConfiguration.Failure.invalidLaunch
        }
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CopyFrostFixture-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
    }

    @MainActor
    func document(markdown: Bool) throws -> FixtureMedia {
        let url = directory.appendingPathComponent(markdown ? "Studio brief.md" : "Studio brief.txt")
        let example = markdown ? "# Studio brief\n\nReview the   first draft.\n"
            : "Studio brief\n\nReview the first draft.\nSend the next edition to the team.\n"
        try Data(example.utf8).write(to: url, options: .withoutOverwriting)
        let reference = try FileResolver().capture(url)
        guard reference.primaryType == .file else { throw FixtureConfiguration.Failure.inconsistentSeed }
        return FixtureMedia(type: .file, name: url.lastPathComponent, uti: PasteboardUTI.originalFile,
                            bytes: try reference.encoded(), reference: reference)
    }

    @MainActor
    func references(_ examples: [FixtureMedia]) throws -> [FixtureMedia] {
        guard examples.count >= 4 else { throw FixtureConfiguration.Failure.inconsistentSeed }
        let originals = [(2, "Studio brief.pdf"), (0, "Evening sail.jpg"), (1, "Sunset sail.mp4"), (3, "Low Tide.wav")]
        return try originals.map { index, name in
            let url = directory.appendingPathComponent(name)
            try examples[index].bytes.write(to: url, options: .withoutOverwriting)
            let reference = try FileResolver().capture(url)
            guard reference.primaryType == examples[index].type else {
                throw FixtureConfiguration.Failure.inconsistentSeed
            }
            return FixtureMedia(type: reference.primaryType, name: name, uti: PasteboardUTI.fileReference,
                                bytes: try reference.encoded(), reference: reference)
        }
    }

    @MainActor
    func reference(_ media: FixtureMedia, named name: String) throws -> FixtureMedia {
        let url = directory.appendingPathComponent(name)
        try media.bytes.write(to: url, options: .withoutOverwriting)
        let reference = try FileResolver().capture(url)
        return FixtureMedia(type: reference.primaryType, name: name, uti: PasteboardUTI.fileReference,
                            bytes: try reference.encoded(), reference: reference)
    }

    /// Only the generated photo in this test's private directory can be invalidated.
    func removeTestPhoto() throws {
        guard Guest.isEnabled, Bundle.main.bundleIdentifier == Guest.hostID else {
            throw FixtureConfiguration.Failure.invalidLaunch
        }
        try FileManager.default.removeItem(at: directory.appendingPathComponent("Evening sail.jpg"))
    }

    func close() {
        try? FileManager.default.removeItem(at: directory)
    }

    deinit { close() }
}

/// The design's desktop colors behind the photographed windows, so the glass takes the same tint.
@MainActor
enum FixtureDesktop {
    static func window(dark: Bool) -> NSWindow? {
        guard Guest.isEnabled, let screen = NSScreen.main else { return nil }
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        // Just under the normal level: above anything else on the guest desktop, below every fixture window.
        window.level = NSWindow.Level(rawValue: -1)
        window.backgroundColor = dark ? NSColor(srgbRed: 0x18 / 255, green: 0x28 / 255, blue: 0x39 / 255, alpha: 1)
            : NSColor(srgbRed: 0xD5 / 255, green: 0xE5 / 255, blue: 0xF4 / 255, alpha: 1)
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.orderFront(nil)
        return window
    }
}

/// Only the test host accepts a scroll offset. These geometry receipts let the comparison
/// cover the complete Settings document without changing the shipped window size.
@MainActor
enum FixtureScroll {
    private static func scrollViews(in view: NSView) -> [NSScrollView] {
        guard !view.isHidden else { return [] }
        var result: [NSScrollView] = []
        if let scroll = view as? NSScrollView, scroll.bounds.width > 220, scroll.bounds.height > 100 {
            result.append(scroll)
        }
        for child in view.subviews { result.append(contentsOf: scrollViews(in: child)) }
        return result
    }

    static func position(_ window: NSWindow, at requested: Int) {
        Task { @MainActor [weak window] in
            try? await Task.sleep(for: .milliseconds(520))
            guard let window, window.isVisible, let root = window.contentView else { return }
            root.layoutSubtreeIfNeeded()
            let candidates = scrollViews(in: root).filter { view in
                let region = view.convert(view.bounds, to: nil)
                return region.minX >= 150 && region.width >= root.bounds.width * 0.6
                    && region.height >= root.bounds.height * 0.42
            }
            guard candidates.count == 1, let scroll = candidates.first, let document = scroll.documentView else {
                print("CN_SCROLL unavailable")
                fflush(stdout)
                return
            }
            let clip = scroll.contentView
            // The lazy log timeline refines offscreen row heights as it scrolls.
            // Recompute the target until the rendered bounds have settled.
            var end: CGFloat = 0
            for _ in 0..<4 {
                end = max(0, document.frame.height - clip.bounds.height)
                let amount = min(CGFloat(requested), end)
                let target = NSPoint(x: clip.bounds.minX, y: document.isFlipped ? amount : end - amount)
                clip.scroll(to: target)
                scroll.reflectScrolledClipView(clip)
                try? await Task.sleep(for: .milliseconds(210))
                root.layoutSubtreeIfNeeded()
                let updated = max(0, document.frame.height - clip.bounds.height)
                let current = document.isFlipped ? clip.bounds.minY : updated - clip.bounds.minY
                if abs(updated - end) < 1 && abs(current - amount) < 1 { break }
            }
            root.layoutSubtreeIfNeeded()
            let frame = clip.convert(clip.bounds, to: nil)
            let settled = max(0, document.frame.height - clip.bounds.height)
            let position = document.isFlipped ? clip.bounds.minY : settled - clip.bounds.minY
            guard abs(settled - end) < 1, abs(position - min(settled, CGFloat(requested))) < 1,
                  scroll.window === window, !scroll.isHiddenOrHasHiddenAncestor else {
                print("CN_SCROLL changed")
                fflush(stdout)
                return
            }
            let scale = window.backingScaleFactor
            let values = [frame.minX, window.frame.height - frame.maxY, frame.width, frame.height,
                          document.frame.height, position, settled].map { Int(($0 * scale).rounded()) }
            print("CN_SCROLL " + values.map(String.init).joined(separator: " "))
            fflush(stdout)
        }
    }
}
#endif
