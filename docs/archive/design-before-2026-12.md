History: the product concept of earlier versions, not the current app (see [design.md](../design.md)).

# Conceptual design before December 2026

## Historical product concept

The original v4 narrative follows. Where older scope, UI examples or packaging plans differ, the current status above takes precedence.

## 1. Executive Summary

A native macOS menu-bar app that delivers Windows 11's clipboard-history experience on Apple's platform, with strong encryption, automatic credential redaction, screen-capture protection, and end-to-end-encrypted iCloud sync to iPhone and iPad.

The product is shaped by three immovable facts:

1. **Windows 11 sets the feature floor.** ⊞-V opens history, items pin, paste-as-plain-text works, sync follows the user across devices. The app must match every one of those features without compromise.
2. **macOS 26 ships its own clipboard history in Spotlight** (30 min / 8 h / 7 d retention, no pinning, plaintext on disk, has leaked through screen recording). The differentiator is therefore **security**, not the existence of history itself.
3. **macOS 26 introduced an iOS-style pasteboard privacy alert.** Apps that read `NSPasteboard.general` outside a user-initiated paste action can be required to re-prompt. The app is designed around the new `accessBehavior` API and the new non-reading **detect** APIs from day one, asks for "always allow" exactly once during onboarding, and never polls more than necessary.

**Current interaction.** Finish or skip setup, after which new copies are saved until you choose Pause. Press **⌥⌘V** to find a recent eligible item, then Return to restore it. Automatic paste depends on Accessibility and the intended target. Lock history before sharing a screen. There is no active cloud transport. See [current behavior](../engineering/local-history.md).

---

## 2. Research Recap

### 2.1 Windows 11 Clipboard History: Full Feature Inventory

| # | Feature | Windows 11 behavior |
|---|---|---|
| 1 | Activation | Off by default; ⊞-V → "Turn on" |
| 2 | Hotkey to open panel | **⊞-V** |
| 3 | Capacity | 25 entries rolling, oldest unpinned evicted |
| 4 | Per-item size cap | 4 MB |
| 5 | Persistence | Cleared on reboot **except pinned items** |
| 6 | Supported types | Text, HTML, bitmap |
| 7 | Pin / favorite | Yes |
| 8 | Paste-as-plain-text | Yes |
| 9 | Image preview | Yes (from supported apps only) |
| 10 | Cloud sync | Optional, tied to Microsoft account |
| 11 | Clear all (preserves pinned) | Yes |
| 12 | Per-item delete | Yes |
| 13 | Search | **No** — known gap |
| 14 | Resize | **No** — fixed-size panel |
| 15 | Encryption at rest | **No** |
| 16 | Credential detection | **No** |
| 17 | Per-item TTL | **No** |
| 18 | Source-app attribution | **No** |
| 19 | Screen-record protection | **No** |

Items 13–19 are the gaps this design closes.

### 2.2 macOS 26 Tahoe: Built-in Spotlight Clipboard

- Toggle: System Settings → Spotlight → "Results from Clipboard"
- Hotkey: ⌘-Space then ⌘-4
- Retention: 30 min / 8 h / 7 d (added in 26.1; original Tahoe was 8 h fixed)
- No pinning, no editing, no per-item TTL, no credential redaction, no source attribution, no encryption at rest. Items have appeared *unredacted* during screen recording in early Tahoe builds.
- Does not sync. Universal Clipboard / Handoff is a separate one-item-at-a-time mechanism.
- Apple's own clipboard manager is exempt from the privacy alert it imposes on third parties.

## 3. Platform Constraints That Shape the Design

