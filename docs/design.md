# Clipboard Manager for macOS: Conceptual Design & Technical Stack (v4)

The current build is a local Swift macOS clipboard manager. The [approved Swift design](ui/gallery.html#swift-review/latest) and [native acceptance map](engineering/design-acceptance.md) cover the December 2026 implementation. [Local history](engineering/local-history.md) records shipped behavior and limits. Older concept sections describe additional ideas. They do not authorize a new vault, a Rust rewrite or a new visual design.

## 0. macOS Version Targeting

| macOS | Code name | Released | Pasteboard privacy alert? |
|---|---|---|---|
| 15.0 – 15.3 | Sequoia | Sept 2024 | No alert (legacy behavior) |
| 15.4 – 15.x | Sequoia | Mar 2025+ | **Developer preview only**, opt-in via `defaults write <bundle> EnablePasteboardPrivacyDeveloperPreview -bool yes`. Not shown to end users by default. |
| **26.x** | **Tahoe** | Sept 2025 | **Enforced for end users.** Detect APIs and `accessBehavior` are the supported path. Last release supporting Intel Macs. |
| 27.x | (TBD) | Sept 2026 | Apple silicon only. Expect continued tightening. |

> Apple skipped numbering 16–25 to align macOS naming with iOS year-based versions (iOS 26, macOS 26, etc.). There is no macOS 16, 17, 18, 19, 20, 21, 22, 23, 24, or 25.

**Implication:** the app must run cleanly on Sequoia without triggering the dev-preview alert, and should use the new detect/`accessBehavior` APIs on Tahoe and forward. Deployment floors today: both the SwiftPM libraries (`Package.swift`, `.macOS(.v15)`) and the shipping `.app` target with its `Info.plist` (`project.yml`) are pinned at **macOS 15**; CLAUDE.md §5 requires the two to stay in sync. `accessBehavior` is reflected behind `if #available(macOS 15.4, *)` (the version that ships the API; `.unknown` below, and 26 Tahoe enforces the prompt on the same code); a `.alwaysDeny` choice short-circuits capture (feature-07, see §0.5). The async detect APIs are deferred (feature-07b).

---

## 0.5 Implementation Status (v0.1)

The current Swift tree keeps the menu-bar app, history, preview, quick strip, configurable shortcuts, per-category retention, on-device classification, opt-in OCR and watched folders. It adds saving that starts only after setup, durable panic lock, bounded admission, guarded delivery, paged search and a confirmed clear of unpinned history.

See [current behavior](engineering/local-history.md) for the actual protection, retention and recovery contracts. The store uses GRDB and AES-GCM for inline data. Schema v7 authenticates retention and protection metadata and encrypts the optional mask fragments. Schema v8 reassesses existing representations and preserves duplicate protection across older pasteboard format orders. Schema v9 preserves earlier deadlines and tracks revisions, stable ordering, retention rules, Secret origin and reference availability. Plaintext metadata still exists. Do not describe this as whole-database encryption.

Custom text recipes use a separate sandboxed Swift XPC service. A restricted grammar and bounded execution replace the old JavaScriptCore approach. Unavailable or untrusted workers leave the recipe inactive. See the [service and device checks](engineering/copynest-device-checks.md) for pending signed evidence.

Settings has eleven sections: General, View, Activity sets, Filters, Transforms, Capture, Clean Up History, Security, Keyboard, Permissions and Logs. Debug builds with telemetry add Telemetry. The earlier Sync page and onboarding wizard are absent. A seven-step setup guide replaced the wizard. Sync, cloud account setup, JavaScript transforms and key rotation are outside the current application. Logs can export metadata. Release leaves out the ways to start a new filter or transform unless its [build condition](engineering/build-features.md) is set. About and Acknowledgements display GNU GPL v3 or later plus both MIT notices.

The [acceptance record](engineering/delivery-results.md) distinguishes the tested candidate from the remaining device checks. The [guest guide](engineering/copynest-tart.md) covers offline verification and UI acceptance. The [native fixture](engineering/copynest-tests.md) has a distinct target, bundle and data. A signed sandbox and permanent Secure Enclave migration need separate evidence.

## Historical product concept

The original v4 narrative follows. Where older scope, UI examples or packaging plans differ, the current status above takes precedence.

## 1. Executive Summary

A native macOS menu-bar app that delivers Windows 11's clipboard-history experience on Apple's platform, with strong encryption, automatic credential redaction, screen-capture protection, and end-to-end-encrypted iCloud sync to iPhone and iPad.

The product is shaped by three immovable facts:

1. **Windows 11 sets the feature floor.** ⊞-V opens history, items pin, paste-as-plain-text works, sync follows the user across devices. The app must match every one of those features without compromise.
2. **macOS 26 ships its own clipboard history in Spotlight** (30 min / 8 h / 7 d retention, no pinning, plaintext on disk, has leaked through screen recording). The differentiator is therefore **security**, not the existence of history itself.
3. **macOS 26 introduced an iOS-style pasteboard privacy alert.** Apps that read `NSPasteboard.general` outside a user-initiated paste action can be required to re-prompt. The app is designed around the new `accessBehavior` API and the new non-reading **detect** APIs from day one, asks for "always allow" exactly once during onboarding, and never polls more than necessary.

**Current interaction.** Finish or skip setup, after which new copies are saved until you choose Pause. Press **⌥⌘V** to find a recent eligible item, then Return to restore it. Automatic paste depends on Accessibility and the intended target. Lock history before sharing a screen. There is no active cloud transport. See [current behavior](engineering/local-history.md).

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

### 2.3 The macOS 26 Pasteboard Privacy Model

- **`NSPasteboard.accessBehavior`** (read-only, `API_AVAILABLE(macos(15.4))`): the SDK cases are `default` / `ask` / `alwaysAllow` / `alwaysDeny`. Reflects the user's choice for our app; the OS owns it and CopyNest never sets it. CopyNest maps it to its own `PasteboardAccess` (`allow` / `ask` / `deny` / `systemDefault` / `unknown`) at the seam edge: `.alwaysAllow` maps to `allow`, `.alwaysDeny` maps to `deny` (the hardest stop, checked before any read), `.ask` maps to `ask`, and `.default` (no per-app choice recorded yet) maps to `systemDefault` (fix-12; before fix-12 it wrongly mapped to `ask`, which left capture dead behind a stuck notice on a fresh, non-enforcement 15.4+ install). The capture path **defers** only on `ask` rather than reading: it would trip the per-app prompt, so the coordinator reads nothing and surfaces an in-app notice instead (ui-15; see §5.4). `systemDefault` proceeds like `allow`, the OS owns any first-read alert and flips the state to `ask` itself if it decides to prompt. Content is read under `allow`, `systemDefault`, or `unknown`.
- **Detect APIs** examine the pasteboard without reading bytes (the synchronous `types()` UTI list today; the async `detectPatterns`/`detectMetadata` are no-read/no-alert and deferred to feature-07b). Asking for types **does not** trigger the alert.
- **Reading bytes** outside a user-recognized paste gesture **may** trigger the alert if `accessBehavior` ≠ `alwaysAllow`; an `alwaysDeny` choice is honored before any read, and an `ask` choice defers (ui-15) so first launch pops no dialog.
- Reset via `tccutil reset Pasteboard <bundle-id>`.
- Apple has not (as of writing) finalized the public Info.plist key for the usage string. Treat as emerging API.

### 2.4 Standardized Sensitive-Content Markers

| Marker UTI | Meaning | Action |
|---|---|---|
| `org.nspasteboard.ConcealedType` | Confidential (passwords) | **Never store**; visually mask if briefly shown |
| `org.nspasteboard.TransientType` | Will be replaced shortly | **Never store** |
| `org.nspasteboard.AutoGeneratedType` | Programmatic, not a user copy | **Never store** |
| `org.nspasteboard.source` | Originating app bundle id | Attribute (preferred over the frontmost sample when present) and deny-check (fix-14) |

---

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

Moved to the UI design doc: see [`docs/ui-design.md`](ui-design.md), "Interaction model & smart-paste". In short: selecting an entry rewrites `NSPasteboard.general` (so a manual ⌘V repeats the same item) and, when the Accessibility permission is granted, synthesizes ⌘V into the previously focused app. The prior clipboard item is preserved as the new top-of-history entry, and ⌥Return restricts the paste to plain text.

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

### 5.2 Capacity & Size Defaults

| Setting | Default | Range / behavior |
|---|---|---|
| Max items in history | **25** | Slider in Settings, 25 → 5000. Pinned items don't count toward the cap. |
| Max image size per item | **10 MB** (5/10/25/50 in Settings) | A clipboard image often carries several representations (a huge `public.tiff` and a smaller `public.png`); capture stores the ones that FIT and drops oversized siblings, so a screenshot with a fitting PNG still captures (`CaptureCoordinator.handle()`). Only when NO representation fits does it skip and post the one-line, suppressible advisory ("Screenshot not saved, over the cap"; ui-12), carrying size + source only, never the image. Clipboard image capture is itself an opt-out toggle (`captureClipboardImages`, default on, gates before the size check). A non-size capture failure (store-write error, unreadable image) posts the action-needed `clipboardCaptureFailed` notice (req-4). TIFF→PNG transcoding for the only-an-oversized-TIFF case is a tracked follow-up. |
| Max inline text size per representation | 4 MB (`maxInlineTextBytes`) | A copy often advertises several non-image representations at once (plain text, HTML, RTF); capture stores the ones that FIT and drops oversized siblings, the same accumulate-and-continue policy the image row above uses (fix-19). Only when NO representation at all fits (no fitting image, no fitting text) does it skip and post the one-line, suppressible `oversizedTextSkipped` advisory ("Copy not saved, over the cap"), carrying the cap + source only, never the content. There is no overflow blob store for text; an oversized representation is dropped, not spilled to a second tier. |
| Max file-reference size | unlimited (we only store the URL/path bookmark, not the file content) | The referenced file is opened lazily on paste. |
| Eviction policy | **LRU on last_seen_at for unpinned** when the cap is reached | Pinned items are immune to LRU eviction; only TTL or explicit delete removes them. A re-copied (bumped) row moves `last_seen_at` forward, so it is never evicted as "oldest" even if its original `capturedAt` is old (fix-16 C). |

This mirrors Windows 11's capacity defaults exactly while giving the user a generous escape hatch through configuration.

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

### 5.4 Capture Pipeline

```
LaunchAgent timer  (1 Hz default, adaptive)
        │
        ▼
NSPasteboard.changeCount changed?  ── no ──► sleep
        │ yes
        ▼
detect(types:)  ──► known sensitive marker?
   │                    │
   │ ConcealedType  ────┼──► drop, log "skipped: concealed", no byte read
   │ TransientType  ────┤
   │ AutoGeneratedType ─┘
   │
   ▼
read NSPasteboardItem(s)  (one access, all needed UTIs at once)
        │
        ▼
Size check  ─► image > 10 MB? ─► skip + notify user briefly
        │
        ▼
Classifier  ─► sensitive shape detected? ─► apply RedactionRule
        │                                   (drop / store-masked / short-TTL)
        ▼
Fingerprint (v2 framed HMAC)  ─► live twin (unexpired/pinned)? ─► bump in place, done
        │ no live twin
        ▼
expired-unpinned twin? ─► purge twin, forward id to index ─┐
        │ no twin                                          │
        ▼                                                  ▼
Encrypt(payload, masterKey)  ─► persist ClipItem  ◄─────────┘
        │
        ▼
Cap enforcement  ─► count > maxItems(unpinned)? ─► evict LRU unpinned
        │
        ▼
XPC notify UI  +  CloudKit queue (if sync enabled)
```

Two design points:

- The `detect` step happens **before** any byte read. Asking for types is free (no privacy alert) on the privacy-aware releases (the API ships on 15.4 and 26 Tahoe enforces the prompt); reading bytes is the gated action. Marker-tagged items are filtered without ever reading their content. Before even that, `CaptureCoordinator.handle` reflects the user's `accessBehavior` via `pasteboardAccess` (gated `15.4+`): an `.alwaysDeny` choice short-circuits as the `accessDenied` skip with no read at all (feature-07).
- **Consent-gated read (ui-15).** Between the type-only checks and the first content read there is one more gate: on `.ask` (the user has been asked and the per-app choice is still undecided) the coordinator reads nothing and skips as the content-free `.accessUndecided`, posting a `clipboardAccessNeeded` notice instead of tripping the OS prompt. A fresh install that has never triggered the alert reports `.default`, which maps to the internal `systemDefault` state and proceeds like `.allow` (fix-12): the OS owns any first-read alert and flips the state to `.ask` itself if it decides to prompt. Content is read under `.allow`, `systemDefault`, or pre-15.4 `.unknown`. The gate sits AFTER the marker/denied-source checks, so a concealed copy under `.ask` still skips for its precise marker with no spurious permission nag. This is the no-launch-prompt invariant: a fresh launch reads no clipboard content and the recording detector is not started, so first start pops no dialog. Detail: [[permission-deferral-arch]].
- **Adaptive polling**: 1 Hz at idle, 4 Hz briefly after focused-app change (`NSWorkspace.didActivateApplicationNotification`), back to 1 Hz after 5 s of no copy activity. CPU and battery cost is negligible; perceived latency stays under 250 ms.
- **Single-read snapshot, changeCount-rechecked (fix-13).** `CaptureCoordinator.handle` pins the pasteboard's `changeCount` as its first statement, gates everything above on that one `types()` list, then reads each advertised payload exactly once into local variables that feed both the classifier and the stored `ContentRef`s (the bytes a clip is judged by and the bytes it is stored as are the same read). Immediately after the read phase, and before the first `await`, it rereads the live `changeCount` and compares it back to the pinned value; a mismatch discards the whole capture as `SkipReason.staleRead` (no store, no index entry, no notice), so a pasteboard mutation mid-capture (a marker-bearing secret arriving between the type check and the byte read included) can never land in history half-classified. The self-write path is closed the same way: `PasteCoordinator` calls `PasteboardPoller.beginSelfWrite()` BEFORE its synchronous pasteboard write and `endSelfWrite(_:)` after, so the poller refuses to tick while a self-write is in flight and never re-captures CopyNest's own re-placed clip. Detail: [[paste-delivery-arch]].
- **Declared-source deny check and attribution (fix-14).** The frontmost-sampled bundle id (passed into `handle` from `AppDelegate`'s `NSWorkspace` sample) is checked against `deniedBundleIDs` early, alongside the marker check, both before the `.ask` gate. A second signal, the pasteboard-declared `org.nspasteboard.source` value, is read once from the snapshot right after the `.ask` gate and before the first content read, so nothing is read at all on the `.deny`/`.ask` paths (preserving ui-15's no-read-under-ask guarantee). That declared value is ORed into the same deny check, catching a deny-listed app that copies from the background while an allowed app stays frontmost (the frontmost-only check above misses this case). When present and non-empty, the declared source also wins attribution over the frontmost sample for the stored row's `sourceBundleID`; a differing declared source drops the app name rather than mislabel it, since there is no headless-derivable display name for a bare bundle id, and the same attributed name feeds the activity-log line so a misattributed row never names the wrong frontmost app. Residual limit: an app that declares no source at all and copies from the background is still attributed to, and evades the deny check under, whichever app is frontmost; there is no third signal `NSPasteboard` offers here, and closing it needs the copying app to cooperate. Both deny-check arms compare `deniedBundleIDs` (a `Set<String>`) with exact, case-sensitive equality; a case-differing bundle id matches neither arm.
- **Pause is a consent boundary, not a delay (fix-15).** Before the `changeCount` diamond above even runs, a paused poller has already stopped ticking: `PasteboardPoller.setPaused(true)` leaves the loop `Task` running (there is nothing to restart) but gates every tick out, and freezes `lastChangeCount` so nothing accumulates while paused. `setPaused(false)` re-syncs `lastChangeCount` to the live `changeCount` before ticking resumes, so the item on the pasteboard when the user hits Resume is treated exactly like whatever was on the pasteboard at launch: never captured. `ScreenshotWatcher.setPaused` gates the folder-watch entry point the same way: `handleEvent` (and the mid-flight `ingest` recheck right after `awaitStableSize`, before any read or store) no-ops while paused, and resume re-baselines every watched folder's `lastSeen` set to the files present right now, so a screenshot that landed mid-pause reads as already-seen rather than queued for capture. `AppDelegate.togglePause` awaits both `setPaused` calls in one `Task`, closing a race in the earlier stop()/start() Task pair where a resume's `start()` could land before a pending pause's `stop()`, get no-op'd by the live task, and then be killed by the late `stop()` anyway ("pause can't be resumed"). See `docs/plan/fix-15-pause-semantics.md`.
- **Dedupe correctness: framed fingerprint, bump not replace (fix-16).** The dedupe MAC now
  runs over a framed v2 input, a fixed domain tag then each advertised `uti`/payload pair
  length-prefixed, so neither a split-boundary concatenation collision nor a same-bytes-
  different-UTI collision can MAC-collide. One-time dedupe amnesty: a pre-fix row's unframed
  digest can never equal a v2 digest, so its first re-copy after upgrade simply inserts a
  fresh row beside it rather than matching; the old row ages out through its own TTL,
  eviction, or manual delete. `insertOrBump` replaces the former single-row `recentHash`
  check and `INSERT OR REPLACE`: a re-copy of any live (unexpired or pinned) row bumps it in
  place, and a re-copy of an expired unpinned row purges that row (forwarding its id to the
  search index) before inserting fresh, so no path deletes a row as a side effect of insert.
  Detail: [[storage-arch]], [[capture-arch]].
- **Credential TTL is one number everywhere (fix-17).** The `.shortTTL` branch reads
  `settings.categoryTTLs[.credential]` at capture time instead of a hardcoded 60 s constant, so
  a user who raised (or set to forever) the credential retention gets that value the moment a
  secret is captured, not just on a later Move to Secure. The 60 s constant survives only as the
  fallback for a genuinely absent map entry, which the categoryTTLs backfill above makes
  unreachable in practice. Detail: [[settings-arch]], [[capture-arch]].
- **Uniform oversized-sibling policy (fix-19).** The phase-2 payload loop no longer aborts the
  whole capture on the first oversized NON-image representation; it accumulates it into its own
  tracking list and continues, mirroring the image-representation handling above, so a browser
  image copy carrying a small text, a fitting PNG, and a huge inline-data-URI `public.html` keeps
  the fitting siblings instead of losing the whole clip to the one oversized one. Only when
  nothing at all fits does the empty-refs branch report a skip or failure, in a fixed arm order:
  `.oversizedImage` (an image rep was in play) outranks `.unreadableImage` (an advertised image
  produced no bytes, the louder never-suppressible failure) outranks the new `.oversizedText`
  advisory outranks a true `.empty`. The pre-existing fix-13 D3 changeCount recheck still runs
  before this whole block, so a stale read is discarded before any of these arms are reached.
  Detail: [[capture-arch]], [[notifications-arch]] (`oversizedTextSkipped`).

---

## 6. Security Architecture

### 6.1 Threat Model

| Adversary | In scope? | Mitigation |
|---|---|---|
| Brief unsupervised access to unlocked Mac | Yes | Idle auto-lock, optional Touch ID reveal, panic hotkey ⌃⌥⌘L |
| Forensic recovery of disk after theft (FileVault on) | Yes | DB encrypted independently of FileVault; key bound to login keychain; Secure Enclave wrap on Apple silicon |
| Malware running with same UID | Partial | Sandbox + Keychain ACLs limit reach. Honest limitation: a same-UID keylogger sees what we capture too. |
| Network adversary (sync mode) | Yes | E2EE: passphrase-derived key (Argon2id) wraps record key; CloudKit only sees ciphertext |
| Apple, the project itself, any vendor | Yes (zero-knowledge) | No telemetry by default; keys never leave device unwrapped; CloudKit ciphertext is opaque |
| Co-resident apps reading the pasteboard | Out of scope | OS-level alert handles this; the app does not duplicate that work |
| **Screen capture / screen recording / screen sharing** | Yes | **Layered defense, see §6.5** |
| Lost iPhone / iPad with synced history | Yes | E2EE. Wiping the app on a lost device plus key rotation removes access |

### 6.2 Cryptography

- **Items at rest**: AES-256-GCM, unique 96-bit nonce per item, AAD = item id + UTI list.
- **DB file**: SQLCipher (AES-256, PBKDF2-HMAC-SHA512), key from Keychain.
- **iCloud sync**: client-side wrap with key derived from user's sync passphrase via **Argon2id** (memory ≥ 64 MB, t ≥ 3, p = 1). CloudKit private DB stores only opaque ciphertext + metadata (timestamp, item id, size). The user's iCloud Keychain is *not* used to store the sync passphrase — the passphrase exists only in user memory + (optionally) the local Keychain on each device, gated by Touch ID.
- **Key rotation**: master key rotation lazily re-encrypts items in a background queue. Sync passphrase rotation re-encrypts the wrapping layer and pushes new ciphertext to CloudKit.
- **Secure deletion**: deleting an item destroys its key wrap entry — the on-disk ciphertext becomes unrecoverable. Periodic `VACUUM` after bulk deletes.

**Implementation status (v0.1).** Live today: per-item **AES-256-GCM** (`CryptoBox`, key in the Keychain), a **keyed-HMAC dedupe fingerprint** so the on-disk `content_hash` cannot be used to confirm guessed values, and the **Secure Enclave key wrap** on Apple-silicon / T2 hardware (feature-11). With the SE wrap shipped the master key no longer sits in the Keychain as plaintext: a permanent, non-extractable SE P-256 key (`.privateKeyUsage` only — silent unwrap, never the Touch-ID lock) ECIES-wraps the 256-bit master key (`SecKeyCreateEncryptedData`/`SecKeyCreateDecryptedData`, `.eciesEncryptionCofactorVariableIVX963SHA256AESGCM`), and only the 113-byte wrapped blob + the `keyID` persist (`service = ai.copynest.MasterKey.wrapped`). A `MasterKeyStoreFactory` picks `SecureEnclaveMasterKeyStore` on SE hardware and the software `KeychainMasterKeyStore` (raw key, unchanged) on older Intel. A one-time idempotent migration lifts any existing raw Keychain key, re-wraps it under the SE key **preserving the `keyID`** (so `CryptoBox`'s AAD is unchanged and every existing sealed row still opens), writes the wrapped blob durably, then deletes the raw item last (crash-safe). The permanent SE key only succeeds in the properly-signed, sandboxed `.app`; under `swift test`/`make run` the create returns `-34018` and the store falls back to the software path, so the SE path requires manual verification in a signed app (the unsigned smoke run keeps using the raw key). **fix-20 hardened store selection and Keychain access.** Both stores now drive their Keychain item through a shared `KeychainItemEngine` sitting on the narrow `KeychainItemClient` seam (`SystemKeychainItemClient` is the only file that spells `kSecUseDataProtectionKeychain`); the engine reads the **data-protection keychain first**, where `ThisDeviceOnly` is actually enforced, and falls back to the legacy file keychain (today's unconditional store) only where DP is unreachable. `MasterKeyStoreFactory.make()` now inspects COMMITTED Keychain state (wrapped/raw item presence, checked across both domains) BEFORE consulting the SE capability probe: a durable committed choice always outranks a live probe that can blip, closing a defect where a transient probe failure routed to the software store and silently orphaned SE-wrapped history. The probe is consulted only in the genuinely fresh cell, where neither item is committed anywhere. Key creation is add-only with duplicate-refetch convergence on `errSecDuplicateItem` (first writer wins, safe against a cross-process creation race); `rotate()` is removed from `MasterKeyStoring` and both stores, since an unconditional delete-then-add could destroy a key another process just committed. A legacy-only item migrates into the data-protection keychain lazily, inside the normal load path: add, read back and byte-verify, delete the legacy copy last, then write a `<service>.dpMigrated` tombstone, so a later unsigned run that cannot reach DP sees the tombstone, fails loud, and never mints a duplicate key over already-migrated history. Dated correction (2026-07-25): an empirical audit (ad-hoc-signed probe binary) found `errSecMissingEntitlement` (-34018) only on a DP ADD; an unsigned process's DP presence/fetch reads instead return `errSecItemNotFound`, mapped to `.absent`. The tombstone check now fires whenever DP fails to answer `.present` (both the `.absent` and `.error` shapes), not only on an explicit DP error. A present item whose value or keyID fails to parse now throws `corruptItem(KeyItemCorruption)` naming the field shape, never the old `keychainFailure(errSecSuccess)`, and is never treated as absent, the same never-mint invariant extended one layer down from a failed unwrap. Detail: [[security-arch]]; plan: `docs/plan/fix-20-master-key-store-hardening-detailed.md`. **fix-21 makes a decrypt read's failure visible without changing its fail-soft behavior.** Every `CryptoBox.open` failure a read path hits (a foreign `key_id`, ciphertext/tag tamper, or a structurally invalid blob) is classified by the pure `DecryptFailureClass.classify` into `keyMismatch` / `authFailure` / `corruptPayload`; the row's stored `key_id` (now read back on every content SELECT, previously write-only) only REFINES the class after the failure, never gates whether the open is attempted, so visibility can never become data loss. `HistoryQuery` debounces per `(itemID, class)` for the app session and delivers exactly one metadata-only summary per query pass through a data-out sink, which `AppDelegate` turns into one unmuteable `security` log line plus a suppressible, count-coalescing `decryptFailure` advisory. A broken row lists inline as "Can't read this item," never masked (it isn't a secret) and never silently blank or missing (the defect this closes). Separately, `AppDelegate` now logs which store arm actually unwrapped the master key from truthful `KeyProvenance` (`loadOrCreateReporting()`) instead of inferring it from the store's concrete type, which used to log "(Secure Enclave)" even on a launch that had silently degraded to software wrapping. A release build (never DEBUG, so `swift test`/`make run` stay quiet) additionally posts a non-suppressible `secureEnclaveFallback` advisory when that degrade happens, via a per-kind `isSuppressible` override on the notice engine (the first advisory severity that can never be muted). A tombstoned (already-migrated-elsewhere) Keychain item now throws a dedicated error case instead of a synthesized `errSecMissingEntitlement`. Detail: [[security-arch]], [[storage-arch]], [[notifications-arch]]; plan: `docs/plan/fix-21-decrypt-failure-surfacing-detailed.md`. Not yet wired: **SQLCipher** DB-file encryption (which would also encrypt the metadata columns); acceptance test: copy `clipboard.sqlite` off-device and confirm it is unreadable (no metadata, no hashes) without the Keychain key. **Binding constraint on the planned sync (§8):** `char_count`, `mask_head`, and `mask_tail` are device-local metadata and MUST be excluded from any future sync payload; a syncing device re-derives them locally from its own plaintext rather than receiving them over the wire.

### 6.3 Sensitive-Content Detection (layered, all on-device)

1. **Marker layer (cheapest, runs on detect-types result)**: nspasteboard.org markers → never store.
2. **Source layer**: bundle-id allowlist of known credential-stamping apps (1Password, Bitwarden, Dashlane, KeePassXC, Apple Passwords) → treat as credential category even without markers.
3. **Format layer (regex)**: API keys, JWTs, AWS keys (AKIA…), GCP service account JSON, SSH private blocks, credit cards (Luhn-validated), IBAN, US SSN, GitHub PATs (`ghp_…`), Slack tokens (`xox[baprs]-…`), `.env` lines, `Authorization: Bearer …`.
4. **Entropy layer**: Shannon entropy ≥ **4.0 bits/char** on tokens of length ≥ 20 and no whitespace → classify as **high-entropy secret**. Tuned to fire on random tokens (`A8f...`) and not on natural-language prose. Skipped when the format layer already labeled the item. The flat 4.0 threshold is the theoretical maximum for a 16-symbol alphabet, so on its own it structurally can't catch a real hex token (a 64-char random hex secret measures roughly 3.79 bits/char, always under the bar no matter how random the bytes are), so **fix-18** adds a dedicated alphabet-aware rule beside it: a trimmed, single-case hex-only candidate (all `0-9a-f` or all `0-9A-F`) of at least 32 characters that isn't a pure digit run classifies as a hex secret regardless of its measured entropy. Digits-only strings stay excluded (Luhn / the PII phone detector keep owning them); any dash already fails "hex-only," so canonical dashed UUIDs need no separate exclusion. One precedence exception: when the format layer's only hit is IBAN and the hex rule also fires (an uppercase 32-34-char hex token whose first four characters happen to look like an IBAN's country-code-plus-checksum prefix), the hex-secret read wins, since a genuine hex-only IBAN tops out around 24 characters and can never reach the 32-char floor. Accepted false positives, all masked rather than missed since a credential-shaped row is maskable/revealable, never dropped: 40-hex git SHAs, un-dashed 32-hex UUIDs, an all-same-character hex run, and fullwidth Unicode hex letters (the SDK's `isHexDigit` accepts the fullwidth forms). Full rule detail, the precedence table, and the collision-probability estimate: [[classifier-arch]].
5. **Natural-language layer** (shipped, feature-08): person names via `NLTagger` `.nameType` (EN-gated through `NLLanguageRecognizer`); phone numbers and postal addresses via Foundation's `NSDataDetector` (language-agnostic). A hit is **not** auto-redacted but tagged (`.personName` / `.phoneNumber` / `.postalAddress`, rule `Tag`) and files the clip under `PrimaryType.personalInfo` so the user can filter it ("Personal" pill) or set its category TTL (default 7 days). The stage runs behind an injectable `PIITagging` seam (`Classifier/PIITagging.swift`, mirroring `ScreenRecordingDetector`'s live-edge/pure-decision split) and is skipped when the format or entropy layer already claimed the item (they return first). v1 scope: person names are **EN only** (RU/ES/DE/FR is feature-08b); `NLTagger`'s `.placeName` / `.organizationName` are **out of scope** (noisy, not a personal contact detail); email stays the format layer's (no double-emit). On-device, no permission, no entitlement.

