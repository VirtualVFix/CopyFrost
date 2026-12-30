// CopyFrost: secure clipboard manager for macOS.
// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import CopyFrostCore
import Foundation

/// Shared with the design's synthetic examples. These values enter through the normal
/// store, never through an alternative rendering path or the system clipboard.
extension FixtureHistory {
    struct Example {
        let type: PrimaryType
        let text: String
        let source: String
        let minutes: Int
        let media: FixtureMedia?
        /// The design's size label, where the small bundled sample differs from it.
        let size: Int?

        init(_ type: PrimaryType, _ text: String, _ source: String, _ minutes: Int,
             media: FixtureMedia? = nil, size: Int? = nil) {
            self.type = type
            self.text = text
            self.source = source
            self.minutes = minutes
            self.media = media
            self.size = size
        }
    }

    var exampleIndex: Int {
        if let comparison = options.comparison { return comparison.sample }
        return switch options.scene {
        case .resize: 2
        case .linkPreview: 1
        case .editableFile: options.after ? 1 : 0
        case .history: options.after ? 3 : 0
        case .expiration: 3
        case .imagePreview, .imageCompact, .imageRich, .peek: 3
        case .videoPreview: 5
        case .pdfPreview: 9
        case .colorPreview: 10
        case .markdownPreview, .markdownEditor: 11
        case .audioPreview: 14
        case .codePreview, .codeEditor: 10
        case .proxyHistory: options.originalStatus == nil ? 0 : 1
        default: 0
        }
    }

    func seedMany(_ count: Int) async throws {
        let now = Date()
        for number in 1...count {
            let text = "Proof note \(number)"
            let bytes = Data(text.utf8)
            try await store.insert(ClipItem(
                contentRefs: [.init(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)],
                primaryType: .text, sourceAppName: "Notes",
                capturedAt: now.addingTimeInterval(-Double(3_600 + number)), byteSize: bytes.count,
                contentHash: crypto.mac(bytes), encryption: EncryptionMetadata(keyID: crypto.keyID)
            ))
        }
    }

