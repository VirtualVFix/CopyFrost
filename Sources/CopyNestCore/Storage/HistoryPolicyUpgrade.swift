// Copyright (C) 2026 CopyNest.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import GRDB

/// Recheck archived representations before search or restore can rely on pre-upgrade decisions.
enum HistoryPolicyUpgrade {
    private struct Assessment {
        let id: String
        let alias: Data?
        let previouslyProtected: Bool
        let needsProtection: Bool
    }

    static func migrate(_ db: Database, crypto: CryptoBox) throws {
        try db.alter(table: "items") { $0.add(column: "canonical_hash", .blob) }
        try db.create(index: "items_canonical_hash_idx", on: "items", columns: ["canonical_hash"])

        let classifier = Classifier()
        var groups: [Data: [Assessment]] = [:]
        let rows = try Row.fetchCursor(db, sql: "SELECT * FROM items")
        while let row = try rows.next() {
            try StoredPolicy.verify(row, crypto: crypto)
            let id: String = row["id"]
            let hash: Data = row["content_hash"]
            let protected = HistoryQuery.shouldMaskPreview(
                primaryType: PrimaryType(rawValue: row["primary_type"]) ?? .other,
                redacted: row["redacted"], labels: HistoryQuery.decodeLabels(row["labels_json"])
            )
            let result = try autoreleasepool {
                try assess(db, id: id, classifier: classifier, crypto: crypto, protected: protected)
            }
            let canonical = result.fingerprint ?? hash
            groups[canonical, default: []].append(Assessment(
                id: id, alias: canonical == hash ? nil : canonical,
                previouslyProtected: protected, needsProtection: result.protect
            ))
        }

        // Old format orders can represent the same clip under different IDs. Preserve every pin
        // and ciphertext, and use the strongest protection in the group.
        for group in groups.values {
            let protected = group.contains { $0.previouslyProtected || $0.needsProtection }
            for item in group {
                let escalate = protected && !item.previouslyProtected
                guard item.alias != nil || escalate else { continue }
                try db.execute(sql: """
                    UPDATE items SET canonical_hash = ?, redacted = redacted OR ?
                    WHERE id = ?
                    """, arguments: [item.alias, escalate, item.id])
                try StoredPolicy.sign(db, id: item.id, crypto: crypto)
            }
        }
    }

    private static func assess(
        _ db: Database, id: String, classifier: Classifier, crypto: CryptoBox, protected: Bool
    ) throws -> (fingerprint: Data?, protect: Bool) {
        let types = try String.fetchAll(db, sql: "SELECT uti FROM payloads WHERE item_id = ?", arguments: [id])
        let supported = PasteboardUTI.payloadTypes.filter { types.contains($0) }
        let needFingerprint = types.count > 1
        var pairs: [(uti: String, payload: Data)] = []
        var protect = protected
        var analysisBudget = Classifier.analysisByteLimit
        var remainingText = AppSettings.maximumTextBytes
        var remainingImages = AppSettings.maximumImageBytes
        var inspect = supported
        if types.contains(PasteboardUTI.ocrText) { inspect.append(PasteboardUTI.ocrText) }

        for type in inspect {
            let image = PasteboardUTI.isImage(type)
            if type == PasteboardUTI.ocrText && protect { continue }
            if !needFingerprint && (image || protect) { continue }
            let limit = image ? remainingImages : remainingText
            let payload = try Row.fetchOne(db, sql: """
                SELECT ciphertext, nonce, tag FROM payloads
                WHERE item_id = ? AND uti = ? AND length(ciphertext) BETWEEN 0 AND ?
                """, arguments: [id, type, limit])
            guard let row = payload, let data: Data = row["ciphertext"],
                  let nonce: Data = row["nonce"], let tag: Data = row["tag"],
                  let bytes = try? crypto.open(
                    SealedPayload(ciphertext: data, nonce: nonce, tag: tag, keyID: crypto.keyID),
                    aad: Data((id + type).utf8)
                  ) else {
                // A failed sidecar cannot invalidate the fingerprint of the original formats.
                if type == PasteboardUTI.ocrText {
                    protect = true
                    continue
                }
                // Let the usual decrypt-failure path identify a broken ordinary text row.
                let singleText = types.count == 1 && type == PasteboardUTI.utf8PlainText && payload != nil
                return (nil, protected || !singleText)
            }
            if image {
                remainingImages -= bytes.count
            } else {
                remainingText -= bytes.count
                if !protect, bytes.count <= analysisBudget, let value = String(data: bytes, encoding: .utf8) {
                    let result = CaptureCoordinator.classifyRepresentation(value, type: type, types: types, using: classifier)
                    protect = result.rule != .tag || result.labels.contains(where: { $0.isCredentialShape })
                    analysisBudget -= bytes.count
                } else {
                    protect = true
                }
            }
            if needFingerprint && type != PasteboardUTI.ocrText { pairs.append((type, bytes)) }
        }
        let fingerprint = pairs.isEmpty ? nil : crypto.mac(CaptureCoordinator.fingerprintInput(pairs))
        return (fingerprint, protect)
    }
}