> Each layer's outcome maps to a **RedactionRule**: `Drop` (never store), `StoreMasked` (metadata only — kind, length, source app — content discarded), `ShortTTL` (store encrypted, masked in list, Touch ID to reveal), or `Tag` (store normally, attach a label for filtering). Defaults: marker → `Drop`. source → `ShortTTL`. format → `ShortTTL` for credentials, `Tag` for PII. entropy → `ShortTTL` (including the fix-18 hex-secret shape rule). NL → `Tag`. All defaults are user-overridable per category in Settings → Security. `ShortTTL`'s expiry is `categoryTTLs[.credential]` (default 60 s), read live at capture time (fix-17), not a fixed constant: the same number Settings ▸ Security shows, which the user can raise or set to forever.

> **User override, "Move to Secure" (shipped, feature-14).** The automatic layers can miss a secret the user recognizes (an internal URL, a passphrase the entropy layer let through). A per-row **Move to Secure** action reclassifies any stored item to `PrimaryType.credential` after the fact, in place. It is the explicit user escalation that complements feature-08: PII tagging is tag-only (a `.personalInfo` row stays previewable and pasteable), whereas this turns a row into a real secret. The secret consequences follow from the category, not from new gates: after the reclassify and a panel reload, the existing `primary_type == .credential` gates mask the row in the list and detail, gate its reveal/paste/copy behind Touch ID, and stamp `ConcealedType` on paste. The whole operation is one atomic metadata UPDATE plus a search-index drop: it flips `primary_type` and otherwise leaves the row alone, including `expires_at` (fix-09: a secured clip keeps its original expiry, pinned or not, instead of being cut down to the credential category TTL the moment it's protected, since manually securing an existing clip isn't the same act as a fresh credential capture), and the app drops the row from the in-memory search index so its plaintext is no longer searchable this session (without that drop, searching the secret's text would confirm the row, a confirmation-oracle leak). It is **not** re-encryption: the ciphertext, nonce, tag, the keyed-HMAC `content_hash`, and `key_id` stay byte-identical (the seal AAD is item id + UTI, category-free), so the payload still decrypts and dedupe is intact. It only ever escalates protection (text to secret), refuses an already-`.credential` row (one-way), keeps the item's position (`captured_at` is unchanged), and logs exactly one metadata-only `security` line carrying no content and not the row id. Surfaced as the row-menu item and an inline shield button (ui-17, the UI consumer of this engine). Un-marking is a deliberate follow-up, not in v1. Detail: [[move-to-secure-arch]].

### 6.4 Auth, Lock, and In-Memory Hygiene

- **Idle auto-lock**: configurable timeout (default 5 min) wipes the in-memory plaintext LRU and the in-memory FTS5 index; re-opening the panel requires Touch ID / Optic ID (if enabled) or simply re-decrypting from the on-disk DB (key still in Keychain).
- **Panic hotkey** (default ⌃⌥⌘L): immediately wipes in-memory state, re-locks Touch-ID-gated reveals, and dismisses the panel.
- **Re-key on demand**: Settings → Security → "Rotate encryption key" generates a new master key, lazily re-encrypts items in the background, and zeroes the prior key. Planned, unbuilt. fix-20 removed the `rotate()` primitive this would have leaned on: it minted a new key and overwrote the committed Keychain item with no re-encryption, a data-loss footgun once any production path could reach it. This feature needs its own two-phase re-encrypt-then-retire API against the `KeychainItemEngine` seam.
- **No plaintext logging, ever.** OSLog messages carry only item IDs, sizes, and category labels — never content. Crash reports go through Apple's first-party reporter (opt-in) and contain no payload data.
- **Historical plaintext memory hygiene (fix-11, superseded by transient row clearing on hide).** Swift `String`/`Data` are immutable copy-on-write values that also transit NSString bridges, the classifier's tokenizer buffers, SQLite statement memory, and JavaScriptCore internals, so deterministic byte-zeroing is not achievable from application code. CopyNest binds scope and triggers instead: which named property may hold plaintext, and the exact call that drops it. Any `memset`-style erasure of a Swift `String` is security theater and is not attempted anywhere in this codebase. Hiding the panel runs a shared `wipeTransientContent()`: it cancels the detail/search/reveal/openURL/gated-paste tasks first, so no in-flight decrypt can land into a wiped slot, then clears the detail body, peek, revealed plaintext, the search needle, and the thumbnail cache. It deliberately keeps the row list, which holds only mask-gated preview strings, the same exposure class the popover carries. Locking is a strict superset of the hide wipe, additionally dropping the row arrays, the search index, the selection, and the last-used transform, so the idle-lock timer converts "hidden and idle" into "locked and wiped." Starting a screen recording clears any already-revealed plaintext and cancels an in-flight reveal, and a reveal that begins while a recording is active is refused before it decrypts, closing a gap where a reveal in flight at recording-start could otherwise land fresh plaintext into the slot after the mask engaged; recording end resurrects nothing, the user re-reveals with fresh consent. One piece of residue is accepted rather than chased: SwiftUI `@State` thumbnails in the panel's retained, `orderOut`-hidden view hierarchy survive a plain hide, because a hidden retained hierarchy never fires `onDisappear`. Locking clears them structurally instead, by destroying the row identities (`rows = []`).
- **Settings ▸ Permissions makes the grant state visible (ui-13).** A read-only Permissions pane shows the live state of every grant the app relies on, grouped by who controls it (app-managed toggles, the OS-managed Accessibility / clipboard-access grants, the always-on guarantees from this section, and the not-in-use iCloud set). The OS owns the TCC grants, so the pane never claims to grant them in process: it reflects the live status and deep-links to System Settings. The launch-at-login row reads the live OS login-item state rather than the stored flag, the pre-15.4 clipboard state reads "Managed by macOS 15.4+" (never "denied"), and the pane carries metadata only (counts and status pips, never a folder name, a bundle id, or clipboard content). No new entitlement. Detail: [[ui-settings-arch]].

### 6.5 Screen-Capture / Screen-Recording Protection

Apply `ScreenCaptureExclusion` to windows containing history. Its Release path fixes the sharing type at `.none`. Only a Debug process can opt into visual test capture. [Apple cautions against relying on this legacy window setting](https://developer.apple.com/documentation/appkit/nswindow/sharingtype-swift.enum/none) to hide a window.

Recording detection is optional and heuristic. It needs the user's grant. Monitor while either the panel or menu popover is visible and invalidate pending previews on detection. Lock history before sharing a screen. Never guarantee invisibility across recording tools.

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

### 7.5 Build, Packaging, Distribution

The Swift package targets macOS 15.0. XcodeGen wraps the app with hardened runtime. Keep the platform floor in `Package.swift`, `project.yml` and `Info.plist` aligned. Pin dependencies with `Package.resolved`. The current graph needs a Swift 6.1 or later toolchain.

| Declared entitlement | Purpose |
|---|---|
| `com.apple.security.app-sandbox` | App Sandbox |
| `com.apple.security.files.user-selected.read-only` | Read a user-selected watched folder |
| `com.apple.security.files.bookmarks.app-scope` | Reopen a security-scoped folder bookmark |
| `keychain-access-groups` | Access the existing application Keychain namespace |

The app has no CloudKit, cloud container, outgoing network or App Group entitlements. Automatic delivery uses the Accessibility runtime grant. Production signing and distribution require the owner's identity, channel decision and separate acceptance. The first-party privacy manifest is part of the application bundle.

### 7.6 Testing

Run SwiftPM unit tests in both configurations and the [isolated native test](engineering/copynest-tests.md). Check the actual menu app with synthetic data separately. Use the [headless Tart runbook](engineering/copynest-tart.md) for launches, evidence and teardown.

### 7.7 Observability

- **No telemetry by default.**
- Local rotating OSLog logs scrubbed of payload content (IDs + sizes only).
- **In-app activity log (feature-16 shipped; Settings ▸ Logs view = ui-19, shipped).**
  A metadata-only `LogStore` in the history DB (the additive `v3` `app_log` table)
  records the important app actions (captures/pastes, skips, expiries, security
  events, behaviour-changing settings, startup with version, plus a DEBUG-only line
  listing the live escape hatches) and every notice transition plus the action
  taken. Two ingress paths feed it: an injected `AppLog` shim for app actions and
  `NoticeCenter.onLog` for notices (which replaced feature-15's `os.Logger` stub).
  Metadata only by construction: a capture line carries the source app, type, byte
  size, and (for files) filenames, never the clipboard payload; a credential paste
  carries no length. Retention and the recorded level floor are build-keyed and read
  from an injected policy (the floor is enforced at write): DEBUG keeps ~2,000
  entries / 90 days down to `.debug`; RELEASE keeps ~500 / 30 days and floors at
  Info. Plaintext at rest (no entry is sensitive); SQLCipher (§6 / feature-10)
  covers it for free since it is the same DB. The read-only Settings ▸ Logs Timeline
  that surfaces it (ui-19, shipped) reads `LogStore.recent` / `clear` / `export`.
  Detail: [[logging-arch]].
- Crash reporting: Apple's first-party reporter only, opt-in, no payload symbolication.

---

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

> Moved to [`docs/ui-design.md`](ui-design.md). That document is the UI design spec: a screen inventory, the interaction / smart-paste model, ASCII mockups for every surface, and a per-surface shipped/planned status. The rendered version with switchable variants is [`docs/ui/ux-design.html`](ui/ux-design.html), and the build requirements (permissions, App Store risk, status) are in [`docs/feature-implementation.md`](feature-implementation.md). This file keeps the architecture, security, storage, sync, and platform decisions.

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