    func seedCountdown() async throws {
        let now = Date()
        for (index, seconds) in [2_516_400, 91_800, 7_440, 335, 155, 44].enumerated() {
            // The design shows the last characters of a protected row.
            let text = options.design ? "sample-token-\(index)-000456" : "Synthetic countdown item \(index)"
            let bytes = Data(text.utf8)
            let value = ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(bytes), byteSize: bytes.count)
            let manual = index < 3
            let style = options.design ? options.settings.secretMaskStyle : .hideAll
            let fragments = manual ? nil : SecretMaskPolicy.storedFragments(text: text, style: style)
            let item = ClipItem(
                contentRefs: [value], primaryType: manual ? .text : .credential,
                capturedAt: now.addingTimeInterval(-Double(index + 1)),
                expiresAt: now.addingTimeInterval(Double(seconds)), redacted: !manual,
                byteSize: bytes.count, contentHash: crypto.mac(bytes),
                encryption: EncryptionMetadata(keyID: crypto.keyID),
                charCount: text.count, maskHead: fragments?.head, maskTail: fragments?.tail,
                retention: .seconds(seconds + index + 1)
            )
            try await store.insert(item)
            if manual {
                guard try await store.reclassifyAsCredential(id: item.id, style: style, now: now,
                                                             secretRetention: .forever)
                else { throw FixtureConfiguration.Failure.inconsistentSeed }
            }
            ids.append(item.id)
        }
    }

    /// The records of the design's History, in the fixture's fixed slots so scene variants keep their indices.
    private func applyDesignRecords(_ samples: inout [Example], media: [FixtureMedia], longStrip: Bool) throws {
        samples[0] = Example(.text, """
        Hey team. Pushed the fix for the rate-limiter retry storm.

        The pull request is ready for review.
        https://example.org/review/42

        TODO: Send notes before EOD.
        """, "Slack", 2, size: 156)
        samples[1] = Example(.link, "https://example.org/paper%20study?utm_source=notes&v=4", "Safari", 16, size: 58)
        samples[2] = Example(.data, samples[2].text, "Xcode", 7, size: 82)
        samples[3] = Example(.image, "Evening sail.jpg", "Preview", 4, media: media[0], size: 89_000)
        samples[4] = Example(.text, """
        Prompt: Turn these field notes into a short release summary.

        ## Context
        - Fix the retry loop
        - Add a status indicator

        ## Format
        Three bullets.
        """, "Notes", 9, size: 142)
        // A link to the original, as the design shows it. The proxy menu brings its own originals, the movie among them.
        let linked = options.scene != .proxies &&
            (options.comparison == nil || options.comparison == .photo || options.comparison?.activity != nil)
        let movie = try linked ? makeOriginal(media[1], named: "Harbor cut.mp4") : media[1]
        samples[5] = Example(.video, "Harbor cut.mp4", "Finder", 11, media: movie, size: 126_000_000)
        samples[6] = Example(.credential, "sample-access-token-000456", "Unknown app", 19)
        samples[7] = Example(.personalInfo, "Casey Rivers\ncasey@example.org", "Contacts", 34)
        if options.comparison != .mixed {
            samples[8] = Example(.file, "Launch brief.key", "Finder", 27, size: 18_000_000)
        }
        samples[9] = Example(.file, "Coastlines.pdf", "Preview", 22, media: media[2], size: 264_000)
        samples[10] = Example(.color, "#0A84FF", "Figma", 24)
        samples[11] = Example(.text, """
        # Review checklist

        A small helper for **pinned** clips.

        ~~~swift
        let saved = clips.filter { $0.pinned }
        ~~~
        """, "ChatGPT", 38, size: 118)
        samples[12] = Example(.code, """
        struct Clip {
            let title: String
            let pinned: Bool
        }

        let favorites = clips.filter { $0.pinned }
        """, "Xcode", 12, size: 117)
        samples[13] = Example(.text, """
        1
        00:00:02,400 --> 00:00:06,100
        Welcome to the harbor.

        2
        00:00:06,500 --> 00:00:08,100
        The light is fading.
        """, "Final Cut Pro", 30, size: 116)
        samples[14] = Example(.music, "Low Tide.wav", "Music", 20, media: media[3], size: 1_500_000)
        if !longStrip {
            samples.append(.init(.text, """
            Build notes - Compiling the editor - Linking CopyFrost - Done.
            Error: No selection
              at readPreview (History.swift:42)
            """, "Terminal", 18, size: 140))
            samples.append(.init(.data, "Place\tClips\nHarbor\t14\nShore\t8\nHarbor\t14", "Numbers", 32, size: 43))
        }
    }

    func seedGallery(includeProxies: Bool = false) async throws {
        let media = try FixtureMedia.examples(for: .imagePreview)
        let note = """
        Hey team. Pushed the fix for the rate-limiter retry storm.

        The pull request is ready for review.
        https://example.org/review/42

        Reviews welcome before EOD.
        """
        let markdown = """
        # Studio notes

        A **new edition** of *Coastlines* is ready for review.

        ## Print checklist
        - [x] Select the cover
        - [ ] Review the colors
        - [ ] Export `proof.pdf`

        > Keep the original artwork.
        """
        let swift = """
        struct Clip {
            let title: String
            let pinned: Bool
        }

        // Keep the starred titles
        func saved(_ all: [Clip]) -> [String] {
            all.filter { $0.pinned }
               .map { $0.title }
        }
        """
        var samples: [Example] = [
            .init(.text, note, "Slack", 2),
            .init(.link, FixtureHistory.reviewAddress, "Safari", 4),
            .init(.data, #"{"region":"west","timeout":30,"retry":{"limit":5,"delay":2},"enabled":true}"#, "Xcode", 7),
            .init(.image, "Evening sail.jpg", "Screenshot", 11, media: media[0]),
            .init(.text, "  “Save   the   first draft.”   \n  We’ll meet at   three.  ", "Notes", 16),
            .init(.video, "Sunset sail.mp4", "Finder", 18, media: media[1]),
            .init(.credential, "Sample only", "Unknown app", 19),
            .init(.personalInfo, "Casey Rivers\ncasey@example.org", "Contacts", 22),
            .init(.image, "Harbor.jpg", "Preview", 29, media: media[0]),
            .init(.file, "Brief.pdf", "Finder", 52, media: media[2]),
            .init(.color, "#0A84FF", "Color picker", 120),
            .init(.text, markdown, "Notes", 180),
            .init(.code, swift, "Xcode", 480),
            .init(.file, "Print proof.pdf", "Finder", 780, media: media[2]),
            .init(.music, "Low Tide.wav", "Finder", 840, media: media[3])
        ]
        let design = options.design && !options.scene.detailedPanel
        // The strip's own long list is only needed where a scene scrolls it or selects past the design's records.
        let longStrip = options.settings.quickStripMode && !(design && options.rows == 1 &&
            [nil, .oneRow, .stripPeek].contains(options.comparison) && (options.stripCount ?? 0) <= 17)
        if design {
            try applyDesignRecords(&samples, media: media, longStrip: longStrip)
        }
        if options.wildcardSearch {
            samples[0] = Example(.text, "text1", "Notes", 1)
            samples[1] = Example(.text, "text2", "Notes", 2)
            samples[2] = Example(.text, "2 text", "Notes", 7)
        }
        if includeProxies || options.scene == .proxies || options.comparison?.usesReferences == true {
            let references = try makeOriginals(media)
            for (index, original) in references.enumerated() {
                samples[index + 1] = Example(original.type, original.name, "Finder", index + 2, media: original)
            }
        }
        if options.scene == .codePreview || options.scene == .codeEditor {
            samples[10] = Example(.code, swift, "Xcode", 480)
            samples[11] = Example(.code, "<article><h2>Coastlines</h2></article>", "Zed", 540)
            samples[12] = Example(.data, "title: Coastlines\nfields:\n  - paper\n  - print", "Notes", 600)
            samples[13] = Example(.data, "<collection><title>Coastlines</title></collection>", "TextEdit", 660)
            samples[14] = Example(.code, "def titles(items):\n    return [item.title() for item in items]", "Zed", 720)
        }
        if options.tidy {
            samples[2] = Example(.data, """
            {
              "enabled": true,
              "region": "west",
              "retry": {
                "delay": 2,
                "limit": 5
              },
              "timeout": 30
            }
            """, "Xcode", 7)
        }
        if longStrip {
            samples[9] = Example(.link, "https://example.org/notes/Work%20in%20progress", "Safari", 38)
            samples[10] = Example(.text, "Q29weUZyb3N0", "Terminal", 44)
            samples[11] = Example(.file, "Brief.pdf", "Finder", 52, media: media[2])
            samples[12] = Example(.text, "Please review the release notes before the team meeting.", "Mail", 60)
            samples[13] = Example(.color, "#0A84FF", "Color picker", 120)
            samples[14] = Example(.text, markdown, "Notes", 180)
            samples += [
                .init(.image, "Mountain study.jpg", "Preview", 300, media: media[0]),
                .init(.text, "Remember to send the proof.", "Notes", 360),
                .init(.text, "Check the revised agenda.", "Mail", 420),
                .init(.code, swift, "Xcode", 480),
                .init(.data, "project: Coastlines\nitems: 12", "Notes", 540),
                .init(.code, "<article>New edition</article>", "Zed", 600),
                .init(.data, "<collection id=\"coast\" />", "TextEdit", 660),
                .init(.code, "def titles(items):\n    return items", "Zed", 720),
                .init(.file, "Print proof.pdf", "Finder", 780, media: media[2]),
                .init(.music, "Low Tide.wav", "Finder", 840, media: media[3])
            ]
            for number in 26...54 {
                let hour = 900 + (number - 26) * 15
                let subject = ["Harbor", "Forest", "Meadow", "Riverside"][number / 5 % 4]
                if options.comparison == .fourth && number == 54 {
                    samples.append(.init(.data, #"{"edition":54,"status":"ready"}"#, "Xcode", hour))
                    continue
                }
                switch number % 5 {
                case 0: samples.append(.init(.data, "{\"name\":\"\(subject)\",\"edition\":\(number)}", "Xcode", hour))
                case 1: samples.append(.init(.text, "Proof the \(subject) print. Edition \(number).", "Notes", hour))
                case 2: samples.append(.init(.link, "https://example.org/prints/\(number)", "Safari", hour))
                case 3: samples.append(.init(.image, "\(subject) \(number).jpg", "Preview", hour, media: media[0]))
                default: samples.append(.init(.file, "\(subject) \(number).pdf", "Finder", hour, media: media[2]))
                }
            }
        }
        if options.tallPhoto {
            samples[3] = Example(.image, "Tall note.png", "Screenshot", 11, media: try .tall())
        }
        if let count = options.stripCount { samples = Array(samples.prefix(count)) }
        let now = Date()
        for (index, sample) in samples.enumerated() {
            let bytes = sample.media?.bytes ?? Data(sample.text.utf8)
            let value = ContentRef(uti: sample.media?.uti ?? PasteboardUTI.utf8PlainText,
                                   storage: .inline(bytes), byteSize: bytes.count)
            var refs = [value]
            if (index == 8 && sample.type == .image) ||
                (index == 3 && options.comparison == .stripPeek && !options.design) {
                let text = index == 3 ? "Evening sail over the bay." : "Morning light over the harbor"
                let caption = Data(text.utf8)
                refs.append(ContentRef(uti: PasteboardUTI.utf8PlainText, storage: .inline(caption),
                                       byteSize: caption.count))
            }
            // Equal minutes would leave the screenshot order, and so the card numbers, to chance.
            let tie = options.design ? Double(index) / 100 : 0
            let captured = now.addingTimeInterval((sample.type == .credential ? -19 : -Double(sample.minutes * 60)) - tie)
            let ttl = options.settings.categoryTTLs[sample.type] ?? .forever
            let deadline = sample.type == .credential ? now.addingTimeInterval(581) : ttl.expiration(from: captured)
            let fragments = sample.type == .credential && options.design
                ? SecretMaskPolicy.storedFragments(text: sample.text, style: options.settings.secretMaskStyle) : nil
            let item = ClipItem(
                contentRefs: refs, primaryType: sample.type,
                // Without an identifier the row menu can't offer "Never capture from".
                sourceBundleID: "invalid.example." + sample.source.lowercased().replacing(" ", with: "-"),
                sourceAppName: sample.source,
                capturedAt: captured, expiresAt: deadline, redacted: sample.type == .credential,
                byteSize: sample.size ?? refs.reduce(0) { $0 + $1.byteSize },
                contentHash: sample.media?.reference?.fingerprint(using: crypto) ?? crypto.mac(bytes + Data(sample.text.utf8)),
                encryption: EncryptionMetadata(keyID: crypto.keyID),
                fileName: sample.media == nil && sample.type != .file ? nil : sample.text,
                charCount: sample.media == nil ? sample.text.count : nil,
                maskHead: fragments?.head, maskTail: fragments?.tail, retention: ttl
            )
            try await store.insert(item)
            ids.append(item.id)
        }
        if let choice = options.comparison, choice.usesReferences {
            let statuses: [(Int, FileAvailability)] = switch choice {
            case .inBin: [(1, .inBin)]
            case .deleted: [(2, .deleted)]
            case .unavailable: [(1, .unavailable)]
            case .stripStatus: [(1, .inBin), (2, .deleted), (3, .unavailable)]
            default: []
            }
            for (slot, status) in statuses {
                let id = ids[slot]
                guard let revision = try await query.deliveryRow(for: id)?.revision,
                      try await store.setFileAvailability(status, id: id, revision: revision)
                else { throw FixtureConfiguration.Failure.inconsistentSeed }
            }
        }
        if options.scene == .proxies && options.after {
            for (index, availability) in [FileAvailability.inBin, .deleted, .unavailable].enumerated() {
                let id = ids[index + 1]
                guard let revision = try await query.deliveryRow(for: id)?.revision,
                      try await store.setFileAvailability(availability, id: id, revision: revision)
                else { throw FixtureConfiguration.Failure.inconsistentSeed }
            }
        }
        print("CN_SEED inserted")
        // The example places a newly captured Secret below the video by a manual move.
        // It must still be live under the real ten-minute cap.
        let initial = try await query.recent()
        // The design lists the Secret below the color swatch.
        let place = options.design && ids.count > 10 ? ids[10] : ids[5]
        guard initial.first?.id == ids[6],
              try await store.move(id: ids[6], to: place, visibleIDs: initial.map(\.id))
        else { throw FixtureConfiguration.Failure.inconsistentSeed }
        print("CN_SEED ordered")
        let pinPhoto = options.design || ([.menu, .history].contains(options.scene) && options.after)
        for index in pinPhoto ? [0, 3] : [0] {
            guard try await store.setPinned(true, id: ids[index]) else {
                throw FixtureConfiguration.Failure.inconsistentSeed
            }
        }
        print("CN_SEED pinned")
    }
}
#endif