| Constraint | Implication |
|---|---|
| Pasteboard privacy alert (macOS 26+) | Use `accessBehavior` + detect APIs. Onboarding requests "always allow" once with a clear justification string. |
| `NSPasteboard` has no change-notification API | Poll `changeCount`. Adaptive interval (1 Hz idle, 4 Hz briefly after focus change). Detect-types-first to avoid reading bytes when not needed. |
| AppKit only works in a GUI login context | Capture lives in a per-user **LaunchAgent** registered via `SMAppService` (macOS 13+), not a system daemon. |
| **⌥⌘V conflicts with Finder's "Move Here"** (after a ⌘C, ⌥⌘V moves instead of copying) | A globally-registered hotkey takes priority — pressing ⌥⌘V opens the panel even in Finder. Side effect: Finder's "Move Here" via keyboard is shadowed; users can still drag with the option key, or add Finder to the per-app exclusion list to pass ⌥⌘V through. |
| ⌥⌘V also has bindings in some IDEs (Xcode "Show Quick Help", VS Code paste-related actions in some configs) | These IDEs allow rebinding; document this in onboarding. |
| Sandbox + notarization for distribution | App Sandbox + Hardened Runtime; entitlements for Keychain access groups, Apple Events (auto-paste), and (optionally) Accessibility. |
| Universal Clipboard (Handoff) | Items arrive as if copied locally. We capture them and mark source as `Handoff`, honoring any markers present. |
| iOS clipboard capture is more restricted | The iOS companion can **read** the pasteboard only while foreground active. The model is "Mac is the writer, iPhone/iPad are readers + selective writers." See §8.3. |
| macOS 26 Spotlight Clipboard is exempt from the alert | We can't replicate that. The pitch is "stronger features, with one permission cost." |
| Screen-recording leak (Tahoe initial) | Our windows opt out of screen capture (§6.5). |
| First-party apps don't always use markers | Classifier (regex + entropy + NaturalLanguage) compensates; conservative-by-default. |
| Tahoe is the last Intel-supporting macOS | Apple silicon is primary. Use Secure Enclave where available; software-protected key on Intel as fallback. |

---

## 4. Product Concept

### 4.1 Vision

> A secure, native, keyboard-first clipboard companion for macOS 15 and macOS 26+ that captures everything you copy, treats every entry as potentially sensitive, gives precise control over what is kept and for how long, and syncs end-to-end-encrypted to your iPhone and iPad.

### 4.2 Differentiation Matrix

| Feature | Win 11 | macOS 26 Spotlight | **This app** |
|---|---|---|---|
| **Open panel** | ⊞V | ⌘-Space → ⌘4 | **⌥⌘V** (default; user-rebindable) |
| Capacity | 25 | "10+", undocumented | **25 default** (Win 11 parity); configurable up to **5000** |
| Per-item text size | 4 MB | Undocumented | 4 MB inline + larger via overflow store |
| **Per-item image size** | 4 MB | Undocumented | **10 MB** (larger images skipped with brief notification) |
| Retention | Until reboot, pinned forever | 30 min / 8 h / 7 d | **Per-category TTL** + global default; pinned never expire |
| Pin / favorite | Yes | No | Yes, with optional per-pin Touch ID |
| Search inside panel | No | Yes | Yes. FTS5 over decrypted content (in memory) |
| Image preview | Yes | Yes | Yes, with EXIF stripped and a thumbnail-only mode |
| Paste as plain text | Yes | No | Yes (⌥Return on a row, or "Paste as text" action) |
| Clear all (keep pinned) | Yes | Yes | Yes |
| Per-item delete | Yes | Yes | Yes |
| Cloud sync | MS account | No | **iCloud, end-to-end encrypted** |
| Cross-device | Win ↔ Win | No | **Mac ↔ Mac ↔ iPhone ↔ iPad** |
| Encryption at rest | No | No | Yes. **AES-256-GCM, key in Secure Enclave** |
| Credential auto-detection | No | No | Yes. Markers + regex + entropy + NL |
| Per-item TTL | No | No | Yes, with countdown UI |
| Screen-record protection | No | No (leaks) | Best effort. Recording can still expose visible content. |
| Source-app attribution | No | No | Yes. Icon and name per item |
| Biometric reveal | No | No | Yes. Touch ID / Optic ID |
| Smart-paste replacing system clipboard | Yes | Yes | Yes (described §4.5) |
| Multi-clip "compose paste" | No | No | Yes (V1.1) |
| Format-stripping | Plain text only | No | Plain text, Markdown round-trip, code-block detect |

