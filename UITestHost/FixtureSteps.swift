// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit

/// Screenshot states that only a click or a key opens. The host presses its own controls through
/// the accessibility tree, so no system permission and no UI test runner is involved.
/// Steps are separated by ";": `press:Name`, `key:cmd+i`, `type:text`, `wait:milliseconds`, `see:Name`,
/// `toggle:Name` (one press on a switch, which reports failure even when it flips),
/// `menu:Name` (a press that opens a menu, only as the last step; `menu:Name/4` goes on to its fourth entry), `click:Name` (the same with the mouse, for
/// SwiftUI menus, which ignore a press), `details` ("Show details" of the row menu,
/// which no step can pick from an open menu), `names` (print every name in the accessibility tree).
/// A Name is an identifier or the English text, and finds the control in every language of the app.
/// The accessibility calls the steps need, on whatever object SwiftUI or AppKit puts in the tree.
@objc private protocol PressableElement {
    @objc optional func accessibilityChildren() -> [Any]?
    @objc optional func accessibilityIdentifier() -> String?
    @objc optional func accessibilityFrame() -> NSRect
    @objc optional func accessibilityRole() -> String?
    @objc optional func accessibilityLabel() -> String?
    @objc optional func accessibilityTitle() -> String?
    @objc optional func accessibilityPerformPress() -> Bool
}

@MainActor
enum FixtureSteps {
    static var showDetails: (() -> Void)?

    /// Keyboard opening rings a control that a pointer user never sees ringed. Editors keep their caret.
    static func clearFocus(after delay: Duration) async {
        try? await Task.sleep(for: delay)
        for window in NSApp.windows where window.isVisible { window.makeFirstResponder(nil) }
    }

    static func run(_ script: String) async {
        guard Guest.isEnabled, Bundle.main.bundleIdentifier == Guest.hostID else { return }
        // SwiftUI builds its accessibility tree only once a client asks for it.
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        try? await Task.sleep(for: .milliseconds(1_200))
        let steps = script.split(separator: ";")
        for (index, step) in steps.enumerated() {
            let parts = step.split(separator: ":", maxSplits: 1).map(String.init)
            let value = parts.count > 1 ? parts[1] : ""
            var done = false
            for _ in 0..<30 where !done {
                switch parts[0] {
                case "press": done = press(value)
                case "key": done = key(value)
                case "type": done = type(value)
                case "see": done = elements().contains { has($0, value) }
                case "details":
                    showDetails?()
                    done = showDetails != nil
                case "toggle": done = toggle(value)
                case "menu", "click":
                    let target = value.split(separator: "/").map(String.init), name = target.first ?? ""
                    guard index == steps.count - 1, elements().contains(where: { has($0, name) })
                    else { break }
                    if target.count > 1, let entries = Int(target[1]) { goDown(entries) }
                    // An open menu holds the main actor until it closes, so report before the press.
                    print("CN_STEPS done")
                    fflush(stdout)
                    _ = parts[0] == "menu" ? press(name) : click(name)
                    return
                case "focus": done = focus(value)
                case "names":
                    for name in names(limit: .max) { print("CN_NAME " + name.replacingOccurrences(of: "\n", with: " ")) }
                    done = true
                case "wait":
                    try? await Task.sleep(for: .milliseconds(Int(value) ?? 500))
                    done = true
                default: break
                }
                if !done { try? await Task.sleep(for: .milliseconds(100)) }
            }
            guard done else {
                print("CN_FIXTURE_MISMATCH step \(index + 1)")
                print("CN_STEPS_SEEN " + names(limit: 150).joined(separator: " | "))
                fflush(stdout)
                return
            }
            try? await Task.sleep(for: .milliseconds(450))
        }
        if !script.contains("type:") { await clearFocus(after: .milliseconds(200)) }
        print("CN_STEPS done")
        fflush(stdout)
    }

    private static func elements() -> [AnyObject] {
        var found: [AnyObject] = []
        var seen: Set<ObjectIdentifier> = []
        // Sheets and popovers first: they cover the window that opened them.
        var queue: [AnyObject] = NSApp.windows.filter(\.isVisible).reversed()
        var next = 0
        while next < queue.count && next < 4_000 {
            let element = queue[next]
            next += 1
            guard seen.insert(ObjectIdentifier(element)).inserted else { continue }
            found.append(element)
            if let children = unsafeBitCast(element, to: PressableElement.self).accessibilityChildren?() ?? nil {
                queue.append(contentsOf: children.map { $0 as AnyObject })
            }
        }
        return found
    }

