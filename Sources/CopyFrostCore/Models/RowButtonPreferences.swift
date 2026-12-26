// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

public enum RowButton: String, CaseIterable, CodingKey, Sendable {
    case transform, edit, moveToSecrets, reveal, paste, pin, delete, location, more
}

public struct RowButtonPreferences: Codable, Hashable, Sendable {
    public static let history = Self(hidden: [.edit, .transform, .more])
    public static let menu = Self(hidden: [.edit])

    private var hidden: Set<RowButton>

    public init() { self = .history }

    private init(hidden: Set<RowButton>) { self.hidden = hidden }

    public subscript(button: RowButton) -> Bool {
        get { !hidden.contains(button) }
        set {
            if newValue { hidden.remove(button) }
            else { hidden.insert(button) }
        }
    }

    public init(from decoder: Decoder) throws {
        try self.init(from: decoder, defaults: .history)
    }

    init(from decoder: Decoder, defaults: Self, onFallback: () -> Void = {}) throws {
        self = defaults
        let values = try decoder.container(keyedBy: RowButton.self)
        for button in values.allKeys {
            if let visible = try? values.decode(Bool.self, forKey: button) {
                self[button] = visible
            } else {
                onFallback()
            }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: RowButton.self)
        for button in RowButton.allCases { try container.encode(self[button], forKey: button) }
    }
}