### 4.3 Personas

1. **Engineer / power user.** Snippets, paths, tokens, IDs all day. Wants search, pinning, paste-as-plain-text, source attribution.
2. **Privacy-conscious knowledge worker.** Confidential drafts. Wants TTL, redaction, encryption, screen-record safety.
3. **Multi-device Apple user.** Copies on Mac, pastes on iPhone or iPad and back. Wants iCloud sync without a third-party server.

### 4.4 Core User Stories (MVP)

1. As a user I press **⌥⌘V** and see my history newest-first.
2. As a user I can search history by content and by source app.
3. As a user I select an item and (by default) it is auto-pasted into the focused field via a synthesized ⌘V; the system clipboard is also updated so a subsequent manual ⌘V pastes the same item (§4.5). If I declined the Accessibility permission, the clipboard is updated but I press ⌘V myself.
4. As a user I can paste an item as plain text via ⌥Return on a row, or by selecting "Paste as text" from the row's action menu.
5. As a user I can pin an item; pinned items survive clears, reboots, and TTLs.
6. As a user I can set a global TTL and per-category overrides ("credentials 60 s, links 30 d, everything else 7 d").
7. As a user, copies originating from my password manager never appear in history.
8. As a user I can require Touch ID before the panel reveals contents and to reveal masked credential rows.
9. As a user I can lock the app immediately (**⌃⌥⌘L**), wiping in-memory plaintext and forcing re-auth.
10. As a user the app's panel cannot leak via screen recording or screenshots.
11. As a user I get exactly one OS-level prompt (the pasteboard "always allow"). After that the app never bothers me again.
12. As a user my Mac history syncs encrypted to my iPhone and iPad; nothing the vendor or Apple can read leaves my device.
13. As a user I can clear iCloud history from any device and have all devices reflect it within seconds.
14. As a user the default 25-item history can be expanded if I need more — there is a slider in Settings up to 5000.

### 4.5 Smart-Paste Semantics

Moved to the UI design doc: see [`docs/ui-design.md`](../ui-design.md), "Interaction model & smart-paste". In short: selecting an entry rewrites `NSPasteboard.general` (so a manual ⌘V repeats the same item) and, when the Accessibility permission is granted, synthesizes ⌘V into the previously focused app. The prior clipboard item is preserved as the new top-of-history entry, and ⌥Return restricts the paste to plain text.

---

## 5. Information Architecture & Data Model

### 5.1 Entities

```
ClipItem
  id: UUID
  contentRefs: [ContentRef]    // multi-UTI: text, RTF, HTML, image, file URL
  primaryType: enum { text, link, image, file, color, code, credential, other }
  sourceBundleID: String?
  sourceAppName: String?
  sourceDevice: enum { thisMac, otherMac, iPhone, iPad, Handoff }
  capturedAt: Date
  expiresAt: Date?              // computed from category + global rules
  pinned: Bool
  redacted: Bool                // true => stored as masked metadata only
  byteSize: Int
  contentHash: SHA-256          // dedupe + change detection
  classifierLabels: [Label]     // {ApiKey, JWT, CreditCard, Email, ...}
  encryption: { keyId, nonce, tag }
  cloudSyncState: enum { local, syncing, synced, conflict }
```

### 5.3 Storage Layout

