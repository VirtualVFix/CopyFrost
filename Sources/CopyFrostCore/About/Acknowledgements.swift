// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// Licensed under the GNU GPL v3 or later; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// One bundled open-source component shown in the Acknowledgements window. Metadata is a code
/// literal (small, fixed); the FULL license text is a bundled resource read by LicenseTextLoader
/// (large, verbatim, shipped for license compliance -- never a Swift string constant).
public struct Acknowledgement: Equatable, Sendable {
    public let name: String
    public let blurb: String
    public let licenseName: String
    /// The bundled resource base-name (a .txt in CopyFrostCore Resources), e.g. "grdb-license".
    public let licenseResource: String

    public init(name: String, blurb: String, licenseName: String, licenseResource: String) {
        self.name = name
        self.blurb = blurb
        self.licenseName = licenseName
        self.licenseResource = licenseResource
    }
}

public extension Acknowledgement {
    /// The app's own GNU GPL v3 or later entry (listed first; the About "License" button focuses it).
    static let applicationLicense = Acknowledgement(
        name: "CopyFrost", blurb: String(localized: "This application"),
        licenseName: "GNU GPL v3 or later", licenseResource: "copyfrost-gpl"
    )

    /// The rendered list, in order: the app's license first, then the MIT dependencies.
    static let all: [Acknowledgement] = [
        applicationLicense,
        Acknowledgement(name: "GRDB.swift", blurb: String(localized: "Local SQLite history store"),
                        licenseName: "MIT", licenseResource: "grdb-license"),
        Acknowledgement(name: "KeyboardShortcuts", blurb: String(localized: "Global ⌥⌘V hotkey"),
                        licenseName: "MIT", licenseResource: "keyboardshortcuts-license")
    ]
}

/// Loads a bundled license text by resource base-name. Injectable for tests (a closure lookup),
/// production reads Bundle.module. A missing/unreadable file degrades to a short fallback string
/// (the window must never crash on a missing resource; the file STILL ships -- this is only the
/// in-app reader's fallback). Mirrors ReleaseNotesLoader's three-init shape.
public struct LicenseTextLoader: Sendable {
    private let read: @Sendable (String) -> String?

    /// Test/explicit seam: map a resource base-name -> its text (or nil).
    public init(read: @escaping @Sendable (String) -> String?) { self.read = read }

    /// Production-with-explicit-bundle. Bundle.module is resolved by the parameterless init,
    /// NOT here as a default arg: the SPM `module` accessor is internal and can't be a public
    /// default value (the constraint ReleaseNotesLoader documents).
    public init(bundle: Bundle) {
        self.read = { name in
            bundle.url(forResource: name, withExtension: "txt")
                .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        }
    }

    /// Production convenience: read the texts shipped in the CopyFrostCore resource bundle.
    public init() { self.init(bundle: .module) }

    public func text(for ack: Acknowledgement) -> String {
        read(ack.licenseResource) ?? String(localized: "License text unavailable. See \(ack.name)'s repository.")
    }
}
