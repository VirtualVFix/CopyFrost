// Copyright (C) 2026 CopyFrost.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import GRDB

extension ClipStore {
    /// Caller must authenticate this particular correction. A legacy or detected secret
    /// lacks a trusted prior category and cannot be downgraded by this operation.
    @discardableResult
    public func moveOutOfSecrets(
        id: UUID, revision: UUID, now: Date = Date(), ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> Bool {
        try await mutate(id, revision: revision, now: now, ifCurrent: ifCurrent) { db, row in
            guard (row["secret_origin"] as String?) == SecretOrigin.manual.rawValue,
                  let original: String = row["prior_type"], let type = PrimaryType(rawValue: original),
                  !HistoryQuery.shouldMaskPreview(primaryType: type, redacted: row["redacted"],
                                                 labels: HistoryQuery.decodeLabels(row["labels_json"]))
            else { return false }
            let formats = try String.fetchAll(db, sql: "SELECT uti FROM payloads WHERE item_id = ?", arguments: [id.uuidString])
            guard !formats.isEmpty, !formats.contains(PasteboardUTI.fileURL) else { return false }
            for uti in formats {
                guard try StoredContent.open(db, id: id.uuidString, uti: uti, crypto: self.crypto) != nil else { return false }
            }
            try db.execute(sql: """
                UPDATE items SET primary_type = prior_type, prior_type = NULL, secret_origin = NULL,
                    mask_head = NULL, mask_tail = NULL WHERE id = ?
                """, arguments: [id.uuidString])
            return true
        }
    }

    /// The caller validates the selected draft and explicit reveal. A failed compare or
    /// representation read leaves the existing ciphertext and its fingerprint untouched.
    @discardableResult
    public func replaceText(
        id: UUID, revision: UUID, text: String, now: Date = Date(),
        secretRetention: TTLOption = .minutes(10), ifCurrent: @escaping @Sendable () -> Bool = { true }
    ) async throws -> Bool {
        guard !text.isEmpty, text.utf8.count <= AppSettings.maximumTextBytes else { return false }
        let bytes = Data(text.utf8)
        return try await mutate(id, revision: revision, now: now, ifCurrent: ifCurrent) { db, row in
            let key = id.uuidString
            let plain = PasteboardUTI.utf8PlainText
            let types = try Set(String.fetchAll(db, sql: "SELECT uti FROM payloads WHERE item_id = ?", arguments: [key]))
            guard try StoredFile.kind(db, row: row) == nil, types.contains(plain),
                  types.subtracting([PasteboardUTI.ocrText]).isSubset(of: PasteboardUTI.payloadTypes),
                  let old = try StoredContent.open(db, id: key, uti: plain, crypto: self.crypto),
                  String(data: old, encoding: .utf8) != nil, old != bytes else { return false }

            let previous: String? = row["prior_type"]
            let original = PrimaryType(rawValue: previous ?? (row["primary_type"] as String)) ?? .other
            let link = Classifier.isWebLink(text)
            let color = (try? TransformColorFormat.hex.convert(text)) != nil
            guard (original != .link && !types.contains(PasteboardUTI.url)) || link,
                  original != .color || color else { return false }

            // Rich text describes the previous value. Keep independent media byte-for-byte.
            let obsolete = [PasteboardUTI.rtf, PasteboardUTI.html]
            var pairs: [(uti: String, payload: Data)] = []
            for uti in PasteboardUTI.payloadTypes where types.contains(uti) && !obsolete.contains(uti) {
                if uti == plain || uti == PasteboardUTI.url {
                    pairs.append((uti, bytes))
                } else {
                    guard let data = try StoredContent.open(db, id: key, uti: uti, crypto: self.crypto) else { return false }
                    pairs.append((uti, data))
                }
            }
            if types.contains(PasteboardUTI.url), bytes.count > AppSettings.maximumTextBytes / 2 { return false }
            let fingerprint = self.crypto.mac(CaptureCoordinator.fingerprintInput(pairs))
            guard try Int.fetchOne(db, sql: """
                SELECT 1 FROM items WHERE id <> ? AND (content_hash = ? OR canonical_hash = ?) LIMIT 1
                """, arguments: [key, fingerprint, fingerprint]) == nil else { return false }

            let outcome = Classifier().classify(text: text, types: pairs.map(\.uti))
            guard outcome.rule != .drop else { return false }
            let protected = HistoryOrder.protected(row)
            let detected = outcome.rule != .tag || outcome.labels.contains(where: { $0.isCredentialShape })
            var type: PrimaryType = .text
            if [.image, .video, .music, .file].contains(original) { type = original }
            else if outcome.labels.contains(where: { $0.isPII }) { type = .personalInfo }
            else if link { type = .link }
            else if color { type = .color }
            else if bytes.count <= Classifier.analysisByteLimit { type = TextSyntax.detect(text)?.primaryType ?? .text }
            if detected && !protected {
                try Self.capSecretLifetime(db, row: row, retention: secretRetention, now: now)
            }
            let newType = protected || detected ? PrimaryType.credential : type
            let previousOrigin: String? = row["secret_origin"]
            let origin = detected ? SecretOrigin.automatic.rawValue : previousOrigin
            let prior = origin == SecretOrigin.manual.rawValue ? type.rawValue : nil
            let labels = try JSONEncoder().encode(outcome.labels.map(\.rawValue).sorted())
            try StoredContent.update(db, id: key, uti: plain, bytes: bytes, crypto: self.crypto)
            if types.contains(PasteboardUTI.url) {
                try StoredContent.update(db, id: key, uti: PasteboardUTI.url, bytes: bytes, crypto: self.crypto)
            }
            try db.execute(sql: "DELETE FROM payloads WHERE item_id = ? AND uti IN (?, ?)",
                           arguments: [key, obsolete[0], obsolete[1]])
            try db.execute(sql: """
                UPDATE items SET primary_type = ?, secret_origin = ?, prior_type = ?, labels_json = ?,
                    content_hash = ?, canonical_hash = NULL, byte_size = ?, char_count = ?,
                    mask_head = NULL, mask_tail = NULL WHERE id = ?
                """, arguments: [newType.rawValue, origin, prior, String(decoding: labels, as: UTF8.self),
                                  fingerprint, pairs.reduce(0) { $0 + $1.payload.count }, text.count, key])
            return true
        }
    }
}

extension ClipStore {
    /// Contains the choices for a single confirmation, never the contents of the clip.
    public struct SecretCorrectionPlan: Equatable, Sendable {
        public let id: UUID
        public let revision: UUID
        public let origin: SecretOrigin
        public let original: PrimaryType?
        public let destinations: [PrimaryType]
        public let pinned: Bool
        public let expiresAt: Date?
        fileprivate let formats: [String]
    }