- **Primary DB**: SQLite via [GRDB.swift](https://github.com/groue/GRDB.swift) with **SQLCipher** for whole-database AES-256 encryption.
- **Location**: `~/Library/Group Containers/<TeamID>.<bundle>/db/clipboard.sqlite` — excluded from Time Machine and iCloud Drive via xattr.
- **Large blobs (images > 256 KB, files)**: separate AES-256-GCM-encrypted blob files in the same Group Container, key-wrapped by the master key.
- **Master key**: 256-bit symmetric, generated on first launch, with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`. On Apple-silicon / T2 hardware it is **ECIES-wrapped by a permanent, non-extractable Secure Enclave-resident** P-256 key (`.privateKeyUsage` only); only the wrapped blob + `keyID` persist in the Keychain (`SecureEnclaveMasterKeyStore`, feature-11). On older Intel without an SE it stays a raw Keychain generic password (`KeychainMasterKeyStore`, software fallback). The `keyID` is preserved across the raw→wrapped migration so existing sealed rows still open.
- **Search index**: SQLite **FTS5** virtual table over decrypted content, **rebuilt in memory** on unlock, never persisted in plaintext.
- **In-memory representation**: bounded LRU; plaintext purged on lock, on idle timeout, or on the panic hotkey.
- **Dedupe is bump-based, not delete-and-reinsert (fix-16).** `ClipStore.insertOrBump` is the
  capture seam's one commit entry point: inside a single transaction it looks up the incoming
  clip's `content_hash` twin and branches on liveness. A live twin (unexpired or pinned) is
  bumped in place, identity, pin, and payload ciphertext untouched, only `last_seen_at`,
  `expires_at`, and the feature-17 mask columns refresh. An expired unpinned twin is purged
  (its id forwarded to the search index) and the fresh copy inserted in the same transaction.
  No twin is a plain `INSERT`. `INSERT OR REPLACE` is gone from the `items` table; a
  `content_hash` UNIQUE conflict now throws instead of silently destroying the existing row.
  Migration v6 adds an index-only `items_last_seen_at_idx` (both hot recency queries now order
  by `last_seen_at`, not `captured_at`). Detail: [[storage-arch]].

## 7. Technical Stack

### 7.1 Language & Frameworks

- **Swift 6** with strict concurrency (`@MainActor`, actors, structured concurrency).
- **SwiftUI** for the panel, preferences, onboarding. **AppKit** bridges for what SwiftUI doesn't cover: `NSStatusItem`, custom borderless floating `NSPanel`, `NSWindow.sharingType`.
- **Combine + async/await** for the capture pipeline.
- **CryptoKit** for AES-GCM, HKDF, P-256 key wrap. **swift-argon2** (vetted) for the iCloud-sync KDF.
- **Security framework** for Keychain + Secure Enclave (`SecKeyCreateRandomKey` with `kSecAttrTokenIDSecureEnclave`).
- **Vision** for OCR over image clips (so image content is searchable in FTS5).
- **NaturalLanguage** (`NLTagger` + `NLLanguageRecognizer`) for person-name tagging and **NSDataDetector** (Foundation) for phone/address in the NL classifier layer (shipped, feature-08).
- **ScreenCaptureKit / CoreGraphics** for active-recording detection.

### 7.2 Storage

- **SQLite via [GRDB.swift](https://github.com/groue/GRDB.swift)** built with **SQLCipher** (`SQLITE_HAS_CODEC=1`).
- **FTS5** virtual table over decrypted text + OCR'd text + source app name + tags. Rebuilt in memory on unlock; never persisted in plaintext.
- Schema sketch: `items(id, captured_at, expires_at, primary_type, source_bundle_id, sensitive_flag, pinned, ttl_seconds, content_hash, byte_size)`, `payloads(item_id, uti, blob_path_or_inline, nonce, tag)`, `labels(item_id, label)`, `items_fts (USING fts5)`.

### 7.3 Sync

- **CloudKit private database**, per-user. Push via `CKSubscription`.
- App-side **E2EE wrap** of the record payload before upload (§6.2). CloudKit sees ciphertext + minimal metadata only.
- **Device pairing**: device 1 generates the sync passphrase; device 2 enters it (or pairs via a short PIN displayed by device 1 + a CKShare-mediated handshake that transports the wrapped key).
- **Conflict resolution**: last-write-wins on payload (clobbering is fine — both copies were the same paste anyway); union on tags + pin flag.
- **Selective sync**: per-category toggles (e.g., "don't sync credentials"); per-device "receive-only" mode for iOS.

### 7.4 Hotkeys & Global Capture

- Carbon `RegisterEventHotKey` wrapped via [`KeyboardShortcuts`](https://github.com/sindresorhus/KeyboardShortcuts) Swift package — sandbox-friendly, well-maintained.
- Background lifecycle via `SMAppService` LaunchAgent (`LSUIElement = YES`). No `launchctl` plist hand-rolling.

## 8. Sync, Continuity, and the iOS Companion

### 8.1 Sync Surface

- **Mac ↔ Mac**: full read/write; full feature parity.
- **Mac → iPhone/iPad**: full read; selective write (see §8.3).
- **iPhone/iPad ↔ iPhone/iPad**: read/write via CloudKit; same E2EE wrap.

### 8.2 Universal Clipboard (Handoff) Interop

Handoff items appear on `NSPasteboard.general` as if locally copied. We mark `sourceDevice = .Handoff` and otherwise treat them normally. nspasteboard.org markers are honored regardless of origin.

### 8.3 iOS Companion

- iOS's clipboard-access model is **stricter than macOS 26's**: third-party apps can read `UIPasteboard.general` only while in the foreground, and Apple shows a system banner for non-user-initiated reads.
- v1 iOS app is therefore **read-mostly**: it displays the synced history, lets the user *write* a selected item to the system pasteboard (one user-initiated action per paste), and exposes a Share-sheet extension and a keyboard extension for fast paste.
- iOS app uses the same CloudKit container + E2EE wrap.
- iOS-specific UX: a custom keyboard for paste-from-history (still requires "Allow Full Access" — disclosed clearly), and an Action extension for "Send to clipboard history" from any app.

---

## 9. Distribution & Lifecycle

- **Channel**: **Mac App Store only** (see §7.5). No Developer ID channel in v1.
- **Auto-update**: App Store auto-update only. No Sparkle.
- **Versioning**: SemVer. v1 covers MVP from §4.4 + §6 minus multi-clip compose (V1.1) and snippet variables (V1.2).
- **Localization**: EN-only at launch; EN/RU/ES/DE/FR for v1.1 (matches the NL classifier coverage).

---

## 10. Recommended v1 Build Order

1. Capture pipeline + detect-API plumbing + classifier (§5.4, §6.3).
2. Storage: GRDB + SQLCipher + Keychain master key + SE wrap on Apple silicon (§5.3, §6.2).
3. Menu bar UI + **⌥⌘V** panel with search, pin, delete, preview (§4).
4. Smart-paste (§4.5) — first the clipboard-write half (works without any extra permission), then layer in Accessibility-driven auto-paste behind a feature flag so it can be defaulted off if review demands.
5. Security hardening: TTL engine, deny-list, Touch ID gate, panic hotkey, screen-record protections (§6.4, §6.5).
6. Onboarding: macOS 26 pasteboard "always allow" prompt, then the Accessibility prompt (presented as "Enable one-key paste — recommended"). Designed so declining Accessibility still leaves a fully functional app; the second prompt has a clearly labeled "Skip for now" path that does not feel like a dead end.
7. Preferences window.
8. Opt-in CloudKit E2EE sync (Mac ↔ Mac first; iOS companion ships after).
9. iOS companion (§8.3).
10. Localization + accessibility audit.

---

## 11. Open Questions

**Resolved in v4:**
- ~~Distribution channel~~ → **Mac App Store only** (§7.5).
- ~~Auto-paste default~~ → **On by default**; falls back gracefully if Accessibility is declined (§4.5).

**Still open:**
1. **Pricing/business model** — free / one-time / subscription? Affects whether Sync is gated behind a "Pro" tier. MAS-only constrains this to App Store IAP (no Stripe, no Paddle).
2. **Snippet variables** in V1.x — `{{date}}`, `{{clipboard}}`, regex transforms (Alfred / aText feature set)?
3. **OCR languages** in v1 — start with system default + EN, or include EN/RU/ES/DE/FR from launch?
4. **Pasteboard usage-description Info.plist key** — Apple hasn't published the final key as of writing; track WWDC 26 docs to lock this in before submission.
5. **App Store reviewer-notes draft** — needs to be written and rehearsed before first submission; should accompany the submission as a video walkthrough showing exactly when each permission prompt fires.

---

## 11b. UI Mockups (ASCII)

> Moved to [`docs/ui-design.md`](../ui-design.md). That document is the UI design spec: a screen inventory, the interaction / smart-paste model, ASCII mockups for every surface, and a per-surface shipped/planned status. The rendered version with switchable variants is [`docs/ui/ux-design.html`](../ui/ux-design.html), and the build requirements (permissions, App Store risk, status) are in [`docs/feature-implementation.md`](../feature-implementation.md). This file keeps the architecture, security, storage, sync, and platform decisions.

---

## 12. Verification Plan

Design-phase verification (before implementation):

1. **API feasibility prototype** (≤ 50 LOC, disposable): poll `changeCount`, call the macOS 26 `detect` API, exercise `accessBehavior` — confirm the no-byte-read path actually avoids the privacy alert on Tahoe.
2. **Sandbox entitlements rehearsal**: empty Xcode project with the §7.5 entitlement set, confirm App Store Connect's validator accepts it; same for Developer ID + notarytool.
3. **SQLCipher + GRDB build**: confirm Hardened Runtime + Sandbox produce a working encrypted SQLite under both Apple silicon and Intel Tahoe.
4. **CloudKit schema** authored and approved in CloudKit Dashboard before app code begins.
5. **Pasteboard fixture harness** stub: a list of payloads + expected RedactionRule outcomes, signed off by the user before classifier implementation.
6. **Threat-model review** (§6.1) signed off by the user.
7. **Design walkthrough** against the differentiation matrix in §4.2 — each row a checklist item.

---

## 13. Sources

- [Office Watch — macOS 26 clipboard history](https://office-watch.com/2025/macos-26-clipboard-history/)
- [MacRumors — Tahoe 26.1 expanded Spotlight clipboard settings](https://www.macrumors.com/2025/11/04/more-spotlight-clipboard-settings-macos-26-1/)
- [Clipboard Extension — Tahoe clipboard history review](https://clipboardextension.com/articles/macos-tahoe-clipboard-history-review)
- [9to5Mac — macOS 16 clipboard privacy protection](https://9to5mac.com/2025/05/12/macos-16-clipboard-privacy-protection/)
- [MacRumors — Apple to block apps from secretly accessing clipboard](https://www.macrumors.com/2025/05/12/apple-mac-apps-clipboard-change/)
- [Michael Tsai — Pasteboard Privacy Preview in macOS 15.4](https://mjtsai.com/blog/2025/05/12/pasteboard-privacy-preview-in-macos-15-4/)
- [SecurityOnline — iOS-style clipboard permissions on macOS](https://securityonline.info/macos-16-to-get-ios-style-clipboard-permissions-for-enhanced-privacy/)
- [nspasteboard.org — pasteboard convention types](http://nspasteboard.org/)
- [Bitwarden desktop #350 — concealed type on macOS](https://github.com/bitwarden/desktop/issues/350)
- [Maccy — open-source reference clipboard manager](https://github.com/p0deje/Maccy)
- [SaneClip — privacy-first reference](https://github.com/sane-apps/SaneClip)
- [Zetetic — SQLCipher on Apple platforms](https://www.zetetic.net/sqlcipher/sqlcipher-apple/)
- [Apple — Keychain data protection](https://support.apple.com/guide/security/keychain-data-protection-secb0694df1a/web)
- [Windows Forum — Win+V privacy](https://windowsforum.com/threads/windows-11-clipboard-history-privacy-use-win-v-safely-with-sync-off-or-manual.409205/)
- [Aditya Sharma — Enhancing Clipboard Privacy in Windows 11](https://www.adityasharma.ai/enhancing-clipboard-privacy-in-windows-11/)
- [lapcatsoftware — making my app worse because of macOS privacy protections](https://lapcatsoftware.com/articles/2025/5/3.html)