    private static func texts(_ element: AnyObject) -> [String] {
        let item = unsafeBitCast(element, to: PressableElement.self)
        return [item.accessibilityIdentifier?(), item.accessibilityLabel?(), item.accessibilityTitle?()]
            .compactMap { ($0 ?? nil) }
            .filter { !$0.isEmpty }
    }

    private static func shown(_ name: String) -> String {
        Bundle.main.localizedString(forKey: name, value: name, table: nil)
    }

    private static func has(_ element: AnyObject, _ name: String) -> Bool {
        let own = texts(element)
        return own.contains(name) || own.contains(shown(name))
    }

    private static func press(_ name: String) -> Bool {
        for element in elements() where has(element, name) {
            if unsafeBitCast(element, to: PressableElement.self).accessibilityPerformPress?() == true { return true }
        }
        return false
    }

    /// An open menu runs its own event loop, where only a timer of the common modes still fires.
    private static func goDown(_ entries: Int) {
        for number in 0..<entries {
            let timer = Timer(timeInterval: 0.8 + Double(number) * 0.2, repeats: false) { _ in
                MainActor.assumeIsolated { _ = key("down") }
            }
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private static func click(_ name: String) -> Bool {
        for element in elements() where has(element, name) {
            guard let frame = unsafeBitCast(element, to: PressableElement.self).accessibilityFrame?(), !frame.isEmpty
            else { continue }
            let center = NSPoint(x: frame.midX, y: frame.midY)
            guard let window = NSApp.windows.first(where: { $0.isKeyWindow && $0.frame.contains(center) }) else { continue }
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                guard let event = NSEvent.mouseEvent(
                    with: type, location: window.convertPoint(fromScreen: center), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                    eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0
                ) else { return false }
                NSApp.postEvent(event, atStart: false)
            }
            return true
        }
        return false
    }

    /// Retrying by the press result would flip a switch back and forth.
    private static func toggle(_ name: String) -> Bool {
        for element in elements() where has(element, name) {
            let item = unsafeBitCast(element, to: PressableElement.self)
            guard (item.accessibilityRole?() ?? nil) == NSAccessibility.Role.checkBox.rawValue else { continue }
            _ = item.accessibilityPerformPress?()
            return true
        }
        return false
    }

    private static let codes: [String: (UInt16, String)] = [
        "a": (0, "a"), "e": (14, "e"), "f": (3, "f"), "i": (34, "i"), "p": (35, "p"), ".": (47, "."),
        "space": (49, " "), "return": (36, "\r"), "tab": (48, "\t"), "escape": (53, "\u{1b}"), "delete": (51, "\u{7f}"),
        "down": (125, "\u{f701}"), "up": (126, "\u{f700}"), "right": (124, "\u{f703}")
    ]

    private static func key(_ spec: String) -> Bool {
        var words = spec.split(separator: "+").map(String.init)
        guard let name = words.popLast(), let (code, characters) = codes[name],
              let window = NSApp.keyWindow else { return false }
        var flags: NSEvent.ModifierFlags = []
        if words.contains("cmd") { flags.insert(.command) }
        if words.contains("shift") { flags.insert(.shift) }
        if words.contains("option") { flags.insert(.option) }
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            guard let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
            ) else { return false }
            NSApp.postEvent(event, atStart: false)
        }
        return true
    }

    private static func type(_ text: String) -> Bool {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { return false }
        editor.insertText(text, replacementRange: editor.selectedRange())
        return true
    }

    /// Text fields take no accessibility press. Find one by its placeholder, or by the name of the element
    /// lying over it (SwiftUI keeps the identifier there, not on the field), and give it the keyboard.
    private static func focus(_ name: String) -> Bool {
        let frames = elements().filter { has($0, name) }
            .compactMap { unsafeBitCast($0, to: PressableElement.self).accessibilityFrame?() }
        var queue = NSApp.windows.filter(\.isVisible).compactMap(\.contentView)
        while let view = queue.popLast() {
            if let field = view as? NSTextField, field.isEditable, let window = field.window {
                let box = window.convertToScreen(field.convert(field.bounds, to: nil))
                let center = NSPoint(x: box.midX, y: box.midY)
                let placeholder = field.placeholderString ?? field.placeholderAttributedString?.string
                if placeholder == name || placeholder == shown(name) || frames.contains(where: { $0.contains(center) }) {
                    return window.makeFirstResponder(field)
                }
            }
            queue.append(contentsOf: view.subviews)
        }
        return false
    }

    private static func names(limit: Int) -> [String] {
        Array(Set(elements().flatMap(texts))).sorted().prefix(limit).map { $0 }
    }
}
#endif