    /// The picker may use a value already shown by the eye. Planning never opens a payload.
    public func planSecretCorrection(
        id: UUID, revision: UUID, revealedText: String? = nil, now: Date = Date()
    ) async throws -> SecretCorrectionPlan? {
        let link = revealedText.map(Self.isCorrectionLink) == true
        let color = revealedText.map(Self.isCorrectionColor) == true
        return try await dbQueue.read { db in
            guard let row = try StoredContent.current(db, id: id, revision: revision, now: now, crypto: self.crypto),
                  HistoryOrder.protected(row), Self.available(row),
                  let value: String = row["secret_origin"], let origin = SecretOrigin(rawValue: value)
            else { return nil }
            let formats = try Self.correctionFormats(db, id: id)
            guard !formats.contains(PasteboardUTI.fileURL) else { return nil }
            let previous = (row["prior_type"] as String?).flatMap(PrimaryType.init(rawValue:))
            let prior = origin == .manual ? previous : nil
            let type = PrimaryType(rawValue: row["primary_type"]) ?? .other
            var choices: [PrimaryType] = []
            if formats.contains(PasteboardUTI.utf8PlainText) {
                choices.append(.text)
                if link || prior == .link || type == .link { choices.append(.link) }
                choices += [.code, .data, .personalInfo]
                if color || prior == .color || type == .color { choices.append(.color) }
            }
            if formats.contains(PasteboardUTI.fileReference) || formats.contains(PasteboardUTI.originalFile) {
                let fileType = prior ?? type
                choices.append([.image, .video, .music].contains(fileType) ? fileType : .file)
            } else if let media = formats.compactMap(PasteboardUTI.mediaType(for:)).first {
                choices.append(media)
            } else if formats.contains(PasteboardUTI.pdf) {
                choices.append(.file)
            }
            guard !choices.isEmpty else { return nil }
            let original = prior.flatMap { choices.contains($0) ? $0 : nil }
            if let original {
                choices.removeAll { $0 == original }
                choices.insert(original, at: 0)
            }
            return SecretCorrectionPlan(
                id: id, revision: revision, origin: origin, original: original, destinations: choices,
                pinned: row["pinned"], expiresAt: (row["expires_at"] as Double?).map(Date.init(timeIntervalSince1970:)),
                formats: formats
            )
        }
    }

    /// Selection and session validity are owned by the presenter. A prior unlock, reveal
    /// or paste grant cannot stand in for this confirmation's fresh challenge.
    @discardableResult
    public func correctSecret(
        confirming plan: SecretCorrectionPlan, destination: PrimaryType,
        authenticate: @escaping @MainActor @Sendable () async -> Bool,
        now: @escaping @Sendable () -> Date = { Date() },
        ifCurrent: @escaping @Sendable () -> Bool
    ) async throws -> Bool {
        guard plan.destinations.contains(destination), !Task.isCancelled, ifCurrent() else { return false }
        let current = try await dbQueue.read { db in
            try StoredContent.current(db, id: plan.id, revision: plan.revision, now: now(), crypto: self.crypto) != nil
        }
        guard current, !Task.isCancelled, ifCurrent(), await authenticate(),
              !Task.isCancelled, ifCurrent() else { return false }
        return try await self.writeIfCurrent(ifCurrent) { db in
            guard let row = try StoredContent.current(db, id: plan.id, revision: plan.revision, now: now(), crypto: self.crypto),
                  HistoryOrder.protected(row), Self.available(row),
                  (row["secret_origin"] as String?) == plan.origin.rawValue,
                  try Self.correctionFormats(db, id: plan.id) == plan.formats,
                  try self.acceptsCorrection(db, row: row, plan: plan, destination: destination)
            else { return false }
            let labels = HistoryQuery.decodeLabels(row["labels_json"]).filter { !$0.isCredentialShape }
            let encoded = try JSONEncoder().encode(labels.map(\.rawValue).sorted())
            if !plan.pinned, let deadline = plan.expiresAt, deadline < now() { return false }
            try db.execute(sql: """
                UPDATE items SET primary_type = ?, redacted = 0, labels_json = ?, prior_type = NULL,
                    secret_origin = NULL, mask_head = NULL, mask_tail = NULL WHERE id = ?
                """, arguments: [destination.rawValue, String(decoding: encoded, as: UTF8.self), plan.id.uuidString])
            try StoredPolicy.sign(db, id: plan.id.uuidString, crypto: self.crypto)
            return true
        }
    }

    private static func correctionFormats(_ db: Database, id: UUID) throws -> [String] {
        try String.fetchAll(db, sql: "SELECT uti FROM payloads WHERE item_id = ? ORDER BY uti", arguments: [id.uuidString])
    }

    private static func isCorrectionLink(_ text: String) -> Bool {
        guard Classifier.isWebLink(text), let url = URLComponents(string: text) else { return false }
        return url.user == nil && url.password == nil
    }

    private static func isCorrectionColor(_ text: String) -> Bool {
        text.first == "#" && [4, 7, 9].contains(text.utf8.count) && text.dropFirst().allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    /// Validate the chosen category against the sealed representations in the same
    /// transaction as the write. A damaged sibling must not become searchable.
    private func acceptsCorrection(
        _ db: Database, row: Row, plan: SecretCorrectionPlan, destination: PrimaryType
    ) throws -> Bool {
        if let kind = try StoredFile.kind(db, row: row) {
            guard let reference = try HistoryQuery.reference(db, row: row, crypto: crypto, kind: kind) else { return false }
            return reference.primaryType == destination && FileResolver().availability(of: reference) == .available
        }
        var compatible = false
        for uti in plan.formats {
            guard uti != PasteboardUTI.fileReference,
                  let bytes = try StoredContent.open(db, id: plan.id.uuidString, uti: uti, crypto: crypto)
            else { return false }
            if uti == PasteboardUTI.utf8PlainText {
                guard let text = String(data: bytes, encoding: .utf8), !text.isEmpty else { return false }
                switch destination {
                case .text, .code, .data, .personalInfo: compatible = true
                case .link: compatible = Self.isCorrectionLink(text)
                case .color: compatible = Self.isCorrectionColor(text)
                default: break
                }
            } else if !bytes.isEmpty && (PasteboardUTI.mediaType(for: uti) == destination ||
                                         (uti == PasteboardUTI.pdf && destination == .file)) {
                compatible = true
            }
        }
        return compatible
    }
}
